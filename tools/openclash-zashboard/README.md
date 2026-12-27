# OpenClash package with the official Zashboard v3.30.0

This recipe rebuilds **only** `luci-app-openclash` against the exact
ImmortalWrt 25.12.2/dhd.3 package set. It does not rebuild or modify the
published firmware image.

## Pinned inputs

- ImmortalWrt 25.12.2 x86_64 SDK:
  `4d4631f134c2f27215a91aa7ef5bf9a01ea96c2450d3b8a5c38048c32462ac60`
- ImmortalWrt LuCI commit:
  `5ee584a3bab1e8766c1adc9e0aae260ee766584d`
- OpenClash upstream version: `0.48.002`
- Rebuilt package version: `0.48.002.3`
- Zashboard official release: `v3.30.0`
- Zashboard `dist.zip`:
  `1f91c014e61e768240a86ad0a9bd565b247ec5a0e26b125fb5d19076682905b7`

The full official `dist.zip` (322 files, including fonts) replaces the
vendored files under `/usr/share/openclash/ui/zashboard`. Its entry bundle is
`assets/index-dYB51AKU.js`, SHA-256
`92ec5d1ac3bf697edeab14c70b99dd504727b0eed35eaf6dd1509836fbc47520`.
Nothing is fetched from the dashboard updater at runtime.

## Packaging fixes

OpenClash's generic `pre-upgrade` hook saves `/usr/share/openclash/ui` to
`/tmp/openclash_ui`, and its `uci-defaults` hook copies that backup back after
the new package is unpacked. A router that previously used Zashboard's
runtime updater would therefore overwrite the newly packaged files and also
keep old, untracked JS bundles. The build patches both sides:

1. `Package/$(PKG_NAME)/preinst` removes the old Zashboard directory after
   saving its backup, so the APK payload is installed into a clean directory.
2. `root/etc/uci-defaults/luci-openclash` discards the UI backup instead of
   restoring it. The existing OpenClash configuration backup/restore is
   unchanged.

The local package version is raised to `0.48.002.3`, so APK recognizes it as
an upgrade from the dhd.3 stock `0.48.002` and from intermediate rebuilds.

## Result and verification

The workflow `.github/workflows/build-openclash-zashboard-apk.yml` runs
`build.sh` on GitHub Actions and uploads the final APK, `SHA256SUMS`, and
`build-info.txt`. Run `52065313158` succeeded on the official SDK.

Final APK: `luci-app-openclash-0.48.002.3.apk`, 15,888,051 bytes,
SHA-256 `c18625ef243db5ab9801ca28b9328658a0e235f07b8a76215d162bb07667eb85`.

On VM106 (dhd.3, real topology) the package was upgraded from stock
`0.48.002` with a runtime-updated 32-file Zashboard. After upgrade:

- installed package version was `0.48.002.3`; 805 packages remained;
- `/usr/share/openclash/ui/zashboard` had exactly 322 files, all owned by
  the APK, with the official entry bundle above and the old runtime bundle
  absent;
- the HTTP dashboard at port `9090/ui/zashboard/` served that entry bundle
  and returned 404 for the old bundle;
- `/etc/config/openclash` and `/etc/openclash/Custom_Clash_Full.yaml` hashes
  were unchanged, OpenClash/Mihomo and its watchdog remained running, and
  Google/YouTube/GitHub HTTPS checks still succeeded.

This is a package-level rebuild; release `v25.12.2-dhd.3` and its firmware
EFI, manifest and checksums do not change. The original package is restored
by rolling the validation VM back to snapshot `pre-openclash-zash-20261227`.
