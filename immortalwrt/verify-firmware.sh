#!/usr/bin/env bash
# Verify the installed-package view of the produced firmware, not just workflow success.
set -euo pipefail

bin_dir="${1:-openwrt/bin/targets/x86/64}"

fail() {
	echo "FIRMWARE VERIFICATION FAILED: $*" >&2
	exit 1
}

rootfs="$(find "$bin_dir" -maxdepth 1 -type f -name '*rootfs.tar.gz' -print -quit)"
manifest="$(find "$bin_dir" -maxdepth 1 -type f -name '*.manifest' -print -quit)"
[[ -s "$rootfs" ]] || fail "rootfs tarball is missing"
[[ -s "$manifest" ]] || fail "package manifest is missing"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
tar -xzf "$rootfs" -C "$tmp"

# The legacy package manager and its metadata/dependency shims must not ship.
for path in bin/opkg usr/bin/opkg sbin/opkg usr/sbin/opkg etc/opkg lib/opkg usr/lib/opkg lib/apk/packages/opkg.conffiles; do
	[[ ! -e "$tmp/$path" && ! -L "$tmp/$path" ]] || fail "legacy opkg path remains: /$path"
done

# APK must remain available as the sole package manager.
[[ -x "$tmp/usr/bin/apk" ]] || fail "apk executable is missing"
[[ -d "$tmp/lib/apk/db" ]] || fail "apk package database is missing"
if grep -Eq '^opkg[[:space:]]' "$manifest"; then
	fail "opkg is listed in the built package manifest"
fi
grep -Eq '^apk-openssl[[:space:]]' "$manifest" || fail "apk-openssl is missing from manifest"

# Argon must be gone from the installed package set and from the filesystem,
# not merely disabled at runtime.
if grep -Eiq '^[^[:space:]]*argon' "$manifest"; then
	fail "Argon package remains in the built manifest"
fi
argon_paths="$(find "$tmp" -iname '*argon*' -print -quit)"
[[ -z "$argon_paths" ]] || fail "Argon payload remains in rootfs: ${argon_paths#"$tmp"}"

# MaoFan must be present in the image, with the theme activated by default.
for path in \
	www/luci-static/maofan/theme.js \
	www/luci-static/resources/view/maofan/overview.js \
	www/luci-static/resources/maofan/core.js \
	usr/share/ucode/luci/template/themes/maofan/header.ut \
	usr/libexec/maofan-stun \
	usr/libexec/maofan-upgrade.sh \
	usr/libexec/maofan-run \
	etc/init.d/maofan-collector \
	etc/config/maofan \
	usr/share/rpcd/acl.d/luci-app-maofan.json; do
	[[ -e "$tmp/$path" ]] || fail "MaoFan payload is missing: /$path"
done
theme_hook="$tmp/etc/uci-defaults/99-luci-theme-maofan"
[[ -x "$theme_hook" ]] || fail "final MaoFan first-boot theme hook is missing"
grep -q 'luci.main.mediaurlbase=/luci-static/maofan' "$theme_hook" ||
	fail "default-theme uci-defaults does not select MaoFan"

# The previous image shipped a 30- MaoFan hook plus an upstream 30_ Argon hook;
# filename order let Argon overwrite the default on first boot.  Require the
# final theme-setting hook in the produced rootfs to be our 99- MaoFan hook.
last_theme_hook="$(
	find "$tmp/etc/uci-defaults" -maxdepth 1 -type f \
		-exec grep -Il 'luci\.main\.mediaurlbase' {} + | LC_ALL=C sort | tail -n 1
)"
[[ "$last_theme_hook" = "$theme_hook" ]] ||
	fail "MaoFan 99- hook is not the final first-boot theme writer: ${last_theme_hook#"$tmp"}"

# The patched maintenance helper must not retain opt-in opkg code paths.
if grep -qi 'opkg' "$tmp/usr/libexec/maofan-upgrade.sh"; then
	fail "MaoFan updater still contains opkg references"
fi

for package in luci-theme-maofan luci-app-maofan maofan-data maofan-stun luci-app-openclash; do
	grep -Eq "^${package}[[:space:]]" "$manifest" || fail "manifest lacks ${package}"
done

# HomeLab OS must ship as a complete local package, but never with site
# settings, authentication state, environment secrets or metrics history.
for path in \
	usr/local/bin/homelab-agent \
	usr/share/homelab-os/dist/index.html \
	usr/share/homelab-os/site.example.json \
	usr/share/homelab-os/build-info \
	usr/share/homelab-os/haproxy-homelab.cfg \
	etc/init.d/homelab-agent \
	etc/init.d/homelab-guardian \
	etc/init.d/homelab-https \
	etc/uci-defaults/90-homelab-https \
	usr/lib/lua/luci/controller/homelab_os.lua \
	lib/upgrade/keep.d/homelab-os; do
	[[ -e "$tmp/$path" ]] || fail "HomeLab OS payload is missing: /$path"
done
[[ -x "$tmp/usr/local/bin/homelab-agent" ]] || fail "HomeLab OS agent is not executable"
[[ -L "$tmp/usr/local/bin/homelab-guard" ]] || fail "HomeLab OS guardian symlink is missing"
[[ "$(readlink "$tmp/usr/local/bin/homelab-guard")" = "homelab-agent" ]] ||
	fail "HomeLab OS guardian symlink has an unexpected target"
file "$tmp/usr/local/bin/homelab-agent" | grep -q 'ELF 64-bit LSB executable, x86-64' ||
	fail "HomeLab OS agent is not an x86-64 ELF binary"
file "$tmp/usr/local/bin/homelab-agent" | grep -q 'statically linked' ||
	fail "HomeLab OS agent is not statically linked"
grep -Eq '^homelab-os[[:space:]]' "$manifest" || fail "manifest lacks homelab-os"
grep -Eq '^haproxy[[:space:]]' "$manifest" || fail "manifest lacks haproxy"
grep -q 'bind 0.0.0.0:8443 ssl' "$tmp/usr/share/homelab-os/haproxy-homelab.cfg" ||
	fail "HomeLab HTTPS reverse proxy listener is missing"
grep -q 'entry({"admin", "services", "homelab-os"}' "$tmp/usr/lib/lua/luci/controller/homelab_os.lua" ||
	fail "HomeLab OS LuCI menu entry is missing"
grep -q 'homelab-https enable' "$tmp/etc/uci-defaults/90-homelab-https" ||
	fail "HomeLab HTTPS first-boot hook does not enable its service"
for path in \
	etc/homelab-os/site.json \
	etc/homelab-os/auth.json \
	etc/homelab-os/agent.env \
	etc/homelab-os/homelab-metrics.db \
	etc/homelab-safeops; do
	[[ ! -e "$tmp/$path" && ! -L "$tmp/$path" ]] ||
		fail "private HomeLab OS state was baked into the image: /$path"
done

echo "Installed package count: $(grep -c '^[^[:space:]]' "$manifest")"
echo "Selected package versions:"
grep -E '^(apk-openssl|apk|homelab-os|luci-app-openclash|luci-theme-maofan|luci-app-maofan|maofan-data|maofan-stun)[[:space:]]' "$manifest" || true
echo "Verified: APK present, no opkg/Argon payload, MaoFan 99- hook is final, HomeLab OS payload is complete and no private HomeLab state was shipped."
