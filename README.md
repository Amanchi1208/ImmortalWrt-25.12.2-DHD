# ImmortalWrt 25.12.2 · DHDAXCW x86_64 插件包移植版

本仓库把 [DHDAXCW/OpenWRT_x86_x64](https://github.com/DHDAXCW/OpenWRT_x86_x64) 的 x86_64 构建框架、配置和第三方插件包，移植到 **ImmortalWrt v25.12.2（Linux 6.12.103）**。

> 这是非官方的社区移植，不是 ImmortalWrt 或 DHDAXCW 的官方发布。固件仅供自用和测试；刷机前请自行备份并能救砖。

## 当前状态

- 目标：`x86/64`，`generic`，ImmortalWrt `25.12.2`，revision `r38135-0c4cd0f9920a`。
- 2026-12-22 的 APK-only 重编构建（GitHub Actions [run 50909787581](https://github.com/Amanchi1208/ImmortalWrt-25.12.2-DHD-x86_64/actions/runs/50909787581)，提交 `3441e50`）已成功。新 Release 发布该次产物中的 EFI 合并刷机镜像 `immortalwrt-x86-64-generic-squashfs-combined-efi.img.gz`（227,665,895 字节）。
- 本版移除了旧版 `opkg` 兼容命令及依赖它的 iStore 包（`luci-app-store`、`luci-lib-ipkg`），不是安装后禁用；APK 仍是包管理器。MaoFan 主题、应用、数据与 Stun 组件已编入镜像并默认启用。
- 下载完整产物后已独立复核 ZIP SHA-256/CRC、内层 `sha256sums`、gzip 解压至 EOF、810 个包与版本、rootfs 无 opkg 路径、APK 数据库、MaoFan 载荷和默认主题；详见该 Release 的验证记录附件。
- 这是**构建产物层面**的验证；尚未完成实机启动、刷机升级和无线/转发稳定性测试。

## 下载已编译固件

最新固件保存在本仓库的 [Release v25.12.2-dhd.2](https://github.com/Amanchi1208/ImmortalWrt-25.12.2-DHD-x86_64/releases/tag/v25.12.2-dhd.2)，不塞进 Git 历史。上一版 `v25.12.2-dhd.1` 保留用于回退。

从 Release 下载单个固件附件 `immortalwrt-x86-64-generic-squashfs-combined-efi.img.gz`（**227,665,895 字节**，约 217 MiB）。这是 `x86/64` generic 的 **EFI 启动 + squashfs 根分区合并镜像**的 gzip 压缩文件；解压得到 `.img` 后，按现有方式写入目标磁盘。它是本次发布唯一需要下载的固件，Release 不提供 1.24 GB 的整包 ZIP 或分片；原样 `sha256sums` 与独立验证记录随 Release 提供。

EFI 镜像 SHA-256（与 Release 附件 `sha256sums` 中的对应项一致）：

```text
863c94d94e8c8ec1732b7ca5cf74d67cb25200329d1f9fb24b8c1b81c3b0a2ce
```

本次完整构建产物 `dhd-immortalwrt-25.12.2-x86_64.zip`（1,234,203,262 字节，SHA-256 `853484311478e548f1b62413d73ee0bda214c2d40ceaf63eecc9471e1db76f44`）包含 EFI/Legacy 合并镜像、squashfs rootfs、rootfs tar.gz、内核与 APK 包等全部构建输出，以 artifact `17511014762` 保留在 Actions 页面（至 2026-12-29）。Release 不提供整包；需要 Legacy BIOS 镜像时可从该 artifact 获取，或在仓库 Actions 页面重新运行工作流。

## 移植内容

- 2026-12-22 重编：从构建配置和源码中移除旧版 `opkg` 兼容命令、`luci-app-store` 与 `luci-lib-ipkg`，保留 APK-only；把 MaoFan 1.3.2 主题/应用/数据与 1.3.1 Stun 组件以仓库内 APK 包形式编入并设为默认主题；重新同步兼容 feed，最终清单 810 个包（145 个版本变化，并非每个版本号都单调增加）。
- 将 DHD 的配置和社区包适配到 ImmortalWrt v25.12.2 的 apk 软件包体系与 Linux 6.12。
- 修复 Quectel `pcie_mhi 1.3.8` 在 Linux 6.12 上的 `llseek`/`bus_type.match` API 变化。
- 修复 `vpnc` 在 GCC 14 下缺少 `<sys/time.h>` 的编译错误。
- 采用 sbwml v5 配套的 `mosdns 5.3.4` 与 `luci-app-mosdns`，解决旧 feed 的 `/etc/init.d/mosdns` 文件归属冲突。
- 处理 libmbim、mihomo 虚包依赖、Go/Rust 工具链和旧软件包补丁等兼容问题；具体修改见 [`immortalwrt/dhd-25.12.2-compat.sh`](immortalwrt/dhd-25.12.2-compat.sh) 和 [`immortalwrt/diy-part1.sh`](immortalwrt/diy-part1.sh)。

## 构建

工作流：[`.github/workflows/x86_64_openwrt.yml`](.github/workflows/x86_64_openwrt.yml)

- 触发方式：GitHub Actions 页面中手动 `workflow_dispatch`；当前没有每日定时任务。
- Ubuntu runner 上分为两个 job，避免单次云端作业 6 小时时限：
  1. `bootstrap-tools-toolchain-kernel`：编译 tools、toolchain、kernel，上传 `dhd-stage1-checkpoint`。
  2. `packages-image`：恢复 stage1，编译剩余包、打包并上传 `dhd-immortalwrt-25.12.2-x86_64.zip`。
- 通常只需不填输入直接运行。需要续编时，可按工作流说明传入 `artifact_run_id`（复用 stage1 产物）或 `packages_run_id`（复用 stage2 包检查点）。
- 分支 `main` 为独立发布线；历史移植提交来自原 fork 的 `dhd-25.12.2-port`，该 fork 已删除，不再作为构建或下载依赖。

## 使用的上游仓库

以下只列**本项目直接克隆、固定或调用的源码仓库**。ImmortalWrt 的软件包配方还会从各包自己的 `PKG_SOURCE_URL` 获取上游源码；那些间接依赖不在此逐条展开。

### 核心源码与官方 feed

| 仓库 | 版本/用途 |
| --- | --- |
| [immortalwrt/immortalwrt](https://github.com/immortalwrt/immortalwrt) | `v25.12.2`，核心源码、配置与构建系统 |
| [immortalwrt/packages](https://github.com/immortalwrt/packages) | ImmortalWrt v25.12.2 `feeds.conf.default` 固定的 packages feed |
| [immortalwrt/luci](https://github.com/immortalwrt/luci) | 官方 LuCI feed，固定提交 `f3a8385c9ed93ded6a6ed61ee481a08d6864dc99` |
| [openwrt/routing](https://github.com/openwrt/routing) | 官方 routing feed，固定提交 `bfe1c696846e6c5bf69df97d155f639879cf9729` |
| [openwrt/telephony](https://github.com/openwrt/telephony) | 官方 telephony feed，固定提交 `c58ec5a6703966dcccb53d0919698c8aba3a9ef5` |
| [openwrt/video](https://github.com/openwrt/video) | 官方 video feed，固定提交 `094bf58da6682f895255a35a84349a79dab4bf95` |

### DHDAXCW 上游

| 仓库 | 用途 |
| --- | --- |
| [DHDAXCW/OpenWRT_x86_x64](https://github.com/DHDAXCW/OpenWRT_x86_x64) | 被移植的构建框架、DHD 配置与补丁来源 |
| [DHDAXCW/dhdaxcw-app](https://github.com/DHDAXCW/dhdaxcw-app) | DHD 应用包集合（移植脚本同步了其中 libmbim 配方） |
| [DHDAXCW/istore](https://github.com/DHDAXCW/istore) | iStore 应用商店 |

### 在 `immortalwrt/diy-part1.sh` 中直接克隆的社区仓库

| 仓库 | 用途 |
| --- | --- |
| [fw876/helloworld](https://github.com/fw876/helloworld) | SSR Plus、PassWall 等相关社区包 |
| [Openwrt-Passwall/openwrt-passwall2](https://github.com/Openwrt-Passwall/openwrt-passwall2) | PassWall 2 |
| [nikkinikki-org/OpenWrt-nikki](https://github.com/nikkinikki-org/OpenWrt-nikki) | Nikki / mihomo 相关包 |
| [jerrykuku/luci-theme-argon](https://github.com/jerrykuku/luci-theme-argon) | Argon LuCI 主题 |
| [jerrykuku/luci-app-argon-config](https://github.com/jerrykuku/luci-app-argon-config) | Argon 主题配置 |
| [Siriling/5G-Modem-Support](https://github.com/Siriling/5G-Modem-Support) | 5G Modem 与 Quectel MHI 支持（构建时移除其中的 rooter） |
| [gdy666/luci-app-lucky](https://github.com/gdy666/luci-app-lucky) | Lucky LuCI 应用 |
| [sbwml/luci-app-mosdns](https://github.com/sbwml/luci-app-mosdns) | 分支 `v5`；本移植使用其配套的 mosdns / luci-app-mosdns |
| [sbwml/v2ray-geodata](https://github.com/sbwml/v2ray-geodata) | mosdns 使用的 geodata 数据包 |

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

- 固件默认管理 IP：`192.168.11.1`；初始用户名 `root`，密码 `password`。首次联网前请修改密码。
- 默认 LuCI 主题为 MaoFan；软件包管理使用 APK（`apk`），不再包含 `opkg` 兼容命令和旧版 iStore。
- 生成的镜像包含 `immortalwrt-x86-64-generic-squashfs-combined-efi.img.gz`（EFI）与 `immortalwrt-x86-64-generic-squashfs-combined.img.gz`（BIOS/Legacy）等，刷机前请核对启动方式和校验和。
- 本仓库是社区移植，不提供可用性保证；原项目及第三方的许可证、商标和免责声明仍归各自权利人。许可证文本见 [COPYING](COPYING)。
