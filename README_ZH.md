<div align="center">

# Nestra

纯本地运行的 macOS 原生 iPhone 与 Mac 空间管理工具及 CLI。

[English](README.md) | 简体中文

[![CI](https://github.com/a4913994/Nestra/actions/workflows/ci.yml/badge.svg)](https://github.com/a4913994/Nestra/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![macOS 14+](https://img.shields.io/badge/macOS-14.0%2B-black.svg)](#源码构建)

<br />

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/space-dark.png">
  <source media="(prefers-color-scheme: light)" srcset="docs/assets/space-light.png">
  <img alt="Nestra 主界面" src="docs/assets/space-dark.png" width="100%">
</picture>

</div>

---

Nestra 内置一个纯 Go 编写的本地守护进程（`CGO_ENABLED=0`），通过 USB 或 Wi-Fi 直接对接 iOS 原生服务（`usbmuxd`、`lockdownd`、`installation_proxy`、`springboardservices`、`afc`、`house_arrest`、`MCInstall`、`crashreportcopymobile`、`syslog_relay`），前端采用原生 SwiftUI 构建。

无账号、无统计上报、无自建远程服务端、不依赖苹果私有 `MobileDevice.framework`，所有数据仅保存在本机。

## 界面预览

| 暗色模式 | 亮色模式 |
| :---: | :---: |
| ![Space Dark](docs/assets/space-dark.png) | ![Space Light](docs/assets/space-light.png) |
| ![Apps Inspector](docs/assets/apps-dark.png) | ![Home Screen Studio](docs/assets/homescreen-light.png) |

## 主要功能

- **空间总览与硬件验机（`⌘1`）**：拆分 iPhone 应用本体与文稿缓存占用，支持触控板翻页的实时多页主屏镜像，Mac 端安全清理（统一走系统废纸篓 `/usr/bin/trash`），以及电池循环/电芯厂商/销售渠道解码、MDM 描述文件、`.ips` 崩溃日志分析与实时 `syslog_relay` 查看。
- **照片整理（`⌘2`）**：同时读取 PhotoKit 与 `/DCIM`，通过 Apple Vision 在本地筛选模糊与相似连拍，支持 Apple Silicon 硬件 HEVC 视频瘦身，导出文件经字节数 + SHA-256 + `CGImageSource` 三重校验后才允许删除。
- **应用与主屏工作台（`⌘3`）**：流式读取应用本体/缓存体积、浏览应用共享文档（`HouseArrest`）、安装本地 `.ipa`；内置 128+ 国内外常见应用的离线瘦身指引；支持主屏图标/文件夹直接拖拽整理，并可通过 `setIconState` 写回真机（写前自动保存原始 plist 与快照备份）。
- **本地归档与设备文件（`⌘4`）**：持久化保存设备结构化快照（应用清单、主屏原始 plist、诊断信息、`/Downloads`），支持通过 AFC 双向传输文件。
- **CLI 与实时双语**：内置守护进程同时可作为 `nestra` 命令行工具使用（`nestra devices`、`nestra inspect`、`nestra apps`）；带菜单栏控台、`⌘K` 命令面板，以及设置内 0ms 切换 `简体中文` / `English`。

## 下载安装

前往 [Releases](https://github.com/a4913994/Nestra/releases) 下载 `Nestra-1.0.0-arm64.dmg`。

> 说明：当前发布包尚未经过 Apple 公证。首次打开请右键点击 `Nestra.app` 选择「打开」，或在终端执行：
> ```bash
> xattr -cr /Applications/Nestra.app
> ```

## 源码构建

需要 macOS 14+、Xcode 16+（Swift 6）、Go 1.21+ 和 Python 3。

```bash
git clone https://github.com/a4913994/Nestra.git
cd Nestra

# 校验 IPC 契约并运行 Go + Swift 全量测试
make test

# 编译打包并运行 Nestra.app
make app
open build/Nestra.app

# 可选：安装 CLI 到 ~/.local/bin/nestra
make install-cli
```

未连接真机时可直接启动体验模式：

```bash
NESTRA_DEMO=1 open build/Nestra.app
```

## 架构概览

```text
Nestra.app (Swift 6, SwiftUI, Apple Vision, IOKit, PhotoKit)
  │
  │  Unix Domain Socket (NDJSON JSON-RPC 2.0 · 47 requests, 4 events)
  ▼
Contents/Helpers/nestra-daemon (纯 Go, CGO_ENABLED=0 — 同时作为 `nestra` CLI)
  └── usbmuxd / lockdownd / afc / house_arrest / springboardservices / MCInstall
```

更多技术细节见 [ARCHITECTURE.md](ARCHITECTURE.md) 与 [docs/SAFETY_AND_RISKS.md](docs/SAFETY_AND_RISKS.md)。

## 隐私与安全边界

- 默认零外网请求。手动点击「核对商店」时仅将公开 `bundle_id` 直连苹果 `itunes.apple.com/lookup` 接口，并本地缓存 24 小时。
- Mac 本机清理采用 6 层路径保护，所有文件均移入废纸篓（`/usr/bin/trash`）。
- 主屏 `setIconState` 写回前必先保存原始 plist 备份与命名快照，随时可一键还原。
- 照片导出拒绝未核验的 iCloud 占位图，并完整校验字节数与 SHA-256。

## 参与贡献与协议

欢迎提交 Issue 和 PR，尤其是为 `Sources/DeviceModels/LocalAppKnowledgeBase.swift` 补充更多常见应用的清理指引。详见 [CONTRIBUTING.md](CONTRIBUTING.md) 与 [SECURITY.md](SECURITY.md)。

基于 [MIT License](LICENSE) 开源。
