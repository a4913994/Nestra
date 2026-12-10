# Safety Invariants, Risk Mitigations & Verification Matrix

This document codifies the architectural guardrails corresponding to Steps 12–23 of the NestClean engineering plan:

1. **iOS 17 / 18+ Protocol Compatibility (Step 12)**:
   - Core features use standard `usbmuxd` + `lockdownd` services (`com.apple.disk_usage`, `com.apple.mobile.battery`, `com.apple.mobile.installation_proxy`, `com.apple.springboardservices`, `com.apple.afc`, `com.apple.mobilebackup2`) plus public macOS `ImageCaptureCore` & `IOKit`.
   - Zero dependency on Apple's private `MobileDevice.framework`.
2. **iCloud Photos & Safe Deletion Redline (Step 13 & Step 19)**:
   - `SafeExportPipeline.exportAndVerify` refuses `isCloudPlaceholderOnly == true` items, writes atomically to `.part`, checks exact byte length + SHA-256 + `CGImageSource` decodability, preserves original timestamps, and copies `.AAE` / Live Photo `.MOV` sidecars.
   - `SafeExportPipeline.authorizeDeletion` and `CompanionPhotoDeletionCoordinator.validateBatch` block deletion unless verified receipts exist.
3. **Third-Party App Sandbox Boundary (Step 14)**:
   - NestClean explicitly reports `StaticDiskUsage` and `DynamicDiskUsage` via `installation_proxy` and labels iOS sandbox boundaries transparently (e.g., WeChat internal cache must be cleared in-app or via backup/reinstall).
4. **BLE Auto-Lock Security Boundary (Step 15)**:
   - `ProximityLockEvaluator` uses EMA smoothing + hysteresis to trigger `pmset displaysleepnow` on sustained departure.
   - NestClean never stores macOS login passwords or injects simulated password keystrokes to bypass loginwindow security.
5. **Direct Distribution & Hardened Runtime (Step 16 & Step 23)**:
   - Distributed outside Mac App Store via signed & notarized DMG + Sparkle (`scripts/release.sh`, `scripts/NestClean.entitlements`), enabling `usbmuxd`, embedded Go helper execution, external SSD backup paths, and `CGEvent` presentation remote.
6. **Large Photo Library Memory & Concurrency Caps (Step 17 & Step 22)**:
   - `VisionMediaAnalyzer` downsamples thumbnails to `512px` max and caps concurrent Vision tasks (`maxConcurrentTasks = 4`).
   - `PhotoGridViewController` uses `NSCollectionView` + `NSCollectionViewPrefetching` + bounded `NSCache` (`countLimit = 400`).
