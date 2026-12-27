package main

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync"
	"testing"
)

func TestSwitchSpeedtestGroupUsesAndRestoresGlobal(t *testing.T) {
	const speedGroup = "测速工具"
	var mu sync.Mutex
	mode, global, speed := "rule", "DIRECT", "DIRECT"

	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		mu.Lock()
		defer mu.Unlock()
		switch {
		case r.Method == http.MethodGet && r.URL.Path == "/configs":
			_ = json.NewEncoder(w).Encode(map[string]string{"mode": mode})
		case r.Method == http.MethodPatch && r.URL.Path == "/configs":
			var body struct {
				Mode string `json:"mode"`
			}
			if json.NewDecoder(r.Body).Decode(&body) == nil {
				mode = body.Mode
			}
			w.WriteHeader(http.StatusNoContent)
		case r.URL.Path == "/proxies/GLOBAL":
			if r.Method == http.MethodGet {
				_ = json.NewEncoder(w).Encode(map[string]any{"now": global, "all": []string{"DIRECT", speedGroup}})
				return
			}
			var body struct {
				Name string `json:"name"`
			}
			if r.Method != http.MethodPut || json.NewDecoder(r.Body).Decode(&body) != nil || body.Name == "" {
				http.Error(w, "bad request", http.StatusBadRequest)
				return
			}
			global = body.Name
			w.WriteHeader(http.StatusNoContent)
		case r.URL.Path == "/proxies/"+speedGroup:
			if r.Method == http.MethodGet {
				_ = json.NewEncoder(w).Encode(map[string]string{"now": speed})
				return
			}
			var body struct {
				Name string `json:"name"`
			}
			if r.Method != http.MethodPut || json.NewDecoder(r.Body).Decode(&body) != nil || body.Name == "" {
				http.Error(w, "bad request", http.StatusBadRequest)
				return
			}
			speed = body.Name
			w.WriteHeader(http.StatusNoContent)
		default:
			http.NotFound(w, r)
		}
	}))
	defer srv.Close()

	a := rhcNewAgent(t, srv.URL)
	sh := streamsRoutes{a}
	restore, ok := sh.switchSpeedtestGroup(speedGroup, "[香港] ₆", "🎯 全球直连")
	if !ok || restore == nil {
		t.Fatal("switchSpeedtestGroup did not switch")
	}
	mu.Lock()
	got := []string{mode, global, speed}
	mu.Unlock()
	want := []string{"global", speedGroup, "[香港] ₆"}
	if strings.Join(got, "|") != strings.Join(want, "|") {
		t.Fatalf("during test = %v, want %v", got, want)
	}

	restore()
	mu.Lock()
	got = []string{mode, global, speed}
	mu.Unlock()
	want = []string{"rule", "DIRECT", "🎯 全球直连"}
	if strings.Join(got, "|") != strings.Join(want, "|") {
		t.Fatalf("after restore = %v, want %v", got, want)
	}
}
