<div align="center">

# Nestra

**100% Local-First Native macOS iPhone & Mac Space Manager**

Built with **SwiftUI + Liquid Glass**, **Pure Go (`CGO_ENABLED=0`)**, and **Apple Vision** — zero telemetry, zero remote servers, zero private Apple frameworks.

English | [简体中文](README_ZH.md)

[![CI](https://github.com/a4913994/Nestra/actions/workflows/ci.yml/badge.svg)](https://github.com/a4913994/Nestra/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![Platform: macOS 14+](https://img.shields.io/badge/macOS-14.0%2B%20%7C%20Liquid%20Glass%2026%2B-black.svg)](#requirements)
[![Swift 6](https://img.shields.io/badge/Swift-6.0-F05138.svg)](Package.swift)
[![Go 1.21+](https://img.shields.io/badge/Go-1.21%2B%20(CGO%3D0)-00ADD8.svg)](daemon/go.mod)

<br />

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/space-dark.png">
  <source media="(prefers-color-scheme: light)" srcset="docs/assets/space-light.png">
  <img alt="Nestra Space Triage & Living iPhone Mirror" src="docs/assets/space-dark.png" width="100%">
</picture>

</div>

---

## Screenshots

| Dark Mode — Space & Living iPhone Mirror | Light Mode — Warm Alabaster Titanium |
| :---: | :---: |
| ![Space Dark](docs/assets/space-dark.png) | ![Space Light](docs/assets/space-light.png) |
| **Apps & 128+ Built-in Local Cleanup Guides** | **Direct-Manipulation Home Screen Studio** |
| ![Apps Inspector Dark](docs/assets/apps-dark.png) | ![Home Screen Studio Light](docs/assets/homescreen-light.png) |

---

## Why Nestra?

Managing iPhone storage from macOS usually means choosing between barebones system dialogs or bloated, closed-source desktop suites with background daemons, paywalls, and cloud tracking.

**Nestra** is an open-source, craft-first native macOS application designed to inspect, clean, archive, organize, and back up real USB/Wi-Fi-connected iPhones alongside local Mac cleanup — while keeping **100% of your personal data on your own machine**.

- **100% Local-First & Private**: No accounts, no telemetry, no custom remote servers. Optional App Store status lookup queries Apple's public `itunes.apple.com/lookup` endpoint directly using only public `bundle_id`s with a 24-hour local cache.
- **Native Craft & Performance**: Built with SwiftUI, native macOS 26+ Liquid Glass (`.glassEffect` + `GlassEffectContainer`) with full accessibility fallbacks (`reduceTransparency` / `reduceMotion`), and an embedded pure-Go daemon that settles at **0.0% idle CPU**.
- **Pure-Go iOS Protocol Stack**: Talks directly to `usbmuxd` and `lockdownd` (`disk_usage`, `installation_proxy`, `springboardservices`, `afc`, `house_arrest`, `MCInstall`, `crashreportcopymobile`, `syslog_relay`) without linking Apple's private `MobileDevice.framework`.

---

## Key Features

### 1. Space Triage & Living iPhone Mirror (`⌘1`)
- **Interactive Squarified Storage Treemap**: Real-time breakdown of iPhone storage with real iOS App PNG icons and adaptive 3-tier density.
- **Living iPhone Home Screen Mirror**: 1:1 multi-page iPhone mirror with your real HD Home Screen wallpaper, native 120Hz Trackpad horizontal paging, wallpaper parallax, scrubbable page dots, and bidirectional hover linking.
- **Dual iPhone + Mac Cleaner**: Safe local Mac cache/log/build artifact cleanup with 6-layer path protection and `/usr/bin/trash` (never blind `rm -rf`).
- **Hardware Diagnostics & Telemetry**: Battery cycle count, real health archive, OEM cell vendor decoding, regional sales channel decoding, MDM/Configuration Profile inspection (`MCInstall`), `.ips` crash report analyzer, live `syslog_relay` console, and Markdown inspection report export.

### 2. Dual-Source Photo Studio (`⌘2`)
- **PhotoKit + `/DCIM` Dual-Source Gallery**: Smooth 120fps justified photo grid, Cinema Lightbox, and Time Machine timeline.
- **On-Device Apple Vision Deduplication**: Finds similar bursts, blurry shots, and clutter entirely offline on Apple Silicon with bounded concurrency.
- **Hardware HEVC Video Slimmer**: Apple Silicon hardware-accelerated HEVC transcoding to reclaim gigabytes from oversized videos.
- **Safe Export & Verification Redline**: Atomic `.part` writes, byte-length + SHA-256 + `CGImageSource` decodability verification, EXIF timestamp & Live Photo `.MOV`/`.AAE` sidecar preservation, and Apple's 30-day "Recently Deleted" protection.

### 3. Apps & Home Screen Studio (`⌘3`)
- **Streaming App Size Hydration**: Inspect exact App Binary (`StaticDiskUsage`) vs. Documents & Cache (`DynamicDiskUsage`), SDK version, iCloud sync entitlements, and shared documents (`HouseArrest`).
- **128+ Built-in Bilingual App Knowledge Base**: Offline cleanup playbooks and safety ratings (`Local-Only` vs. `Cloud-Safe`) covering major Chinese & global iOS apps (WeChat, TikTok, WhatsApp, Signal, Telegram, Instagram, Spotify, YouTube, Netflix, Google Maps, Obsidian, Notion, Genshin Impact, Minecraft, Roblox, COD Mobile, and 110+ more).
- **Direct-Manipulation Home Screen Studio**: Full-width drag-and-drop across pages, folders, and Dock; `+ New Folder`, inline rename/extract/dissolve, 30-step Undo (`⌘Z`), named layout snapshots, smart categorization preview, and **safe real-device `setIconState` write-back** with mandatory pre-write raw plist backup & post-write verification.
- **Local `.ipa` Sideload / Install** & 1-pass batch uninstall with secondary confirmation.

### 4. Backup Vault & Device Files (`⌘4`)
- **Real Local Device Archive Snapshots**: Persists `installed-apps.json`, `homescreen-layout.json`, `homescreen-raw.plist`, `device-diagnostics.json`, and device `/Downloads` with free-space guards and external drive detection.
- **Bidirectional Device File Browser (AFC / HouseArrest)**: Browse, batch export (`iPhone → Mac`), and upload (`Mac → iPhone`) files seamlessly.

### 5. Native Power-User Extras
- **Live Bilingual UI (`简体中文` / `English` / `System`)**: Instant 0ms reactive switching in Settings (`⌘,`) without restarting the app.
- **0ms Command Palette (`⌘K`)**, native **Menu Bar Popover**, multi-device hot-switching, Wi-Fi Sync toggle, and a standalone **`nestra` CLI** sharing the exact same Go daemon binary.

---

## Architecture

```text
Nestra.app (Swift 6 + SwiftUI + Liquid Glass + Apple Vision)
 ├── Sources/DesignTokens   — Adaptive tokens, Liquid Glass modifiers, live NestL10n i18n
 ├── Sources/DeviceModels   — Shared Codable models & 128+ LocalAppKnowledgeBase
 ├── Sources/IPCClient      — POSIX AF_UNIX client, typed RPCs, daemon lifecycle supervisor
 ├── Sources/NativeBridges  — IOKit USB, PhotoKit, ImageCaptureCore, Keychain, direct App Store lookup
 ├── Sources/MediaEngine    — SafeExportPipeline (SHA-256), VisionMediaAnalyzer, HEVC VideoTranscoder
 └── Sources/MacUI          — 4 workspaces (Space · Photos · Apps · Backup), MenuBar, Settings, ⌘K
         │
         │  Unix Domain Socket (NDJSON JSON-RPC 2.0 · 47 requests, 4 streaming events)
         ▼
Contents/Helpers/nestra-daemon (Pure Go, CGO_ENABLED=0, also usable as `nestra` CLI)
 ├── internal/ipc           — Socket server, event broadcaster, cancellable JobManager
 ├── internal/device        — USB/Wi-Fi device manager & hot-plug monitor
 ├── internal/services      — diagnostics, apps, springboard, afc, cleaner, profiles, crash/syslog
 ├── internal/transport     — usbmuxd & lockdownd TLS/pairing clients
 └── internal/protocol      — XML & binary plist encoder/decoder
```

See [ARCHITECTURE.md](ARCHITECTURE.md), [DESIGN.md](DESIGN.md), and [docs/SAFETY_AND_RISKS.md](docs/SAFETY_AND_RISKS.md) for deep technical details.

---

## Requirements

- **macOS 14.0+** (macOS 26+ recommended for native `.glassEffect` Liquid Glass materials)
- **Xcode 16+ / Swift 6.0+**
- **Go 1.21+** (`CGO_ENABLED=0`)
- **Python 3** (for IPC contract verification)
- An iPhone connected via USB (trusted on this Mac) or Wi-Fi Sync

---

## Quick Start (Build from Source)

```bash
# 1. Clone the repository
git clone https://github.com/a4913994/Nestra.git
cd Nestra

# 2. Run the full verification suite (IPC contract + Go daemon tests + Swift tests)
make test

# 3. Build and assemble Nestra.app
make app
open build/Nestra.app
```

### Install the `nestra` CLI

```bash
make install-cli
nestra devices
nestra inspect
nestra apps
```

### Build a Distributable DMG

```bash
./scripts/release.sh
# Optional: Developer ID signing & Apple notarization
SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
NOTARY_PROFILE="nestra-notary" \
./scripts/release.sh
```

---

## Privacy & Safety Commitments

1. **Zero Data Exfiltration**: Your device UDIDs, photo metadata, app lists, crash logs, and backups never leave your Mac.
2. **Strict IPC Contract Parity**: `schema/ipc-contract.json` is verified automatically in CI (`scripts/verify_ipc_contract.py`) to keep Go and Swift RPC definitions 100% synchronized.
3. **Destructive Action Guardrails**:
   - Home Screen `setIconState` write-back always saves a raw plist backup (`homescreen-raw-backup-<udid>.plist`) and a named snapshot first.
   - Local Mac cleanup enforces 6-layer path validation and moves files to Trash (`/usr/bin/trash`).
   - Photo deletion respects Apple's 30-day Recently Deleted album and refuses to delete unverified iCloud placeholders.

See [SECURITY.md](SECURITY.md) for our security policy and vulnerability reporting process.

---

## Contributing

Contributions are warmly welcomed — especially new entries in `Sources/DeviceModels/LocalAppKnowledgeBase.swift`, translations, iOS protocol improvements, and bug fixes!

Please read [CONTRIBUTING.md](CONTRIBUTING.md) before opening a Pull Request.

---

## License

Nestra is open-source software licensed under the [MIT License](LICENSE).
