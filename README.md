# ImmortalWrt 25.12.2 · DHDAXCW x86_64 插件包移植版

本仓库把 [DHDAXCW/OpenWRT_x86_x64](https://github.com/DHDAXCW/OpenWRT_x86_x64) 的 x86_64 构建框架、配置和第三方插件包，移植到 **ImmortalWrt v25.12.2（Linux 6.12.103）**。

> 这是非官方的社区移植，不是 ImmortalWrt 或 DHDAXCW 的官方发布。固件仅供自用和测试；刷机前请自行备份并能救砖。

## 当前状态

- 目标：`x86/64`，`generic`，ImmortalWrt `25.12.2`，revision `r38135-0c4cd0f9920a`。
- 最新固件是 **v25.12.2-dhd.4（HomeLab OS 集成版）**：由 `main` 的合并提交 `d228c8c`（源码提交 `c0e43fb`）构建，GitHub Actions [run 52085170147](https://github.com/Amanchi1208/ImmortalWrt-25.12.2-DHD/actions/runs/52085170147) 的 `packages-image` job 成功。复用了已验证的 bootstrap checkpoint（bootstrap job 因此显示 skipped），完成编译、打包、组装、内容校验与上传。Release 提供 EFI 合并刷机镜像 `immortalwrt-x86-64-generic-squashfs-combined-efi.img.gz`（246,179,501 字节）。
- 本版**彻底移除 Argon 主题套件**（`luci-theme-argon`、`luci-app-argon-config`、`luci-i18n-argon-config-zh-cn` 均不在安装清单），并移除旧的早序 MaoFan 钩子，改用 `etc/uci-defaults/99-luci-theme-maofan` 在首启最后设置 `/luci-static/maofan`。PVE 全新首启和热重启后，UCI 与 LuCI HTTP 均确认默认主题是 MaoFan，Argon 资源为 404。
- 继续保持 **APK-only**：没有 `opkg` 兼容命令，没有 `luci-app-store` / `luci-lib-ipkg` / iStore，也不是“安装后禁用”。MaoFan 主题、应用、数据与 Stun 组件仍编入镜像。
- 2026-12-24 在 PVE 新建的 VM106 做了独立验证：EFI 首次启动、805 个运行包与 manifest 逐项一致、默认 MaoFan 主题、APK-only 及重启持久性均通过。随后按实际硬件拓扑复验：WAN 直通 I226-V `0000:02:00.0`（guest `eth1`/`igc`，由真实小米路由器 DHCP 取得 `192.168.31.221/24`，网关/DNS `192.168.31.1`）；LAN 不直通，guest `eth0`/virtio → PVE `vmbr0` → 宿主机 `nic1`（USB RTL8156B），VM 运行态 LAN 设为 `10.0.12.2/24`。经该 LAN 访问 LuCI 只加载 MaoFan 资产（Argon 404），PVE 经其 DNS/HTTPS 正常，重启后配置与 805 个 APK 包保持。镜像默认 LAN 仍为 `192.168.11.1/24`；详细证据与验证边界见 Release 附件 `firmware-51452230093-verification.md`；上一版实测发现的首启超时问题已在本版修复。
- 软件包全量对账：相对 dhd.2，最终安装包 805 个（dhd.2 为 810）：新增 13、移除 18、同名包版本字符串变化 200、未变 592。**200 项包含升级、重建和回退，不是 200 个都升级**；移除项包括主动删除的 Argon 三包，其余来自 feed/配方及依赖选择变化，无编译失败包。完整清单见 Release 附件 `v25.12.2-dhd.3-package-changes.md` 与 manifest。
- 2026-12-27 HomeLab OS 集成验证：在 PVE 创建一次性 VM100，用本次镜像首次启动到 ImmortalWrt 25.12.2 / Linux 6.12.103；`apk info` 确认 `homelab-os 1.0.0-r1`，两个 init 脚本已启用，手动启动服务后 `/api/v1/health` 返回 `ok:true`、Web 根路径 HTTP 200。验证后已销毁 VM100 并清理临时桥和测试文件；原有 VM106 未改动。证据见 Release 附件 `firmware-52085170147-verification.md`。

## 下载已编译固件

最新固件保存在本仓库的 [Release v25.12.2-dhd.4](https://github.com/Amanchi1208/ImmortalWrt-25.12.2-DHD/releases/tag/v25.12.2-dhd.4)，不塞进 Git 历史。`v25.12.2-dhd.3`、`v25.12.2-dhd.2` 与 `v25.12.2-dhd.1` 保留用于回退。

从 Release 下载 `immortalwrt-x86-64-generic-squashfs-combined-efi.img.gz`（**246,179,501 字节**，约 235 MiB）。这是 `x86/64` generic 的 **EFI 启动 + squashfs 根分区合并镜像**的 gzip 压缩文件；解压得到 `.img` 后，按现有方式写入目标磁盘。它是本次发布唯一需要下载的固件，Release 不提供 1.24 GB 的整包 ZIP 或分片；`sha256sums`、manifest 与独立验证记录随 Release 提供。

EFI gzip 文件 SHA-256（与 Release 附件 `sha256sums` 中的对应项一致）：

```text
287720c3f0708f7784c3cd36ddc58a0f8a3e582cc798c6c4458795d77e6902eb
```

解压后 raw 镜像为 1,111,784,960 字节，SHA-256 `afc3b9c64025f38d5cd2a28d6045321d0e4faeab0b1af69ee39e2b691c65ff97`。本次完整 Actions artifact `dhd-immortalwrt-25.12.2-x86_64`（id `17979751857`，1,335,721,947 字节）包含全部构建输出，按 GitHub Actions 的保留策略保存在该工作流页面；Release 不提供整包。需要其他镜像格式时可从 artifact 获取，或在 Actions 页面重新运行工作流。

## 移植与本次重编内容

- **dhd.3（2026-12-24）**：从构建源彻底移除 Argon 主题及配置；MaoFan 钩子改为 `99-luci-theme-maofan` 并保留可验证的默认值检查。再次刷新并固定官方 feed 与社区插件提交，修复刷新后 LuCI 所需的 ucode 版本约束：采用同代更新 ImmortalWrt 的 ucode `2026.07.09~b885dd0f-r5` 整套配方和补丁（替换旧 recipe 与本地补丁，不只手改版本）。同时保留 ucode C23 const、libffi host 配置、glib2、batman-adv/`libcrc32c` 依赖链等修复，最终 805 包成功装配。
- **dhd.2（2026-12-22）**：从配置和源码移除旧版 `opkg` 兼容命令、`luci-app-store` 与 `luci-lib-ipkg`，保留 APK-only；将 MaoFan 1.3.2 主题/应用/数据与 1.3.1 Stun 组件编入，作为 APK-only 版本的基线。
- 将 DHD 的配置和社区包适配到 ImmortalWrt v25.12.2 的 APK 软件包体系与 Linux 6.12。
- 保留 Quectel `pcie_mhi 1.3.8` 的 Linux 6.12 API 兼容、`vpnc` 的 GCC 14 `<sys/time.h>` 修复、sbwml v5 配套 mosdns 5.3.4 文件归属处理、libmbim / mihomo 虚包 / Go・Rust 工具链及旧包补丁等适配。具体见 [`immortalwrt/dhd-25.12.2-compat.sh`](immortalwrt/dhd-25.12.2-compat.sh) 和 [`immortalwrt/diy-part1.sh`](immortalwrt/diy-part1.sh)。

## 构建

工作流：[`.github/workflows/x86_64_openwrt.yml`](.github/workflows/x86_64_openwrt.yml)

- 触发方式：GitHub Actions 页面中手动 `workflow_dispatch`；当前没有每日定时任务。
- Ubuntu runner 上分为两个 job，避免单次云端作业 6 小时时限：
  1. `bootstrap-tools-toolchain-kernel`：编译 tools、toolchain、kernel，上传 `dhd-stage1-checkpoint`。
  2. `packages-image`：恢复 stage1，编译剩余包、打包并上传 `dhd-immortalwrt-25.12.2-x86_64.zip`。
- 通常不填输入直接运行。需要续编时，可传入 `artifact_run_id`（复用 stage1 产物）或 `packages_run_id`（复用 stage2 包检查点）；恢复后工作流会清理旧包构建残留、校验新增配置、回收本地检查点归档并为 runner 根分区预留空间。详细逻辑在 workflow 与验证脚本中。
- 分支 `main` 为独立发布线；历史移植提交来自原 fork 的 `dhd-25.12.2-port`，该 fork 已删除，不再作为构建或下载依赖。

### 内置 HomeLab OS 本地包

- `homelab-os/` 是 [imetn/homelab-os](https://github.com/imetn/homelab-os) 的源码快照；`immortalwrt/homelab-os/` 是对应的 OpenWrt 本地包、procd 服务和安装说明。两个 job 在编译前会自动安装 Node 26、pnpm 12、Go 1.26.12，并运行 `bash tools/homelab-os/build-package.sh` 生成 `linux/amd64` 静态二进制和 Web 载荷（产物目录不入库）。恢复旧检查点时，workflow 会把 `CONFIG_PACKAGE_homelab-os=y` 补进 `.config`，`diy-part1.sh` 再把本地包复制进 OpenWrt 的 `package/`。
- 包不携带真实 `site.json`、`auth.json`、`agent.env`、代理密钥或历史数据库。`verify-firmware.sh` 会核对 homelab 的二进制、Web 资源、init 脚本、manifest 和备份保留路径，并拒绝这些私有状态混进镜像。首次配置、SSH 隧道入口、升级与卸载见 [`immortalwrt/homelab-os/README.md`](immortalwrt/homelab-os/README.md)；HomeLab OS 原项目说明见 [`homelab-os/README.md`](homelab-os/README.md)。
- CI 实际构建验证（2026-12-27）：分支 `feat/homelab-os-package` 的提交 `c0e43fb` 在 [run 52085170147](https://github.com/Amanchi1208/ImmortalWrt-25.12.2-DHD/actions/runs/52085170147) 的 `packages-image` job 中完成编译、组装、内容校验和上传；安装清单含 806 个包，明确选中 `homelab-os 1.0.0-r1`，校验脚本确认载荷完整且没有私有 HomeLab 状态。产物 `dhd-immortalwrt-25.12.2-x86_64`（1,335,721,947 字节）的 SHA-256 为 `e9e4dc308046d5e9e211f9dcb35cf0eddd32e8b72f1aaa207ad32091c5a2a83a`。这次 run 通过 `artifact_run_id` 复用上一轮 bootstrap checkpoint，因此 bootstrap job 显示 skipped。另在 PVE 创建一次性 VM100 完成隔离首启：串口进入 ImmortalWrt 25.12.2 / Linux 6.12.103，`apk info` 确认 `homelab-os 1.0.0-r1`，`build-info` 为 `source_revision=c0e43fb`，启动服务后 `/api/v1/health` 返回 `ok:true`、Web 根路径 HTTP 200；验证后已销毁 VM100、清理临时桥和测试文件，原有 VM106 未改动。详见 Release 附件 `firmware-52085170147-verification.md`。

## 使用的上游仓库

以下只列**本项目直接克隆、固定或调用的源码仓库**。ImmortalWrt 的软件包配方还会从各包自己的 `PKG_SOURCE_URL` 获取上游源码；那些间接依赖不在此逐条展开。

### 核心源码与官方 feed

| 仓库 | 版本/用途 |
| --- | --- |
| [immortalwrt/immortalwrt](https://github.com/immortalwrt/immortalwrt) | `v25.12.2`，核心源码、配置与构建系统（含本次 ucode 配方来源 `openwrt-25.12` 分支提交 `8ad73ba681cad9344e94cd4ca2093d681fe28471`） |
| [immortalwrt/packages](https://github.com/immortalwrt/packages) | 官方 packages feed，dhd.3 固定提交 `1b1c520da8b5249c6c902e42bf6685c21c5e4d55` |
| [immortalwrt/luci](https://github.com/immortalwrt/luci) | 官方 LuCI feed，dhd.3 固定提交 `5ee584a3bab1e8766c1adc9e0aae260ee766584d` |
| [openwrt/routing](https://github.com/openwrt/routing) | 官方 routing feed，dhd.3 固定提交 `e6ce3af430da766998bcc8c4f6126e2892f60743` |
| [openwrt/telephony](https://github.com/openwrt/telephony) | 官方 telephony feed，dhd.3 固定提交 `06feffc2c154993f555b43756ef7db6dd7e58225` |
| [openwrt/video](https://github.com/openwrt/video) | 官方 video feed，dhd.3 固定提交 `dcc17f1e849233246aac8f3233e0a2e04213f993` |

### DHDAXCW 上游

| 仓库 | 用途 |
| --- | --- |
| [DHDAXCW/OpenWRT_x86_x64](https://github.com/DHDAXCW/OpenWRT_x86_x64) | 被移植的构建框架、DHD 配置与补丁来源 |
| [DHDAXCW/dhdaxcw-app](https://github.com/DHDAXCW/dhdaxcw-app) | DHD 应用包集合（移植脚本同步了其中 libmbim 配方） |

旧版使用的 DHDAXCW iStore 已不再克隆或安装。

### 在 `immortalwrt/diy-part1.sh` 中直接克隆的社区仓库

| 仓库 | 用途 |
| --- | --- |
| [fw876/helloworld](https://github.com/fw876/helloworld) | SSR Plus、PassWall 等相关社区包 |
| [Openwrt-Passwall/openwrt-passwall2](https://github.com/Openwrt-Passwall/openwrt-passwall2) | PassWall 2 |
| [nikkinikki-org/OpenWrt-nikki](https://github.com/nikkinikki-org/OpenWrt-nikki) | Nikki / mihomo 相关包 |
| [Siriling/5G-Modem-Support](https://github.com/Siriling/5G-Modem-Support) | 5G Modem 与 Quectel MHI 支持（构建时移除其中的 rooter） |
| [gdy666/luci-app-lucky](https://github.com/gdy666/luci-app-lucky) | Lucky LuCI 应用 |
| [sbwml/luci-app-mosdns](https://github.com/sbwml/luci-app-mosdns) | 分支 `v5`；本移植使用其配套的 mosdns / luci-app-mosdns |
| [sbwml/v2ray-geodata](https://github.com/sbwml/v2ray-geodata) | mosdns 使用的 geodata 数据包 |

以上社区仓库在 dhd.3 源码中固定到具体提交以复现构建；精确提交见 [`immortalwrt/diy-part1.sh`](immortalwrt/diy-part1.sh)。Argon 主题与 iStore 的克隆行已删除。

### GitHub Actions 运行时依赖

- [actions/checkout](https://github.com/actions/checkout) `@main`
- [actions/upload-artifact](https://github.com/actions/upload-artifact) `@v4`
- [actions/download-artifact](https://github.com/actions/download-artifact) `@v4`
- [easimon/maximize-build-space](https://github.com/easimon/maximize-build-space) `@master`

## 原项目鸣谢（保留出处）

以下项目出现在 DHDAXCW 原 README 的鸣谢中，其工作为本构建框架提供了上游基础；它们不等同于当前工作流直接克隆的全部仓库：

- [OpenWrt 官方项目](https://github.com/openwrt/openwrt)
- [Lean 的 LEDE](https://github.com/coolsnowwolf/lede)
- [ImmortalWrt](https://github.com/immortalwrt/immortalwrt)
- [P3TERX/Actions-OpenWrt](https://github.com/P3TERX/Actions-OpenWrt)
- [SuLingGG/OpenWrt-Rpi](https://github.com/SuLingGG/OpenWrt-Rpi)

## 默认设置与提示

- 固件默认管理 IP：`192.168.11.1/24`（LAN `eth0`），默认 WAN 为 `eth1` DHCP；实际硬件刷机时网口名请按设备识别。本次真实拓扑复验仅在 PVE VM106 的运行态把 LAN 设为 `10.0.12.2/24`，没有改镜像默认值。初始用户名 `root`，密码 `password`。首次联网前请修改密码。
- 默认 LuCI 主题为 MaoFan，旧的 Argon 主题套件已移除；软件包管理使用 APK（`apk`），不包含 `opkg` 兼容命令或旧版 iStore。
- 本次 Release 提供的是 `immortalwrt-x86-64-generic-squashfs-combined-efi.img.gz`（EFI 合并镜像）；如需 Legacy BIOS 或完整镜像，请用 Actions artifact，刷机前核对启动方式和校验和。
- 本仓库是社区移植，不提供可用性保证；原项目及第三方的许可证、商标和免责声明仍归各自权利人。许可证文本见 [COPYING](COPYING)。
