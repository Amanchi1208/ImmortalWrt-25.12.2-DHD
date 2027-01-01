# ImmortalWrt 25.12.3 · DHDAXCW x86_64 APK-only + HomeLab OS v25.12.3-dhd.1（2027-01-02）

本版本把 DHD 的 ImmortalWrt 基线从 25.12.2（Linux 6.12.103）升级到 **25.12.3（Linux 6.12.122）**，保留 APK-only x86_64 配置和 **HomeLab OS 1.0.0-r1**，并加入 HomeLab OS 的 LuCI 入口及 HTTPS 反向代理。

- 构建提交：`0cb1097c147134fe21c1e00bb36114ae1433ac3e`
- GitHub Actions：[run 53136369665](https://github.com/Amanchi1208/ImmortalWrt-25.12.2-DHD/actions/runs/53136369665)（成功）
- 安装包清单：**804** 个包
- 关键版本：`homelab-os 1.0.0-r1`、`haproxy`、`apk-openssl 3.0.5-r3`、`luci-app-openclash 0.48.002`、`luci-app-maofan 1.3.2-r1`
- 目标：`x86/64`，`generic`，squashfs-combined-efi

## 本次变更

- `feeds.conf.default` 与三个构建 workflow 切到 ImmortalWrt `v25.12.3`，更新对应 feed 提交与兼容补丁。
- 修复 25.12.3 中 `batman-adv` 迁到 routing feed 后的预检路径。
- HomeLab OS：在 LuCI「服务 → HomeLab OS」加入跳转入口，指向当前主机的 `https://<host>:8443/`。
- HTTPS：新增 `homelab-https` init 脚本与 `haproxy-homelab.cfg`，8443 上 TLS 终止后反代到 `127.0.0.1:4180`；首次启动幂等添加 LAN 入站规则并启用服务。证书沿用 HomeLab 首次启动生成的 `/etc/homelab-safeops/rescue.pem`。
- CI 校验确认 `homelab-os` 与 `haproxy` 已选包，HomeLab payload 完整，且镜像不包含私有 `site.json`、认证状态和数据库。

## 校验

GitHub Actions 的 `Verify packaged firmware contents` 已通过：APK-only，无 opkg/Argon payload，MaoFan 99- hook 为最终版本，HomeLab OS 载荷完整，未夹带私有 HomeLab 状态。完整校验见 Actions 日志与发布附件 `sha256sums`。

## 升级注意

该版本面向现有 HomeLab 数据目录在 `/overlay/homelab-os` 的 VM106 做了升级前备份和 `sysupgrade` 保留处理。普通后续升级仍应沿用现有的 `sysupgrade.conf`/keep.d 配置；升级前先备份 `/etc/config`、`/etc/homelab-safeops`、`/overlay/homelab-os`，并确认升级包与本机架构、引导方式一致。
