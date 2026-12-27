#!/usr/bin/env bash
set -euo pipefail

# Rebuild only the LuCI OpenClash package on top of the exact ImmortalWrt
# 25.12.2 recipe used by the dhd.3 image, with the static Zashboard frontend
# replaced by a pinned official release. The firmware itself is not rebuilt.

SDK_URL="https://downloads.immortalwrt.org/releases/25.12.2/targets/x86/64/immortalwrt-sdk-25.12.2-x86-64_gcc-14.3.0_musl.Linux-x86_64.tar.zst"
SDK_SHA256="4d4631f134c2f27215a91aa7ef5bf9a01ea96c2450d3b8a5c38048c32462ac60"
LUCI_COMMIT="5ee584a3bab1e8766c1adc9e0aae260ee766584d"
OPENCLASH_UPSTREAM_VERSION="0.48.002"
OPENCLASH_PACKAGE_VERSION="0.48.002.3"
ZASHBOARD_VERSION="v3.30.0"
ZASHBOARD_ZIP_SHA256="1f91c014e61e768240a86ad0a9bd565b247ec5a0e26b125fb5d19076682905b7"
ZASHBOARD_RELEASE_URL="https://github.com/Zephyruso/zashboard/releases/download/${ZASHBOARD_VERSION}/dist.zip"

REPO_ROOT="$(git rev-parse --show-toplevel)"
WORK_DIR="${RUNNER_TEMP:-/tmp}/openclash-zashboard-build"
OUT_DIR="${REPO_ROOT}/openclash-zashboard-out"
LOG_FILE="${WORK_DIR}/compile.log"

mkdir -p "${WORK_DIR}" "${OUT_DIR}"
rm -rf "${WORK_DIR}"/*
find "${OUT_DIR}" -mindepth 1 -maxdepth 1 -type f -delete

echo "== Download official ImmortalWrt SDK =="
curl --fail --location --silent --show-error --retry 5 --retry-delay 5 \
  --output "${WORK_DIR}/sdk.tar.zst" "${SDK_URL}"
echo "${SDK_SHA256}  ${WORK_DIR}/sdk.tar.zst" | sha256sum -c -
tar --zstd -xf "${WORK_DIR}/sdk.tar.zst" -C "${WORK_DIR}"
SDK_DIR="$(find "${WORK_DIR}" -mindepth 1 -maxdepth 1 -type d -name 'immortalwrt-sdk-*' -print -quit)"
if [ -z "${SDK_DIR}" ]; then
  echo "ERROR: ImmortalWrt SDK directory was not found after extraction" >&2
  exit 1
fi
echo "SDK_DIR=${SDK_DIR}"

echo "== Check out pinned luci-app-openclash source at ${LUCI_COMMIT} =="
git init "${WORK_DIR}/luci-src"
git -C "${WORK_DIR}/luci-src" remote add origin https://github.com/immortalwrt/luci.git
git -C "${WORK_DIR}/luci-src" sparse-checkout init --cone
git -C "${WORK_DIR}/luci-src" sparse-checkout set applications/luci-app-openclash modules/luci-base/src
git -C "${WORK_DIR}/luci-src" fetch --depth 1 origin "${LUCI_COMMIT}"
git -C "${WORK_DIR}/luci-src" checkout --detach FETCH_HEAD
test "$(git -C "${WORK_DIR}/luci-src" rev-parse HEAD)" = "${LUCI_COMMIT}"

PKG_DIR="${WORK_DIR}/luci-src/applications/luci-app-openclash"
PKG_MAKEFILE="${PKG_DIR}/Makefile"
ZASH_DIR="${PKG_DIR}/root/usr/share/openclash/ui/zashboard"

echo "== Build the LuCI po2lmo host tool from the same pinned LuCI source =="
PO2LMO_SRC="${WORK_DIR}/luci-src/modules/luci-base/src"
make -C "${PO2LMO_SRC}" po2lmo LDFLAGS="-lm"
install -D -m 0755 "${PO2LMO_SRC}/po2lmo" "${WORK_DIR}/bin/po2lmo"
export PATH="${WORK_DIR}/bin:${PATH}"
test -x "${WORK_DIR}/bin/po2lmo"

echo "== Download and verify Zashboard ${ZASHBOARD_VERSION} dist.zip =="
curl --fail --location --silent --show-error --retry 5 --retry-delay 5 \
  --output "${WORK_DIR}/zashboard.zip" "${ZASHBOARD_RELEASE_URL}"
echo "${ZASHBOARD_ZIP_SHA256}  ${WORK_DIR}/zashboard.zip" | sha256sum -c -
mkdir -p "${WORK_DIR}/zashboard-unzip"
unzip -q "${WORK_DIR}/zashboard.zip" -d "${WORK_DIR}/zashboard-unzip"
test -f "${WORK_DIR}/zashboard-unzip/dist/index.html"
test -f "${WORK_DIR}/zashboard-unzip/dist/assets/index-dYB51AKU.js"
grep -Fq 'index-dYB51AKU.js' "${WORK_DIR}/zashboard-unzip/dist/index.html"
grep -Fq '3.30.0' "${WORK_DIR}/zashboard-unzip/dist/assets/index-dYB51AKU.js"

echo "== Replace vendored Zashboard and give the local rebuild a higher version =="
grep -Fxq "PKG_VERSION:=${OPENCLASH_UPSTREAM_VERSION}" "${PKG_MAKEFILE}"
sed -i "s/^PKG_VERSION:=${OPENCLASH_UPSTREAM_VERSION}$/PKG_VERSION:=${OPENCLASH_PACKAGE_VERSION}/" "${PKG_MAKEFILE}"
grep -Fxq "PKG_VERSION:=${OPENCLASH_PACKAGE_VERSION}" "${PKG_MAKEFILE}"
rm -rf "${ZASH_DIR}"
mkdir -p "${ZASH_DIR}"
cp -a "${WORK_DIR}/zashboard-unzip/dist/." "${ZASH_DIR}/"
test "$(find "${ZASH_DIR}" -type f | wc -l)" -eq 322
grep -Fq 'index-dYB51AKU.js' "${ZASH_DIR}/index.html"

echo "== Patch the package upgrade hook to keep the bundled Zashboard =="
# OpenClash's preinst copies the installed UI to /tmp/openclash_ui, and its
# uci-defaults hook restores that copy after the package payload is unpacked.
# On a router whose runtime updater already replaced Zashboard, that restore
# overwrites our pinned release with the old 32-file gh-pages build. Keep the
# packaged UI instead (config/rule restoration remains untouched).
python3 - "${PKG_DIR}/root/etc/uci-defaults/luci-openclash" <<'PY'
from pathlib import Path
import re
import sys

path = Path(sys.argv[1])
text = path.read_text()
pattern = re.compile(
    r'^\t#ui\n\tif \[ -d "/tmp/openclash_ui/" \]; then\n.*?^\tfi\n',
    re.MULTILINE | re.DOTALL,
)
replacement = (
    "\t#ui: keep the pinned Zashboard shipped by this rebuilt package.\n"
    "\t#Discard the pre-upgrade UI backup instead of copying it over the\n"
    "\t#new package files (config restoration above still takes place).\n"
    '\trm -rf "/tmp/openclash_ui/" >/dev/null 2>&1\n'
)
text, count = pattern.subn(replacement, text)
if count != 1:
    raise SystemExit(f"ERROR: expected one #ui restore block, patched {count}")
if 'cp -rf "/tmp/openclash_ui/." "/usr/share/openclash/ui/"' in text:
    raise SystemExit("ERROR: stale UI restore remained after patching")
path.write_text(text)
PY
grep -Fq 'keep the pinned Zashboard shipped by this rebuilt package' "${PKG_DIR}/root/etc/uci-defaults/luci-openclash"
! grep -Fq 'cp -rf "/tmp/openclash_ui/." "/usr/share/openclash/ui/"' "${PKG_DIR}/root/etc/uci-defaults/luci-openclash"

echo "== Remove untracked runtime Zashboard files before APK extraction =="
# A runtime dashboard update writes files that are not owned by the old APK.
# apk replaces package-owned files but does not remove those extra files.
# Drop the old Zashboard directory in preinst after the backup; the payload
# then recreates it with exactly the pinned official release. The config
# backup is untouched and our uci-defaults patch discards only its UI copy.
python3 - "${PKG_MAKEFILE}" <<'PY'
from pathlib import Path
import sys

path = Path(sys.argv[1])
text = path.read_text()
marker = "define Package/$(PKG_NAME)/preinst"
start = text.index(marker)
end = text.index("\nendef", start) + len("\nendef")
block = text[start:end]
backup = '\t\tcp -rf "/usr/share/openclash/ui" "/tmp/openclash_ui" >/dev/null 2>&1\n'
if block.count(backup) != 1:
    raise SystemExit("ERROR: OpenClash preinst UI backup line not found exactly once")
cleanup = '\t\trm -rf "/usr/share/openclash/ui/zashboard" >/dev/null 2>&1\n'
block = block.replace(backup, backup + cleanup)
text = text[:start] + block + text[end:]
if text.count(cleanup) != 1:
    raise SystemExit("ERROR: expected exactly one preinst Zashboard cleanup")
path.write_text(text)
PY
grep -Fq 'rm -rf "/usr/share/openclash/ui/zashboard"' "${PKG_MAKEFILE}"

echo "== Compile only luci-app-openclash using the official SDK =="
mkdir -p "${SDK_DIR}/package/custom"
rm -rf "${SDK_DIR}/package/custom/luci-app-openclash"
cp -a "${PKG_DIR}" "${SDK_DIR}/package/custom/luci-app-openclash"
cd "${SDK_DIR}"
make defconfig > "${WORK_DIR}/defconfig.log" 2>&1
if ! grep -q '^CONFIG_PACKAGE_luci-app-openclash=' .config; then
  echo 'CONFIG_PACKAGE_luci-app-openclash=m' >> .config
  make defconfig >> "${WORK_DIR}/defconfig.log" 2>&1
fi
grep '^CONFIG_PACKAGE_luci-app-openclash=' .config
make -j"$(nproc)" V=s package/luci-app-openclash/compile 2>&1 | tee "${LOG_FILE}"

mapfile -t APKS < <(find "${SDK_DIR}/bin" -type f -name 'luci-app-openclash-*.apk' -print)
if [ "${#APKS[@]}" -ne 1 ]; then
  echo "ERROR: expected exactly one built luci-app-openclash APK, found ${#APKS[@]}" >&2
  printf '%s\n' "${APKS[@]}" >&2
  exit 1
fi
APK="${APKS[0]}"
APK_NAME="$(basename "${APK}")"
cp -a "${APK}" "${OUT_DIR}/${APK_NAME}"
(cd "${OUT_DIR}" && sha256sum "${APK_NAME}" > SHA256SUMS)

{
  echo "package=luci-app-openclash"
  echo "package_version=${OPENCLASH_PACKAGE_VERSION}"
  echo "upstream_version=${OPENCLASH_UPSTREAM_VERSION}"
  echo "luci_source_commit=${LUCI_COMMIT}"
  echo "zashboard_version=${ZASHBOARD_VERSION}"
  echo "zashboard_dist_zip_sha256=${ZASHBOARD_ZIP_SHA256}"
  echo "sdk_url=${SDK_URL}"
  echo "sdk_sha256=${SDK_SHA256}"
  echo "recipe_commit=${GITHUB_SHA:-local}"
  echo "built_utc=$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "packaging_patch=discard pre-upgrade openclash_ui backup; remove untracked old Zashboard files in preinst; keep bundled official Zashboard"
} > "${OUT_DIR}/build-info.txt"

echo "== Built package =="
ls -lh "${OUT_DIR}"
cat "${OUT_DIR}/SHA256SUMS"
