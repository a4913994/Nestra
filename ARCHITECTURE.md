# NestClean Architecture & Directory Blueprint

NestClean uses a **100% local-first C/S architecture**:
- **Native macOS Client (`NestClean.app`)**: Swift 6 + SwiftUI + AppKit bridges + native macOS 26+ Liquid Glass (`.glassEffect` / `GlassEffectContainer`) + Apple frameworks (`IOKit`, `PhotoKit`, `ImageCaptureCore`, `Vision`, `AVFoundation`, `CoreBluetooth`, `Security`).
- **Embedded Helper Daemon & CLI (`nestclean-daemon` / `nestclean`)**: Pure Go (`CGO_ENABLED=0`) static binary embedded at `Contents/Helpers/nestclean-daemon`, communicating over a local Unix Domain Socket (`NDJSON JSON-RPC 2.0` + streaming `event.*` notifications + cancellable `JobManager`).

## Dependency Direction (Strictly Inward)

```text
NestCleanApp (SwiftUI App, Main Window, MenuBarExtra, Native Settings Scene, ⌘K Commands)
    │
MacUI (Features/*, Components/*, Shell/*, Stores/NestCleanAppStore)
    ├── DesignTokens   (Adaptive colors, LiquidGlassModifiers, SurfaceMaterials, NestL10n i18n)
    ├── NativeBridges  (IOKit USB, PhotoKit, ImageCaptureCore, Keychain, LocalAppStoreLookup, Logger)
    ├── MediaEngine    (SafeExportPipeline SHA-256, VisionMediaAnalyzer, HEVC VideoTranscoder)
    └── IPCClient      (POSIX AF_UNIX connection, DaemonProcessManager, typed async RPC client)
            │
        DeviceModels   (Sendable/Codable domain contracts, EvidenceItem, 128+ LocalAppKnowledgeBase)
            │
    === Unix Domain Socket (JSON-RPC 2.0 · 47 requests, 4 streaming events) ===
            │
daemon/ (Pure-Go Embedded Helper + Standalone CLI)
    ├── cmd/nestclean-daemon (serve | ping | devices | inspect | apps | profiles | wallpaper | crashes | upload | archive | backup | version)
    ├── internal/ipc         (Unix socket server, router, broadcaster, cancellable JobManager)
    ├── internal/device      (USB/Wi-Fi discovery, hot-plug monitor, DeviceOverview)
    ├── internal/services    (diagnostics, apps, app_icons, springboard, afc, files_backup, cleaner, profiles, crash_syslog, history)
    ├── internal/transport   (usbmuxd, lockdownd TLS/pairing)
    ├── internal/protocol    (XML & binary plist encoder/decoder)
    └── internal/store       (persistent local state, layout snapshots, archive cursors, history)
```

## Directory Layout

- `Sources/DesignTokens/` — Semantic tokens, Liquid Glass modifiers with 4-state accessibility fallbacks (`reduceTransparency` / `reduceMotion`), and reactive bilingual localization (`NestL10n`).
- `Sources/DeviceModels/` — Shared Codable domain contracts, Evidence provenance (`observation` / `derivation` / `inference` / `unknown`), and the 128+ offline bilingual `LocalAppKnowledgeBase`.
- `Sources/IPCClient/` — POSIX `AF_UNIX` transport, `--watch-stdin` zombie-free daemon supervision, and typed async RPC methods.
- `Sources/NativeBridges/` — macOS system framework bridges (`IOKit`, `PhotoKit`, `ImageCaptureCore`, `Security/Keychain`, `CoreBluetooth`, zero-server `LocalAppStoreLookup`).
- `Sources/MediaEngine/` — Offline Apple Silicon media pipelines (atomic SHA-256 `SafeExportPipeline`, `VisionMediaAnalyzer`, hardware HEVC `VideoTranscoder`).
- `Sources/MacUI/` — 4 symmetrical workspaces (`Space` · `Photos` · `Apps & Home Screen` · `Backup & Files`), Living iPhone Trackpad Mirror, Menu Bar Popover, Native Settings, and `⌘K` Command Palette.
- `Sources/NestCleanApp/` — macOS application entry point and window/menu wiring.
- `daemon/` — Pure-Go iOS protocol daemon & CLI (`CGO_ENABLED=0`).
- `schema/ipc-contract.json` — Machine-verified Go ↔ Swift IPC contract (`scripts/verify_ipc_contract.py`).
- `CompanionIOS/` — Optional SwiftUI iOS companion target for `PHPhotoLibrary` 30-day deletion handoff.
- `scripts/` — Bundle assembly, local code signing, icon & DMG background generation, and release scripts.
- `Tests/` — Swift unit, IPC E2E, media safety redline, and UI store tests.
