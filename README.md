# ImmortalWrt 25.12.2 · DHDAXCW x86_64 插件包移植版

本仓库把 [DHDAXCW/OpenWRT_x86_x64](https://github.com/DHDAXCW/OpenWRT_x86_x64) 的 x86_64 构建框架、配置和第三方插件包，移植到 **ImmortalWrt v25.12.2（Linux 6.12.103）**。

> 这是非官方的社区移植，不是 ImmortalWrt 或 DHDAXCW 的官方发布。固件仅供自用和测试；刷机前请自行备份并能救砖。

## 当前状态

- 目标：`x86/64`，`generic`，ImmortalWrt `25.12.2`，revision `r38135-0c4cd0f9920a`。
- 2026-12-21 的 GitHub Actions 移植构建已成功；Release 发布的是该次产物中的 EFI 合并刷机镜像 `immortalwrt-x86-64-generic-squashfs-combined-efi.img.gz`（229,617,937 字节）。
- 产物内 `sha256sums` 的 11 项校验、四个 gzip 流的完整解压、rootfs 的 OpenWrt 版本和关键包存在性均已验证。
- 这是**构建产物层面**的验证；尚未完成实机启动、刷机升级和无线/转发稳定性测试。

## 下载已编译固件

固件保存在本仓库的 [Release v25.12.2-dhd.1](https://github.com/Amanchi1208/ImmortalWrt-25.12.2-DHD-x86_64/releases/tag/v25.12.2-dhd.1)，不塞进 Git 历史。

从 Release 下载单个附件 `immortalwrt-x86-64-generic-squashfs-combined-efi.img.gz`（**229,617,937 字节**，约 219 MiB）。这是 `x86/64` generic 的 **EFI 启动 + squashfs 根分区合并镜像**的 gzip 压缩文件；解压得到 `.img` 后，按现有方式写入目标磁盘。它是本次发布唯一需要下载的固件，Release 不提供 1.24 GB 的整包 ZIP 或分片。

EFI 镜像 SHA-256（与 Release 附件 `sha256sums` 中的对应项一致）：

```text
14d858d3cb35e4dbbad94ac41cf63c83b3a6291e6b79250fa19760cb4f65860c
```

完整原始构建 artifact 是 `dhd-immortalwrt-25.12.2-x86_64.zip`（1,244,432,928 字节，SHA-256 `78e6aaafa1e8afc07d5cec854c7da3d565a4f984402487fb19886759aa533257`），包含 EFI/Legacy 两种合并镜像、squashfs rootfs、rootfs tar.gz、内核与 APK 包等全部构建输出，可在[构建记录 #369](https://github.com/Amanchi1208/OpenWRT_x86_x64/actions/runs/50736031597) 的 Artifacts 中下载（GitHub 保留至 2026-12-28 21:08，北京时间）。需要 Legacy BIOS 镜像时，从该整包取 `immortalwrt-x86-64-generic-squashfs-combined.img.gz`。

## 移植内容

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
- 分支 `main` 为独立发布线；历史移植提交来自原 fork 的 `dhd-25.12.2-port`。

## 使用的上游仓库

以下只列**本项目直接克隆、固定或调用的源码仓库**。ImmortalWrt 的软件包配方还会从各包自己的 `PKG_SOURCE_URL` 获取上游源码；那些间接依赖不在此逐条展开。

### 核心源码与官方 feed

| 仓库 | 版本/用途 |
| --- | --- |
| [immortalwrt/immortalwrt](https://github.com/immortalwrt/immortalwrt) | `v25.12.2`，核心源码、配置与构建系统 |
| [immortalwrt/packages](https://github.com/immortalwrt/packages) | ImmortalWrt v25.12.2 `feeds.conf.default` 固定的 packages feed |
| [immortalwrt/luci](https://github.com/immortalwrt/luci) | 官方 LuCI feed，固定提交 `d6167ea0645cbd1327708d85f94824f42d0eb872` |
| [openwrt/routing](https://github.com/openwrt/routing) | 官方 routing feed，固定提交 `e49d76035aafb85ddc993b59271d8c7ba56b5362` |
| [openwrt/telephony](https://github.com/openwrt/telephony) | 官方 telephony feed，固定提交 `2618106d5846a4a542fdf5809f0d3ed228ce439b` |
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
- 生成的镜像包含 `immortalwrt-x86-64-generic-squashfs-combined-efi.img.gz`（EFI）与 `immortalwrt-x86-64-generic-squashfs-combined.img.gz`（BIOS/Legacy）等，刷机前请核对启动方式和校验和。
- 本仓库是社区移植，不提供可用性保证；原项目及第三方的许可证、商标和免责声明仍归各自权利人。许可证文本见 [COPYING](COPYING)。
