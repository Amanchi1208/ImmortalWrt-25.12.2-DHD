# OpenClash package with an updated Zashboard frontend

This recipe rebuilds **only** `luci-app-openclash` on top of the dhd.3
ImmortalWrt 25.12.2 package set. The published firmware image is untouched.

Pinned inputs:

- ImmortalWrt 25.12.2 x86_64 SDK: `4d4631f134c2f27215a91aa7ef5bf9a01ea96c2450d3b8a5c38048c32462ac60`
- ImmortalWrt LuCI commit: `5ee584a3bab1e8766c1adc9e0aae260ee766584d`
- OpenClash upstream version: `0.48.002`
- Zashboard release: `v3.30.0`
- Zashboard `dist.zip`: `1f91c014e61e768240a86ad0a9bd565b247ec5a0e26b125fb5d19076682905b7`

The local package version is `0.48.002.1`. Only the vendored files under
`/usr/share/openclash/ui/zashboard` are replaced, with the official full
`dist.zip` (bundled fonts). Nothing is fetched at runtime.

The workflow `.github/workflows/build-openclash-zashboard-apk.yml` runs
`build.sh` on GitHub Actions and uploads the resulting APK, `SHA256SUMS`, and
`build-info.txt`. This is a package-level rebuild; the firmware release
`v25.12.2-dhd.3` does not change.
