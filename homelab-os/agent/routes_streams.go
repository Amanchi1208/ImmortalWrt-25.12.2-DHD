package main

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	gw "homelab-agent/internal/gateway"
	"homelab-agent/internal/httpx"
	"log"
	"net/http"
	"net/url"
	"strconv"
	"strings"
	"sync"
	"time"
)

const (
	proxyDownDuration = gw.ProxyDownDuration
	proxyDownWarmup   = gw.ProxyDownWarmup
	proxyUpDuration   = gw.ProxyUpDuration
	proxyUpWarmup     = gw.ProxyUpWarmup
)

type (
	proxyBenchMeta  = gw.ProxyBenchMeta
	proxyDownResult = gw.ProxyDownResult
	proxyUpResult   = gw.ProxyUpResult
)

var (
	orderedBenchMirrors = gw.OrderedBenchMirrors
	probeProxyBenchMeta = gw.ProbeProxyBenchMeta
)

type streamsRoutes struct{ a *Agent }

func (h streamsRoutes) register(mux *http.ServeMux) {
	mux.HandleFunc("/api/v1/speedtest/stream", h.handleSpeedtestStream)
	mux.HandleFunc("/api/v1/proxy-speedtest/stream", h.handleProxySpeedtestStream)
}

func setSSEHeaders(w http.ResponseWriter) {
	w.Header().Set("Content-Type", "text/event-stream")
	w.Header().Set("Cache-Control", "no-store, no-transform")
	w.Header().Set("Connection", "keep-alive")
	w.Header().Set("X-Accel-Buffering", "no")
}

func (h streamsRoutes) handleSpeedtestStream(w http.ResponseWriter, r *http.Request) {
	a := h.a
	if r.Method != http.MethodGet {
		writeAPIError(w, http.StatusMethodNotAllowed, httpx.CodeMethodNotAllowed, "method not allowed")
		return
	}
	flusher, ok := w.(http.Flusher)
	if !ok {
		writeAPIError(w, http.StatusInternalServerError, httpx.CodeInternalError, "streaming unsupported")
		return
	}
	setSSEHeaders(w)

	var sseMu sync.Mutex
	closed := false
	sendSSE := func(payload map[string]any) {
		sseMu.Lock()
		defer sseMu.Unlock()
		if closed {
			return
		}
		b, _ := json.Marshal(payload)
		_, _ = fmt.Fprintf(w, "data: %s\n\n", b)
		flusher.Flush()
	}

	sendSSE(map[string]any{"phase": "ping", "message": "正在连接" + a.siteConfig().SpeedNodeDisplayLabel() + "..."})
	stopHB := make(chan struct{})
	hbDone := make(chan struct{})
	go func() {
		defer recoverTask("speedtest_heartbeat")
		defer close(hbDone)
		ticker := time.NewTicker(4 * time.Second)
		defer ticker.Stop()
		for {
			select {
			case <-stopHB:
				return
			case <-r.Context().Done():
				return
			case <-ticker.C:
				sendSSE(map[string]any{"phase": "keepalive"})
			}
		}
	}()
	res, saved, err := (gatewayBridge{a}).runWAN(r.Context(), func(event wanEvent) {
		payload := map[string]any{"phase": event.Phase, "ms": event.Ms, "mbps": event.Mbps}
		if event.Message != "" {
			payload["message"] = event.Message
		}
		sendSSE(payload)
	})
	close(stopHB)
	<-hbDone
	if err != nil {
		log.Printf("streams: wan speedtest failed: %v", err)
		msg := "外网测速未完成，请稍后重试"
		if strings.Contains(err.Error(), "正在进行中") {
			msg = "已有测速或探测正在进行中，请稍候"
		}
		sendSSE(map[string]any{"phase": "error", "error": msg})
	} else {
		sendSSE(map[string]any{"phase": "done", "result": res, "historySaved": saved})
	}
	sseMu.Lock()
	closed = true
	sseMu.Unlock()
}

func parseProxySpeedtestParams(r *http.Request) (target string, streams int, sourcePref string) {
	target = strings.TrimSpace(r.URL.Query().Get("node"))
	streams = 6
	if rawStreams := strings.TrimSpace(r.URL.Query().Get("streams")); rawStreams != "" {
		if n, err := strconv.Atoi(rawStreams); err == nil {
			streams = min(max(n, 1), 8)
		}
	}
	sourcePref = strings.ToLower(strings.TrimSpace(r.URL.Query().Get("source")))
	if sourcePref != "cloudflare" && sourcePref != "vultr" && sourcePref != "cachefly" {
		sourcePref = "auto"
	}
	return target, streams, sourcePref
}

func (h streamsRoutes) handleProxySpeedtestStream(w http.ResponseWriter, r *http.Request) {
	a := h.a
	if r.Method != http.MethodGet {
		writeAPIError(w, http.StatusMethodNotAllowed, httpx.CodeMethodNotAllowed, "method not allowed")
		return
	}
	flusher, ok := w.(http.Flusher)
	if !ok {
		writeAPIError(w, http.StatusInternalServerError, httpx.CodeInternalError, "streaming unsupported")
		return
	}
	target, streams, sourcePref := parseProxySpeedtestParams(r)
	if target == "" {
		writeAPIError(w, http.StatusBadRequest, httpx.CodeBadRequest, "missing node")
		return
	}
	setSSEHeaders(w)
	sendSSE := func(payload map[string]any) {
		b, _ := json.Marshal(payload)
		_, _ = fmt.Fprintf(w, "data: %s\n\n", b)
		flusher.Flush()
	}

	select {
	case a.ops.proxyTestSem <- struct{}{}:
		defer func() { <-a.ops.proxyTestSem }()
	case <-r.Context().Done():
		return
	}

	speedGroup := h.a.siteConfig().SpeedTest.ProxyGroup
	var (
		resolvedLeaf, speedTarget, prevSel = h.resolveProxySpeedTarget(target, speedGroup)
		meta                               proxyBenchMeta
		downRes                            proxyDownResult
		upRes                              proxyUpResult
	)
	sendSSE(map[string]any{"phase": "ping", "node": target, "resolvedNode": resolvedLeaf})

	latencyMs, aborted := h.measureProxyLatency(r.Context(), resolvedLeaf)
	if aborted {
		return
	}
	latencyOk := latencyMs > 0
	sendSSE(map[string]any{"phase": "ping_done", "latencyMs": latencyMs, "latencyOk": latencyOk, "resolvedNode": resolvedLeaf})

	inSpeedGroup := speedTarget != ""
	if inSpeedGroup {
		if restore, switched := h.switchSpeedtestGroup(speedGroup, speedTarget, prevSel); switched {
			defer restore()
			proxyURL, proxyErr := readNikkiMixedProxyURL()
			if proxyErr != nil || proxyURL == nil {
				sendSSE(map[string]any{"phase": "error", "error": "无法解析本地代理地址，已中止测速防止误走直连"})
				return
			}
			cfg := gw.ProxyWorkerConfig{
				ProxyURL:   proxyURL.String(),
				Streams:    streams,
				SourcePref: sourcePref,
			}
			runRes, runErr := (gatewayBridge{a}).runProxy(r.Context(), cfg, func(ev gw.ProxyEvent) {
				switch ev.Phase {
				case "meta":
					if ev.Meta != nil && (ev.Meta.ExitIP != "" || ev.Meta.ExitColo != "") {
						sendSSE(map[string]any{
							"phase": "meta", "exitIp": ev.Meta.ExitIP, "colo": ev.Meta.ExitColo, "asOrg": ev.Meta.ExitOrg,
							"streams": streams, "source": sourcePref, "node": target, "resolved": resolvedLeaf,
						})
					}
				case "down":
					sendSSE(map[string]any{"phase": "down", "ms": ev.Ms, "mbps": ev.Mbps, "avgMbps": ev.AvgMbps, "streams": streams})
				case "up":
					sendSSE(map[string]any{"phase": "up", "ms": ev.Ms, "mbps": ev.Mbps})
				}
			})
			if r.Context().Err() != nil {
				return
			}
			if runErr != nil {
				log.Printf("streams: proxy speedtest failed: %v", runErr)
				msg := "代理测速未完成，请稍后重试"
				if errors.Is(runErr, gw.ErrProxySpeedBusy) {
					msg = gw.ErrProxySpeedBusy.Error()
				}
				sendSSE(map[string]any{"phase": "error", "error": msg})
				return
			}
			meta, downRes, upRes = runRes.Meta, runRes.Down, runRes.Up
		}
	}

	historySaved := h.saveProxySpeedHistory(target, resolvedLeaf, streams, latencyMs, downRes, upRes)
	var upMbpsVal any
	if upRes.UpOK {
		upMbpsVal = upRes.UpMbps
	}
	sendSSE(map[string]any{
		"phase": "done", "ok": latencyOk || downRes.ThroughputOK,
		"latencyOk": latencyOk, "throughputOk": downRes.ThroughputOK, "downloadOk": downRes.ThroughputOK,
		"uploadOk": upRes.UpOK, "upOk": upRes.UpOK, "historySaved": historySaved,
		"routed": inSpeedGroup, "node": target, "resolvedNode": resolvedLeaf,
		"latencyMs": latencyMs, "downMbps": downRes.DownMbps, "peakDownMbps": downRes.PeakDownMbps,
		"upMbps": upMbpsVal, "bytes": downRes.BytesRead, "streams": streams, "source": downRes.UsedSource,
		"exitIp": meta.ExitIP, "colo": meta.ExitColo, "asOrg": meta.ExitOrg,
		"timestamp": time.Now().In(cstZone).Format("15:04:05"),
		"result":    map[string]any{"downMbps": downRes.DownMbps, "upMbps": upMbpsVal, "latencyMs": latencyMs, "jitterMs": 0},
	})
}

func (h streamsRoutes) resolveProxySpeedTarget(target, speedGroup string) (resolvedLeaf, speedTarget, prevSel string) {
	ob := opsBridge(h)
	ob.refreshMihomoMeta(true)
	mi := ob.readMihomoCached()
	type mProxy struct {
		Type string   `json:"type"`
		Now  string   `json:"now"`
		All  []string `json:"all"`
	}
	parsed := make(map[string]mProxy, len(mi.Proxies))
	for k, raw := range mi.Proxies {
		var mp mProxy
		if json.Unmarshal(raw, &mp) == nil {
			parsed[k] = mp
		}
	}
	resolvedLeaf = target
	for range 6 {
		mp, ok := parsed[resolvedLeaf]
		if !ok || mp.Now == "" {
			break
		}
		resolvedLeaf = mp.Now
	}
	sg, hasSpeedGroup := parsed[speedGroup]
	if !hasSpeedGroup {
		return resolvedLeaf, "", ""
	}
	prevSel = sg.Now
	for _, item := range sg.All {
		if item == target {
			return resolvedLeaf, target, prevSel
		}
	}
	if resolvedLeaf != "" && resolvedLeaf != target {
		for _, item := range sg.All {
			if item == resolvedLeaf {
				return resolvedLeaf, resolvedLeaf, prevSel
			}
		}
	}
	return resolvedLeaf, "", prevSel
}

func (h streamsRoutes) measureProxyLatency(ctx context.Context, resolvedLeaf string) (int, bool) {
	var samples []int
	for range 2 {
		if ctx.Err() != nil {
			return 0, true
		}
		if d := h.a.measureMihomoNodeDelay(ctx, resolvedLeaf); d > 0 {
			samples = append(samples, d)
		}
	}
	if len(samples) == 0 {
		return 0, false
	}
	sum := 0
	for _, d := range samples {
		sum += d
	}
	return sum / len(samples), false
}

func (h streamsRoutes) switchSpeedtestGroup(speedGroup, speedTarget, prevSel string) (func(), bool) {
	ob := opsBridge(h)
	putSelection := func(ctx context.Context, group, target string) bool {
		pl, _ := json.Marshal(map[string]string{"name": target})
		r, err := ob.mihomoReqCtx(ctx, http.MethodPut, "/proxies/"+url.PathEscape(group), bytes.NewReader(pl))
		if err != nil {
			return false
		}
		_ = r.Body.Close()
		return r.StatusCode < 400
	}
	now := func(ctx context.Context, group string) (string, bool) {
		r, err := ob.mihomoReqCtx(ctx, http.MethodGet, "/proxies/"+url.PathEscape(group), nil)
		if err != nil {
			return "", false
		}
		defer r.Body.Close()
		if r.StatusCode >= 400 {
			return "", false
		}
		var cur struct {
			Now string `json:"now"`
		}
		if json.NewDecoder(r.Body).Decode(&cur) != nil || cur.Now == "" {
			return "", false
		}
		return cur.Now, true
	}
	readMode := func(ctx context.Context) (string, bool) {
		r, err := ob.mihomoReqCtx(ctx, http.MethodGet, "/configs", nil)
		if err != nil {
			return "", false
		}
		defer r.Body.Close()
		if r.StatusCode >= 400 {
			return "", false
		}
		var cfg struct {
			Mode string `json:"mode"`
		}
		if json.NewDecoder(r.Body).Decode(&cfg) != nil {
			return "", false
		}
		mode := strings.ToLower(strings.TrimSpace(cfg.Mode))
		return mode, mode != ""
	}
	patchMode := func(ctx context.Context, mode string) bool {
		pl, _ := json.Marshal(map[string]string{"mode": mode})
		r, err := ob.mihomoReqCtx(ctx, http.MethodPatch, "/configs", bytes.NewReader(pl))
		if err != nil {
			return false
		}
		_ = r.Body.Close()
		return r.StatusCode < 400
	}
	withTimeout := func(fn func(context.Context) bool) bool {
		ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second)
		defer cancel()
		return fn(ctx)
	}

	// In rule mode, changing only the selected speed-test group does not
	// change the actual route through the local mixed listener. Remember
	// the global dispatcher first so the test can temporarily force this
	// one group without touching the user's routing rules.
	prevMode, modeOK := "", false
	_ = withTimeout(func(ctx context.Context) bool {
		prevMode, modeOK = readMode(ctx)
		return modeOK
	})
	prevGlobal, globalOK := "", false
	_ = withTimeout(func(ctx context.Context) bool {
		prevGlobal, globalOK = now(ctx, "GLOBAL")
		return globalOK
	})
	useGlobal := modeOK && globalOK && prevMode != "direct"

	globalSwitched, modeSwitched := false, false
	restore := func() {
		restoreCtx, cancel := context.WithTimeout(context.Background(), 3*time.Second)
		defer cancel()
		if modeSwitched {
			if curMode, ok := readMode(restoreCtx); ok && curMode == "global" && !patchMode(restoreCtx, prevMode) {
				log.Printf("streams: restore mode %s failed", prevMode)
			}
		}
		if globalSwitched {
			if cur, ok := now(restoreCtx, "GLOBAL"); ok && cur == speedGroup && prevGlobal != "" && !putSelection(restoreCtx, "GLOBAL", prevGlobal) {
				log.Printf("streams: restore GLOBAL %s failed", prevGlobal)
			}
		}
		if cur, ok := now(restoreCtx, speedGroup); ok && cur == speedTarget && prevSel != "" && prevSel != speedTarget && !putSelection(restoreCtx, speedGroup, prevSel) {
			log.Printf("streams: restore %s failed", speedGroup)
		}
	}

	if !withTimeout(func(ctx context.Context) bool { return putSelection(ctx, speedGroup, speedTarget) }) {
		return nil, false
	}
	if useGlobal {
		// Selecting the speed group in GLOBAL only affects traffic in global
		// mode. Restore both values if either switch is rejected.
		if !withTimeout(func(ctx context.Context) bool { return putSelection(ctx, "GLOBAL", speedGroup) }) {
			restore()
			return nil, false
		}
		globalSwitched = true
		if prevMode != "global" {
			if !withTimeout(func(ctx context.Context) bool { return patchMode(ctx, "global") }) {
				restore()
				return nil, false
			}
			modeSwitched = true
		}
	}
	return restore, true
}

func (h streamsRoutes) saveProxySpeedHistory(target, resolvedLeaf string, streams, latencyMs int, downRes proxyDownResult, upRes proxyUpResult) bool {
	if !downRes.ThroughputOK {
		return false
	}
	label := target
	if resolvedLeaf != "" && resolvedLeaf != target {
		label = fmt.Sprintf("%s → %s", target, resolvedLeaf)
	}
	var upPtr *float64
	if upRes.UpOK {
		u := upRes.UpMbps
		upPtr = &u
	}
	srcTag := "cloudflare-proxy"
	if downRes.UsedSource != "" {
		srcTag = downRes.UsedSource + "-proxy"
	}
	_, herr := h.a.appendSpeedHistory(SpeedHistoryItem{
		Type:        "proxy",
		DownMbps:    downRes.DownMbps,
		UpMbps:      upPtr,
		LatencyMs:   float64(latencyMs),
		JitterMs:    0,
		Target:      label,
		Device:      fmt.Sprintf("%s (%dT)", h.a.siteConfig().GatewayDeviceLabel(), streams),
		Source:      srcTag,
		DownBytes:   downRes.TotalBytes,
		UpBytes:     upRes.TotalBytes,
		DownSamples: downRes.Samples,
		UpSamples:   upRes.Samples,
	})
	return herr == nil
}
