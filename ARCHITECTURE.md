# NestClean Architecture & Directory Blueprint

NestClean adopts a **C/S local architecture modeled after Rex**:
- **Native macOS Client (`NestClean.app`)**: Swift 6 + AppKit shell + localized SwiftUI `Charts` + Apple native frameworks (`IOKit`, `ImageCaptureCore`, `Vision`, `CoreML`, `CoreBluetooth`, `Network`).
- **Background Helper & CLI (`nestclean-daemon`)**: Pure Go (`CGO_ENABLED=0`) static binary embedded at `Contents/Helpers/nestclean-daemon`, communicating over a Unix Domain Socket (`NDJSON JSON-RPC 2.0` + streaming notifications + cancellable `JobManager`).

## Dependency Direction (Strictly Inward)

```text
NestCleanApp (AppDelegate, NSStatusItem, Sparkle hooks)
    │
AppKitUI (Features/*, Components/*, MainWindowController)
    ├── DesignTokens (adaptive colors, typography, spacing)
    ├── NativeBridges (IOKit USB, ImageCaptureCore, Keychain, BLE, CGEvent)
    ├── MediaEngine (Vision FeaturePrint, FaceQuality, Blur, CoreML Clutter, EXIF Geo)
    └── IPCClient (UnixSocketConnection, DaemonProcessManager, typed RPC client)
            │
        DeviceModels (Sendable/Codable domain contracts, EvidenceItem, RPCError)
            │
    === Unix Domain Socket (JSON-RPC 2.0 + event.* notifications) ===
            │
daemon/ (Go Helper + CLI)
    ├── cmd/nestclean-daemon (serve | ping | devices | apps | archive | backup | version)
    ├── internal/ipc (Unix socket server, router, broadcaster, JobManager)
    ├── internal/device (USB/Wi-Fi discovery, hot-plug monitor, DeviceOverview)
    ├── internal/services (diagnostics, photos/afc, apps, springboard, files, backup2, companion)
    ├── internal/transport (usbmuxd, lockdownd, rsd_tunnel)
    ├── internal/protocol (plist encoder/decoder, binary framing)
    └── internal/store (persistent archive cursors, layout snapshots, cache metadata)
```

## Directory Layout

- `Sources/DesignTokens/` — Semantic colors, spacing, radii, typography.
- `Sources/DeviceModels/` — Shared domain types, Evidence provenance (`observation` / `derivation` / `inference` / `unknown`), error taxonomy.
- `Sources/IPCClient/` — POSIX `AF_UNIX` transport, daemon process supervision, typed async RPC methods.
- `Sources/NativeBridges/` — macOS native hardware & system framework wrappers (`IOKit`, `ImageCaptureCore`, `Security/Keychain`, `CoreBluetooth`, `CGEvent`, `Network`).
- `Sources/MediaEngine/` — Offline Apple Silicon media analysis (SHA-256 verification, Vision similarity/best-shot scoring, Laplacian blur, OCR/CLIP clutter detection, offline city geocoding).
- `Sources/AppKitUI/` — AppKit window shell, toolbar, reusable components, and feature modules (`Overview`, `Cleanup`, `Photos`, `EasyOrganize`, `Places`, `Apps`, `HomeScreen`, `Files`, `Backup`, `MenuBar`).
- `Sources/NestCleanApp/` — macOS app entry point, menu bar, status item, auto-update integration.
- `daemon/` — Pure-Go device daemon & CLI.
- `CompanionIOS/` — Optional SwiftUI iOS companion app (`PHPhotoLibrary` 30-day delete, LAN encrypted transfer, BLE proximity & presentation remote).
- `scripts/` — Build, bundle, signing, notarization, and release scripts.
- `Tests/` — Unit, IPC E2E, data-safety redline, and benchmark tests.
