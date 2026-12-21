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
grep -q 'luci.main.mediaurlbase=/luci-static/maofan' \
	"$tmp/etc/uci-defaults/30-luci-theme-maofan" ||
	fail "default-theme uci-defaults is missing"

# The patched maintenance helper must not retain opt-in opkg code paths.
if grep -qi 'opkg' "$tmp/usr/libexec/maofan-upgrade.sh"; then
	fail "MaoFan updater still contains opkg references"
fi

for package in luci-theme-maofan luci-app-maofan maofan-data maofan-stun luci-app-openclash; do
	grep -Eq "^${package}[[:space:]]" "$manifest" || fail "manifest lacks ${package}"
done

echo "Installed package count: $(grep -c '^[^[:space:]]' "$manifest")"
echo "Selected package versions:"
grep -E '^(apk-openssl|apk|luci-app-openclash|luci-theme-maofan|luci-app-maofan|maofan-data|maofan-stun)[[:space:]]' "$manifest" || true
echo "Verified: APK present, no opkg payload, MaoFan baked in and selected as default theme."
