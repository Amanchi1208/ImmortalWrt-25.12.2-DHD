#!/bin/bash

# Merge_package
function merge_package(){
    repo=`echo $1 | rev | cut -d'/' -f 1 | rev`
    pkg=`echo $2 | rev | cut -d'/' -f 1 | rev`
    # find package/ -follow -name $pkg -not -path "package/openwrt-packages/*" | xargs -rt rm -rf
    git clone --depth=1 --single-branch $1
    [ -d package/openwrt-packages ] || mkdir -p package/openwrt-packages
    mv $2 package/openwrt-packages/
    rm -rf $repo
}

# Reconcile-time source pins.  Every community tree is checked out at the
# commit recorded here instead of silently following a moving branch.
clone_pinned() {
    local repo="$1" dir="$2" commit="$3"
    git clone --depth=1 --filter=blob:none --no-checkout --single-branch "$repo" "$dir"
    if ! git -C "$dir" cat-file -e "$commit^{commit}" 2>/dev/null; then
        git -C "$dir" fetch --depth=1 origin "$commit"
    fi
    git -C "$dir" checkout --detach "$commit"
}

# Argon and its configuration app are intentionally not installed or cloned.
# The only bundled desktop theme is the repository-local MaoFan package.

# Clone community packages to package/community
mkdir package/community
pushd package/community
clone_pinned https://github.com/fw876/helloworld helloworld 34ca9afe740b6ab5e5dca15554e4c21d9190d519
clone_pinned https://github.com/Openwrt-Passwall/openwrt-passwall2 openwrt-passwall2 432261c7dff230d48fcfea1ef403683278276b38
clone_pinned https://github.com/nikkinikki-org/OpenWrt-nikki OpenWrt-nikki 2f47af550bc2562f103b4966f494e456b0e0b931
clone_pinned https://github.com/DHDAXCW/dhdaxcw-app dhdaxcw-app 9a6dfb5c12fa12dd8fe47ade724f2566698bb46d
clone_pinned https://github.com/Siriling/5G-Modem-Support 5G-Modem-Support b1d9a12ac4c209b82fb9db533b067c3fec95a9a6
rm -rf 5G-Modem-Support/rooter
clone_pinned https://github.com/gdy666/luci-app-lucky luci-app-lucky 6a45642e369c70d8eb4ecb7aba092e2787d42dfb
popd

# add luci-app-mosdns
rm -rf feeds/packages/net/v2ray-geodata
clone_pinned https://github.com/sbwml/luci-app-mosdns package/mosdns a8a6caffe04167dbb17407a63463eb4ce7243873
clone_pinned https://github.com/sbwml/v2ray-geodata package/v2ray-geodata 2e3845caae172326f02b3406048c7a3613f3dee5

# MaoFan 1.3.2 is vendored in this repository and pinned by content.  Build it
# into the image; the repo-local package is APK-only and selects MaoFan as the
# default LuCI theme on first boot.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
rm -rf package/maofan
cp -a "$SCRIPT_DIR/maofan" package/maofan

# HomeLab OS is a repo-local package. Generate its prebuilt payload first with
# tools/homelab-os/build-package.sh (the CI workflow does this before this hook).
rm -rf package/homelab-os
cp -a "$SCRIPT_DIR/homelab-os" package/homelab-os

# Compatibility patches run after all additional feeds have been cloned.
# In particular, the mosdns fix must see the sbwml checkout above.
bash "$SCRIPT_DIR/dhd-25.12.2-compat.sh"
