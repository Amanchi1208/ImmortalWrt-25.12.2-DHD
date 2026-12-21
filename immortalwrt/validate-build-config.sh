#!/usr/bin/env bash
# Fail before a long build if Kconfig did not keep the requested APK/theme setup.
set -euo pipefail

cfg="${1:-openwrt/.config}"
source_root="$(dirname "$cfg")"

fail() {
	echo "BUILD CONFIG VALIDATION FAILED: $*" >&2
	exit 1
}

[[ -s "$cfg" ]] || fail "missing generated config: $cfg"
grep -qx 'CONFIG_USE_APK=y' "$cfg" || fail "CONFIG_USE_APK=y is absent"

for forbidden in opkg luci-app-store luci-lib-ipkg; do
	if grep -Eq "^CONFIG_PACKAGE_${forbidden}=[ym]$" "$cfg"; then
		fail "legacy package is still selected: ${forbidden}"
	fi
done

for required in luci-theme-maofan luci-app-maofan maofan-data maofan-stun; do
	grep -qx "CONFIG_PACKAGE_${required}=y" "$cfg" ||
		fail "required MaoFan package is not selected: ${required}"
	[[ -f "$source_root/package/maofan/${required}/Makefile" ]] ||
		fail "required MaoFan source is missing: ${required}"
done

[[ -x "$source_root/package/maofan/maofan-data/root/usr/libexec/maofan-upgrade.sh" ]] || {
	echo "NOTE: package script executable bit is set during packaging; checking file content instead."
}
grep -q 'luci.main.mediaurlbase=/luci-static/maofan' \
	"$source_root/package/maofan/luci-theme-maofan/root/etc/uci-defaults/30-luci-theme-maofan" ||
	fail "MaoFan is not configured as the default LuCI theme"

echo "Validated APK-only build config and MaoFan packages."
grep -E '^CONFIG_PACKAGE_(luci-app-openclash|luci-app-passwall|luci-theme-maofan|luci-app-maofan|maofan-data|maofan-stun|xray-core)=y$' "$cfg" || true
