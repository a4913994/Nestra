# Changelog

All notable changes to **NestClean** are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.0.0] - 2026-12-11

### Added
- **Pure-Go Embedded Device Daemon & `nestclean` CLI** (`CGO_ENABLED=0`) communicating over Unix Domain Socket (`NDJSON JSON-RPC 2.0`, IPC contract `v1.0.0` with 47 requests and 4 streaming events), zero dependency on Apple's private `MobileDevice.framework`.
- **Space Triage & Living iPhone Mirror (`⌘1`)**:
  - Squarified storage treemap with real HD iOS App icons and adaptive 3-tier density.
  - 1:1 multi-page iPhone Home Screen mirror with real HD wallpaper, native 120Hz Trackpad horizontal paging, wallpaper parallax, scrubbable page dots, and bidirectional hover linking.
  - Dual iPhone + Mac safe cleanup (6-layer path protection + `/usr/bin/trash`).
  - Hardware Diagnostics 3-tab modal: battery health archive, OEM cell & regional sales channel decoders, MDM / Configuration Profile inspector (`MCInstall`), `.ips` crash report analyzer, live `syslog_relay` console, and Markdown inspection report export.
- **Dual-Source Photo Studio (`⌘2`)**:
  - `PhotoKit` + `/DCIM` 120fps gallery, Cinema Lightbox, and Time Machine timeline.
  - Offline Apple Silicon Vision deduplication & blur detection.
  - Hardware-accelerated Apple Silicon HEVC video transcoder.
  - Atomic SHA-256 verified export pipeline preserving EXIF timestamps and Live Photo `.MOV`/`.AAE` sidecars.
- **Apps & Home Screen Studio (`⌘3`)**:
  - Streaming static/dynamic app size hydration, SDK/iCloud metadata, shared document browser (`HouseArrest`), local `.ipa` install, and 1-pass batch uninstall.
  - **128+ Built-in Bilingual Local App Knowledge Base** covering major Chinese & global iOS apps with data-safety tiers and menu-level cleanup playbooks, plus optional zero-server direct Apple iTunes Store lookup.
  - Full-width drag-and-drop Home Screen editor with folders, Dock editing, 30-step Undo (`⌘Z`), named snapshots, smart categorization preview, and safe real-device `setIconState` write-back with mandatory pre-write raw plist backup.
- **Backup Vault & Device Files (`⌘4`)**:
  - Local structured device archive snapshots (`installed-apps.json`, `homescreen-layout.json`, `homescreen-raw.plist`, `device-diagnostics.json`, `/Downloads`) with free-space guards.
  - Bidirectional AFC file browser (`iPhone → Mac` batch export and `Mac → iPhone` file upload).
- **Live Bilingual i18n (`NestL10n`)**: Instant 0ms reactive switching between `简体中文`, `English`, and `System` in Settings (`⌘,`), Menu Bar Popover, and all workspaces.
- **Native macOS 26+ Liquid Glass Design System** with full 4-state accessibility fallbacks (`reduceTransparency` / `reduceMotion`), `⌘K` Command Palette, multi-device hot-switching, Wi-Fi Sync toggle, and commercial Dark-Aurora DMG packaging.
