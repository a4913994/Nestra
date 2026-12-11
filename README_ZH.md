<div align="center">

# Nestra

**100% 纯本地原生 macOS iPhone 与 Mac 空间管理专家**

基于 **SwiftUI + Liquid Glass**、**纯 Go（`CGO_ENABLED=0`）** 与 **Apple Vision** 打造 — 零遥测、零远程服务器、零苹果私有框架依赖。

[English](README.md) | 简体中文

[![CI](https://github.com/a4913994/Nestra/actions/workflows/ci.yml/badge.svg)](https://github.com/a4913994/Nestra/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![Platform: macOS 14+](https://img.shields.io/badge/macOS-14.0%2B%20%7C%20Liquid%20Glass%2026%2B-black.svg)](#环境要求)
[![Swift 6](https://img.shields.io/badge/Swift-6.0-F05138.svg)](Package.swift)
[![Go 1.21+](https://img.shields.io/badge/Go-1.21%2B%20(CGO%3D0)-00ADD8.svg)](daemon/go.mod)

<br />

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/space-dark.png">
  <source media="(prefers-color-scheme: light)" srcset="docs/assets/space-light.png">
  <img alt="Nestra 空间总览与实时 iPhone 镜像" src="docs/assets/space-dark.png" width="100%">
</picture>

</div>

---

## 界面预览

| 暗色模式 — 阳极曜石与实时 iPhone 镜像 | 亮色模式 — 暖钛宣纸液态玻璃 |
| :---: | :---: |
| ![Space Dark](docs/assets/space-dark.png) | ![Space Light](docs/assets/space-light.png) |
| **应用空间拆解与 128+ 纯本地瘦身百科** | **直接操控主屏工作台与真机安全写回** |
| ![Apps Inspector Dark](docs/assets/apps-dark.png) | ![Home Screen Studio Light](docs/assets/homescreen-light.png) |

---

## 为什么做 Nestra？

在 Mac 上整理和清理 iPhone 空间时，用户往往只能在功能简陋的系统窗口与臃肿、闭源、带付费墙和云端追踪的商业工具之间妥协。

**Nestra** 是一款开源、本地优先、追求原生工艺的 macOS 应用，用于直连管理真实 USB / Wi-Fi iPhone 并兼顾 Mac 本机深度清理——同时确保 **100% 的个人数据始终留在你的本地电脑上**：

- **100% 纯本地离线优先**：无需账号登录、零统计上报、零第三方服务端。可选的 App Store 状态核对仅直连苹果官方 `itunes.apple.com/lookup`（只传公开 `bundle_id`，带 24 小时本地缓存）。
- **原生液态玻璃质感与极致功耗**：采用 SwiftUI 与 macOS 26+ 原生 Liquid Glass（`.glassEffect` + `GlassEffectContainer`），完整支持「减弱透明度 / 减弱动态效果」四态无障碍回退；内嵌纯 Go 守护进程稳态静置 **0.0% CPU**。
- **纯 Go iOS 底层协议栈**：直接通过 `usbmuxd` + `lockdownd` 对接 `disk_usage`、`installation_proxy`、`springboardservices`、`afc`、`house_arrest`、`MCInstall`、`crashreportcopymobile`、`syslog_relay`，**零依赖苹果私有 `MobileDevice.framework`**。

---

## 核心特性

### 1. 空间总览与实时 iPhone 镜像（`⌘1`）
- **交互式空间热力图（Treemap）**：按真实占用比例展示 iPhone 应用与媒体空间，配真实高清 App 图标。
- **实时多页 iPhone 主屏镜像**：1:1 呈现真机多页主屏与高清原图壁纸，支持 120Hz 触控板双指横向顺滑翻页、壁纸视差、可拖动页面指示点，以及与空间地图双向悬停联动。
- **iPhone + Mac 双端安全清理**：Mac 端清理遵循 6 层路径安全校验，所有删除均走系统废纸篓（`/usr/bin/trash`），绝不盲目 `rm -rf`。
- **深度硬件验机与诊断**：电池循环次数与健康度档案、电芯厂商解码、国行/外版销售渠道识别、MDM 监管与描述文件检测（`MCInstall`）、`.ips` 崩溃日志分析、实时 `syslog_relay` 系统日志流及 Markdown 验机报告导出。

### 2. 双源相册与媒体工作室（`⌘2`）
- **PhotoKit + `/DCIM` 双源图库**：120fps 等高瀑布流、沉浸式灯箱与时间机器视图。
- **端侧 Apple Vision 智能去重**：完全离线在 Apple Silicon 本地识别连拍相似图、模糊废片与杂图。
- **硬件 HEVC 视频瘦身**：调用 Apple Silicon 硬件编解码引擎无损级压缩超大视频，一键腾出数 GB。
- **安全导出红线**：`.part` 原子写入、字节数 + SHA-256 + `CGImageSource` 可解码三重校验、保留 EXIF 时间戳及 Live Photo `.MOV`/`.AAE` 附属文件，严格遵守苹果「最近删除」30 天后悔期。

### 3. 应用洞察与主屏工作台（`⌘3`）
- **流式体积洞察**：精准拆分「程序本体（Static）」与「文稿缓存（Dynamic）」，读取编译 SDK、iCloud 同步权限与 `HouseArrest` 共享文档。
- **内置 128+ 国内外常见应用双语百科**：离线覆盖微信、抖音、小红书、B站、淘宝、支付宝、TikTok、WhatsApp、Signal、Telegram、Spotify、YouTube、Netflix、Google Maps、Obsidian、Notion、原神、王者荣耀、Minecraft、Roblox、使命召唤手游等 128+ 高频应用，提供安全评级（本地核心 vs. 云端安全重装）与精确到菜单级的瘦身指引。
- **直接操控主屏布局并写回真机**：支持跨页拖拽、合并建文件夹、文件夹重命名/拆解、Dock 编排、30 步撤销（`⌘Z`）、命名快照、智能分类预览，以及 **真机 `setIconState` 安全写回**（写前强制本地原始 plist 备份 + 快照备份 + 写后校验）。
- **本地 `.ipa` 安装** 与带二次确认的批量卸载。

### 4. 备份保险箱与设备文件（`⌘4`）
- **真机结构化本地归档快照**：自动保存 `installed-apps.json`、`homescreen-layout.json`、`homescreen-raw.plist`、`device-diagnostics.json` 与 `/Downloads`，并具备磁盘空间预检与外置硬盘保护。
- **双向设备文件管理（AFC / HouseArrest）**：支持面包屑导航、批量导出到 Mac，以及反向从 Mac 上传文件至 iPhone。

### 5. 原生效率体验
- **实时中英双语切换（`简体中文` / `English` / `跟随系统`）**：在 `⌘,` 设置中切换后 0ms 全局生效，无需重启。
- **0ms 全局命令面板（`⌘K`）**、原生菜单栏快捷控台、多设备无缝热切换、Wi-Fi 同步开关，以及共用同一纯 Go 二进制的 **`nestra` CLI**。

---

## 环境要求

- **macOS 14.0+**（推荐 macOS 26+ 以体验原生 Liquid Glass 材质）
- **Xcode 16+ / Swift 6.0+**
- **Go 1.21+**（`CGO_ENABLED=0`）
- **Python 3**（用于 IPC 契约一致性校验）
- 通过 USB（已信任此电脑）或 Wi-Fi 同步连接的 iPhone

---

## 快速开始（源码构建）

```bash
# 1. 克隆仓库
git clone https://github.com/a4913994/Nestra.git
cd Nestra

# 2. 运行全量测试套件（IPC 契约校验 + Go 守护进程单测 + Swift 单测）
make test

# 3. 编译并打包 Nestra.app
make app
open build/Nestra.app
```

### 安装 `nestra` 命令行工具

```bash
make install-cli
nestra devices
nestra inspect
nestra apps
```

### 打包商业级 DMG 安装包

```bash
./scripts/release.sh
# 可选：Developer ID 正式签名与 Apple 公证
SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
NOTARY_PROFILE="nestra-notary" \
./scripts/release.sh
```

---

## 隐私与安全承诺

1. **零数据外流**：你的设备 UDID、照片元数据、应用清单、崩溃日志和本地备份永远不会离开你的 Mac。
2. **严格 IPC 契约校验**：`schema/ipc-contract.json` 通过 CI 自动验证 Go 与 Swift 两侧接口 100% 一致。
3. **高危操作防线**：主屏写回必先备份原始 plist、Mac 清理走 6 层校验 + 系统废纸篓、照片清理拒绝删除未验证的 iCloud 占位图。

详见 [SECURITY.md](SECURITY.md) 与 [docs/SAFETY_AND_RISKS.md](docs/SAFETY_AND_RISKS.md)。

---

## 参与贡献

欢迎提交 PR 与 Issue！尤其欢迎为 `Sources/DeviceModels/LocalAppKnowledgeBase.swift` 补充更多常见 iOS 应用的瘦身指引、优化多语言翻译或增强 iOS 协议支持。请先阅读 [CONTRIBUTING.md](CONTRIBUTING.md)。

---

## 开源协议

Nestra 基于 [MIT License](LICENSE) 开源。
