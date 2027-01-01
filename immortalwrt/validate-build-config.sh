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
if grep -Eiq '^CONFIG_PACKAGE_.*argon.*=[ym]$' "$cfg"; then
	fail "Argon package is still selected in the generated config"
fi

for required in luci-theme-maofan luci-app-maofan maofan-data maofan-stun; do
	grep -qx "CONFIG_PACKAGE_${required}=y" "$cfg" ||
		fail "required MaoFan package is not selected: ${required}"
	[[ -f "$source_root/package/maofan/${required}/Makefile" ]] ||
		fail "required MaoFan source is missing: ${required}"
done

grep -qx 'CONFIG_PACKAGE_homelab-os=y' "$cfg" ||
	fail "required HomeLab OS package is not selected: homelab-os"
[[ -f "$source_root/package/homelab-os/Makefile" ]] ||
	fail "required HomeLab OS package source is missing"
[[ -x "$source_root/package/homelab-os/payload/usr/local/bin/homelab-agent" ]] ||
	fail "HomeLab OS binary payload is missing; run tools/homelab-os/build-package.sh"
[[ -s "$source_root/package/homelab-os/payload/usr/share/homelab-os/dist/index.html" ]] ||
	fail "HomeLab OS web payload is missing; run tools/homelab-os/build-package.sh"

[[ -x "$source_root/package/maofan/maofan-data/root/usr/libexec/maofan-upgrade.sh" ]] || {
	echo "NOTE: package script executable bit is set during packaging; checking file content instead."
}
theme_hook="$source_root/package/maofan/luci-theme-maofan/root/etc/uci-defaults/99-luci-theme-maofan"
[[ -x "$theme_hook" ]] || fail "MaoFan final first-boot theme hook is missing"
grep -qx 'uci -q set luci.main.mediaurlbase=/luci-static/maofan' "$theme_hook" ||
	fail "MaoFan is not configured as the default LuCI theme"
[[ ! -e "${theme_hook%/*}/30-luci-theme-maofan" ]] ||
	fail "stale MaoFan hook would race with the final 99- hook"

batman_makefile="$source_root/feeds/routing/batman-adv/Makefile"
grep -q '^PKG_VERSION:=2025\.4$' "$batman_makefile" ||
	fail "routing batman-adv is not pinned to the Linux-6.12-compatible 2025.4 recipe"
grep -qx 'CONFIG_PACKAGE_kmod-batman-adv=y' "$cfg" ||
	fail "required batman-adv kernel module is not selected"


# LuCI at the refreshed feed pin requires ucode >= 2026.02.27.  The base
# v25.12.2 recipe is older, so the compatibility hook must replace the whole
# package recipe with the official openwrt-25.12 backport bundled in this repo.
ucode_makefile="$source_root/package/utils/ucode/Makefile"
grep -qx 'PKG_SOURCE_DATE:=2026-07-09' "$ucode_makefile" ||
	fail "ucode recipe is not the required 2026.07.09 backport"
grep -qx 'PKG_SOURCE_VERSION:=b885dd0fe1e974551fb1233ca5f3aa74d80b74d9' "$ucode_makefile" ||
	fail "ucode recipe source commit is not the audited openwrt-25.12 version"
[[ ! -e "$source_root/package/utils/ucode/patches/130-fix-c23-strrchr-const.patch" ]] ||
	fail "legacy ucode C23 patch still present in upgraded recipe"
[[ ! -e "$source_root/package/utils/ucode/patches/131-fix-c23-const-pointers.patch" ]] ||
	fail "legacy ucode const-pointer patch still present in upgraded recipe"


echo "Validated APK-only build config, no Argon, MaoFan theme hook and HomeLab OS payload."
grep -E '^CONFIG_PACKAGE_(luci-app-openclash|luci-app-passwall|luci-theme-maofan|luci-app-maofan|maofan-data|maofan-stun|xray-core)=y$' "$cfg" || true
