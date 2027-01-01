include $(TOPDIR)/rules.mk

PKG_NAME:=homelab-os
PKG_VERSION:=1.0.0
PKG_RELEASE:=1
PKG_LICENSE:=LicenseRef-MITNC-1.0
PKG_MAINTAINER:=HomeLab OS packaging

include $(INCLUDE_DIR)/package.mk

define Package/homelab-os
  SECTION:=admin
  CATEGORY:=Administration
  TITLE:=HomeLab OS local gateway console
  DEPENDS:=@TARGET_x86_64 +luci-base +haproxy
endef

define Package/homelab-os/description
  HomeLab OS gateway console and local collector. This package carries a
  statically linked amd64 agent, prebuilt browser assets and OpenWrt service
  files. Site settings, authentication state and metrics are not installed;
  configure /etc/homelab-os after first boot.
endef

define Build/Prepare
	@test -x ./payload/usr/local/bin/homelab-agent || { echo "ERROR: run bash tools/homelab-os/build-package.sh before building this package" >&2; exit 1; }
	@test -s ./payload/usr/share/homelab-os/dist/index.html || { echo "ERROR: HomeLab OS web build is missing from payload" >&2; exit 1; }
	rm -rf $(PKG_BUILD_DIR)
	mkdir -p $(PKG_BUILD_DIR)
	$(CP) ./files/. $(PKG_BUILD_DIR)/
	$(CP) ./payload/. $(PKG_BUILD_DIR)/
endef

define Build/Compile
endef

define Package/homelab-os/install
	$(INSTALL_DIR) $(1)/usr/local/bin
	$(INSTALL_DIR) $(1)/usr/share/homelab-os
	$(INSTALL_DIR) $(1)/etc/init.d
	$(INSTALL_DIR) $(1)/lib/upgrade/keep.d
	$(INSTALL_DIR) $(1)/etc/homelab-os
	$(INSTALL_DIR) $(1)/etc/uci-defaults
	$(INSTALL_DIR) $(1)/usr/lib/lua/luci/controller
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/usr/local/bin/homelab-agent $(1)/usr/local/bin/homelab-agent
	$(LN) homelab-agent $(1)/usr/local/bin/homelab-guard
	$(CP) $(PKG_BUILD_DIR)/usr/share/homelab-os/. $(1)/usr/share/homelab-os/
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/etc/init.d/homelab-agent $(1)/etc/init.d/homelab-agent
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/etc/init.d/homelab-guardian $(1)/etc/init.d/homelab-guardian
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/etc/init.d/homelab-https $(1)/etc/init.d/homelab-https
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/etc/uci-defaults/90-homelab-https $(1)/etc/uci-defaults/90-homelab-https
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/usr/lib/lua/luci/controller/homelab_os.lua $(1)/usr/lib/lua/luci/controller/homelab_os.lua
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/lib/upgrade/keep.d/homelab-os $(1)/lib/upgrade/keep.d/homelab-os
endef

$(eval $(call BuildPackage,homelab-os))
