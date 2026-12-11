<div align="center">

# Nestra

Local-first macOS app and CLI for inspecting, cleaning, and backing up iPhones over USB or Wi-Fi.

English | [简体中文](README_ZH.md)

[![CI](https://github.com/a4913994/Nestra/actions/workflows/ci.yml/badge.svg)](https://github.com/a4913994/Nestra/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![macOS 14+](https://img.shields.io/badge/macOS-14.0%2B-black.svg)](#build-from-source)

<br />

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/space-dark.png">
  <source media="(prefers-color-scheme: light)" srcset="docs/assets/space-light.png">
  <img alt="Nestra main window" src="docs/assets/space-dark.png" width="100%">
</picture>

</div>

---

Nestra talks directly to iOS system services (`usbmuxd`, `lockdownd`, `installation_proxy`, `springboardservices`, `afc`, `house_arrest`, `MCInstall`, `crashreportcopymobile`, `syslog_relay`) through an embedded pure-Go daemon (`CGO_ENABLED=0`), paired with a native SwiftUI macOS interface.

No account, no analytics, no remote backend, and no private `MobileDevice.framework`. Everything stays on your Mac.

## Screenshots

| Dark | Light |
| :---: | :---: |
| ![Space Dark](docs/assets/space-dark.png) | ![Space Light](docs/assets/space-light.png) |
| ![Apps Inspector](docs/assets/apps-dark.png) | ![Home Screen Studio](docs/assets/homescreen-light.png) |

## What it does

- **Storage & Device Inspection (`⌘1`)** — Breaks down iPhone storage by app binary vs. documents/cache, mirrors your live multi-page Home Screen with trackpad paging, cleans local Mac caches via Trash (`/usr/bin/trash`), and reads battery cycles, cell vendor, sales region, MDM profiles, `.ips` crash logs, and live `syslog_relay`.
- **Photos (`⌘2`)** — Reads both PhotoKit and `/DCIM`, finds blurry or duplicate shots locally with Apple Vision, transcodes large videos to HEVC on Apple Silicon, and verifies exports with SHA-256 + `CGImageSource` before touching deletion.
- **Apps & Home Screen (`⌘3`)** — Streams per-app static/dynamic disk usage, browses shared app containers (`HouseArrest`), installs local `.ipa` files, includes an offline bilingual cleanup guide for 128+ common iOS apps, and lets you drag-and-drop Home Screen icons/folders and write layouts back via `setIconState` (always backing up the raw plist first).
- **Backup & Files (`⌘4`)** — Exports structured local snapshots (`installed-apps.json`, `homescreen-raw.plist`, diagnostics, `/Downloads`) and transfers files in both directions over AFC.
- **CLI & Bilingual UI** — Ships the same Go binary as a `nestra` CLI (`nestra devices`, `nestra inspect`, `nestra apps`), a Menu Bar popover, `⌘K` command palette, and instant `English` / `简体中文` switching in Settings (`⌘,`).

## Download

Grab `Nestra-1.0.0-arm64.dmg` from [Releases](https://github.com/a4913994/Nestra/releases).

> Note: Release builds are not Apple-notarized yet. On first launch, right-click `Nestra.app` → **Open**, or run:
> ```bash
> xattr -cr /Applications/Nestra.app
> ```

## Build from source

Requires macOS 14+, Xcode 16+ (Swift 6), Go 1.21+, and Python 3.

```bash
git clone https://github.com/a4913994/Nestra.git
cd Nestra

# Verify IPC contract + run Go & Swift tests
make test

# Build and launch Nestra.app
make app
open build/Nestra.app

# Optional: install the CLI to ~/.local/bin/nestra
make install-cli
```

To try the UI without plugging in a phone:

```bash
NESTRA_DEMO=1 open build/Nestra.app
```

## Architecture

```text
Nestra.app (Swift 6, SwiftUI, Apple Vision, IOKit, PhotoKit)
  │
  │  Unix Domain Socket (NDJSON JSON-RPC 2.0 · 47 requests, 4 events)
  ▼
Contents/Helpers/nestra-daemon (Pure Go, CGO_ENABLED=0 — also the `nestra` CLI)
  └── usbmuxd / lockdownd / afc / house_arrest / springboardservices / MCInstall
```

Details live in [ARCHITECTURE.md](ARCHITECTURE.md) and [docs/SAFETY_AND_RISKS.md](docs/SAFETY_AND_RISKS.md).

## Privacy & safety boundaries

- Nothing leaves your Mac by default. The optional **Check Store** button queries Apple's public `itunes.apple.com/lookup` API using only public `bundle_id`s and caches results locally for 24 hours.
- Mac cleanup enforces 6-layer path validation and moves files to Trash (`/usr/bin/trash`).
- Home Screen `setIconState` write-back saves a raw plist backup and rollback snapshot before modifying the device.
- Photo export refuses unverified iCloud placeholders and verifies byte length + SHA-256 before allowing deletion.

## Contributing & License

PRs and issues are welcome — especially new entries in `Sources/DeviceModels/LocalAppKnowledgeBase.swift`. See [CONTRIBUTING.md](CONTRIBUTING.md) and [SECURITY.md](SECURITY.md).

Licensed under the [MIT License](LICENSE).
