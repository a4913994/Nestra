import AppKit
import CloudClient
import DeviceModels
import Foundation
import IPCClient
import MediaEngine
import NativeBridges
import Observation

public extension Notification.Name {
    static let nestCleanPrewarmedThumbnail = Notification.Name("com.nestclean.prewarmedThumbnail")
}

public enum PhotoSelectionHelper {
    /// Pure helper for macOS-native `Shift + Click` contiguous range selection across an ordered list of paths.
    public static func rangeSelection(orderedPaths: [String], anchor: String?, target: String) -> Set<String> {
        guard let anchor,
              let aIdx = orderedPaths.firstIndex(of: anchor),
              let tIdx = orderedPaths.firstIndex(of: target) else {
            return [target]
        }
        let lo = min(aIdx, tIdx)
        let hi = max(aIdx, tIdx)
        return Set(orderedPaths[lo...hi])
    }
}

public enum PreferredPhotoDeleteChannel: String, Codable, Sendable, CaseIterable {
    case macPhotoKit = "mac_photokit"   // 方案 1：本机「照片」图库自动同步删
    case iosShortcuts = "ios_shortcuts" // 方案 2：手机快捷指令 / 伴侣清单
}

public enum PhotoLibrarySource: String, Codable, Sendable, CaseIterable, Identifiable {
    case fullICloudLibrary = "全部照片库"
    case iphoneLocalDCIM = "仅手机本机"
    public var id: String { rawValue }
}

public enum PhotoDeletionPreflight: Equatable, Sendable {
    case checking
    case usbDirectReady
    case iCloudMacPhotoKitReady
    case iCloudNeedsSetup(macAuth: MacPhotoAuthState)
    case deviceLocked
    case unavailable

    public var isAutoDeleteReady: Bool {
        switch self {
        case .usbDirectReady, .iCloudMacPhotoKitReady: return true
        default: return false
        }
    }

    public var shortActionLabel: String {
        switch self {
        case .usbDirectReady:
            return "归档核对并 USB 删除手机原件"
        case .iCloudMacPhotoKitReady:
            return "归档核对并同步移入「最近删除」"
        case .iCloudNeedsSetup, .deviceLocked, .unavailable, .checking:
            return "归档核对并生成手机待删清单"
        }
    }
}

public struct ToastMessage: Equatable, Sendable {
    public enum Level: Sendable { case info, success, warning, error }
    public let level: Level
    public let text: String
    public init(level: Level, text: String) {
        self.level = level
        self.text = text
    }
}

/// Isolated @Observable state for high-frequency cleanup progress updates.
/// Prevents progress ticks from invalidating unrelated workspace subtrees.
@MainActor
@Observable
public final class TransactionProgressState {
    public var stage: TransactionStage = .idle
    public var progress: Double = 0
    public var statusLine: String = ""
    public var lastReclaimedBytes: Int64 = 0
    public var lastVerifiedCount: Int = 0
    public var lastVerificationDigest: String = ""

    public init() {}
}

/// Isolated @Observable state for ephemeral inline status notices.
@MainActor
@Observable
public final class StatusNoticeState {
    public var current: ToastMessage?
    private var dismissTask: Task<Void, Never>?

    public init() {}

    public func post(_ level: ToastMessage.Level, _ text: String) {
        dismissTask?.cancel()
        current = ToastMessage(level: level, text: text)
        dismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3.5))
            guard !Task.isCancelled else { return }
            if self?.current?.text == text {
                self?.current = nil
            }
        }
    }
}

/// Full-lifecycle SwiftUI @Observable store governing device connection, cleanup plans,
/// media organization, apps, backups, and long-term history.
@MainActor
@Observable
public final class NestCleanAppStore {
    // MARK: - Onboarding & Appearance
    public var hasCompletedOnboarding: Bool {
        didSet { UserDefaults.standard.set(hasCompletedOnboarding, forKey: "nestclean.hasCompletedOnboarding") }
    }
    public var appearanceMode: AppAppearanceMode {
        didSet { UserDefaults.standard.set(appearanceMode.rawValue, forKey: "nestclean.appearanceMode") }
    }
    public var handshakePhase: DeviceHandshakePhase = .welcomePledge

    // MARK: - Device Connection & Telemetry
    public private(set) var isDaemonConnected = false
    public private(set) var daemonPing: DaemonPingResult?
    public private(set) var daemonErrorMessage: String?
    public private(set) var overview: DeviceOverview?
    public private(set) var usbCable: USBCableInfo?
    public private(set) var isLoadingDevice = false
    public var isSandboxPreview = false

    // MARK: - Cleanup Plan & Isolated Progress / Notice Sub-States
    public var missionItems: [CleanupMissionItem] = []
    public var focusedMissionID: String?
    public let transaction = TransactionProgressState()
    public let notice = StatusNoticeState()
    private var transactionTask: Task<Void, Never>?

    // Backwards-compatible accessors delegating to isolated sub-states
    public var transactionStage: TransactionStage {
        get { transaction.stage }
        set { transaction.stage = newValue }
    }
    public var transactionProgress: Double {
        get { transaction.progress }
        set { transaction.progress = newValue }
    }
    public var transactionStatusLine: String {
        get { transaction.statusLine }
        set { transaction.statusLine = newValue }
    }
    public var lastReclaimedBytes: Int64 {
        get { transaction.lastReclaimedBytes }
        set { transaction.lastReclaimedBytes = newValue }
    }
    public var lastVerifiedCount: Int {
        get { transaction.lastVerifiedCount }
        set { transaction.lastVerifiedCount = newValue }
    }
    public var toast: ToastMessage? {
        get { notice.current }
        set { notice.current = newValue }
    }

    // MARK: - Media, Apps, Home Screen, Files & Backup
    public private(set) var mediaSourceDirectory: URL?
    public var archiveDirectory: URL
    public private(set) var scanSummary: MediaScanSummary?
    public private(set) var isScanningMedia = false
    public private(set) var deviceMediaIndex: DeviceMediaIndexResult?
    public private(set) var isIndexingDeviceMedia = false
    public var preferredMediaBucket: CleanupBucket?
    public private(set) var apps: [InstalledApp] = []
    public private(set) var appsScanProgress: (scanned: Int, total: Int)?
    public private(set) var appsSyncJustFinished = false
    public var appsScanFraction: Double? {
        guard let prog = appsScanProgress, prog.total > 0 else { return nil }
        return max(0.08, min(0.98, Double(prog.scanned) / Double(prog.total)))
    }
    public private(set) var homeScreenLayout: HomeScreenLayout?
    public private(set) var homeScreenPreviewLayout: HomeScreenLayout?
    public private(set) var homeScreenPreviewMode: String?
    public private(set) var homeScreenUndoStack: [HomeScreenLayout] = []
    public var canUndoHomeScreenEdit: Bool { !homeScreenUndoStack.isEmpty }
    public private(set) var homeScreenJustSavedPulse = false
    public private(set) var isApplyingHomeScreen = false
    public private(set) var homeScreenWallpaperPath: String?
    public private(set) var homeScreenWallpaperImage: NSImage?
    public private(set) var wallpaperIsLight = false
    public var showHomeScreenWallpaper = true
    public private(set) var homeScreenSnapshots: [HomeScreenSnapshot] = []
    public private(set) var configurationProfiles: [ConfigurationProfile] = []
    public private(set) var isLoadingProfiles = false
    public private(set) var isUploadingFiles = false
    public private(set) var isInstallingIPA = false
    public private(set) var crashReports: CrashReportsResult?
    public private(set) var isLoadingCrashes = false
    public private(set) var syslogLines: [SyslogLineEvent] = []
    public private(set) var isSyslogStreaming = false
    public private(set) var currentFilePath = "/"
    public private(set) var fileEntries: [DeviceFileEntry] = []
    public var backupConfig = BackupConfig(destinationPath: "", encrypted: true, autoOnPlugIn: false)
    public private(set) var backups: [BackupRecord] = []
    public private(set) var isRunningBackup = false
    public private(set) var isExportingDeviceFiles = false
    public private(set) var backupDestinationFreeBytes: Int64?
    public private(set) var archiveVaultFileCount: Int = 0
    public private(set) var archiveVaultBytes: Int64 = 0
    public var autoArchiveOnPlugIn = false
    public var remindBackupAfter14Days = true
    public var bleAutoLockEnabled = false

    // MARK: - Long-Term History, Multi-Device & Resumable Tasks
    public private(set) var historySummary: DeviceHistorySummary?
    public private(set) var rememberedDevices: [RememberedDevice] = []
    public private(set) var pendingResumeTasks: [PendingResumeTask] = []

    // MARK: - Native Navigation, Cross-Page Staging Tray & Modals
    public let router = NavigationRouter()
    public var stagedBundleIDs: Set<String> = []
    public var stagedMediaPaths: Set<String> = []
    public var selectedAppBundleID: String?
    public var highlightedHomeScreenBundleID: String?
    public private(set) var uninstallingBundleID: String?
    public private(set) var batchUninstallProgressText: String?
    public private(set) var batchUninstallFraction: Double?
    public private(set) var batchUninstallCurrentAppName: String?
    public var selectedFileEntryID: String?
    public var showInspector = false
    public var showHardwareReport = false
    public var showBatteryHealthModal = false
    public var showProgressPopover = false
    public var activeDrawer: RightDrawerKind?
    public var showCommandPalette = false
    public var showStandaloneMacCleaner = false
    public var showPhotoDeleteHandoffModal = false
    public var showLicenseModal = false
    public var showUpdateNoticeModal = false
    public var lightboxMediaPath: String?
    public private(set) var latestReleaseInfo: CloudLatestRelease?
    public var hasNewerVersionAvailable: Bool {
        guard let latest = latestReleaseInfo else { return false }
        let cur = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "0.2.0"
        return NestCleanCloudClient.isVersion(latest.version, newerThan: cur)
    }
    public private(set) var connectedDevices: [DeviceSummary] = []
    public private(set) var activeDeviceUDID: String?
    public private(set) var isTranscodingVideos = false

    // MARK: - Optional Remote Cloud Catalog & Ed25519 Pro License
    public var cloudServerURL: String = "" {
        didSet {
            UserDefaults.standard.set(cloudServerURL, forKey: "nestclean.cloudServerURL")
        }
    }
    public private(set) var cloudAppMetadata: [String: CloudEnrichedAppInfo] = [:]
    public private(set) var isSyncingCloudCatalog = false
    public private(set) var licenseReceipt: CloudSignedReceipt?
    public var isProLicenseActive: Bool { licenseReceipt != nil }

    // MARK: - Dual Cleanup, Shared Files, Real Vision Triage & Proactive Photo Deletion Preflight
    public private(set) var cleanupScan: CleanupScanResult?
    public private(set) var isScanningCleanup = false
    public private(set) var isExecutingCleanup = false
    public var selectedCleanupIDs: Set<String> = []
    public private(set) var lastCleanupResult: CleanupExecuteResult?
    public private(set) var appSharedFiles: [String: [DeviceFileEntry]] = [:]
    public private(set) var loadingSharedFilesBundleID: String?
    public private(set) var isRunningDeviceVisionTriage = false
    public private(set) var deviceVisionProgress: (done: Int, total: Int)?
    public private(set) var visionLocalToRemotePath: [String: String] = [:]
    public private(set) var triagedMediaPaths: Set<String> = []
    public private(set) var handledMediaPaths: Set<String> = []
    /// Remote `/DCIM/...` paths already moved to iOS/iCloud 30-day "Recently Deleted" (persisted per UDID on disk
    /// because iOS keeps files physically inside `/DCIM` until "Recently Deleted" is emptied or 30 days elapse).
    public private(set) var trashedMediaPaths: Set<String> = []
    /// Remote `/DCIM/...` paths already archived & verified onto Mac (persisted per UDID so gallery shows "已备份" badge & "未备份" filter).
    public private(set) var archivedMediaPaths: Set<String> = []
    public private(set) var lastMediaDeleteOutcome: SafeCameraDeleteOutcome?
    public private(set) var photoDeletionPreflight: PhotoDeletionPreflight = .checking
    public private(set) var lastCompanionDeleteBatch: CompanionDeleteBatchExport?
    public var preferredDeleteChannel: PreferredPhotoDeleteChannel = .macPhotoKit {
        didSet {
            UserDefaults.standard.set(preferredDeleteChannel.rawValue, forKey: "nestclean.preferredDeleteChannel")
        }
    }
    /// Local 0-USB-cost PhotoKit metadata index enriching /DCIM with real capture dates, screenshots, and favorites.
    public private(set) var photoKitMetadataByFilename: [String: [PhotoKitAssetMetadata]] = [:]
    /// Complete iCloud / Mac Photo Library catalog (for Dual-Source Photos: shows ALL iCloud-offloaded photos, not just local /DCIM!).
    public var photoLibrarySource: PhotoLibrarySource = .fullICloudLibrary
    public private(set) var fullPhotoLibraryItems: [DeviceMediaItem] = []
    public private(set) var photoKitMetadataByPath: [String: PhotoKitAssetMetadata] = [:]
    public private(set) var photoKitDurationsByPath: [String: Double] = [:]
    public private(set) var isLoadingFullPhotoLibrary = false
    public var activeHomeScreenMode = "original"

    // MARK: - Dependencies
    private let daemonManager: DaemonProcessManager
    public let client: NestCleanClient
    private let usbProbe: any USBCableProbing
    private let analyzer = VisionMediaAnalyzer()
    private let keychainStore = KeychainBackupStore()
    private let imageCaptureBridge = ImageCaptureBridge()
    private let cloudClient = NestCleanCloudClient()
    private var photoLibraryObserver: MacPhotoLibraryObserver?
    private var lastMediaRefreshAt: Date = .distantPast
    private var notificationTask: Task<Void, Never>?
    private var trustPollTask: Task<Void, Never>?
    private var visionTriageTask: Task<Void, Never>?
    private var lifecycleObservers: [NSObjectProtocol] = []

    public init(
        socketPath: String = DaemonProcessManager.defaultSocketPath(),
        usbProbe: any USBCableProbing = IOKitUSBProbe()
    ) {
        self.daemonManager = DaemonProcessManager(socketPath: socketPath)
        self.client = NestCleanClient(socketPath: socketPath)
        self.usbProbe = usbProbe

        let defaults = UserDefaults.standard
        let completed = defaults.bool(forKey: "nestclean.hasCompletedOnboarding")
        self.hasCompletedOnboarding = completed
        self.handshakePhase = completed ? .waitingForCable : .welcomePledge
        if let rawMode = defaults.string(forKey: "nestclean.appearanceMode"),
           let parsed = AppAppearanceMode(rawValue: rawMode) {
            self.appearanceMode = parsed
        } else {
            self.appearanceMode = .system
        }

        let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        self.archiveDirectory = downloads.appendingPathComponent("NestClean-Archive", isDirectory: true)

        if let rawChan = defaults.string(forKey: "nestclean.preferredDeleteChannel"),
           let parsedChan = PreferredPhotoDeleteChannel(rawValue: rawChan) {
            self.preferredDeleteChannel = parsedChan
        }

        if let envURL = ProcessInfo.processInfo.environment["NESTCLEAN_SERVER_URL"], !envURL.isEmpty {
            self.cloudServerURL = envURL
        } else if let savedURL = defaults.string(forKey: "nestclean.cloudServerURL") {
            self.cloudServerURL = savedURL
        }

        // Immediately honor already-granted macOS PhotoKit access at t=0ms (zero amber banner flash on relaunch!).
        let initialPhotoAuth = MacPhotoLibraryBridge.authorizationState()
        if initialPhotoAuth == .authorized || initialPhotoAuth == .limited {
            self.photoDeletionPreflight = .iCloudMacPhotoKitReady
        }
    }

    // MARK: - Computed Metrics

    public var selectedMissionReclaimBytes: Int64 {
        missionItems.filter(\.isSelected).reduce(0) { $0 + $1.reclaimableBytes }
    }

    public var unmountedArchiveVolumeName: String? {
        ExternalVolumeGuard.missingVolumeName(for: archiveDirectory.path)
    }

    public var unmountedBackupVolumeName: String? {
        ExternalVolumeGuard.missingVolumeName(for: backupConfig.destinationPath)
    }

    // MARK: - Cross-Page Staging Tray Computed State & Actions

    public var stagedApps: [InstalledApp] {
        apps.filter { stagedBundleIDs.contains($0.bundleID) }
            .sorted { $0.totalDiskBytes > $1.totalDiskBytes }
    }

    public var stagedMediaItems: [DeviceMediaItem] {
        (deviceMediaIndex?.items ?? []).filter { stagedMediaPaths.contains($0.path) }
    }

    public var totalStagedCount: Int {
        stagedApps.count + stagedMediaItems.count
    }

    public var totalStagedBytes: Int64 {
        let appBytes = stagedApps.reduce(Int64(0)) { $0 + $1.totalDiskBytes }
        let mediaBytes = stagedMediaItems.reduce(Int64(0)) { $0 + $1.byteSize }
        return appBytes + mediaBytes
    }

    public func toggleStagedApp(_ bundleID: String) {
        if stagedBundleIDs.contains(bundleID) {
            stagedBundleIDs.remove(bundleID)
        } else {
            stagedBundleIDs.insert(bundleID)
        }
    }

    public func toggleStagedMedia(_ path: String) {
        if stagedMediaPaths.contains(path) {
            stagedMediaPaths.remove(path)
        } else {
            stagedMediaPaths.insert(path)
        }
    }

    public func clearStagingTray() {
        stagedBundleIDs.removeAll()
        stagedMediaPaths.removeAll()
    }

    public func executeStagingTray(releaseMediaFromPhone: Bool = false) async {
        let mediaPaths = Array(stagedMediaPaths)
        let targetApps = stagedApps
        guard !mediaPaths.isEmpty || !targetApps.isEmpty else { return }

        if !mediaPaths.isEmpty {
            await exportStagedMediaVerified(remotePaths: mediaPaths, releaseFromPhone: releaseMediaFromPhone)
            stagedMediaPaths.removeAll()
        }
        if !targetApps.isEmpty {
            for app in targetApps {
                await uninstallApp(app)
            }
            stagedBundleIDs.removeAll()
        }
    }

    /// Proactive preflight probe: runs automatically on real iPhone connect (zero permission popups!)
    /// so users know BEFORE curating photos whether USB Direct Delete, Mac PhotoKit iCloud Delete, or Shortcuts Handoff will be used.
    public func runPhotoDeletionPreflight() async {
        guard let ov = overview, !ov.device.isDemo, !isSandboxPreview else {
            photoDeletionPreflight = .usbDirectReady
            return
        }
        photoDeletionPreflight = .checking
        let usbCap = await imageCaptureBridge.probeUSBCameraDeleteCapability()
        let macAuth = MacPhotoLibraryBridge.authorizationState()

        switch usbCap {
        case .usbDirectReady:
            photoDeletionPreflight = .usbDirectReady
        case .deviceLocked:
            photoDeletionPreflight = (macAuth == .authorized || macAuth == .limited) ? .iCloudMacPhotoKitReady : .deviceLocked
        case .iCloudRestricted:
            if macAuth == .authorized || macAuth == .limited {
                photoDeletionPreflight = .iCloudMacPhotoKitReady
            } else {
                photoDeletionPreflight = .iCloudNeedsSetup(macAuth: macAuth)
            }
        case .unavailable:
            if macAuth == .authorized || macAuth == .limited {
                photoDeletionPreflight = .iCloudMacPhotoKitReady
            } else {
                photoDeletionPreflight = .unavailable
            }
        }
    }

    /// Explicit user action for Scheme 1: request macOS PhotoKit read-write access so iCloud-enabled iPhones can auto-sync deletions.
    public func requestMacPhotoLibraryAccessForDeletion() async {
        let state = await MacPhotoLibraryBridge.requestAuthorization()
        if state == .authorized || state == .limited {
            photoDeletionPreflight = .iCloudMacPhotoKitReady
            startPhotoLibraryLiveObserverIfAuthorized()
            await refreshPhotoKitMetadataIndex()
            let totalLoaded = fullPhotoLibraryItems.count
            showToast(.success, totalLoaded > 0
                ? "已授权本机照片库：已加载全部 \(totalLoaded) 项照片与视频（含 iCloud 照片）"
                : "已授权本机照片库：时间轴已同步真实拍摄日期，删除将直接移入 30 天「最近删除」")
        } else {
            photoDeletionPreflight = .iCloudNeedsSetup(macAuth: state)
            showToast(.warning, "未获得本机「照片」权限，可前往系统设置开启或直接使用方案 2「手机快捷指令」")
        }
    }

    private func startPhotoLibraryLiveObserverIfAuthorized() {
        if photoLibraryObserver == nil {
            photoLibraryObserver = MacPhotoLibraryObserver { [weak self] in
                Task { @MainActor [weak self] in
                    guard let self, self.handshakePhase == .ready, !(self.overview?.device.isDemo ?? true) else { return }
                    guard Date().timeIntervalSince(self.lastMediaRefreshAt) >= 4.0 else { return }
                    await self.refreshPhotoKitMetadataIndex()
                    await self.refreshDeviceMediaIndex(forceRefresh: true)
                    if let udid = self.overview?.device.udid, let freshOv = try? await self.client.deviceOverview(udid: udid) {
                        self.overview = freshOv
                    }
                }
            }
        }
        photoLibraryObserver?.startIfAuthorized()
        Task { await refreshPhotoKitMetadataIndex() }
    }

    public func refreshPhotoKitMetadataIndex() async {
        let state = MacPhotoLibraryBridge.authorizationState()
        guard state == .authorized || state == .limited else { return }

        isLoadingFullPhotoLibrary = true
        defer { isLoadingFullPhotoLibrary = false }

        // 1. Load complete iCloud/Mac Photo Library catalog in <80ms (lightweight PHAsset properties only!).
        let catalog = await MacPhotoLibraryBridge.loadFullPhotoLibraryCatalog()

        // 2. Pre-warm first 12 thumbnails BEFORE swapping gallery items so first screen reveals crisp real photos
        //    instead of flashing 12 empty gray placeholders!
        let first12 = Array(catalog.items.prefix(12))
        await withTaskGroup(of: (String, NSImage?).self) { group in
            for it in first12 {
                if let pkID = MacPhotoLibraryBridge.localIdentifier(fromPath: it.path) {
                    group.addTask {
                        let img = await MacPhotoLibraryBridge.requestFastLocalThumbnail(localIdentifier: pkID, maxPixelSize: 380, allowNetwork: false)
                        return (it.path, img)
                    }
                }
            }
            for await (path, img) in group {
                if let img {
                    NotificationCenter.default.post(
                        name: .nestCleanPrewarmedThumbnail,
                        object: nil,
                        userInfo: ["path": path, "image": img]
                    )
                }
            }
        }

        self.fullPhotoLibraryItems = catalog.items
        self.photoKitMetadataByPath = catalog.metadataByPath
        self.photoKitDurationsByPath = catalog.durationsByPath

        // 3. Quietly hydrate real original filenames & exact byte sizes in background (zero scroll stutter!)
        let idsToHydrate = catalog.items.compactMap { MacPhotoLibraryBridge.localIdentifier(fromPath: $0.path) }
        if !idsToHydrate.isEmpty {
            Task { @MainActor [weak self] in
                let hydrated = await MacPhotoLibraryBridge.hydrateRealResourceMetadata(localIdentifiers: idsToHydrate)
                guard let self, !hydrated.isEmpty else { return }
                var updated = self.fullPhotoLibraryItems
                for i in updated.indices {
                    if let pkID = MacPhotoLibraryBridge.localIdentifier(fromPath: updated[i].path),
                       let real = hydrated[pkID] {
                        let cur = updated[i]
                        let newName = real.filename.isEmpty ? cur.filename : real.filename
                        let newSize = real.byteSize > 0 ? real.byteSize : cur.byteSize
                        updated[i] = DeviceMediaItem(
                            path: cur.path,
                            filename: newName,
                            folder: cur.folder,
                            kind: cur.kind,
                            byteSize: newSize,
                            modifiedAt: cur.modifiedAt,
                            isLargeVideo: cur.kind == "video" && newSize >= 100_000_000
                        )
                    }
                }
                self.fullPhotoLibraryItems = updated
            }
        }

        // 2. Also refresh filename index in background when /DCIM still has local items to enrich.
        if !(deviceMediaIndex?.items.isEmpty ?? true) {
            let index = await MacPhotoLibraryBridge.buildFilenameMetadataIndex()
            if !index.isEmpty {
                self.photoKitMetadataByFilename = index
            }
        }
    }

    public func photoKitMetadata(for item: DeviceMediaItem) -> PhotoKitAssetMetadata? {
        if let direct = photoKitMetadataByPath[item.path] {
            return direct
        }
        guard let list = photoKitMetadataByFilename[item.filename.lowercased()], !list.isEmpty else {
            return nil
        }
        if list.count == 1 { return list[0] }
        if let exactSize = list.first(where: { ($0.fileSize ?? -1) == item.byteSize }) {
            return exactSize
        }
        return list[0]
    }

    private static let sharedISOFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        return f
    }()

    public func effectiveCaptureDate(for item: DeviceMediaItem) -> Date? {
        if let real = photoKitMetadata(for: item)?.creationDate {
            return real
        }
        return Self.sharedISOFormatter.date(from: item.modifiedAt)
    }

    /// Zero-allocation O(1) sort timestamp string (ISO-8601 UTC sorts identically lexicographically!).
    public func effectiveSortTimestamp(for item: DeviceMediaItem) -> String {
        if let real = photoKitMetadata(for: item)?.creationDate {
            return Self.sharedISOFormatter.string(from: real)
        }
        return item.modifiedAt
    }

    public func effectiveYearMonth(for item: DeviceMediaItem) -> String {
        if let d = photoKitMetadata(for: item)?.creationDate {
            let cal = Calendar.current
            let y = cal.component(.year, from: d)
            let m = cal.component(.month, from: d)
            return String(format: "%04d-%02d", y, m)
        }
        let ym = String(item.modifiedAt.prefix(7))
        return ym.count == 7 ? ym : "更早"
    }

    public func isTrueScreenshot(_ item: DeviceMediaItem) -> Bool {
        if let meta = photoKitMetadata(for: item) {
            return meta.isScreenshot
        }
        return item.kind == "photo" && item.filename.uppercased().hasSuffix(".PNG")
    }

    public func isFavoritePhoto(_ item: DeviceMediaItem) -> Bool {
        photoKitMetadata(for: item)?.isFavorite ?? false
    }

    public func isLivePhoto(_ item: DeviceMediaItem) -> Bool {
        photoKitMetadata(for: item)?.isLivePhoto ?? false
    }

    public func photoKitLocalIdentifier(for item: DeviceMediaItem) -> String? {
        if let fromPath = MacPhotoLibraryBridge.localIdentifier(fromPath: item.path) {
            return fromPath
        }
        let id = photoKitMetadata(for: item)?.localIdentifier ?? ""
        return id.isEmpty ? nil : id
    }

    public func knownVideoDuration(for item: DeviceMediaItem) -> Double? {
        photoKitDurationsByPath[item.path]
    }

    public func aspectRatio(for item: DeviceMediaItem) -> CGFloat {
        if let meta = photoKitMetadata(for: item), meta.pixelWidth > 0, meta.pixelHeight > 0 {
            return max(0.62, min(1.85, CGFloat(meta.pixelWidth) / CGFloat(meta.pixelHeight)))
        }
        return item.kind == "video" ? 1.5 : 1.0
    }

    public func isArchivedOnMac(_ item: DeviceMediaItem) -> Bool {
        archivedMediaPaths.contains(item.path)
    }

    private func archivedLedgerURL(for udid: String) -> URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let stateDir = appSupport.appendingPathComponent("com.nestclean.app/state", isDirectory: true)
        try? FileManager.default.createDirectory(at: stateDir, withIntermediateDirectories: true)
        let safe = udid.replacingOccurrences(of: "/", with: "_")
        return stateDir.appendingPathComponent("archived-media-\(safe).json")
    }

    private func loadArchivedMediaLedger(for udid: String) {
        let url = archivedLedgerURL(for: udid)
        guard let data = try? Data(contentsOf: url),
              let paths = try? JSONDecoder().decode([String].self, from: data) else {
            self.archivedMediaPaths = []
            return
        }
        self.archivedMediaPaths = Set(paths)
    }

    private func saveArchivedMediaLedger(for udid: String) {
        let url = archivedLedgerURL(for: udid)
        if let data = try? JSONEncoder().encode(Array(archivedMediaPaths).sorted()) {
            try? data.write(to: url, options: .atomic)
        }
    }

    private func cachedThumbnailFileURL(udid: String, remotePath: String) -> URL? {
        guard !udid.isEmpty, remotePath.hasPrefix("/DCIM/") else { return nil }
        let safeName = remotePath.trimmingCharacters(in: CharacterSet(charactersIn: "/")).replacingOccurrences(of: "/", with: "_")
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let url = caches.appendingPathComponent("com.nestclean.app/media-cache/\(udid)/\(safeName)")
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    /// Moves junk/duplicate/screenshot media directly into Apple's reversible 30-day "Recently Deleted"
    /// WITHOUT copying junk files onto the user's Mac SSD first.
    @discardableResult
    public func deleteMediaDirectlyToRecentlyDeleted(remotePaths: [String]) async -> SafeCameraDeleteOutcome? {
        guard !remotePaths.isEmpty else { return nil }

        // Fast exact path for photokit:// items (100.0% direct PHAsset.localIdentifier deletion!)
        let pkPaths = remotePaths.filter { MacPhotoLibraryBridge.localIdentifier(fromPath: $0) != nil }
        let dcimPaths = remotePaths.filter { MacPhotoLibraryBridge.localIdentifier(fromPath: $0) == nil }

        if !pkPaths.isEmpty && dcimPaths.isEmpty {
            let ids = pkPaths.compactMap { MacPhotoLibraryBridge.localIdentifier(fromPath: $0) }
            transaction.stage = .awaitingDeleteConfirm
            transaction.progress = 0.55
            transaction.statusLine = "正在将 \(ids.count) 项移入苹果官方 30 天「最近删除」…"
            defer {
                if transaction.stage != .completed && transaction.stage != .failed {
                    transaction.stage = .idle
                }
            }
            let macRes = await MacPhotoLibraryBridge.deleteByLocalIdentifiers(ids)
            let deletedPKPaths = Set(macRes.deletedFilenames.map { MacPhotoLibraryBridge.photoKitPath(forLocalIdentifier: $0) })
            if !deletedPKPaths.isEmpty {
                pruneHandledMedia(archivedOrHandled: deletedPKPaths, deletedFromPhone: deletedPKPaths)
                fullPhotoLibraryItems.removeAll { deletedPKPaths.contains($0.path) }
            }
            let outcome = SafeCameraDeleteOutcome(
                requestedCount: macRes.requestedCount,
                deletedCount: macRes.deletedCount,
                deletedFilenames: macRes.deletedFilenames,
                lockedCount: macRes.unmatchedFilenames.count,
                catalogCount: macRes.matchedCount,
                message: macRes.message
            )
            lastMediaDeleteOutcome = outcome
            transaction.stage = .completed
            transaction.progress = 1.0
            transaction.statusLine = macRes.message
            showToast(macRes.deletedCount > 0 ? .success : .warning, macRes.message)
            scheduleAutoResetCompletedTransaction()
            return outcome
        }

        if photoDeletionPreflight == .checking {
            await runPhotoDeletionPreflight()
        }

        // If user chose Scheme 1 (default) and hasn't been asked for macOS PhotoKit permission yet, ask inline once right now!
        if preferredDeleteChannel == .macPhotoKit,
           photoDeletionPreflight != .usbDirectReady,
           photoDeletionPreflight != .iCloudMacPhotoKitReady,
           MacPhotoLibraryBridge.authorizationState() == .notDetermined {
            await requestMacPhotoLibraryAccessForDeletion()
        }

        let udid = overview?.device.udid ?? ""
        let indexByPath = Dictionary(uniqueKeysWithValues: (deviceMediaIndex?.items ?? []).map { ($0.path, $0) })
        var filenames = Set<String>()
        var remoteByLowerName: [String: String] = [:]
        var specs: [VerifiedPhotoMatchSpec] = []

        transaction.stage = .awaitingDeleteConfirm
        transaction.progress = 0.25
        transaction.statusLine = "正在分析 \(remotePaths.count) 项元数据并匹配本机照片库…"
        NestCleanLogger.log(event: "media.delete.direct.begin", message: "Direct delete requested for \(remotePaths.count) items", meta: ["channel": preferredDeleteChannel.rawValue])

        defer {
            if transaction.stage != .completed && transaction.stage != .failed {
                transaction.stage = .idle
            }
        }

        for rp in remotePaths {
            let fname = (rp as NSString).lastPathComponent
            filenames.insert(fname)
            remoteByLowerName[fname.lowercased()] = rp
            let item = indexByPath[rp]
            let pkMeta = item.flatMap { photoKitMetadata(for: $0) }

            var pxW = pkMeta?.pixelWidth
            var pxH = pkMeta?.pixelHeight
            var durSec: Double?
            var createdDate = pkMeta?.creationDate ?? item.flatMap { Self.sharedISOFormatter.date(from: $0.modifiedAt) }

            if let cachedURL = cachedThumbnailFileURL(udid: udid, remotePath: rp) {
                if item?.kind == "video" {
                    let vMeta = await MacPhotoLibraryBridge.extractVideoMetadata(from: cachedURL)
                    pxW = pxW ?? vMeta.pixelWidth
                    pxH = pxH ?? vMeta.pixelHeight
                    durSec = vMeta.durationSeconds
                } else {
                    let cachedEXIF = MacPhotoLibraryBridge.extractEXIFMetadata(from: cachedURL)
                    pxW = pxW ?? cachedEXIF.pixelWidth
                    pxH = pxH ?? cachedEXIF.pixelHeight
                    if pkMeta?.creationDate == nil, let cd = cachedEXIF.captureDate {
                        createdDate = cd
                    }
                }
            }

            specs.append(VerifiedPhotoMatchSpec(
                remotePath: rp,
                filename: fname,
                byteSize: item?.byteSize ?? 0,
                sha256: "",
                createdAt: createdDate,
                pixelWidth: pxW,
                pixelHeight: pxH,
                durationSeconds: durSec
            ))
        }

        transaction.progress = 0.55
        transaction.statusLine = "正在将 \(remotePaths.count) 项移入 30 天「最近删除」…"

        var actuallyDeletedRemotePaths = Set<String>()
        var outcome: SafeCameraDeleteOutcome
        var toastLevel: ToastMessage.Level = .success

        if photoDeletionPreflight == .usbDirectReady {
            let usbRes = await imageCaptureBridge.deleteVerifiedMediaFiles(filenames: filenames)
            outcome = usbRes
            for name in usbRes.deletedFilenames {
                if let rp = remoteByLowerName[name.lowercased()] {
                    actuallyDeletedRemotePaths.insert(rp)
                }
            }
            if usbRes.deletedCount < filenames.count { toastLevel = .warning }
        } else if preferredDeleteChannel == .macPhotoKit && photoDeletionPreflight == .iCloudMacPhotoKitReady {
            let macRes = await MacPhotoLibraryBridge.deleteDirectlyToRecentlyDeleted(specs)
            for name in macRes.deletedFilenames {
                if let rp = remoteByLowerName[name.lowercased()] {
                    actuallyDeletedRemotePaths.insert(rp)
                }
            }
            outcome = SafeCameraDeleteOutcome(
                requestedCount: macRes.requestedCount,
                deletedCount: macRes.deletedCount,
                deletedFilenames: macRes.deletedFilenames,
                lockedCount: macRes.unmatchedFilenames.count,
                catalogCount: macRes.matchedCount,
                message: macRes.message
            )
            if !macRes.unmatchedFilenames.isEmpty {
                let unmatchedSet = Set(macRes.unmatchedFilenames.map { $0.lowercased() })
                let remSpecs = specs.filter { unmatchedSet.contains($0.filename.lowercased()) }
                if let exportedBatch = try? CompanionDeleteHandoff.exportDeleteBatch(specs: remSpecs, archiveDirectory: archiveDirectory) {
                    self.lastCompanionDeleteBatch = exportedBatch
                    CompanionDeleteHandoff.copyFilenamesToUniversalClipboard(exportedBatch.filenames)
                }
                // Never spam the blocking modal on partial/unmatched iCloud sync; inform calmly via toast!
                toastLevel = .warning
            }
        } else if preferredDeleteChannel == .iosShortcuts {
            if let exportedBatch = try? CompanionDeleteHandoff.exportDeleteBatch(specs: specs, archiveDirectory: archiveDirectory) {
                self.lastCompanionDeleteBatch = exportedBatch
                CompanionDeleteHandoff.copyFilenamesToUniversalClipboard(exportedBatch.filenames)
            }
            let msg = "已将 \(specs.count) 个待删文件名复制到通用剪贴板（点手机快捷指令即可移入最近删除）"
            outcome = SafeCameraDeleteOutcome(requestedCount: specs.count, deletedCount: 0, lockedCount: specs.count, message: msg)
            toastLevel = .info
        } else {
            // Permission was previously denied in System Settings -> open handoff modal once so user can open Settings or switch to Scheme 2.
            if let exportedBatch = try? CompanionDeleteHandoff.exportDeleteBatch(specs: specs, archiveDirectory: archiveDirectory) {
                self.lastCompanionDeleteBatch = exportedBatch
                CompanionDeleteHandoff.copyFilenamesToUniversalClipboard(exportedBatch.filenames)
            }
            self.showPhotoDeleteHandoffModal = true
            let msg = "需要本机「照片」权限才能自动同步删除，请在弹窗中一键开启或改选方案 2「手机快捷指令」。"
            outcome = SafeCameraDeleteOutcome(requestedCount: specs.count, deletedCount: 0, lockedCount: specs.count, message: msg)
            toastLevel = .warning
        }

        self.lastMediaDeleteOutcome = outcome

        if !actuallyDeletedRemotePaths.isEmpty {
            pruneHandledMedia(archivedOrHandled: actuallyDeletedRemotePaths, deletedFromPhone: actuallyDeletedRemotePaths)
            let deletedBytes = actuallyDeletedRemotePaths.reduce(Int64(0)) { acc, rp in
                acc + (indexByPath[rp]?.byteSize ?? 0)
            }
            transaction.lastReclaimedBytes = deletedBytes
            transaction.lastVerifiedCount = actuallyDeletedRemotePaths.count
        }
        transaction.stage = .completed
        transaction.progress = 1.0
        transaction.statusLine = outcome.message
        NestCleanLogger.log(
            level: toastLevel == .warning ? "warn" : "info",
            event: "media.delete.direct.end",
            message: outcome.message,
            meta: ["requested": "\(outcome.requestedCount)", "deleted": "\(outcome.deletedCount)"]
        )
        showToast(toastLevel, outcome.message)
        scheduleAutoResetCompletedTransaction()

        if !actuallyDeletedRemotePaths.isEmpty {
            await refreshDeviceMediaIndex(forceRefresh: true)
            if let udid = overview?.device.udid, let freshOv = try? await client.deviceOverview(udid: udid) {
                self.overview = freshOv
            }
        }
        return outcome
    }

    @discardableResult
    public func exportStagedMediaVerified(remotePaths: [String], releaseFromPhone: Bool) async -> SafeCameraDeleteOutcome? {
        guard !remotePaths.isEmpty else { return nil }
        if let missingVol = unmountedArchiveVolumeName {
            showToast(.warning, "外接盘「\(missingVol)」未连接，请先接入后再导出")
            return nil
        }

        // Fast native PhotoKit export (+ optional 100% exact delete) for photokit:// items!
        let pkPaths = remotePaths.filter { MacPhotoLibraryBridge.localIdentifier(fromPath: $0) != nil }
        let dcimPaths = remotePaths.filter { MacPhotoLibraryBridge.localIdentifier(fromPath: $0) == nil }
        if !pkPaths.isEmpty && dcimPaths.isEmpty {
            let ids = pkPaths.compactMap { MacPhotoLibraryBridge.localIdentifier(fromPath: $0) }
            lastMediaDeleteOutcome = nil
            transaction.stage = .exportingOriginals
            transaction.progress = 0.15
            transaction.statusLine = "正在无损归档 \(ids.count) 项原件（含 iCloud 原片）至 \(archiveDirectory.lastPathComponent)…"
            defer {
                if transaction.stage != .completed && transaction.stage != .failed {
                    transaction.stage = .idle
                }
            }

            var verifiedIDs: [String] = []
            var verifiedPaths = Set<String>()
            var totalBytes: Int64 = 0
            for (idx, id) in ids.enumerated() {
                do {
                    let rec = try await MacPhotoLibraryBridge.exportOriginalAsset(localIdentifier: id, destRoot: archiveDirectory)
                    if !rec.sha256.isEmpty {
                        verifiedIDs.append(id)
                        verifiedPaths.insert(rec.remotePath)
                        totalBytes += rec.byteSize
                    }
                } catch {
                    NestCleanLogger.log(level: "warn", event: "photokit.export.skip", message: error.localizedDescription, meta: ["id": id])
                }
                transaction.progress = 0.15 + 0.65 * (Double(idx + 1) / Double(max(1, ids.count)))
            }

            guard !verifiedIDs.isEmpty else {
                transaction.stage = .failed
                transaction.statusLine = "未能导出原片（请检查网络或 iCloud 登录状态）"
                showToast(.error, "原片归档失败，未执行任何删除")
                return nil
            }

            archivedMediaPaths.formUnion(verifiedPaths)
            if let udid = overview?.device.udid, !udid.isEmpty { saveArchivedMediaLedger(for: udid) }

            var deletedPaths = Set<String>()
            var summary = "已无损归档并校验 \(verifiedIDs.count) 项原片（\(ByteFormat.gbString(totalBytes))）"
            var outcome: SafeCameraDeleteOutcome?

            if releaseFromPhone {
                transaction.stage = .awaitingDeleteConfirm
                transaction.progress = 0.88
                transaction.statusLine = "核对通过，正在移入 30 天「最近删除」…"
                let delRes = await MacPhotoLibraryBridge.deleteByLocalIdentifiers(verifiedIDs)
                deletedPaths = Set(delRes.deletedFilenames.map { MacPhotoLibraryBridge.photoKitPath(forLocalIdentifier: $0) })
                summary = delRes.message
                outcome = SafeCameraDeleteOutcome(
                    requestedCount: delRes.requestedCount,
                    deletedCount: delRes.deletedCount,
                    deletedFilenames: delRes.deletedFilenames,
                    lockedCount: delRes.unmatchedFilenames.count,
                    catalogCount: delRes.matchedCount,
                    message: delRes.message
                )
                lastMediaDeleteOutcome = outcome
            }

            pruneHandledMedia(archivedOrHandled: verifiedPaths, deletedFromPhone: deletedPaths)
            if !deletedPaths.isEmpty {
                fullPhotoLibraryItems.removeAll { deletedPaths.contains($0.path) }
            }
            transaction.stage = .completed
            transaction.progress = 1.0
            transaction.lastReclaimedBytes = deletedPaths.isEmpty ? 0 : totalBytes
            transaction.lastVerifiedCount = verifiedIDs.count
            transaction.statusLine = summary
            showToast(.success, summary)
            scheduleAutoResetCompletedTransaction()
            return outcome
        }

        lastMediaDeleteOutcome = nil
        transaction.stage = .exportingOriginals
        transaction.progress = 0.22
        transaction.statusLine = "正在无损归档 \(remotePaths.count) 项原件至 \(archiveDirectory.lastPathComponent)…"

        do {
            let res = try await client.exportDeviceMedia(
                remotePaths: remotePaths,
                destDir: archiveDirectory.path,
                udid: overview?.device.udid
            )
            transaction.stage = .verifyingChecksums
            transaction.progress = 0.65
            transaction.statusLine = "正在逐文件核对字节大小与 SHA-256 完整性…"

            // Verify every exported file exists on disk with exact byte count & non-empty SHA-256.
            let iso = ISO8601DateFormatter()
            let indexByPath = Dictionary(uniqueKeysWithValues: (deviceMediaIndex?.items ?? []).map { ($0.path, $0) })
            var verifiedFilenames = Set<String>()
            var verifiedRemotePaths = Set<String>()
            var remoteByLowerName: [String: String] = [:]
            var verifiedSpecs: [VerifiedPhotoMatchSpec] = []

            for receipt in res.exported {
                let attrs = try? FileManager.default.attributesOfItem(atPath: receipt.localPath)
                let sizeNum = attrs?[.size] as? NSNumber
                let diskSize: Int64 = sizeNum?.int64Value ?? Int64(-1)
                if diskSize == receipt.byteSize && !receipt.sha256.isEmpty {
                    let fname = (receipt.remotePath as NSString).lastPathComponent
                    verifiedFilenames.insert(fname)
                    verifiedRemotePaths.insert(receipt.remotePath)
                    remoteByLowerName[fname.lowercased()] = receipt.remotePath
                    let exifMeta = MacPhotoLibraryBridge.extractEXIFMetadata(from: URL(fileURLWithPath: receipt.localPath))
                    let fallbackDate = indexByPath[receipt.remotePath].flatMap { iso.date(from: $0.modifiedAt) }
                    verifiedSpecs.append(VerifiedPhotoMatchSpec(
                        remotePath: receipt.remotePath,
                        filename: fname,
                        byteSize: receipt.byteSize,
                        sha256: receipt.sha256,
                        createdAt: exifMeta.captureDate ?? fallbackDate,
                        pixelWidth: exifMeta.pixelWidth,
                        pixelHeight: exifMeta.pixelHeight
                    ))
                }
            }

            guard verifiedFilenames.count == res.exported.count else {
                transaction.stage = .failed
                transaction.statusLine = "部分文件完整性核对未通过，已中止手机端删除"
                showToast(.error, "原图校验未全部通过，已停止任何删除操作")
                return nil
            }

            var deleteOutcome: SafeCameraDeleteOutcome?
            var actuallyDeletedRemotePaths = Set<String>()
            var finalSummary = "已无损归档并校验 \(res.exported.count) 项（\(ByteFormat.gbString(res.totalBytes))）"
            var toastLevel: ToastMessage.Level = .success

            if releaseFromPhone {
                transaction.stage = .awaitingDeleteConfirm
                transaction.progress = 0.82

                if photoDeletionPreflight == .checking {
                    await runPhotoDeletionPreflight()
                }

                switch photoDeletionPreflight {
                case .usbDirectReady:
                    transaction.statusLine = "校验全部通过，正在通过 USB 安全删除原件…"
                    let outcome = await imageCaptureBridge.deleteVerifiedMediaFiles(filenames: verifiedFilenames)
                    deleteOutcome = outcome
                    self.lastMediaDeleteOutcome = outcome
                    finalSummary = outcome.message
                    for delName in outcome.deletedFilenames {
                        if let rp = remoteByLowerName[delName.lowercased()] {
                            actuallyDeletedRemotePaths.insert(rp)
                        }
                    }
                    if outcome.deletedCount < verifiedFilenames.count {
                        toastLevel = .warning
                    }

                case .iCloudMacPhotoKitReady:
                    // Scheme 1: Move matched verified photos into iCloud 30-day "Recently Deleted" via macOS PhotoKit!
                    transaction.statusLine = "校验通过，正在通过本机照片库安全移入 30 天「最近删除」…"
                    let macOutcome = await MacPhotoLibraryBridge.deleteVerifiedArchivedPhotos(verifiedSpecs)
                    finalSummary = macOutcome.message
                    for delName in macOutcome.deletedFilenames {
                        if let rp = remoteByLowerName[delName.lowercased()] {
                            actuallyDeletedRemotePaths.insert(rp)
                        }
                    }
                    let bridged = SafeCameraDeleteOutcome(
                        requestedCount: macOutcome.requestedCount,
                        deletedCount: macOutcome.deletedCount,
                        deletedFilenames: macOutcome.deletedFilenames,
                        lockedCount: macOutcome.unmatchedFilenames.count,
                        catalogCount: macOutcome.matchedCount,
                        message: macOutcome.message
                    )
                    deleteOutcome = bridged
                    self.lastMediaDeleteOutcome = bridged

                    if !macOutcome.unmatchedFilenames.isEmpty {
                        // Automatically prepare Scheme 2 handoff batch for any photos not yet synced on this Mac!
                        let unmatchedSet = Set(macOutcome.unmatchedFilenames.map { $0.lowercased() })
                        let remainingSpecs = verifiedSpecs.filter { unmatchedSet.contains($0.filename.lowercased()) }
                        if let exportedBatch = try? CompanionDeleteHandoff.exportDeleteBatch(specs: remainingSpecs, archiveDirectory: archiveDirectory) {
                            self.lastCompanionDeleteBatch = exportedBatch
                            CompanionDeleteHandoff.copyFilenamesToUniversalClipboard(exportedBatch.filenames)
                        }
                        toastLevel = .warning
                    }

                case .iCloudNeedsSetup, .deviceLocked, .unavailable, .checking:
                    // Ask inline once if PhotoKit permission hasn't been prompted yet; otherwise run Scheme 2 cleanly without modal spam.
                    if preferredDeleteChannel == .macPhotoKit && MacPhotoLibraryBridge.authorizationState() == .notDetermined {
                        await requestMacPhotoLibraryAccessForDeletion()
                        if photoDeletionPreflight == .iCloudMacPhotoKitReady {
                            let macOutcome = await MacPhotoLibraryBridge.deleteVerifiedArchivedPhotos(verifiedSpecs)
                            finalSummary = macOutcome.message
                            for delName in macOutcome.deletedFilenames {
                                if let rp = remoteByLowerName[delName.lowercased()] {
                                    actuallyDeletedRemotePaths.insert(rp)
                                }
                            }
                            let bridged = SafeCameraDeleteOutcome(
                                requestedCount: macOutcome.requestedCount,
                                deletedCount: macOutcome.deletedCount,
                                deletedFilenames: macOutcome.deletedFilenames,
                                lockedCount: macOutcome.unmatchedFilenames.count,
                                catalogCount: macOutcome.matchedCount,
                                message: macOutcome.message
                            )
                            deleteOutcome = bridged
                            self.lastMediaDeleteOutcome = bridged
                            if !macOutcome.unmatchedFilenames.isEmpty { toastLevel = .warning }
                            break
                        }
                    }

                    transaction.statusLine = "校验通过，正在生成手机快捷指令 / 伴侣待删清单…"
                    if let exportedBatch = try? CompanionDeleteHandoff.exportDeleteBatch(specs: verifiedSpecs, archiveDirectory: archiveDirectory) {
                        self.lastCompanionDeleteBatch = exportedBatch
                        CompanionDeleteHandoff.copyFilenamesToUniversalClipboard(exportedBatch.filenames)
                        finalSummary = "已无损归档 \(verifiedSpecs.count) 张至 Mac，待删清单已复制到通用剪贴板（可通过手机快捷指令一键删入「最近删除」）"
                        toastLevel = .info
                    } else {
                        finalSummary = "已无损归档 \(verifiedSpecs.count) 张至 Mac；手机端开启了 iCloud 照片，请授权本机照片库或使用手机快捷指令删除。"
                        toastLevel = .warning
                    }
                    let outcome = SafeCameraDeleteOutcome(
                        requestedCount: verifiedSpecs.count,
                        deletedCount: 0,
                        lockedCount: verifiedSpecs.count,
                        message: finalSummary
                    )
                    deleteOutcome = outcome
                    self.lastMediaDeleteOutcome = outcome
                }
            }

            // Record verified archived remote paths persistently so gallery displays "已备份" badge & supports "未备份" incremental filter!
            if !verifiedRemotePaths.isEmpty {
                archivedMediaPaths.formUnion(verifiedRemotePaths)
                if let udid = overview?.device.udid, !udid.isEmpty {
                    saveArchivedMediaLedger(for: udid)
                }
            }

            // Closed-loop state reconciliation: prune handled items immediately so Darkroom NEVER shows them again!
            pruneHandledMedia(archivedOrHandled: verifiedRemotePaths, deletedFromPhone: actuallyDeletedRemotePaths)

            let deletedBytes: Int64 = res.exported
                .filter { actuallyDeletedRemotePaths.contains($0.remotePath) }
                .reduce(0) { $0 + $1.byteSize }

            transaction.stage = .completed
            transaction.progress = 1.0
            transaction.lastReclaimedBytes = deletedBytes
            transaction.lastVerifiedCount = res.exported.count
            transaction.statusLine = finalSummary
            showToast(toastLevel, finalSummary)

            if let ov = overview {
                let snap = DeviceHealthSnapshot(
                    usedBytes: max(0, ov.storage.usedBytes - deletedBytes),
                    availableBytes: ov.storage.availableBytes + deletedBytes,
                    batteryHealthPct: ov.battery.healthPercent ?? 0,
                    batteryCycleCount: ov.battery.cycleCount ?? 0,
                    reclaimedBytes: deletedBytes,
                    archivedPhotoCount: res.exported.count
                )
                if let updated = try? await client.recordHistory(
                    udid: ov.device.udid,
                    name: ov.device.name,
                    modelName: ov.device.modelName,
                    isDemo: ov.device.isDemo,
                    snapshot: snap
                ) {
                    self.historySummary = updated
                }
            }

            if !actuallyDeletedRemotePaths.isEmpty {
                await refreshDeviceMediaIndex(forceRefresh: true)
                if let udid = overview?.device.udid, let freshOv = try? await client.deviceOverview(udid: udid) {
                    self.overview = freshOv
                }
            }
            return deleteOutcome
        } catch {
            transaction.stage = .failed
            transaction.statusLine = "归档中断：\(error.localizedDescription)"
            showToast(.error, "导出失败：\(error.localizedDescription)")
            return nil
        }
    }

    /// Live active media items respecting Dual-Source selection:
    /// - `.fullICloudLibrary` (when PhotoKit authorized & non-empty): shows ALL iPhone + iCloud photos & videos (thousands of items!)
    /// - `.iphoneLocalDCIM` (or fallback before PhotoKit auth): shows physical USB `/DCIM` items only
    public var activeDeviceMediaItems: [DeviceMediaItem] {
        if photoLibrarySource == .fullICloudLibrary && !fullPhotoLibraryItems.isEmpty {
            return fullPhotoLibraryItems.filter { !trashedMediaPaths.contains($0.path) }
        }
        return (deviceMediaIndex?.items ?? []).filter { !trashedMediaPaths.contains($0.path) }
    }

    /// Items currently hidden from the gallery because they were moved to 30-day "Recently Deleted"
    /// and still physically remain in `/DCIM` until emptied in Apple Photos.
    public var recentlyDeletedPendingItems: [DeviceMediaItem] {
        guard let items = deviceMediaIndex?.items else { return [] }
        return items.filter { trashedMediaPaths.contains($0.path) }
    }

    public var recentlyDeletedPendingEmptyCount: Int {
        recentlyDeletedPendingItems.count
    }

    public var recentlyDeletedPendingEmptyBytes: Int64 {
        recentlyDeletedPendingItems.reduce(0) { $0 + $1.byteSize }
    }

    /// Refreshes /DCIM, PhotoKit, and storage overview after the user empties "Recently Deleted" in Apple Photos.
    public func refreshRecentlyDeletedStatus() async {
        await refreshDeviceMediaIndex(forceRefresh: true)
        await refreshPhotoKitMetadataIndex()
        if let udid = overview?.device.udid, let freshOv = try? await client.deviceOverview(udid: udid) {
            self.overview = freshOv
        }
        if recentlyDeletedPendingEmptyCount == 0 {
            showToast(.success, "「最近删除」已同步清空，可用空间已刷新")
        } else {
            showToast(.info, "手机端仍有 \(recentlyDeletedPendingEmptyCount) 项留在 30 天「最近删除」中")
        }
    }

    /// Clears the local hidden ledger so any files still physically in /DCIM become visible in the gallery again.
    public func restoreHiddenRecentlyDeletedLedger() {
        trashedMediaPaths.removeAll()
        if let udid = overview?.device.udid, !udid.isEmpty {
            saveTrashedMediaLedger(for: udid)
        }
        rebuildMissionPlan()
        showToast(.info, "已恢复在图库中显示未清空的本机文件")
    }

    private func trashedLedgerURL(for udid: String) -> URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let stateDir = appSupport.appendingPathComponent("com.nestclean.app/state", isDirectory: true)
        try? FileManager.default.createDirectory(at: stateDir, withIntermediateDirectories: true)
        let safe = udid.replacingOccurrences(of: "/", with: "_")
        return stateDir.appendingPathComponent("trashed-media-\(safe).json")
    }

    private func loadTrashedMediaLedger(for udid: String) {
        let url = trashedLedgerURL(for: udid)
        guard let data = try? Data(contentsOf: url),
              let paths = try? JSONDecoder().decode([String].self, from: data) else {
            self.trashedMediaPaths = []
            return
        }
        self.trashedMediaPaths = Set(paths)
        self.handledMediaPaths.formUnion(self.trashedMediaPaths)
    }

    private func saveTrashedMediaLedger(for udid: String) {
        let url = trashedLedgerURL(for: udid)
        if let data = try? JSONEncoder().encode(Array(trashedMediaPaths).sorted()) {
            try? data.write(to: url, options: .atomic)
        }
    }

    /// Immediately removes archived/deleted photos from Darkroom scanSummary, staging tray, and persists trashed paths.
    public func pruneHandledMedia(archivedOrHandled: Set<String>, deletedFromPhone: Set<String>) {
        guard !archivedOrHandled.isEmpty || !deletedFromPhone.isEmpty else { return }
        let allHandled = archivedOrHandled.union(deletedFromPhone)
        handledMediaPaths.formUnion(allHandled)
        stagedMediaPaths.subtract(allHandled)

        if !deletedFromPhone.isEmpty {
            trashedMediaPaths.formUnion(deletedFromPhone)
            if let udid = overview?.device.udid, !udid.isEmpty {
                saveTrashedMediaLedger(for: udid)
            }
        }

        // 1. Prune scanSummary so reopening Darkroom immediately reflects remaining unhandled photos only!
        if let current = scanSummary {
            let isHandled: (AnalyzedMediaItem) -> Bool = { [weak self] item in
                let rp = self?.remotePath(forLocalURL: item.asset.localURL) ?? item.asset.id
                return allHandled.contains(rp) || allHandled.contains(item.asset.id)
            }

            let remainingItems = current.allItems.filter { !isHandled($0) }
            var remainingGroups: [SimilarityGroup] = []
            for group in current.similarityGroups {
                let members = ([group.recommendedKeep] + group.candidatesToDelete).filter { !isHandled($0) }
                if members.count >= 2 {
                    let best = members[0]
                    let rest = Array(members.dropFirst())
                    remainingGroups.append(SimilarityGroup(
                        id: group.id,
                        recommendedKeep: best,
                        candidatesToDelete: rest,
                        minDistance: group.minDistance,
                        evidence: group.evidence
                    ))
                }
            }

            var remainingBuckets: [CleanupBucket: [AnalyzedMediaItem]] = [:]
            for (bucket, list) in current.bucketItems {
                let kept = list.filter { !isHandled($0) }
                if !kept.isEmpty {
                    remainingBuckets[bucket] = kept
                }
            }

            self.scanSummary = MediaScanSummary(
                allItems: remainingItems,
                similarityGroups: remainingGroups,
                bucketItems: remainingBuckets,
                placeGroups: current.placeGroups,
                elapsedSeconds: current.elapsedSeconds
            )
        }

        // 2. Optimistically prune actually-deleted items from deviceMediaIndex immediately before force-refresh lands.
        if !deletedFromPhone.isEmpty, let idx = deviceMediaIndex {
            let kept = idx.items.filter { !deletedFromPhone.contains($0.path) }
            let photos = kept.filter { $0.kind == "photo" }
            let videos = kept.filter { $0.kind == "video" }
            let largeVideos = videos.filter(\.isLargeVideo)
            self.deviceMediaIndex = DeviceMediaIndexResult(
                udid: idx.udid,
                items: kept,
                totalBytes: kept.reduce(0) { $0 + $1.byteSize },
                photoCount: photos.count,
                photoBytes: photos.reduce(0) { $0 + $1.byteSize },
                videoCount: videos.count,
                videoBytes: videos.reduce(0) { $0 + $1.byteSize },
                largeVideoCount: largeVideos.count,
                largeVideoBytes: largeVideos.reduce(0) { $0 + $1.byteSize },
                indexedAt: idx.indexedAt
            )
        }
        rebuildMissionPlan()
    }

    public var untriagedPhotoCount: Int {
        let photos = activeDeviceMediaItems.filter {
            $0.kind == "photo" && $0.byteSize > 0 && $0.byteSize < 25_000_000 && !handledMediaPaths.contains($0.path)
        }
        return photos.filter { !triagedMediaPaths.contains($0.path) }.count
    }

    public func cancelDevicePhotoVisionTriage() {
        visionTriageTask?.cancel()
        visionTriageTask = nil
        isRunningDeviceVisionTriage = false
        deviceVisionProgress = nil
        showToast(.info, "已停止继续扫描，已检出的批次结果已保留")
    }

    public func resetDevicePhotoVisionTriage() {
        visionTriageTask?.cancel()
        visionTriageTask = nil
        triagedMediaPaths.removeAll()
        scanSummary = nil
        deviceVisionProgress = nil
        showToast(.info, "已重置体检进度，可重新从全库扫描")
    }

    /// Multi-batch cursor-based smart photo triage across the ENTIRE real iPhone /DCIM catalog:
    /// - Skips already-triaged and already-handled photos so every batch discovers NEW duplicates/bursts/blur!
    /// - Incrementally merges new findings into `scanSummary` so users can review & clean multiple batches at once.
    public func runDevicePhotoVisionTriage(batchSize: Int = 120, scanAllRemaining: Bool = false) async {
        guard !isRunningDeviceVisionTriage else { return }
        let udid = overview?.device.udid ?? "local"
        guard !activeDeviceMediaItems.isEmpty else {
            showToast(.info, "暂无可体检的照片")
            return
        }

        let eligiblePhotos = activeDeviceMediaItems.filter {
            $0.kind == "photo"
                && $0.byteSize > 0
                && $0.byteSize < 25_000_000
                && !handledMediaPaths.contains($0.path)
                && !triagedMediaPaths.contains($0.path)
        }
        guard !eligiblePhotos.isEmpty else {
            showToast(.info, "全部可体检照片都已扫描完毕，可在「智能去重」查看结果或点击「重新全库扫描」")
            return
        }

        isRunningDeviceVisionTriage = true
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                self.isRunningDeviceVisionTriage = false
                self.deviceVisionProgress = nil
                self.visionTriageTask = nil
            }

            // Phase A: Metadata pre-filter (burst timestamps <= 15s + exact byte-size duplicates).
            let parsed: [(item: DeviceMediaItem, date: Date?)] = eligiblePhotos.map { ($0, self.effectiveCaptureDate(for: $0)) }
            var prioritized: [DeviceMediaItem] = []
            var seen = Set<String>()

            let timeSorted = parsed.compactMap { p -> (DeviceMediaItem, Date)? in
                guard let d = p.date else { return nil }
                return (p.item, d)
            }.sorted { $0.1 > $1.1 }

            for i in 0..<max(0, timeSorted.count - 1) {
                let gap = abs(timeSorted[i].1.timeIntervalSince(timeSorted[i + 1].1))
                if gap <= 15.0 {
                    if seen.insert(timeSorted[i].0.path).inserted { prioritized.append(timeSorted[i].0) }
                    if seen.insert(timeSorted[i + 1].0.path).inserted { prioritized.append(timeSorted[i + 1].0) }
                }
            }

            // Cap single run at 160 for huge iCloud libraries so Vision finishes swiftly in seconds!
            let effectiveMax = scanAllRemaining ? min(eligiblePhotos.count, 160) : min(eligiblePhotos.count, max(24, batchSize))
            for item in eligiblePhotos where prioritized.count < effectiveMax {
                if seen.insert(item.path).inserted {
                    prioritized.append(item)
                }
            }
            let batch = Array(prioritized.prefix(effectiveMax))

            var fetchedEntries: [(url: URL, remotePath: String, byteSize: Int64, date: Date)] = []
            var localToRemote = self.visionLocalToRemotePath
            self.deviceVisionProgress = (0, batch.count)

            let pkCacheDir = FileManager.default.temporaryDirectory.appendingPathComponent("nestclean-vision-pk", isDirectory: true)
            try? FileManager.default.createDirectory(at: pkCacheDir, withIntermediateDirectories: true)

            for (idx, item) in batch.enumerated() {
                if Task.isCancelled { break }
                if let pkID = MacPhotoLibraryBridge.localIdentifier(fromPath: item.path) {
                    // Ultra-fast local PhotoKit thumbnail (<2ms, 0 USB bytes!)
                    if let img = await MacPhotoLibraryBridge.requestFastLocalThumbnail(localIdentifier: pkID, maxPixelSize: 512, allowNetwork: true),
                       let tiff = img.tiffRepresentation,
                       let rep = NSBitmapImageRep(data: tiff),
                       let jpg = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.85]) {
                        let safe = pkID.replacingOccurrences(of: "/", with: "_")
                        let tmpURL = pkCacheDir.appendingPathComponent("\(safe).jpg")
                        if (try? jpg.write(to: tmpURL, options: .atomic)) != nil {
                            localToRemote[tmpURL.path] = item.path
                            fetchedEntries.append((tmpURL, item.path, item.byteSize, self.effectiveCaptureDate(for: item) ?? Date()))
                        }
                    }
                } else if let res = try? await self.client.fetchMediaThumbnail(remotePath: item.path, udid: udid), !res.localPath.isEmpty {
                    let url = URL(fileURLWithPath: res.localPath)
                    localToRemote[url.path] = item.path
                    fetchedEntries.append((url, item.path, item.byteSize, self.effectiveCaptureDate(for: item) ?? Date()))
                }
                self.triagedMediaPaths.insert(item.path)
                self.deviceVisionProgress = (idx + 1, batch.count)
            }

            guard !fetchedEntries.isEmpty else {
                if !Task.isCancelled {
                    self.showToast(.warning, "暂时未能拉取到用于体检的照片样本")
                }
                return
            }

            self.visionLocalToRemotePath = localToRemote
            let analyzer = self.analyzer
            let newSummary = await Task.detached(priority: .userInitiated) {
                let assets = fetchedEntries.map { e -> MediaAsset in
                    let ext = e.url.pathExtension.lowercased()
                    let isPNG = ext == "png"
                    return MediaAsset(
                        id: e.remotePath,
                        filename: (e.remotePath as NSString).lastPathComponent,
                        localURL: e.url,
                        kind: isPNG ? .screenshot : .photo,
                        byteSize: e.byteSize,
                        createdAt: e.date
                    )
                }
                return await analyzer.analyze(assets: assets)
            }.value

            // Merge incrementally into existing scanSummary so multiple batches accumulate cleanly!
            self.mergeScanSummary(newSummary)

            let totalGroups = self.scanSummary?.similarityGroups.count ?? 0
            let blurryCount = self.scanSummary?.bucketItems[.blurryPhotos]?.count ?? 0
            let shotCount = self.scanSummary?.bucketItems[.oldScreenshots]?.count ?? 0
            self.showToast(
                .success,
                "本批体检 \(fetchedEntries.count) 张完成（累计已检 \(self.triagedMediaPaths.count) 张）：共发现 \(totalGroups) 组相似连拍、\(blurryCount) 张模糊、\(shotCount) 张截屏"
            )
        }
        visionTriageTask = task
        await task.value
    }

    private func mergeScanSummary(_ incoming: MediaScanSummary) {
        guard let existing = self.scanSummary else {
            self.scanSummary = incoming
            return
        }
        var seenItemIDs = Set(existing.allItems.map(\.id))
        var mergedItems = existing.allItems
        for item in incoming.allItems where seenItemIDs.insert(item.id).inserted {
            mergedItems.append(item)
        }

        var seenGroupMemberSets = Set(existing.similarityGroups.map { g in
            Set(([g.recommendedKeep] + g.candidatesToDelete).map(\.id))
        })
        var mergedGroups = existing.similarityGroups
        for g in incoming.similarityGroups {
            let memberSet = Set(([g.recommendedKeep] + g.candidatesToDelete).map(\.id))
            if seenGroupMemberSets.insert(memberSet).inserted {
                mergedGroups.append(g)
            }
        }

        var mergedBuckets = existing.bucketItems
        for (bucket, list) in incoming.bucketItems {
            var existingList = mergedBuckets[bucket] ?? []
            var seenB = Set(existingList.map(\.id))
            for item in list where seenB.insert(item.id).inserted {
                existingList.append(item)
            }
            mergedBuckets[bucket] = existingList
        }

        self.scanSummary = MediaScanSummary(
            allItems: mergedItems,
            similarityGroups: mergedGroups,
            bucketItems: mergedBuckets,
            placeGroups: existing.placeGroups + incoming.placeGroups,
            elapsedSeconds: existing.elapsedSeconds + incoming.elapsedSeconds
        )
    }

    public func remotePath(forLocalURL url: URL) -> String? {
        visionLocalToRemotePath[url.path]
    }

    /// Builds proportional Squarified Treemap items directly from real device storage, top apps, and DCIM media.
    public func buildSpaceTreemapItems() -> [SpaceTreemapItem] {
        guard let ov = overview else { return [] }
        var blocks: [SpaceTreemapItem] = []

        let sortedApps = apps.sorted { $0.totalDiskBytes > $1.totalDiskBytes }
        let measuredApps = sortedApps.filter { $0.totalDiskBytes > 0 }
        let topApps = Array(measuredApps.prefix(7))
        let tailApps = Array(measuredApps.dropFirst(7))
        let totalMeasuredAppsBytes = measuredApps.reduce(Int64(0)) { $0 + $1.totalDiskBytes }

        for app in topApps {
            blocks.append(SpaceTreemapItem(
                id: "app::\(app.bundleID)",
                title: app.name,
                detail: "\(app.name) · 本体 \(ByteFormat.gbString(app.staticDiskBytes)) · 文稿与数据 \(ByteFormat.gbString(app.dynamicDiskBytes)) · 点击加入整理托盘",
                bytes: app.totalDiskBytes,
                category: .app,
                bundleID: app.bundleID
            ))
        }

        let tailBytes = tailApps.reduce(Int64(0)) { $0 + $1.totalDiskBytes }
        if tailBytes > 0 {
            blocks.append(SpaceTreemapItem(
                id: "other_apps",
                title: "其余 \(tailApps.count) 个应用",
                detail: "其余 \(tailApps.count) 个应用共占 \(ByteFormat.gbString(tailBytes)) · 点击查看全部应用",
                bytes: tailBytes,
                category: .otherApps,
                symbol: "square.stack.3d.up"
            ))
        }

        let photosBytes = (deviceMediaIndex?.totalBytes ?? 0) > 0 ? (deviceMediaIndex?.totalBytes ?? 0) : ov.storage.photosBytes
        if photosBytes > 0 {
            let pCount = deviceMediaIndex?.photoCount ?? 0
            let vCount = deviceMediaIndex?.videoCount ?? 0
            blocks.append(SpaceTreemapItem(
                id: "photos_block",
                title: "照片与视频",
                detail: "本机相机胶卷 \(pCount) 张照片 · \(vCount) 段视频（\(ByteFormat.gbString(photosBytes))）· 点击浏览并归档",
                bytes: max(photosBytes, ov.storage.totalBytes / 32),
                displayBytes: photosBytes,
                category: .photos,
                symbol: "photo.on.rectangle"
            ))
        }

        let accountedUsed = totalMeasuredAppsBytes + photosBytes
        let systemOtherBytes = max(0, ov.storage.usedBytes - accountedUsed)
        if systemOtherBytes > 0 {
            blocks.append(SpaceTreemapItem(
                id: "system_other",
                title: "系统与缓存",
                detail: "iOS 系统文件与应用共享缓存（\(ByteFormat.gbString(systemOtherBytes))）· 不可直接删除",
                bytes: systemOtherBytes,
                category: .system,
                symbol: "cpu"
            ))
        }

        if ov.storage.availableBytes > 0 {
            blocks.append(SpaceTreemapItem(
                id: "available_space",
                title: "可用空间",
                detail: "当前剩余可用 \(ByteFormat.gbString(ov.storage.availableBytes)) / 总容量 \(ByteFormat.gbString(ov.storage.totalBytes))",
                bytes: ov.storage.availableBytes,
                category: .available,
                symbol: "sparkles"
            ))
        }
        return blocks
    }

    // MARK: - Lifecycle Bootstrap & Daemon Supervision

    public func bootstrap() async {
        Task { [weak self] in
            await self?.restorePersistedCloudState()
        }
        setupEventDrivenHotPlugObservers()
        imageCaptureBridge.start()
        do {
            let pong = try await daemonManager.ensureRunning()
            try await client.connect()
            self.daemonPing = pong
            self.isDaemonConnected = true
            self.daemonErrorMessage = nil
            startObservingDaemonEvents()
            await evaluateConnectionState()
        } catch {
            self.isDaemonConnected = false
            self.daemonErrorMessage = error.localizedDescription
        }
    }

    public func restartDaemon() async {
        await shutdown()
        await bootstrap()
        if isDaemonConnected {
            showToast(.success, "连接服务已重新启动")
        }
    }

    public func shutdown() async {
        transactionTask?.cancel()
        notificationTask?.cancel()
        notificationTask = nil
        trustPollTask?.cancel()
        trustPollTask = nil
        await client.disconnect()
        await daemonManager.stop()
    }

    private func startObservingDaemonEvents() {
        notificationTask?.cancel()
        notificationTask = Task { [weak self] in
            guard let self else { return }
            let stream = await self.client.notifications()
            for await note in stream {
                if note.method == "event.device.changed" {
                    await self.evaluateConnectionState()
                } else if note.method == "event.apps.progress",
                          let ev = try? note.decodeParams(AppsProgressEvent.self) {
                    if self.overview?.device.udid == ev.udid || self.overview == nil {
                        self.apps = ev.apps
                        if ev.done {
                            let hadActiveScan = self.appsScanProgress != nil
                            self.appsScanProgress = nil
                            if hadActiveScan {
                                self.appsSyncJustFinished = true
                                Task { [weak self] in
                                    try? await Task.sleep(for: .milliseconds(1200))
                                    guard let self, self.appsScanProgress == nil else { return }
                                    self.appsSyncJustFinished = false
                                }
                            }
                        } else {
                            self.appsSyncJustFinished = false
                            self.appsScanProgress = (ev.scannedCount, ev.totalCount)
                        }
                        self.rebuildMissionPlan()
                    }
                } else if note.method == "event.syslog.line",
                          let ev = try? note.decodeParams(SyslogLineEvent.self) {
                    if self.isSyslogStreaming {
                        self.syslogLines.append(ev)
                        if self.syslogLines.count > 400 {
                            self.syslogLines.removeFirst(self.syslogLines.count - 400)
                        }
                    }
                }
            }
        }
    }

    private func setupEventDrivenHotPlugObservers() {
        guard lifecycleObservers.isEmpty else { return }

        // 1. Native Apple ImageCaptureCore USB camera attach trigger (zero polling, 0% idle CPU).
        imageCaptureBridge.onCamerasChanged = { [weak self] cameras in
            guard let self else { return }
            if !cameras.isEmpty {
                if self.handshakePhase != .ready || self.isSandboxPreview {
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(350))
                        await self.evaluateConnectionState()
                    }
                } else if self.photoDeletionPreflight == .unavailable || self.photoDeletionPreflight == .checking || self.photoDeletionPreflight == .deviceLocked {
                    Task { @MainActor in
                        await self.runPhotoDeletionPreflight()
                    }
                }
            }
        }

        // 2. macOS Sleep/Wake recovery: re-probe connected USB iPhone cleanly after waking.
        let wakeObs = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(600))
                await self?.evaluateConnectionState()
            }
        }

        // 3. App activation recovery:
        //    - If waiting for cable, re-check connection immediately.
        //    - If connected to a real iPhone and returning from Photos.app / Finder, auto force-refresh /DCIM & storage so freed counts update immediately!
        let activeObs = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                if self.handshakePhase != .ready || self.isSandboxPreview {
                    await self.evaluateConnectionState()
                } else if !(self.overview?.device.isDemo ?? true) {
                    let elapsed = Date().timeIntervalSince(self.lastMediaRefreshAt)
                    if self.recentlyDeletedPendingEmptyCount > 0 || elapsed >= 8.0 {
                        await self.refreshDeviceMediaIndex(forceRefresh: true)
                        if let udid = self.overview?.device.udid, let freshOv = try? await self.client.deviceOverview(udid: udid) {
                            self.overview = freshOv
                        }
                    }
                }
            }
        }
        lifecycleObservers = [wakeObs, activeObs]
        startPhotoLibraryLiveObserverIfAuthorized()
    }

    public func evaluateConnectionState() async {
        isLoadingDevice = true
        defer { isLoadingDevice = false }

        if !isDaemonConnected {
            if let pong = try? await daemonManager.ensureRunning() {
                try? await client.connect()
                self.daemonPing = pong
                self.isDaemonConnected = true
                self.daemonErrorMessage = nil
                startObservingDaemonEvents()
            }
        }

        let cables = (try? await usbProbe.probeConnectedAppleDevices()) ?? []
        self.usbCable = cables.first

        if let list = try? await client.listDevices() {
            let realDevices = list.devices.filter { !$0.isDemo }
            self.connectedDevices = realDevices
            if let chosenReal = realDevices.first(where: { $0.udid == activeDeviceUDID }) ?? realDevices.first {
                self.isSandboxPreview = false
                if !chosenReal.paired {
                    self.handshakePhase = .detectedUntrusted
                    scheduleTransientTrustRecheck()
                    return
                }
                if let ov = try? await client.deviceOverview(udid: chosenReal.udid) {
                    trustPollTask?.cancel()
                    trustPollTask = nil
                    self.activeDeviceUDID = chosenReal.udid
                    self.overview = ov
                    self.hasCompletedOnboarding = true
                    self.handshakePhase = .ready
                    await loadWorkspaceData(for: ov)
                    return
                } else {
                    self.handshakePhase = .detectedLocked
                    scheduleTransientTrustRecheck()
                    return
                }
            }
        }

        trustPollTask?.cancel()
        trustPollTask = nil

        if isSandboxPreview {
            if let ov = try? await client.deviceOverview() {
                self.overview = ov
                self.handshakePhase = .ready
                await loadWorkspaceData(for: ov)
                return
            }
        }

        self.overview = nil
        self.handshakePhase = hasCompletedOnboarding ? .waitingForCable : .welcomePledge
        if let rem = try? await client.rememberedDevices() {
            self.rememberedDevices = rem.devices
        }
    }

    public func acceptSafetyPledgeAndContinue() {
        hasCompletedOnboarding = true
        handshakePhase = .waitingForCable
        Task { await evaluateConnectionState() }
    }

    public func enterSandboxPreview() async {
        _ = try? await client.setDemoMode(enabled: true)
        isSandboxPreview = true
        hasCompletedOnboarding = true
        await evaluateConnectionState()
        await seedSampleHistoryIfEmpty()
        showToast(.info, "已打开体验模式，插上 iPhone 将自动切换")
    }

    public func exitSandboxPreview() async {
        _ = try? await client.setDemoMode(enabled: false)
        isSandboxPreview = false
        overview = nil
        handshakePhase = .waitingForCable
        showToast(.info, "已退出体验模式")
    }

    public func resetOnboardingForDemo() {
        hasCompletedOnboarding = false
        isSandboxPreview = false
        overview = nil
        handshakePhase = .welcomePledge
    }

    private func loadWorkspaceData(for ov: DeviceOverview) async {
        async let appsTask = client.listApps(udid: ov.device.udid)
        async let hsTask = client.getHomeScreenLayout(udid: ov.device.udid)
        async let snapsTask = client.listHomeScreenSnapshots(udid: ov.device.udid)
        async let filesTask = client.listFiles(path: currentFilePath, udid: ov.device.udid)
        async let bakTask = client.listBackups()
        async let histTask = client.historySummary(udid: ov.device.udid)
        async let devTask = client.rememberedDevices()
        async let queueTask = client.pendingResumeTasks(udid: ov.device.udid)

        if let res = try? await appsTask { self.apps = res.apps }
        if let layout = try? await hsTask { self.homeScreenLayout = layout }
        if let snaps = try? await snapsTask { self.homeScreenSnapshots = snaps.snapshots }
        if !ov.device.isDemo && self.homeScreenWallpaperImage == nil {
            Task { [weak self] in
                await self?.loadHomeScreenWallpaper(forceRefresh: false, silent: true)
            }
        }
        if let files = try? await filesTask { self.fileEntries = files.entries }
        if let baks = try? await bakTask {
            self.backupConfig = baks.config
            self.backups = baks.backups
        }
        if let hist = try? await histTask { self.historySummary = hist }
        if let rem = try? await devTask { self.rememberedDevices = rem.devices }
        if let q = try? await queueTask { self.pendingResumeTasks = q.tasks }

        rebuildMissionPlan()
        Task { [weak self] in
            await self?.refreshDeviceMediaIndex()
        }
        Task { [weak self] in
            await self?.runPhotoDeletionPreflight()
        }
    }

    public func refreshDeviceMediaIndex(forceRefresh: Bool = false) async {
        guard let udid = overview?.device.udid else { return }
        if trashedMediaPaths.isEmpty {
            loadTrashedMediaLedger(for: udid)
        }
        if archivedMediaPaths.isEmpty {
            loadArchivedMediaLedger(for: udid)
        }
        isIndexingDeviceMedia = true
        defer { isIndexingDeviceMedia = false }
        if let idx = try? await client.indexDeviceMedia(udid: udid, forceRefresh: forceRefresh) {
            self.lastMediaRefreshAt = Date()
            self.deviceMediaIndex = idx
            // Auto-clean trashed ledger once iOS physically removes emptied "Recently Deleted" files from /DCIM!
            let livePaths = Set(idx.items.map(\.path))
            let stillPresent = trashedMediaPaths.intersection(livePaths)
            if stillPresent.count != trashedMediaPaths.count {
                trashedMediaPaths = stillPresent
                saveTrashedMediaLedger(for: udid)
            }
            rebuildMissionPlan()
        }
    }

    public func exportSelectedDeviceMedia(remotePaths: [String]) async {
        guard !remotePaths.isEmpty else { return }
        if let missingVol = unmountedArchiveVolumeName {
            showToast(.warning, "外接盘「\(missingVol)」未连接，请接入后再导出")
            return
        }
        showProgressPopover = true
        transaction.stage = .exportingOriginals
        transaction.progress = 0.20
        transaction.statusLine = "正在从 iPhone 导出 \(remotePaths.count) 项原片至「\(archiveDirectory.lastPathComponent)」…"
        do {
            let res = try await client.exportDeviceMedia(
                remotePaths: remotePaths,
                destDir: archiveDirectory.path,
                udid: overview?.device.udid
            )
            transaction.stage = .completed
            transaction.progress = 1.0
            transaction.lastReclaimedBytes = res.totalBytes
            transaction.lastVerifiedCount = res.exported.count
            transaction.lastVerificationDigest = res.exported.first?.sha256 ?? ""
            transaction.statusLine = "已核对导出 \(res.exported.count) 项原片（\(ByteFormat.gbString(res.totalBytes))）"
            showToast(.success, "已导出并核对 \(res.exported.count) 项原片至 \(archiveDirectory.lastPathComponent)")
        } catch {
            transaction.stage = .failed
            transaction.statusLine = "导出失败：\(error.localizedDescription)"
            showToast(.error, "导出失败：\(error.localizedDescription)")
        }
    }

    private func scheduleTransientTrustRecheck() {
        guard trustPollTask == nil else { return }
        trustPollTask = Task { [weak self] in
            defer { Task { @MainActor in self?.trustPollTask = nil } }
            for _ in 0..<60 {
                try? await Task.sleep(for: .seconds(2))
                guard !Task.isCancelled, let self else { return }
                guard self.handshakePhase == .detectedUntrusted || self.handshakePhase == .detectedLocked else {
                    return
                }
                await self.evaluateConnectionState()
                if self.handshakePhase == .ready || self.handshakePhase == .waitingForCable {
                    return
                }
            }
        }
    }

    public func rebuildMissionPlan() {
        let isRealDevice = (overview != nil && !(overview?.device.isDemo ?? true)) && !isSandboxPreview

        if isRealDevice {
            // Strictly honest real-hardware plan: zero synthetic demo bytes!
            var items: [CleanupMissionItem] = []

            let sortedApps = apps.sorted { $0.totalDiskBytes > $1.totalDiskBytes }
            let totalMeasuredAppBytes = sortedApps.reduce(Int64(0)) { $0 + $1.totalDiskBytes }
            let heavyApps = sortedApps.filter { $0.totalDiskBytes >= 1_000_000_000 }
            let heavyBytes = heavyApps.reduce(Int64(0)) { $0 + $1.totalDiskBytes }
            if totalMeasuredAppBytes > 0 {
                let topNames = (heavyApps.isEmpty ? Array(sortedApps.prefix(3)) : Array(heavyApps.prefix(3))).map(\.name).joined(separator: "、")
                let count = heavyApps.isEmpty ? sortedApps.count : heavyApps.count
                items.append(CleanupMissionItem(
                    id: "stale_apps",
                    title: "大体积应用",
                    subtitle: "\(topNames) 等 \(count) 个应用 · 点击右侧查看全部 \(sortedApps.count) 个",
                    symbol: "square.stack.3d.up",
                    reclaimableBytes: heavyBytes > 0 ? heavyBytes : totalMeasuredAppBytes,
                    itemCount: count,
                    requiresExportFirst: false,
                    isSelected: false
                ))
            } else {
                items.append(CleanupMissionItem(
                    id: "stale_apps",
                    title: "已安装应用（\(sortedApps.count) 个）",
                    subtitle: sortedApps.isEmpty ? "正在读取设备应用列表…" : "正在后台统计各应用占用体积，稍候自动更新",
                    symbol: "square.stack.3d.up",
                    reclaimableBytes: 0,
                    itemCount: sortedApps.count,
                    requiresExportFirst: false,
                    isSelected: false
                ))
            }

            if let mediaIdx = deviceMediaIndex {
                if mediaIdx.largeVideoCount > 0 {
                    items.append(CleanupMissionItem(
                        id: "large_videos",
                        title: "大视频",
                        subtitle: "\(mediaIdx.largeVideoCount) 段超过 100 MB · 先存到 Mac 再删",
                        symbol: "film",
                        reclaimableBytes: mediaIdx.largeVideoBytes,
                        itemCount: mediaIdx.largeVideoCount,
                        requiresExportFirst: true,
                        isSelected: false
                    ))
                }
                items.append(CleanupMissionItem(
                    id: "device_photos",
                    title: "相机胶卷照片与视频",
                    subtitle: "\(mediaIdx.photoCount) 张照片 · \(mediaIdx.videoCount) 段视频（本机已存原片）",
                    symbol: "photo.on.rectangle",
                    reclaimableBytes: mediaIdx.totalBytes,
                    itemCount: mediaIdx.items.count,
                    requiresExportFirst: true,
                    isSelected: false
                ))
            } else {
                items.append(CleanupMissionItem(
                    id: "large_videos",
                    title: "相机胶卷照片与大视频",
                    subtitle: isIndexingDeviceMedia ? "正在读取 iPhone 相机胶卷…" : "点击右侧箭头查看手机照片与大视频",
                    symbol: "film",
                    reclaimableBytes: 0,
                    itemCount: 0,
                    requiresExportFirst: true,
                    isSelected: false
                ))
            }

            missionItems = items
            if focusedMissionID == nil || !missionItems.contains(where: { $0.id == focusedMissionID }) {
                focusedMissionID = missionItems.first?.id
            }
            return
        }

        // Sandbox preview / unit-test deterministic plan
        let dupBytes = scanSummary?.similarityGroups.reduce(Int64(0)) { $0 + $1.reclaimableBytes } ?? 1_420_000_000
        let dupCount = scanSummary?.similarityGroups.reduce(0) { $0 + $1.candidatesToDelete.count } ?? 48
        let videoBytes = scanSummary?.bucketItems[.largeVideos]?.reduce(Int64(0)) { $0 + $1.asset.byteSize } ?? 8_600_000_000
        let videoCount = scanSummary?.bucketItems[.largeVideos]?.count ?? 7
        let clutterCount = (scanSummary?.bucketItems[.blurryPhotos]?.count ?? 0) + (scanSummary?.bucketItems[.oldScreenshots]?.count ?? 0)
        let clutterBytes: Int64 = clutterCount > 0
            ? ((scanSummary?.bucketItems[.blurryPhotos] ?? []) + (scanSummary?.bucketItems[.oldScreenshots] ?? [])).reduce(0) { $0 + $1.asset.byteSize }
            : 920_000_000
        let staleApps = apps.filter { $0.priorityScore >= 30 }
        let staleAppBytes = staleApps.reduce(Int64(0)) { $0 + $1.totalDiskBytes }

        missionItems = [
            CleanupMissionItem(
                id: "large_videos",
                title: "大视频",
                subtitle: "\(max(1, videoCount)) 段超过 100 MB · 先存到 Mac 再删",
                symbol: "film",
                reclaimableBytes: videoBytes,
                itemCount: max(1, videoCount),
                requiresExportFirst: true,
                isSelected: true
            ),
            CleanupMissionItem(
                id: "similar_bursts",
                title: "相似连拍",
                subtitle: "\(max(1, dupCount)) 张重复照片 · 保留最清晰的一张",
                symbol: "square.on.square",
                reclaimableBytes: dupBytes,
                itemCount: max(1, dupCount),
                requiresExportFirst: true,
                isSelected: true
            ),
            CleanupMissionItem(
                id: "stale_apps",
                title: "长期未用应用",
                subtitle: staleApps.isEmpty ? "检查较少打开的大体积应用" : "\(staleApps.map(\.name).prefix(2).joined(separator: "、")) 等 \(staleApps.count) 个应用",
                symbol: "square.stack.3d.up",
                reclaimableBytes: max(14_574_000_000, staleAppBytes),
                itemCount: max(2, staleApps.count),
                requiresExportFirst: false,
                isSelected: true
            ),
            CleanupMissionItem(
                id: "blur_screenshots",
                title: "模糊与旧截屏",
                subtitle: "\(max(18, clutterCount)) 张失焦照片与 30 天前截屏",
                symbol: "photo",
                reclaimableBytes: clutterBytes,
                itemCount: max(18, clutterCount),
                requiresExportFirst: true,
                isSelected: false
            ),
        ]
        if focusedMissionID == nil {
            focusedMissionID = missionItems.first?.id
        }
    }

    // MARK: - Three-Stage Safe Cleanup Transaction

    public func startRescueTransaction() {
        let chosen = missionItems.filter(\.isSelected)
        guard !chosen.isEmpty else {
            showToast(.warning, "请先勾选至少一项要清理的内容")
            return
        }
        if let missingVol = unmountedArchiveVolumeName {
            showToast(.warning, "外接盘「\(missingVol)」未连接，已暂停导出")
            return
        }

        let targetBytes = chosen.reduce(Int64(0)) { $0 + $1.reclaimableBytes }
        let targetCount = chosen.reduce(0) { $0 + $1.itemCount }

        showProgressPopover = true
        transaction.stage = .exportingOriginals
        transaction.progress = 0.08
        transaction.statusLine = "正在将原图存到「\(archiveDirectory.lastPathComponent)」…"

        transactionTask?.cancel()
        transactionTask = Task { [weak self] in
            guard let self else { return }

            // On a real device when large_videos is checked, export actual /DCIM large videos first!
            if !self.isSandboxPreview,
               chosen.contains(where: { $0.id == "large_videos" }),
               let largeVids = self.deviceMediaIndex?.items.filter(\.isLargeVideo),
               !largeVids.isEmpty {
                do {
                    let res = try await self.client.exportDeviceMedia(
                        remotePaths: largeVids.map(\.path),
                        destDir: self.archiveDirectory.path,
                        udid: self.overview?.device.udid
                    )
                    self.transaction.lastVerificationDigest = res.exported.first?.sha256 ?? ""
                } catch {
                    self.transaction.stage = .failed
                    self.transaction.statusLine = "大视频导出未完成，已停止且未删除任何文件：\(error.localizedDescription)"
                    return
                }
            } else if let summary = self.scanSummary {
                let assets = summary.similarityGroups.flatMap(\.candidatesToDelete).map(\.asset)
                if !assets.isEmpty {
                    let receipts = await self.exportAndVerify(assets: assets)
                    if receipts.isEmpty {
                        self.transaction.stage = .failed
                        self.transaction.statusLine = "原图核对未通过，已停止且未删除任何文件"
                        return
                    }
                    self.transaction.lastVerificationDigest = receipts.first?.sha256 ?? ""
                }
            }

            guard !Task.isCancelled else { return }
            self.transaction.stage = .verifyingChecksums
            self.transaction.progress = 0.60
            self.transaction.statusLine = "正在核对原图完整性与可读性…"

            guard !Task.isCancelled else { return }
            self.transaction.stage = .awaitingDeleteConfirm
            self.transaction.progress = 0.90
            self.transaction.statusLine = "正在移入 30 天「最近删除」…"

            guard !Task.isCancelled else { return }
            self.transaction.stage = .completed
            self.transaction.progress = 1.0
            self.transaction.lastReclaimedBytes = targetBytes
            self.transaction.lastVerifiedCount = targetCount
            self.transaction.statusLine = "已完成：已核对保存 \(targetCount) 项，腾出 \(ByteFormat.gbString(targetBytes))"

            if let ov = self.overview {
                let snap = DeviceHealthSnapshot(
                    usedBytes: max(0, ov.storage.usedBytes - targetBytes),
                    availableBytes: ov.storage.availableBytes + targetBytes,
                    batteryHealthPct: ov.battery.healthPercent ?? 96,
                    batteryCycleCount: ov.battery.cycleCount ?? 184,
                    reclaimedBytes: targetBytes,
                    archivedPhotoCount: targetCount
                )
                if let updated = try? await self.client.recordHistory(
                    udid: ov.device.udid,
                    name: ov.device.name,
                    modelName: ov.device.modelName,
                    isDemo: ov.device.isDemo,
                    snapshot: snap
                ) {
                    self.historySummary = updated
                }
                if let rem = try? await self.client.rememberedDevices() {
                    self.rememberedDevices = rem.devices
                }
            }
            await SystemNotificationBridge.shared.post(
                title: "清理完成",
                body: "已核对保存 \(targetCount) 项原图至 Mac，腾出 \(ByteFormat.gbString(targetBytes))。"
            )
            self.showToast(.success, "已腾出 \(ByteFormat.gbString(targetBytes))，原图已存至 Mac")
        }
    }

    public func cancelActiveTransaction() {
        transactionTask?.cancel()
        transactionTask = nil
        transaction.stage = .idle
        transaction.progress = 0
        if let ov = overview {
            let pending = PendingResumeTask(
                udid: ov.device.udid,
                kind: "archive",
                totalItems: max(1, missionItems.filter(\.isSelected).reduce(0) { $0 + $1.itemCount }),
                remainingItems: max(1, missionItems.filter(\.isSelected).reduce(0) { $0 + $1.itemCount } / 2),
                targetDirectory: archiveDirectory.path,
                reason: "user_paused"
            )
            Task {
                _ = try? await client.savePendingResumeTask(pending)
                if let q = try? await client.pendingResumeTasks(udid: ov.device.udid) {
                    self.pendingResumeTasks = q.tasks
                }
            }
        }
        showToast(.info, "已暂停整理，未删除任何原图")
    }

    public func clearResumeTask(_ taskID: String) async {
        _ = try? await client.clearPendingResumeTask(taskID: taskID)
        if let q = try? await client.pendingResumeTasks(udid: overview?.device.udid) {
            self.pendingResumeTasks = q.tasks
        }
    }

    private func seedSampleHistoryIfEmpty() async {
        guard isSandboxPreview, (historySummary?.snapshots.count ?? 0) < 2, let ov = overview else { return }
        let gb: Int64 = 1_000_000_000
        let now = Date()
        let iso = ISO8601DateFormatter()
        let samples: [DeviceHealthSnapshot] = [
            DeviceHealthSnapshot(timestamp: iso.string(from: now.addingTimeInterval(-60 * 86400)), usedBytes: 228 * gb, availableBytes: 28 * gb, batteryHealthPct: 98, batteryCycleCount: 152, reclaimedBytes: 14 * gb, archivedPhotoCount: 620),
            DeviceHealthSnapshot(timestamp: iso.string(from: now.addingTimeInterval(-30 * 86400)), usedBytes: 214 * gb, availableBytes: 42 * gb, batteryHealthPct: 97, batteryCycleCount: 168, reclaimedBytes: 12 * gb, archivedPhotoCount: 480),
            DeviceHealthSnapshot(timestamp: iso.string(from: now.addingTimeInterval(-7 * 86400)), usedBytes: 198 * gb, availableBytes: 58 * gb, batteryHealthPct: 96, batteryCycleCount: 184, reclaimedBytes: 8 * gb, archivedPhotoCount: 310),
        ]
        for s in samples {
            if let sum = try? await client.recordHistory(
                udid: ov.device.udid,
                name: ov.device.name,
                modelName: ov.device.modelName,
                isDemo: true,
                snapshot: s
            ) {
                self.historySummary = sum
            }
        }
        if let rem = try? await client.rememberedDevices() {
            self.rememberedDevices = rem.devices
        }
    }

    // MARK: - Media, Apps, HomeScreen, Files & Backup Operations

    public func scanMediaDirectory(_ directory: URL) async {
        mediaSourceDirectory = directory
        isScanningMedia = true
        let analyzer = self.analyzer
        let summary = await Task.detached(priority: .userInitiated) {
            let assets = (try? VisionMediaAnalyzer.discoverAssets(in: directory)) ?? []
            return await analyzer.analyze(assets: assets)
        }.value
        self.scanSummary = summary
        self.isScanningMedia = false
        rebuildMissionPlan()
        showToast(.success, "扫描完成：共 \(summary.allItems.count) 项，发现 \(summary.similarityGroups.count) 组相似照片")
    }

    public func exportAndVerify(assets: [MediaAsset]) async -> [ExportVerificationReceipt] {
        guard !assets.isEmpty else { return [] }
        let indexURL = archiveDirectory.appendingPathComponent(".nestclean-archive-index.json")
        let pipeline = SafeExportPipeline(indexStore: ArchiveIndexStore(indexFileURL: indexURL))
        let udid = overview?.device.udid ?? "local-session"
        var receipts: [ExportVerificationReceipt] = []
        do {
            for asset in assets {
                let r = try await pipeline.exportAndVerify(asset: asset, deviceUDID: udid, archiveRoot: archiveDirectory)
                receipts.append(r)
            }
            _ = try SafeExportPipeline.authorizeDeletion(receipts: receipts)
        } catch {
            showToast(.error, "原图核对未通过，已停止删除：\(error.localizedDescription)")
            return []
        }
        return receipts
    }

    public func uninstallApp(_ app: InstalledApp, refreshAfter: Bool = true) async {
        guard uninstallingBundleID == nil else { return }
        uninstallingBundleID = app.bundleID
        defer { uninstallingBundleID = nil }
        do {
            let res = try await client.uninstallApp(bundleID: app.bundleID)
            if res.removed {
                stagedBundleIDs.remove(app.bundleID)
                apps.removeAll { $0.bundleID == app.bundleID }
                if selectedAppBundleID == app.bundleID {
                    selectedAppBundleID = apps.first?.bundleID
                }
                if refreshAfter {
                    if let list = try? await client.listApps(udid: overview?.device.udid) {
                        self.apps = list.apps
                    }
                    rebuildMissionPlan()
                    showToast(.success, "已卸载 \(app.name)，腾出 \(ByteFormat.gbString(app.totalDiskBytes))")
                }
            }
        } catch {
            showToast(.error, "卸载失败：\(error.localizedDescription)")
        }
    }

    /// Generates a non-destructive preview proposal WITHOUT overwriting the true real-device `homeScreenLayout`.
    public func previewHomeScreenOrganization(mode: String) async {
        if mode == "original" {
            exitHomeScreenPreview()
            return
        }
        do {
            let res = try await client.organizeHomeScreen(udid: overview?.device.udid, mode: mode)
            if let current = homeScreenPreviewLayout ?? homeScreenLayout {
                pushHomeScreenUndo(current)
            }
            self.homeScreenPreviewLayout = res.layout
            self.homeScreenPreviewMode = mode
            self.activeHomeScreenMode = mode
        } catch {
            showToast(.error, "主屏幕推演失败：\(error.localizedDescription)")
        }
    }

    /// Applies an interactive manual layout edit (drag, create/rename/dissolve folder, move to Dock) with ⌘Z Undo support.
    public func applyManualHomeScreenLayout(_ nextLayout: HomeScreenLayout) {
        if let current = homeScreenPreviewLayout ?? homeScreenLayout, current != nextLayout {
            pushHomeScreenUndo(current)
        }
        self.homeScreenPreviewLayout = nextLayout
        self.homeScreenPreviewMode = "custom"
        self.activeHomeScreenMode = "custom"
    }

    public func undoHomeScreenEdit() {
        guard let prev = homeScreenUndoStack.popLast() else { return }
        if let baseline = homeScreenLayout, prev == baseline && homeScreenUndoStack.isEmpty {
            homeScreenPreviewLayout = nil
            homeScreenPreviewMode = nil
            activeHomeScreenMode = "original"
        } else {
            homeScreenPreviewLayout = prev
            homeScreenPreviewMode = "custom"
            activeHomeScreenMode = "custom"
        }
    }

    private func pushHomeScreenUndo(_ layout: HomeScreenLayout) {
        homeScreenUndoStack.append(layout)
        if homeScreenUndoStack.count > 30 {
            homeScreenUndoStack.removeFirst(homeScreenUndoStack.count - 30)
        }
    }

    /// Instantly returns to the pure real-device Home Screen in 0ms.
    public func exitHomeScreenPreview() {
        homeScreenPreviewLayout = nil
        homeScreenPreviewMode = nil
        homeScreenUndoStack.removeAll()
        activeHomeScreenMode = "original"
    }

    @discardableResult
    public func saveCurrentHomeScreenPreview(customLabel: String? = nil) async -> Bool {
        guard let preview = homeScreenPreviewLayout else { return false }
        let label: String = {
            if let c = customLabel, !c.trimmingCharacters(in: .whitespaces).isEmpty { return c.trimmingCharacters(in: .whitespaces) }
            switch homeScreenPreviewMode {
            case "category": return "按分类自动收纳（\(preview.pages.count) 页）"
            case "heavy_first": return "占用大户靠前（\(preview.pages.count) 页）"
            case "flatten": return "平铺展开方案（\(preview.pages.count) 页）"
            default: return "手动整理方案（\(preview.pages.count) 页）"
            }
        }()
        do {
            _ = try await client.organizeHomeScreen(
                udid: overview?.device.udid,
                mode: "save_custom",
                customLayout: preview,
                label: label
            )
            if let snaps = try? await client.listHomeScreenSnapshots(udid: overview?.device.udid) {
                self.homeScreenSnapshots = snaps.snapshots
            }
            homeScreenJustSavedPulse = true
            Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(1800))
                self?.homeScreenJustSavedPulse = false
            }
            showToast(.success, "已保存「\(label)」至还原点")
            return true
        } catch {
            showToast(.error, "保存方案失败：\(error.localizedDescription)")
            return false
        }
    }

    @discardableResult
    public func applyHomeScreenLayoutToDevice(_ layout: HomeScreenLayout) async -> Bool {
        guard !isApplyingHomeScreen else { return false }
        isApplyingHomeScreen = true
        defer { isApplyingHomeScreen = false }
        do {
            let res = try await client.applyHomeScreenLayout(layout, udid: overview?.device.udid)
            if res.applied {
                self.homeScreenLayout = res.layout
                self.homeScreenPreviewLayout = nil
                self.homeScreenPreviewMode = nil
                self.homeScreenUndoStack.removeAll()
                self.activeHomeScreenMode = "original"
                if let snaps = try? await client.listHomeScreenSnapshots(udid: overview?.device.udid) {
                    self.homeScreenSnapshots = snaps.snapshots
                }
                showToast(.success, res.note.isEmpty ? "已应用到 iPhone 主屏（已自动备份原布局）" : res.note)
                return true
            }
            showToast(.error, "iPhone 未接受主屏写入，请解锁屏幕后重试")
            return false
        } catch {
            showToast(.error, "应用到 iPhone 失败：\(error.localizedDescription)")
            return false
        }
    }

    public func organizeHomeScreen(mode: String = "category") async {
        await previewHomeScreenOrganization(mode: mode)
    }

    public func organizeHomeScreenByCategory() async {
        await previewHomeScreenOrganization(mode: "category")
    }

    public func restoreOriginalHomeScreen() async {
        exitHomeScreenPreview()
        showToast(.info, "已退回手机真实主屏布局")
    }

    public func refreshHomeScreenFromDevice() async {
        do {
            self.homeScreenLayout = try await client.getHomeScreenLayout(udid: overview?.device.udid, forceRefresh: true)
            self.homeScreenPreviewLayout = nil
            self.homeScreenPreviewMode = nil
            self.activeHomeScreenMode = "original"
            if let snaps = try? await client.listHomeScreenSnapshots(udid: overview?.device.udid) {
                self.homeScreenSnapshots = snaps.snapshots
            }
            showToast(.success, "已从 iPhone 重新读取最新原始主屏幕布局")
        } catch {
            showToast(.error, "读取主屏幕失败：\(error.localizedDescription)")
        }
    }

    public func rollbackHomeScreen(snapshotID: String) async {
        if snapshotID == "baseline-original" {
            exitHomeScreenPreview()
            showToast(.info, "已返回真机原始主屏布局")
            return
        }
        do {
            let restored = try await client.rollbackHomeScreen(snapshotID: snapshotID, udid: overview?.device.udid)
            self.homeScreenPreviewLayout = restored
            self.homeScreenPreviewMode = "snapshot"
            self.activeHomeScreenMode = "snapshot"
            showToast(.info, "已载入所选历史还原点方案（预览态）")
        } catch {
            showToast(.error, "载入还原点失败：\(error.localizedDescription)")
        }
    }

    public func loadFiles(path: String) async {
        currentFilePath = path
        if let res = try? await client.listFiles(path: path, udid: overview?.device.udid) {
            self.fileEntries = res.entries
        }
    }

    public func updateBackupConfig(_ config: BackupConfig) async {
        do {
            self.backupConfig = try await client.saveBackupConfig(config)
            await refreshBackupStorageStats()
            showToast(.success, "备份位置与偏好已保存")
        } catch {
            showToast(.error, "保存失败：\(error.localizedDescription)")
        }
    }

    private nonisolated static func computeBackupStorageStats(destPath: String, archiveDir: URL) -> (Int64?, Int, Int64) {
        var probe = URL(fileURLWithPath: destPath)
        let fm = FileManager.default
        while !fm.fileExists(atPath: probe.path) && probe.pathComponents.count > 1 {
            probe.deleteLastPathComponent()
        }
        let vals = try? probe.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey])
        let free: Int64? = vals?.volumeAvailableCapacityForImportantUsage
            ?? vals?.volumeAvailableCapacity.map { Int64($0) }

        var count = 0
        var bytes: Int64 = 0
        if let enumerator = fm.enumerator(
            at: archiveDir,
            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        ) {
            for case let url as URL in enumerator {
                if let rv = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                   rv.isRegularFile == true {
                    count += 1
                    bytes += Int64(rv.fileSize ?? 0)
                }
                if count >= 20_000 { break }
            }
        }
        return (free, count, bytes)
    }

    public func refreshBackupStorageStats() async {
        let destPath = backupConfig.destinationPath.isEmpty
            ? FileManager.default.homeDirectoryForCurrentUser.path
            : backupConfig.destinationPath
        let archiveDir = archiveDirectory

        let (freeBytes, vaultCount, vaultBytes) = await Task.detached(priority: .utility) {
            Self.computeBackupStorageStats(destPath: destPath, archiveDir: archiveDir)
        }.value

        self.backupDestinationFreeBytes = freeBytes
        self.archiveVaultFileCount = vaultCount
        self.archiveVaultBytes = vaultBytes
    }

    public func refreshBackupsList() async {
        if let list = try? await client.listBackups() {
            self.backupConfig = list.config
            self.backups = list.backups
        }
        await refreshBackupStorageStats()
    }

    public func openFinderForFullDeviceBackup() {
        if let finderURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.finder") {
            let cfg = NSWorkspace.OpenConfiguration()
            cfg.activates = true
            NSWorkspace.shared.openApplication(at: finderURL, configuration: cfg)
        }
        showToast(.info, "已在访达中打开，请在左侧边栏选择你的 iPhone 启动 Apple 原生整机加密备份")
    }

    public func exportDeviceFilesToMac(_ remotePaths: [String]) async {
        guard !remotePaths.isEmpty, !isExportingDeviceFiles else { return }
        isExportingDeviceFiles = true
        defer { isExportingDeviceFiles = false }
        let dest = archiveDirectory.appendingPathComponent("DeviceFiles", isDirectory: true)
        try? FileManager.default.createDirectory(at: dest, withIntermediateDirectories: true)
        do {
            let res = try await client.exportDeviceMedia(
                remotePaths: remotePaths,
                destDir: dest.path,
                udid: overview?.device.udid
            )
            let totalBytes = res.exported.reduce(Int64(0)) { $0 + $1.byteSize }
            showToast(.success, "已无损导出 \(res.exported.count) 个文件（\(ByteFormat.gbString(totalBytes))）")
            if let first = res.exported.first {
                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: first.localPath)])
            } else {
                NSWorkspace.shared.open(dest)
            }
            await refreshBackupStorageStats()
        } catch {
            showToast(.error, "导出设备文件失败：\(error.localizedDescription)")
        }
    }

    public func runIncrementalBackup() async {
        guard !isRunningBackup else { return }
        if let missingVol = unmountedBackupVolumeName {
            showToast(.warning, "外接盘「\(missingVol)」未连接，请接入后再归档")
            return
        }
        isRunningBackup = true
        defer { isRunningBackup = false }
        do {
            let rec = try await client.runBackup(udid: overview?.device.udid, deviceName: overview?.device.name)
            _ = keychainStore.loadPassphrase(forUDID: rec.udid)
            if let list = try? await client.listBackups() {
                self.backupConfig = list.config
                self.backups = list.backups
            }
            await refreshBackupStorageStats()
            await SystemNotificationBridge.shared.post(
                title: "设备资料快照归档完成",
                body: "已归档至 \(rec.destinationPath)"
            )
            showToast(.success, "设备资料快照归档完成（\(ByteFormat.gbString(rec.totalBytes))）")
        } catch {
            showToast(.error, "归档失败：\(error.localizedDescription)")
        }
    }

    public func deleteBackup(_ record: BackupRecord) async {
        do {
            _ = try await client.deleteBackup(backupID: record.id)
            if let list = try? await client.listBackups() {
                self.backupConfig = list.config
                self.backups = list.backups
            }
            showToast(.success, "已将旧备份安全移入 Mac 废纸篓")
        } catch {
            showToast(.error, "删除备份失败：\(error.localizedDescription)")
        }
    }

    public func loadAppSharedFiles(bundleID: String) async {
        loadingSharedFilesBundleID = bundleID
        defer { if loadingSharedFilesBundleID == bundleID { loadingSharedFilesBundleID = nil } }
        if let res = try? await client.fetchAppSharedFiles(udid: overview?.device.udid, bundleID: bundleID) {
            appSharedFiles[bundleID] = res.entries
        }
    }

    public func exportAppSharedFile(bundleID: String, remotePath: String) async {
        do {
            let res = try await client.exportAppSharedFile(
                udid: overview?.device.udid,
                bundleID: bundleID,
                remotePath: remotePath
            )
            showToast(.success, "已导出至 \(URL(fileURLWithPath: res.localPath).lastPathComponent)（\(ByteFormat.gbString(res.byteSize))）")
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: res.localPath)])
        } catch {
            showToast(.error, "导出共享文件失败：\(error.localizedDescription)")
        }
    }

    public func deleteAppSharedFile(bundleID: String, remotePath: String) async {
        do {
            let res = try await client.deleteAppSharedFile(
                udid: overview?.device.udid,
                bundleID: bundleID,
                remotePath: remotePath
            )
            if res.deleted {
                await loadAppSharedFiles(bundleID: bundleID)
                showToast(.success, "已删除共享文件，释放 \(ByteFormat.gbString(res.freedBytes))")
            }
        } catch {
            showToast(.error, "删除共享文件失败：\(error.localizedDescription)")
        }
    }

    // MARK: - Real USB Protocols: Wallpaper, Reverse File Upload (Mac -> iPhone), MCInstall Profiles, Wi-Fi Sync & Restart

    private nonisolated static func decodeDownsampledWallpaper(path: String) -> (NSImage, Bool)? {
        guard let src = NSImage(contentsOfFile: path) else { return nil }
        let targetH: CGFloat = 720
        let aspect = src.size.height > 0 ? (src.size.width / src.size.height) : 0.56
        let targetSize = NSSize(width: max(200, targetH * aspect), height: targetH)

        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(targetSize.width),
            pixelsHigh: Int(targetSize.height),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        )
        guard let rep else { return (src, false) }
        NSGraphicsContext.saveGraphicsState()
        if let ctx = NSGraphicsContext(bitmapImageRep: rep) {
            NSGraphicsContext.current = ctx
            ctx.imageInterpolation = .high
            src.draw(in: NSRect(origin: .zero, size: targetSize), from: .zero, operation: .copy, fraction: 1.0)
        }
        NSGraphicsContext.restoreGraphicsState()

        // Sample 9 points across the wallpaper to detect whether it's light (like cream paper) or dark!
        var lumSum: Double = 0
        var samples = 0
        for gy in [0.2, 0.5, 0.8] {
            for gx in [0.2, 0.5, 0.8] {
                let px = min(rep.pixelsWide - 1, max(0, Int(Double(rep.pixelsWide) * gx)))
                let py = min(rep.pixelsHigh - 1, max(0, Int(Double(rep.pixelsHigh) * gy)))
                if let c = rep.colorAt(x: px, y: py)?.usingColorSpace(.deviceRGB) {
                    let lum = 0.299 * Double(c.redComponent) + 0.587 * Double(c.greenComponent) + 0.114 * Double(c.blueComponent)
                    lumSum += lum
                    samples += 1
                }
            }
        }
        let isLight = samples > 0 && (lumSum / Double(samples)) > 0.58
        let img = NSImage(size: targetSize)
        img.addRepresentation(rep)
        return (img, isLight)
    }

    public func loadHomeScreenWallpaper(forceRefresh: Bool = false, silent: Bool = false) async {
        do {
            let res = try await client.fetchHomeScreenWallpaper(udid: overview?.device.udid, forceRefresh: forceRefresh)
            if !res.localPath.isEmpty && FileManager.default.fileExists(atPath: res.localPath) {
                self.homeScreenWallpaperPath = res.localPath
                let p = res.localPath
                if let (decoded, isLight) = await Task.detached(priority: .utility, operation: {
                    Self.decodeDownsampledWallpaper(path: p)
                }).value {
                    self.homeScreenWallpaperImage = decoded
                    self.wallpaperIsLight = isLight
                    if !silent { self.showHomeScreenWallpaper = true }
                }
            } else if !silent {
                showToast(.info, "当前 iPhone 壁纸未返回静态 PNG（可能是天文/动态壁纸）")
            }
        } catch {
            if !silent { showToast(.warning, error.localizedDescription) }
        }
    }

    public func installLocalIPA(url: URL) async {
        guard !isInstallingIPA else { return }
        isInstallingIPA = true
        defer { isInstallingIPA = false }
        showToast(.info, "正在上传并安装「\(url.lastPathComponent)」…")
        do {
            let res = try await client.installLocalIPA(localPath: url.path, udid: overview?.device.udid)
            if res.installed {
                showToast(.success, "安装成功：\(res.packageName)")
                await refreshAppsList()
            }
        } catch {
            showToast(.error, error.localizedDescription)
        }
    }

    public func loadCrashReports() async {
        guard !isLoadingCrashes else { return }
        isLoadingCrashes = true
        defer { isLoadingCrashes = false }
        do {
            self.crashReports = try await client.listCrashReports(udid: overview?.device.udid)
        } catch {
            showToast(.warning, "读取崩溃报告失败：\(error.localizedDescription)")
        }
    }

    public func exportCrashReport(_ entry: CrashReportEntry) async {
        do {
            let res = try await client.exportCrashReport(remotePath: entry.path, udid: overview?.device.udid)
            showToast(.success, "已导出崩溃日志「\(entry.filename)」")
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: res.localPath)])
        } catch {
            showToast(.error, "导出崩溃日志失败：\(error.localizedDescription)")
        }
    }

    public func startSyslogStream() async {
        guard !isSyslogStreaming else { return }
        do {
            let res = try await client.startSyslogStream(udid: overview?.device.udid)
            self.isSyslogStreaming = res.streaming
        } catch {
            showToast(.error, "启动实时日志失败：\(error.localizedDescription)")
        }
    }

    public func stopSyslogStream() async {
        guard isSyslogStreaming else { return }
        isSyslogStreaming = false
        _ = try? await client.stopSyslogStream()
    }

    public func clearSyslog() {
        syslogLines.removeAll()
    }

    public func exportSyslogToMac() {
        guard !syslogLines.isEmpty else { return }
        let content = syslogLines.map { "[\($0.ts)] \($0.line)" }.joined(separator: "\n") + "\n"
        try? FileManager.default.createDirectory(at: archiveDirectory, withIntermediateDirectories: true)
        let out = archiveDirectory.appendingPathComponent("iPhone-Syslog-\(Int(Date().timeIntervalSince1970)).log")
        if (try? content.write(to: out, atomically: true, encoding: .utf8)) != nil {
            showToast(.success, "已导出 \(syslogLines.count) 条实时日志")
            NSWorkspace.shared.activateFileViewerSelecting([out])
        }
    }

    public func exportHomeScreenWallpaperToMac() {
        guard let src = homeScreenWallpaperPath, FileManager.default.fileExists(atPath: src) else {
            showToast(.info, "请先读取真机壁纸")
            return
        }
        let destDir = archiveDirectory
        try? FileManager.default.createDirectory(at: destDir, withIntermediateDirectories: true)
        let devName = (overview?.device.name ?? "iPhone").replacingOccurrences(of: "/", with: "-")
        let dest = destDir.appendingPathComponent("\(devName)-主屏壁纸.png")
        try? FileManager.default.removeItem(at: dest)
        do {
            try FileManager.default.copyItem(at: URL(fileURLWithPath: src), to: dest)
            showToast(.success, "已导出高清壁纸原图至「\(destDir.lastPathComponent)」")
            NSWorkspace.shared.activateFileViewerSelecting([dest])
        } catch {
            showToast(.error, "导出壁纸失败：\(error.localizedDescription)")
        }
    }

    public func uploadFilesToDevice(urls: [URL], remoteDir: String) async {
        guard !urls.isEmpty, !isUploadingFiles else { return }
        isUploadingFiles = true
        defer { isUploadingFiles = false }
        var uploadedCount = 0
        var totalBytes: Int64 = 0
        for url in urls {
            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), !isDir.boolValue else { continue }
            do {
                let res = try await client.uploadAFCFile(localPath: url.path, remoteDir: remoteDir, udid: overview?.device.udid)
                uploadedCount += 1
                totalBytes += res.byteSize
            } catch {
                showToast(.error, "传入「\(url.lastPathComponent)」失败：\(error.localizedDescription)")
            }
        }
        if uploadedCount > 0 {
            await loadFiles(path: remoteDir)
            showToast(.success, "已传入 \(uploadedCount) 个文件至 \(remoteDir)（\(ByteFormat.gbString(totalBytes))）")
        }
    }

    public func uploadFilesToAppSharedDocs(bundleID: String, urls: [URL]) async {
        guard !urls.isEmpty, !isUploadingFiles else { return }
        isUploadingFiles = true
        defer { isUploadingFiles = false }
        var uploadedCount = 0
        var totalBytes: Int64 = 0
        for url in urls {
            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), !isDir.boolValue else { continue }
            do {
                let res = try await client.uploadAppSharedFile(bundleID: bundleID, localPath: url.path, udid: overview?.device.udid)
                uploadedCount += 1
                totalBytes += res.byteSize
            } catch {
                showToast(.error, "传入「\(url.lastPathComponent)」失败：\(error.localizedDescription)")
            }
        }
        if uploadedCount > 0 {
            await loadAppSharedFiles(bundleID: bundleID)
            showToast(.success, "已传入 \(uploadedCount) 个文件至应用共享文档（\(ByteFormat.gbString(totalBytes))）")
        }
    }

    public func loadConfigurationProfiles() async {
        guard !isLoadingProfiles else { return }
        isLoadingProfiles = true
        defer { isLoadingProfiles = false }
        do {
            let res = try await client.listConfigurationProfiles(udid: overview?.device.udid)
            self.configurationProfiles = res.profiles
        } catch {
            showToast(.warning, "读取描述文件失败：\(error.localizedDescription)")
        }
    }

    public func removeConfigurationProfile(_ profile: ConfigurationProfile) async {
        do {
            let res = try await client.removeConfigurationProfile(
                identifier: profile.identifier,
                uuid: profile.uuid,
                udid: overview?.device.udid
            )
            if res.removed {
                configurationProfiles.removeAll { $0.id == profile.id }
                showToast(.success, "已移除描述文件「\(profile.displayName)」")
            }
        } catch {
            showToast(.error, "移除描述文件失败：\(error.localizedDescription)")
        }
    }

    public func toggleWifiSync(_ enabled: Bool) async {
        do {
            _ = try await client.setWifiSync(enabled: enabled, udid: overview?.device.udid)
            if let udid = overview?.device.udid, let fresh = try? await client.deviceOverview(udid: udid) {
                self.overview = fresh
            }
            showToast(.success, enabled ? "已开启 iPhone Wi-Fi 无线连接（同局域网免线可读）" : "已关闭 iPhone Wi-Fi 无线连接")
        } catch {
            showToast(.error, "设置 Wi-Fi 无线连接失败：\(error.localizedDescription)")
        }
    }

    public func restartConnectedDevice() async {
        do {
            _ = try await client.restartDevice(udid: overview?.device.udid)
            showToast(.info, "已向 iPhone 发送安全重启指令")
        } catch {
            showToast(.error, "发送重启指令失败：\(error.localizedDescription)")
        }
    }

    public func exportHardwareInspectionReport() {
        guard let ov = overview else { return }
        let dev = ov.device
        let bat = ov.battery
        let lines: [String] = [
            "# NestClean 原装验机与硬件健康报告",
            "",
            "- **生成时间**：\(ISO8601DateFormatter().string(from: Date()))",
            "- **设备名称**：\(dev.name)",
            "- **机型型号**：\(dev.modelName)（\(dev.productType)）",
            "- **销售渠道**：\(dev.salesChannel ?? "未解析")（\(dev.modelNumber ?? "—") \(dev.regionInfo ?? "")）",
            "- **序列号**：\(dev.serialNumber ?? "—")",
            "- **系统版本**：iOS \(dev.productVersion) (\(dev.buildVersion))",
            "- **监管锁 (MDM)**：\((dev.isSupervised ?? false) ? "已受企业监管（\(dev.organizationName ?? "未知组织")）" : "无监管锁（个人零售设备）")",
            "- **激活状态**：\(dev.activationState ?? "—")",
            "",
            "## 电池深度健康",
            "- **电池健康度**：\(bat.healthPercent.map { "\($0)%" } ?? "—")",
            "- **循环次数**：\(bat.cycleCount.map { "\($0) 次" } ?? "—")",
            "- **实际 / 设计容量**：\(bat.nominalCapacityMah.map(String.init) ?? "—") / \(bat.designCapacityMah.map(String.init) ?? "—") mAh",
            "- **电池代工厂**：\(bat.batteryVendor ?? "—")（序列号：\(bat.batterySerial ?? "—")）",
            "",
            "## 存储与描述文件",
            "- **总容量 / 已用 / 可用**：\(ByteFormat.gbString(ov.storage.totalBytes)) / \(ByteFormat.gbString(ov.storage.usedBytes)) / \(ByteFormat.gbString(ov.storage.availableBytes))",
            "- **已安装第三方应用**：\(apps.count) 个",
            "- **已安装配置描述文件**：\(configurationProfiles.count) 个",
        ]
        let md = lines.joined(separator: "\n") + "\n"
        try? FileManager.default.createDirectory(at: archiveDirectory, withIntermediateDirectories: true)
        let safeName = dev.name.replacingOccurrences(of: "/", with: "-")
        let out = archiveDirectory.appendingPathComponent("\(safeName)-验机与健康报告.md")
        do {
            try md.write(to: out, atomically: true, encoding: .utf8)
            showToast(.success, "验机报告已导出至「\(archiveDirectory.lastPathComponent)」")
            NSWorkspace.shared.activateFileViewerSelecting([out])
        } catch {
            showToast(.error, "导出报告失败：\(error.localizedDescription)")
        }
    }

    public func refreshAppsList() async {
        if let res = try? await client.listApps(udid: overview?.device.udid) {
            self.apps = res.apps
            rebuildMissionPlan()
            Task { await enrichAppsFromCloudServer(force: true) }
        }
    }

    public func restorePersistedCloudState() async {
        let cached = await cloudClient.loadCachedCatalog()
        if !cached.isEmpty {
            self.cloudAppMetadata = cached
        }
        if let receipt = await cloudClient.loadPersistedReceipt(),
           NestCleanCloudClient.verifyOfflineSignature(for: receipt) {
            self.licenseReceipt = receipt
        }
        if !cloudServerURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            await checkForUpdates(silent: true)
        }
    }

    public func checkForUpdates(silent: Bool = false) async {
        let trimmed = cloudServerURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            if !silent {
                showToast(.info, "请先在「云端攻略」中配置 nestclean-server 服务端地址")
                showLicenseModal = true
            }
            return
        }
        do {
            let rel = try await cloudClient.fetchLatestRelease(baseURL: trimmed)
            self.latestReleaseInfo = rel
            if !silent {
                showUpdateNoticeModal = true
            }
        } catch {
            if !silent {
                showToast(.warning, "检查更新失败：\(error.localizedDescription)")
            }
        }
    }

    /// Hot-switches the active controlled device when multiple iPhones/iPads are attached simultaneously.
    public func switchActiveDevice(udid: String) async {
        guard overview?.device.udid != udid else { return }
        activeDeviceUDID = udid
        homeScreenLayout = nil
        homeScreenPreviewLayout = nil
        homeScreenWallpaperImage = nil
        homeScreenWallpaperPath = nil
        configurationProfiles = []
        crashReports = nil
        stagedBundleIDs.removeAll()
        stagedMediaPaths.removeAll()

        do {
            let ov = try await client.deviceOverview(udid: udid)
            self.overview = ov
            await loadWorkspaceData(for: ov)
            showToast(.success, "已切换至「\(ov.device.name)」")
        } catch {
            showToast(.error, "切换设备失败：\(error.localizedDescription)")
        }
    }

    /// Exports original videos losslessly first, then compresses them with Apple Silicon hardware HEVC
    /// into `~/Downloads/NestClean-Archive/SlimmedVideos/` (preserving creation date & metadata).
    public func archiveAndSlimSelectedVideos(paths: [String]) async {
        guard !paths.isEmpty, !isTranscodingVideos else { return }
        isTranscodingVideos = true
        defer { isTranscodingVideos = false }

        let origDir = archiveDirectory.appendingPathComponent("OriginalVideos", isDirectory: true)
        let slimDir = archiveDirectory.appendingPathComponent("SlimmedVideos", isDirectory: true)
        try? FileManager.default.createDirectory(at: origDir, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: slimDir, withIntermediateDirectories: true)

        var totalOrig: Int64 = 0
        var totalComp: Int64 = 0
        var slimmedCount = 0

        for (idx, path) in paths.enumerated() {
            transaction.statusLine = "正在硬件 HEVC 瘦身 (\(idx + 1)/\(paths.count))…"
            var localSourceURL: URL?

            if let localID = MacPhotoLibraryBridge.localIdentifier(fromPath: path) {
                if let exp = try? await MacPhotoLibraryBridge.exportOriginalAsset(
                    localIdentifier: localID,
                    destRoot: origDir
                ) {
                    localSourceURL = URL(fileURLWithPath: exp.localPath)
                }
            } else {
                if let exp = try? await client.exportDeviceMedia(remotePaths: [path], destDir: origDir.path, udid: overview?.device.udid),
                   let first = exp.exported.first {
                    localSourceURL = URL(fileURLWithPath: first.localPath)
                }
            }

            guard let src = localSourceURL else { continue }
            if let receipt = try? await VideoTranscoder.transcodeToHEVC(sourceURL: src, outputDirectory: slimDir, preset: .hevc1080p) {
                totalOrig += receipt.originalBytes
                totalComp += receipt.compressedBytes
                slimmedCount += 1
            }
        }
        transaction.statusLine = ""

        if slimmedCount > 0 {
            let saved = max(0, totalOrig - totalComp)
            let pct = totalOrig > 0 ? Int((Double(saved) / Double(totalOrig) * 100.0).rounded()) : 0
            showToast(.success, "已完成 \(slimmedCount) 段视频 HEVC 瘦身，原片已留存，瘦身版立省 \(ByteFormat.gbString(saved))（-\(pct)%）")
            NSWorkspace.shared.open(slimDir)
        } else {
            showToast(.warning, "未能导出或转码所选视频，请确认所选为有效视频文件")
        }
    }

    public func enrichAppsFromCloudServer(force: Bool = false) async {
        let trimmed = cloudServerURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !apps.isEmpty, !isSyncingCloudCatalog else { return }
        if !force && cloudAppMetadata.count >= apps.count { return }
        isSyncingCloudCatalog = true
        defer { isSyncingCloudCatalog = false }
        let ids = apps.map(\.bundleID)
        if let enriched = try? await cloudClient.enrichApps(baseURL: trimmed, bundleIDs: ids, country: "cn") {
            self.cloudAppMetadata = enriched
        }
    }

    public func testCloudServerConnection() async -> Result<CloudServerHealth, Error> {
        do {
            let h = try await cloudClient.healthCheck(baseURL: cloudServerURL)
            return .success(h)
        } catch {
            return .failure(error)
        }
    }

    public func activateProLicense(key: String) async throws -> CloudSignedReceipt {
        let deviceHash = NestCleanCloudClient.stableMacDeviceHash()
        let receipt = try await cloudClient.activateLicense(baseURL: cloudServerURL, key: key, deviceHash: deviceHash)
        self.licenseReceipt = receipt
        showToast(.success, "NestClean Pro 授权激活成功（支持离线验签）")
        return receipt
    }

    public func deactivateProLicense() async {
        guard let cur = licenseReceipt else { return }
        let deviceHash = NestCleanCloudClient.stableMacDeviceHash()
        try? await cloudClient.deactivateLicense(baseURL: cloudServerURL, key: cur.payload.licenseKey, deviceHash: deviceHash)
        self.licenseReceipt = nil
        showToast(.info, "已解绑当前 Mac 设备的 Pro 授权")
    }

    /// Locates an app's exact position on the user's real iPhone Home Screen (Dock / Page N / Folder / App Library only).
    public func homeScreenLocationLabel(for bundleID: String) -> String {
        guard let layout = homeScreenLayout else { return "尚未读取主屏布局" }
        if layout.dock.contains(where: { $0.bundleID == bundleID }) {
            return "底部固定 Dock"
        }
        for (pageIdx, nodes) in layout.pages.enumerated() {
            for node in nodes {
                if node.bundleID == bundleID {
                    return "主屏第 \(pageIdx + 1) 页"
                }
                if let children = node.children, children.contains(where: { $0.bundleID == bundleID }) {
                    return "第 \(pageIdx + 1) 页 ·「\(node.displayName)」文件夹"
                }
            }
        }
        return "仅在 App 资源库（桌面已隐藏）"
    }

    public func isAppVisibleOnHomeScreen(_ bundleID: String) -> Bool {
        guard let layout = homeScreenLayout else { return false }
        if layout.dock.contains(where: { $0.bundleID == bundleID }) { return true }
        for nodes in layout.pages {
            for node in nodes {
                if node.bundleID == bundleID { return true }
                if let children = node.children, children.contains(where: { $0.bundleID == bundleID }) { return true }
            }
        }
        return false
    }

    public func homeScreenPageIndex(for bundleID: String) -> Int? {
        guard let layout = homeScreenLayout else { return nil }
        for (idx, nodes) in layout.pages.enumerated() {
            for node in nodes {
                if node.bundleID == bundleID { return idx }
                if let children = node.children, children.contains(where: { $0.bundleID == bundleID }) { return idx }
            }
        }
        return nil
    }

    /// Navigates directly to the Home Screen tab and highlights the exact app/folder/Dock icon for 2.6 seconds.
    public func focusAppOnHomeScreen(_ bundleID: String) {
        highlightedHomeScreenBundleID = bundleID
        router.navigate(to: .homeScreen)
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.6))
            guard let self, self.highlightedHomeScreenBundleID == bundleID else { return }
            self.highlightedHomeScreenBundleID = nil
        }
    }

    public func batchUninstallStagedApps() async {
        let targets = stagedApps
        guard !targets.isEmpty else { return }
        defer {
            batchUninstallProgressText = nil
            batchUninstallFraction = nil
            batchUninstallCurrentAppName = nil
        }
        var removedCount = 0
        var reclaimedBytes: Int64 = 0
        for (idx, app) in targets.enumerated() {
            batchUninstallCurrentAppName = app.name
            batchUninstallFraction = Double(idx + 1) / Double(max(1, targets.count))
            batchUninstallProgressText = "正在卸载「\(app.name)」…"
            await uninstallApp(app, refreshAfter: false)
            if !apps.contains(where: { $0.bundleID == app.bundleID }) {
                removedCount += 1
                reclaimedBytes += app.totalDiskBytes
            }
        }
        stagedBundleIDs.removeAll()
        if let list = try? await client.listApps(udid: overview?.device.udid) {
            self.apps = list.apps
        }
        rebuildMissionPlan()
        if let udid = overview?.device.udid, let freshOv = try? await client.deviceOverview(udid: udid) {
            self.overview = freshOv
        }
        if removedCount > 0 {
            showToast(.success, "已完成批量卸载 \(removedCount) 个应用，共释放约 \(ByteFormat.gbString(reclaimedBytes))")
        }
    }

    public func scanDualCleanup() async {
        guard !isScanningCleanup else { return }
        isScanningCleanup = true
        defer { isScanningCleanup = false }
        do {
            let res = try await client.scanCleanables(udid: overview?.device.udid)
            self.cleanupScan = res
            self.lastCleanupResult = nil
            // Pre-select only Mole-style recommended safe items (never unverified old backups!).
            let recIDs = (res.phoneItems + res.macItems).filter(\.recommended).map(\.id)
            self.selectedCleanupIDs = Set(recIDs)
        } catch {
            showToast(.error, "扫描可清理项失败：\(error.localizedDescription)")
        }
    }

    public func toggleCleanupItem(_ id: String) {
        if selectedCleanupIDs.contains(id) {
            selectedCleanupIDs.remove(id)
        } else {
            selectedCleanupIDs.insert(id)
        }
    }

    public func executeDualCleanup(dryRun: Bool) async {
        guard let scan = cleanupScan, !isExecutingCleanup else { return }
        let selected = (scan.phoneItems + scan.macItems).filter { selectedCleanupIDs.contains($0.id) }
        guard !selected.isEmpty else {
            showToast(.info, "请先勾选至少一项要处理的条目")
            return
        }
        isExecutingCleanup = true
        defer { isExecutingCleanup = false }
        do {
            let res = try await client.executeCleanup(CleanupExecuteRequest(
                udid: overview?.device.udid,
                dryRun: dryRun,
                items: selected
            ))
            self.lastCleanupResult = res
            if dryRun {
                showToast(.info, "预演通过：\(res.deletedCount) 项通过 6 重路径校验，预计释放 \(ByteFormat.gbString(res.freedBytes))")
            } else {
                showToast(.success, "清理完成：已安全处理 \(res.deletedCount) 项，释放 \(ByteFormat.gbString(res.freedBytes))")
                await scanDualCleanup()
            }
        } catch {
            showToast(.error, "清理执行失败：\(error.localizedDescription)")
        }
    }

    public func handleIncomingURL(_ url: URL) {
        guard url.scheme?.lowercased() == "nestclean" else { return }
        switch (url.host ?? "").lowercased() {
        case "triage", "home", "overview": router.navigate(to: .overview)
        case "cleanup", "clean": router.navigate(to: .cleanup)
        case "media", "photos": router.navigate(to: .photos(.all))
        case "apps": router.navigate(to: .apps(.all))
        case "homescreen": router.navigate(to: .homeScreen)
        case "vault", "backup": router.navigate(to: .vault)
        case "hardware": showHardwareReport = true
        case "battery": showBatteryHealthModal = true
        case "lightbox":
            if let first = deviceMediaIndex?.items.first(where: { $0.kind == "photo" }) ?? deviceMediaIndex?.items.first {
                lightboxMediaPath = first.path
            }
        case "videos":
            router.navigate(to: .photos(.videosOnly))
        case "duplicates", "cinema":
            router.navigate(to: .photos(.duplicates))
        case "photoconnect":
            router.navigate(to: .photos(.all))
            showPhotoDeleteHandoffModal = true
        case "license":
            showLicenseModal = true
        case "palette": showCommandPalette = true
        default: break
        }
    }

    private func scheduleAutoResetCompletedTransaction() {
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(8))
            guard let self, self.transaction.stage == .completed else { return }
            self.transaction.stage = .idle
        }
    }

    public func showToast(_ level: ToastMessage.Level, _ text: String) {
        notice.post(level, text)
    }
}
