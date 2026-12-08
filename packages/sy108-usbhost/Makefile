include $(TOPDIR)/rules.mk

PKG_NAME:=sy108-usbhost
PKG_VERSION:=1.0.0
PKG_RELEASE:=2
PKG_LICENSE:=GPL-3.0-or-later

include $(INCLUDE_DIR)/package.mk

define Package/sy108-usbhost
  SECTION:=utils
  CATEGORY:=Utilities
  TITLE:=UDX710 第二 USB 控制器（Host）配置与状态
  # 无用户态依赖：Host 与 NCM 所需的 dwc3 / xhci-hcd / cdc_ncm / r8152
  # 都由内核镜像（target/linux/sprd/udx710/config-7.3）内建提供，
  # 不再依赖 kmod-* 包，避免在只带内建驱动的系统上无法安装。
endef

define Package/sy108-usbhost/description
  UDX710 有两套独立 USB 控制器：29100000 固定跑 NCM 设备模式（管理口），
  21400000 由 DTB 置为 host，提供 USB 根集线器。本包负责 host 侧的状态查询、
  外设识别与 host 网卡接口的拉起/下线，默认 enabled=0，不改动任何硬件状态。

  注意两点硬件事实（已真机验证）：
  1. 3.0 口没有 VBUS 输出，外设必须自供电（带电源的 USB hub），否则插上会拉崩整机；
  2. dwc3 驱动抑制了 bind/unbind 属性，控制器无法在运行期下线，
     要彻底关闭 host 只能刷入不启用 host 的 boot 镜像。
endef

define Package/sy108-usbhost/conffiles
/etc/config/sy108usbhost
endef

define Build/Compile
endef

define Package/sy108-usbhost/install
	$(INSTALL_DIR) $(1)/etc/config
	$(INSTALL_CONF) ./files/sy108usbhost.config $(1)/etc/config/sy108usbhost

	$(INSTALL_DIR) $(1)/etc/init.d
	$(INSTALL_BIN) ./files/sy108usbhost.init $(1)/etc/init.d/sy108usbhost

	$(INSTALL_DIR) $(1)/usr/sbin
	$(INSTALL_BIN) ./files/sy108-usbhost.sh $(1)/usr/sbin/sy108-usbhost

	$(INSTALL_DIR) $(1)/usr/share/luci/menu.d
	$(INSTALL_DATA) ./files/luci/menu.json $(1)/usr/share/luci/menu.d/luci-app-sy108-usbhost.json

	$(INSTALL_DIR) $(1)/usr/share/rpcd/acl.d
	$(INSTALL_DATA) ./files/luci/acl.json $(1)/usr/share/rpcd/acl.d/luci-app-sy108-usbhost.json

	$(INSTALL_DIR) $(1)/www/luci-static/resources/view/sy108-usbhost
	$(INSTALL_DATA) ./files/luci/overview.js $(1)/www/luci-static/resources/view/sy108-usbhost/overview.js
endef

$(eval $(call BuildPackage,sy108-usbhost))
