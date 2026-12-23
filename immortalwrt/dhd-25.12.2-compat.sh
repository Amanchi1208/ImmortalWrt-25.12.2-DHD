#!/bin/bash
#
# Compatibility fixes for building DHDAXCW's DHD package set with the
# upstream ImmortalWrt v25.12.2 feeds.
#
# Run from the ImmortalWrt source root after `feeds update -a` and
# `feeds install -a`, and after diy-part1.sh has cloned its community feeds.

set -euo pipefail
DHD_SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# The packages feed pin for dhd.3 no longer ships libs/libffi, although
# glib2-gobject and glib2-gio still declare +libffi. With no system libffi,
# GLib's Meson build silently bundled its own libffi.so.8 and the OpenWrt
# dependency check then rejected the package as having no provider for it.
# Restore the 3.4.7 recipe that shipped with the dhd.2 feed pin so the normal
# libffi package is built first and GLib links to the packaged library.
if [ ! -f feeds/packages/libs/libffi/Makefile ]; then
    install -d package/libs/libffi
    install -m 0644 "$DHD_SCRIPT_DIR/libffi/Makefile" package/libs/libffi/Makefile
    echo "restored missing libffi recipe: package/libs/libffi"
fi

python3 - <<'PY'
from pathlib import Path
import shutil


def patch_once(path: str, old: str, new: str, already: str) -> None:
    file = Path(path)
    if not file.is_file():
        raise SystemExit(f"DHD 25.12 compatibility: missing file: {path}")
    text = file.read_text(encoding="utf-8")
    if already in text:
        print(f"already prepared: {path}")
        return
    if text.count(old) != 1:
        raise SystemExit(
            f"DHD 25.12 compatibility: upstream changed; expected one match in {path}"
        )
    file.write_text(text.replace(old, new, 1), encoding="utf-8")
    print(f"patched: {path}")


# v25.12 exports quectel-cm and luci-proto-quectel from the official LuCI
# feed. The community 5G-Modem-Support tree also contains a package with the
# same name and a different dependency graph, which makes Kconfig see several
# false recursive dependencies. Keep the official feed's copy.
duplicate_quectel = Path("package/community/5G-Modem-Support/quectel_cm_5G")
if duplicate_quectel.exists():
    shutil.rmtree(duplicate_quectel)
    print(f"removed duplicate provider: {duplicate_quectel}")

# DHDAXCW's bundled dhdaxcw-app tree still ships libmbim 1.30.0.  Because
# in-tree packages take precedence over the same-named feed package, that
# old copy shadows feeds/packages/libs/libmbim (1.32.0).  ModemManager 1.24.0
# requires mbim-glib >= 1.32.0, so sync the bundled recipe with the v25.12.2
# feed recipe (same source URL/options, only version/release/hash differ).
patch_once(
    "package/community/dhdaxcw-app/libmbim/Makefile",
    "PKG_VERSION:=1.30.0\n"
    "PKG_RELEASE:=2\n"
    "\n"
    "PKG_SOURCE_PROTO:=git\n"
    "PKG_SOURCE_URL:=https://gitlab.freedesktop.org/mobile-broadband/libmbim.git\n"
    "PKG_SOURCE_VERSION:=$(PKG_VERSION)\n"
    "PKG_MIRROR_HASH:=0ff9212138eb68c2e33ad9220aa64df2e9a0da86f03dd02bf6d4cf02bcd95a68\n",
    "PKG_VERSION:=1.32.0\n"
    "PKG_RELEASE:=1\n"
    "\n"
    "PKG_SOURCE_PROTO:=git\n"
    "PKG_SOURCE_URL:=https://gitlab.freedesktop.org/mobile-broadband/libmbim.git\n"
    "PKG_SOURCE_VERSION:=$(PKG_VERSION)\n"
    "PKG_MIRROR_HASH:=75720195b8beb8bfaf75495dd54ef9b9674aa5152c749ae52ca426b315a5c191\n",
    "PKG_VERSION:=1.32.0\n"
    "PKG_RELEASE:=1\n"
    "\n"
    "PKG_SOURCE_PROTO:=git\n"
    "PKG_SOURCE_URL:=https://gitlab.freedesktop.org/mobile-broadband/libmbim.git\n"
    "PKG_SOURCE_VERSION:=$(PKG_VERSION)\n"
    "PKG_MIRROR_HASH:=75720195b8beb8bfaf75495dd54ef9b9674aa5152c749ae52ca426b315a5c191\n",
)

# Upstream tuic-client 2.1.0 moved its binary into a Cargo workspace and no
# longer uses the unstable `ip` feature. The old DHD patch targets
# `tuic-client/src/main.rs`, which no longer exists, so prepare aborts before
# cargo even starts. Drop that obsolete patch when the package is present.
obsolete_tuic_patch = Path(
    "package/community/helloworld/tuic-client/patches/"
    "001-Fix-rust-stable-build.patch"
)
if obsolete_tuic_patch.exists():
    obsolete_tuic_patch.unlink()
    print(f"removed obsolete patch: {obsolete_tuic_patch}")

# boring-sys uses bindgen while cross-compiling tuic-client. Its libclang
# needs the OpenWrt musl sysroot explicitly, otherwise it reports that
# stddef.h is missing. The official smartdns recipe uses the same variable.
patch_once(
    "package/community/helloworld/tuic-client/Makefile",
    "\t\t$(CARGO_PKG_CONFIG_VARS) \\\n"
    "\t\tcargo build --locked --release \\\n",
    "\t\t$(CARGO_PKG_CONFIG_VARS) \\\n"
    '\t\tBINDGEN_EXTRA_CLANG_ARGS="--sysroot=$(TOOLCHAIN_ROOT_DIR)" \\\n'
    "\t\tcargo build --locked --release \\\n",
    'BINDGEN_EXTRA_CLANG_ARGS="--sysroot=$(TOOLCHAIN_ROOT_DIR)"',
)

# Both helloworld and the refreshed official ImmortalWrt packages feed now ship
# Xray-core 26.11.9. Keep the official package as the single provider; it uses
# the feed's current Go 1.27 default. Dropping the fork's duplicate avoids two
# recipes claiming the same package name and loses only the fork's optional
# Cronet/NaiveProxy outbound; the standard Xray protocols remain.
duplicate_xray = Path("package/community/helloworld/xray-core")
if duplicate_xray.exists():
    shutil.rmtree(duplicate_xray)
    print(f"removed Go-1.27-only fork package, using official feed: {duplicate_xray}")
xray_link = Path("package/feeds/packages/xray-core")
if (
    Path("feeds/packages/net/xray-core/Makefile").is_file()
    and not xray_link.exists()
):
    xray_link.parent.mkdir(parents=True, exist_ok=True)
    xray_link.symlink_to("../../../feeds/packages/net/xray-core")
    print(f"linked official xray-core feed package: {xray_link}")

# The reconciled official packages feed moved its default from Go 1.26 to
# 1.27.5 (golang1.27) and Xray-core moved to 26.11.9 with it. Fail loudly if a
# stale feed is accidentally restored instead of silently building with an
# incompatible Go 1.26 toolchain.
golang_values = Path("feeds/packages/lang/golang/golang-values.mk")
if golang_values.is_file():
    if "GO_DEFAULT_VERSION:=1.27" not in golang_values.read_text(encoding="utf-8"):
        raise SystemExit(
            "DHD 25.12 compatibility: refreshed feed no longer selects Go 1.27; "
            "reconcile the Go/toolchain pins before building"
        )
    print("verified refreshed Go default: 1.27")
else:
    print(f"golang feed values not present; skipped Go version check: {golang_values}")

# helloworld's luci-app-ssr-plus uses the virtual package name `mihomo`,
# which is provided by both mihomo-meta and mihomo-alpha in OpenWrt-nikki.
# The conditional feature dependency then makes Kconfig report a
# dependency on itself. Pin it to the meta variant selected by the DHD
# defconfig.
patch_once(
    "package/community/helloworld/luci-app-ssr-plus/Makefile",
    "+PACKAGE_$(PKG_NAME)_INCLUDE_Mihomo:mihomo \\\n",
    "+PACKAGE_$(PKG_NAME)_INCLUDE_Mihomo:mihomo-meta \\\n",
    "+PACKAGE_$(PKG_NAME)_INCLUDE_Mihomo:mihomo-meta \\\n",
)

# mihomo-meta and mihomo-alpha both PROVIDE mihomo and declared CONFLICTS
# against each other. With a virtual provider selected this is another
# recursive dependency. DHD uses mihomo-meta (the upstream default
# variant), so remove the reverse conflict from the unselected alpha
# variant; meta still conflicts with alpha.
patch_once(
    "package/community/OpenWrt-nikki/mihomo-alpha/Makefile",
    "  CONFLICTS:=mihomo-meta\n",
    "  # DHD 25.12: avoid Kconfig provider recursion; DHD uses mihomo-meta.\n",
    "# DHD 25.12: avoid Kconfig provider recursion; DHD uses mihomo-meta.\n",
)

# fw876/helloworld's default `dev` branch still carries old git-archive
# settings that make the generated source archives fail PKG_MIRROR_HASH on
# the current tree. Its `master` branch uses the current archive names:
#   644299de3b11f2db5bba37869d54ed221267b571  shadowsocks-libev
#   2abdc9aa9e19607774dc9789709212b70b8607c6  simple-obfs
# However, master's mirror hashes were generated by a newer archiver. The
# v25.12.2 dl_github_archive.py cannot fetch submodules and its git-archive
# fallback produces a different but valid archive:
#   simple-obfs tar.gz 5c14135c4be4646e8a65d84bc3873abf14434715acf516892a5515251ad4d7d2
#   shadowsocks-libev tar.zst bd2927b472c1f661ee4615a2890420a3b6f49e3f197573ae73fbf832a9090422
# The sources remain pinned by PKG_SOURCE_VERSION; disable only the
# reproducibility hash for these two tarballs, as supported by download.mk.
patch_once(
    "package/community/helloworld/simple-obfs/Makefile",
    "PKG_SOURCE_SUBDIR:=$(PKG_NAME)-$(PKG_VERSION)\n"
    "PKG_SOURCE:=$(PKG_SOURCE_SUBDIR).tar.xz\n"
    "PKG_MIRROR_HASH:=7a0154d2de18373e52783d1b64cf5204471049c2d2c64f0b3323d7f430aa4275\n",
    "PKG_SOURCE:=$(PKG_NAME)-$(PKG_VERSION).tar.gz\n"
    "PKG_MIRROR_HASH:=skip\n",
    "PKG_SOURCE:=$(PKG_NAME)-$(PKG_VERSION).tar.gz\n"
    "PKG_MIRROR_HASH:=skip\n",
)

# With PKG_SOURCE unset, include/download.mk selects the default
# $(PKG_NAME)-$(PKG_VERSION).tar.zst produced by dl_github_archive.py.
# This is the layout used by upstream helloworld master. Again, skip only
# the source archive's reproducibility hash; PKG_SOURCE_VERSION stays pinned.
patch_once(
    "package/community/helloworld/shadowsocks-libev/Makefile",
    "PKG_SOURCE_SUBDIR:=$(PKG_NAME)-$(PKG_VERSION)\n"
    "PKG_SOURCE:=$(PKG_SOURCE_SUBDIR).tar.xz\n"
    "PKG_MIRROR_HASH:=b3898ad0a557bc8b0bbb2f3888101d461944239b0b7d4d4c6f164d73694a4595\n",
    "PKG_MIRROR_HASH:=skip\n",
    "PKG_MIRROR_HASH:=skip\n",
)

# Upstream v25.12.2's opkg git snapshot also rebuilds to a different archive
# digest with the host git version here (the source commit is unchanged):
#   expected 41fb2c79ce6014e28f7dd0cd8c65efe803986278f2587d1d4681883d8847d87c
#   got      dbe5cb21e881d60733587cad22e01aab52ab5261b5f21003d32d06ff88442add
# The immutable PKG_SOURCE_VERSION pin remains; skip only this mirror hash.
patch_once(
    "package/system/opkg/Makefile",
    "PKG_MIRROR_HASH:=41fb2c79ce6014e28f7dd0cd8c65efe803986278f2587d1d4681883d8847d87c\n",
    "PKG_MIRROR_HASH:=skip\n",
    "PKG_MIRROR_HASH:=skip\n",
)

# GN is also a host-only git snapshot. With the same host tools, Git generated
# its archive at the pinned commit with a different digest:
#   expected edda199791eeb9f574430d0f2b22bc6a27f646cebc1ad180b49293dbed1ee8f1
#   got      fd00295d54608a8a0c6f70a2e45876664394aa3c11b72ffdee43e49b8ccf6bfc
# Keep PKG_SOURCE_VERSION pinned to b81108519d9a556ae5a36f055214470d8cc7af11.
patch_once(
    "package/community/helloworld/gn/Makefile",
    "PKG_MIRROR_HASH:=edda199791eeb9f574430d0f2b22bc6a27f646cebc1ad180b49293dbed1ee8f1\n",
    "PKG_MIRROR_HASH:=skip\n",
    "PKG_MIRROR_HASH:=skip\n",
)

# GN's 2026-12-10 generator otherwise downloads Google's hermetic Clang and
# sysroot with `cipd`, which is not part of OpenWrt's build prerequisites (and
# would make the build depend on fetching host binaries). Supplying CXX takes
# gen.py's normal non-hermetic path and uses OpenWrt's host GCC instead.
patch_once(
    "package/community/helloworld/gn/Makefile",
    "define Host/Configure\n\t$(PYTHON) $(HOST_BUILD_DIR)/build/gen.py \\\n",
    "define Host/Configure\n"
    "\tCXX=$(STAGING_DIR_HOST)/bin/g++ \\\n"
    "\t$(PYTHON) $(HOST_BUILD_DIR)/build/gen.py \\\n",
    "\tCXX=$(STAGING_DIR_HOST)/bin/g++ \\\n",
)

# Rust 1.96.0's host bootstrap tried to fetch a CI-built LLVM archive that is
# no longer available. The refreshed feed already selects the bundled LLVM
# path; keep this compatibility guard for older feed snapshots. No target
# package is disabled by this change.
patch_once(
    "feeds/packages/lang/rust/Makefile",
    "\t--set=llvm.download-ci-llvm=true \\\n",
    "\t--set=llvm.download-ci-llvm=false \\\n",
    "\t--set=llvm.download-ci-llvm=false \\\n",
)

# The DHD 5G-Modem-Support feed still carries Quectel's pcie_mhi 1.3.8
# driver against older kernel APIs. Linux 6.12 removed no_llseek (the
# non-seekable character device uses noop_llseek) and made bus_type.match
# take a const struct device_driver pointer. Adapt only these API uses so
# the driver can build on ImmortalWrt 25.12 / Linux 6.12.
mhi_init = "package/community/5G-Modem-Support/quectel_MHI/src/core/mhi_init.c"
patch_once(
    mhi_init,
    "\t.llseek =\tno_llseek,\n",
    "\t.llseek =\tnoop_llseek,\n",
    "\t.llseek =\tnoop_llseek,\n",
)
patch_once(
    mhi_init,
    "static int mhi_match(struct device *dev, struct device_driver *drv)\n"
    "{\n"
    "\tstruct mhi_device *mhi_dev = to_mhi_device(dev);\n"
    "\tstruct mhi_driver *mhi_drv = to_mhi_driver(drv);\n",
    "static int mhi_match(struct device *dev,\n"
    "\t\t     const struct device_driver *drv)\n"
    "{\n"
    "\tstruct mhi_device *mhi_dev = to_mhi_device(dev);\n"
    "\tstruct mhi_driver *mhi_drv = (struct mhi_driver *)to_mhi_driver(drv);\n",
    "static int mhi_match(struct device *dev,\n"
    "\t\t     const struct device_driver *drv)\n"
    "{\n"
    "\tstruct mhi_device *mhi_dev = to_mhi_device(dev);\n"
    "\tstruct mhi_driver *mhi_drv = (struct mhi_driver *)to_mhi_driver(drv);\n",
)

# vpnc's config.c uses gettimeofday() without including <sys/time.h>. GCC 14
# rejects the resulting implicit function declaration. The upstream recipe
# also calls a bare `mkdir $(PKG_BUILD_DIR)/bin`, so its own -j1 fallback can
# only report "File exists" after the first compiler failure, hiding the real
# diagnostic. Add the missing include and make the directory setup idempotent
# so the package builds (and any future failure remains actionable).
vpnc_dir = Path("feeds/packages/net/vpnc")
patch_once(
    str(vpnc_dir / "Makefile"),
    "\tmkdir $(PKG_BUILD_DIR)/bin\n",
    "\tmkdir -p $(PKG_BUILD_DIR)/bin\n",
    "\tmkdir -p $(PKG_BUILD_DIR)/bin\n",
)
vpnc_time_patch = (
    "--- a/src/config.c\n"
    "+++ b/src/config.c\n"
    "@@ -29,6 +29,7 @@\n"
    " #include <unistd.h>\n"
    " #include <string.h>\n"
    " #include <errno.h>\n"
    "+#include <sys/time.h>\n"
    " #include <sys/ttydefaults.h>\n"
    " #include <sys/types.h>\n"
    " #include <sys/utsname.h>\n"
)
vpnc_time_patch_file = vpnc_dir / "patches/120-gcc14-gettimeofday.patch"
if vpnc_time_patch_file.exists():
    if vpnc_time_patch_file.read_text(encoding="utf-8") != vpnc_time_patch:
        raise SystemExit(
            f"DHD 25.12 compatibility: unexpected existing patch: {vpnc_time_patch_file}"
        )
    print(f"already prepared: {vpnc_time_patch_file}")
else:
    vpnc_time_patch_file.write_text(vpnc_time_patch, encoding="utf-8")
    print(f"created: {vpnc_time_patch_file}")

# DHD installs the feeds before cloning sbwml's v5 mosdns tree. The old
# packages-feed mosdns (5.3.3) and luci-app-mosdns both shipped
# /etc/init.d/mosdns, so the image rootfs fails with a file-ownership clash.
# In sbwml v5 the init script/config belong to luci-app-mosdns and its
# mosdns 5.3.4 recipe installs only the binary. The old feed path wins during
# the build because its symlink under package/feeds already exists. Replace
# that old recipe tree with the paired sbwml one, leaving the feed symlink
# (package/feeds/packages/mosdns) valid and removing the duplicate copy.
old_feed_mosdns = Path("feeds/packages/net/mosdns")
new_mosdns = Path("package/mosdns/mosdns")
if new_mosdns.is_dir():
    if not old_feed_mosdns.is_dir():
        raise SystemExit(
            "DHD 25.12 compatibility: old mosdns feed directory not found; "
            "cannot install paired sbwml mosdns recipe"
        )
    shutil.rmtree(old_feed_mosdns)
    shutil.move(str(new_mosdns), str(old_feed_mosdns))
    print(f"replaced old feed recipe: {old_feed_mosdns} <- sbwml v5 mosdns")
else:
    print(f"already prepared or not cloned yet: {new_mosdns}")
PY

# The refreshed packages feed moved batman-adv to 2026.4, which requires
# Linux >= 6.18.60; ImmortalWrt 25.12.2 is still on Linux 6.12.103.  Its
# 2026.3-r3 compat shim had also dropped the < 6.15 crc32c include
# (upstream commit 0c7944ab1285), so 2026.3-r3 still fails here.  Keep the
# rest of the refreshed feed, but restore the last compatible 2026.3-r2
# recipe AND its complete compat-hacks.h from parent 7a36244fa55f.
batman_feed_dir="feeds/packages/net/batman-adv"
batman_makefile="$batman_feed_dir/Makefile"
batman_hacks="$batman_feed_dir/src/compat-hacks.h"
if [ ! -f "$batman_makefile" ]; then
    echo "DHD 25.12 compatibility: batman-adv feed recipe not found" >&2
    exit 1
fi
if grep -q '^PKG_VERSION:=2026\.4$' "$batman_makefile"; then
    install -m 0644 "$DHD_SCRIPT_DIR/batman-adv-compat/Makefile" \
        "$batman_makefile"
    install -m 0644 "$DHD_SCRIPT_DIR/batman-adv-compat/src/compat-hacks.h" \
        "$batman_hacks"
    echo "restored kernel-6.12-compatible batman-adv 2026.3-r2 recipe"
elif grep -q '^PKG_VERSION:=2026\.3$' "$batman_makefile"; then
    echo "already prepared: batman-adv 2026.3"
else
    echo "DHD 25.12 compatibility: unexpected batman-adv feed version" >&2
    exit 1
fi
grep -q '^#include <linux/crc32c.h>$' "$batman_hacks" || {
    echo "DHD 25.12 compatibility: batman-adv compat header lacks crc32c include" >&2
    exit 1
}
grep -Eq '^[[:space:]]*DEPENDS:=.*\+kmod-lib-crc32c([[:space:]]|$)' "$batman_makefile" || {
    echo "DHD 25.12 compatibility: batman-adv recipe lacks kmod-lib-crc32c dependency" >&2
    exit 1
}

# The refreshed LuCI feed requires ucode >= 2026.02.27, but the ImmortalWrt
# v25.12.2 base still carries the 2026.01.16 recipe.  Its old C23 warnings
# were patched locally before; that workaround cannot satisfy the new APK
# dependency metadata.  Backport the complete ucode recipe from the official
# immortalwrt/immortalwrt openwrt-25.12 branch (source 2026-07-09) instead.
# Store the imported recipe in this repository so the build is reproducible
# and no network fetch is needed at this point in the build.
ucode_pkg_dir="package/utils/ucode"
ucode_recipe_dir="$DHD_SCRIPT_DIR/ucode-override"
if [ ! -f "$ucode_recipe_dir/Makefile" ] || [ ! -d "$ucode_recipe_dir/patches" ]; then
    echo "DHD 25.12 compatibility: missing bundled ucode recipe" >&2
    exit 1
fi
rm -rf "$ucode_pkg_dir"
install -d -m 0755 "$ucode_pkg_dir/patches"
install -m 0644 "$ucode_recipe_dir/Makefile" "$ucode_pkg_dir/Makefile"
install -m 0644 "$ucode_recipe_dir"/patches/*.patch "$ucode_pkg_dir/patches/"
for expected in \
    'PKG_RELEASE:=5' \
    'PKG_SOURCE_DATE:=2026-07-09' \
    'PKG_SOURCE_VERSION:=b885dd0fe1e974551fb1233ca5f3aa74d80b74d9' \
    'PKG_MIRROR_HASH:=654ba9dc8714aa8caf75ef422962fb465c2b21c8fbe4518a47f9de391cce6e71'; do
    grep -Fqx "$expected" "$ucode_pkg_dir/Makefile" || {
        echo "DHD 25.12 compatibility: unexpected ucode override: $expected" >&2
        exit 1
    }
done
[ "$(find "$ucode_pkg_dir/patches" -type f -name '*.patch' | wc -l)" -eq 7 ] || {
    echo "DHD 25.12 compatibility: unexpected ucode patch set" >&2
    exit 1
}
if [ -e "$ucode_pkg_dir/patches/130-fix-c23-strrchr-const.patch" ] || \
   [ -e "$ucode_pkg_dir/patches/131-fix-c23-const-pointers.patch" ]; then
    echo "DHD 25.12 compatibility: stale ucode C23 patches remain" >&2
    exit 1
fi
echo "installed ImmortalWrt openwrt-25.12 ucode recipe 2026.07.09 (r5)"
