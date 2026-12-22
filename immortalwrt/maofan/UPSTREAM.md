# MaoFan packages vendored for the DHD x86_64 build

- Upstream: https://github.com/huladabang/luci-theme-maofan
- Upstream tag: `v1.3.2`
- Upstream commit: `b462e42bf99ee4f79a8592eab0c0f06af734decb`
- Vendored packages: `luci-theme-maofan` 1.3.2, `luci-app-maofan` 1.3.2,
  `maofan-data` 1.3.2, `maofan-stun` 1.3.1.
- The upstream LICENSE and NOTICE are included beside the packages.

Local changes for this firmware:

1. `luci-theme-maofan/root/etc/uci-defaults/99-luci-theme-maofan` registers
   the theme and sets `luci.main.mediaurlbase=/luci-static/maofan`.  The `99-`
   prefix makes it the final first-boot theme hook, so upstream Bootstrap and
   any other earlier theme defaults cannot overwrite MaoFan.  Argon is not
   built into this firmware and the theme's removal fallback no longer points
   at Argon.
2. The maintenance helper `maofan-upgrade.sh` always uses its existing
   `install_via_unpack` path. Dormant opkg detection, installer and status
   handling were removed; APK firmware remains the only target.
3. The MaoFan app's software shortcut no longer falls back to the retired
   `admin/system/opkg` route.

These packages are copied into `openwrt/package/maofan` by `diy-part1.sh`;
they are not downloaded from a moving branch during the image build.
