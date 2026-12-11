import DeviceModels
import Foundation

private struct DemoJobParams: Encodable, Sendable {
    let steps: Int
    let intervalMS: Int

    enum CodingKeys: String, CodingKey {
        case steps
        case intervalMS = "interval_ms"
    }
}

private struct CancelJobParams: Encodable, Sendable {
    let jobID: String

    enum CodingKeys: String, CodingKey {
        case jobID = "job_id"
    }
}

private struct OverviewParams: Encodable, Sendable {
    let udid: String?
}

private struct SetDemoModeParams: Encodable, Sendable {
    let enabled: Bool
}

private struct UninstallAppParams: Encodable, Sendable {
    let udid: String?
    let bundleID: String

    enum CodingKeys: String, CodingKey {
        case udid
        case bundleID = "bundle_id"
    }
}

private struct AppIconParams: Encodable, Sendable {
    let udid: String?
    let bundleID: String

    enum CodingKeys: String, CodingKey {
        case udid
        case bundleID = "bundle_id"
    }
}

private struct MediaIndexParams: Encodable, Sendable {
    let udid: String?
    let forceRefresh: Bool

    enum CodingKeys: String, CodingKey {
        case udid
        case forceRefresh = "force_refresh"
    }
}

private struct MediaThumbnailParams: Encodable, Sendable {
    let udid: String?
    let remotePath: String

    enum CodingKeys: String, CodingKey {
        case udid
        case remotePath = "remote_path"
    }
}

private struct MediaExportParams: Encodable, Sendable {
    let udid: String?
    let remotePaths: [String]
    let destDir: String?

    enum CodingKeys: String, CodingKey {
        case udid
        case remotePaths = "remote_paths"
        case destDir = "dest_dir"
    }
}

private struct HomeScreenGetParams: Encodable, Sendable {
    let udid: String?
    let forceRefresh: Bool

    enum CodingKeys: String, CodingKey {
        case udid
        case forceRefresh = "force_refresh"
    }
}

private struct HomeScreenOrganizeParams: Encodable, Sendable {
    let udid: String?
    let mode: String
    let customLayout: HomeScreenLayout?
    let label: String?

    enum CodingKeys: String, CodingKey {
        case udid, mode, label
        case customLayout = "custom_layout"
    }
}

private struct HomeScreenRollbackParams: Encodable, Sendable {
    let udid: String?
    let snapshotID: String

    enum CodingKeys: String, CodingKey {
        case udid
        case snapshotID = "snapshot_id"
    }
}

private struct HomeScreenApplyParams: Encodable, Sendable {
    let udid: String?
    let layout: HomeScreenLayout
}

private struct FileUploadParams: Encodable, Sendable {
    let udid: String?
    let localPath: String
    let remoteDir: String?

    enum CodingKeys: String, CodingKey {
        case udid
        case localPath = "local_path"
        case remoteDir = "remote_dir"
    }
}

private struct SharedFileUploadParams: Encodable, Sendable {
    let udid: String?
    let bundleID: String
    let localPath: String

    enum CodingKeys: String, CodingKey {
        case udid
        case bundleID = "bundle_id"
        case localPath = "local_path"
    }
}

private struct ProfileRemoveParams: Encodable, Sendable {
    let udid: String?
    let identifier: String
    let uuid: String?
}

private struct WifiSyncParams: Encodable, Sendable {
    let udid: String?
    let enabled: Bool
}

private struct IPAInstallParams: Encodable, Sendable {
    let udid: String?
    let localPath: String

    enum CodingKeys: String, CodingKey {
        case udid
        case localPath = "local_path"
    }
}

private struct CrashExportParams: Encodable, Sendable {
    let udid: String?
    let remotePath: String
    let destDir: String?

    enum CodingKeys: String, CodingKey {
        case udid
        case remotePath = "remote_path"
        case destDir = "dest_dir"
    }
}

private struct FilesListParams: Encodable, Sendable {
    let udid: String?
    let path: String
}

private struct BackupDeleteParams: Encodable, Sendable {
    let backupID: String

    enum CodingKeys: String, CodingKey {
        case backupID = "backup_id"
    }
}

private struct SharedFileOpParams: Encodable, Sendable {
    let udid: String?
    let bundleID: String
    let remotePath: String
    let destDir: String?

    enum CodingKeys: String, CodingKey {
        case udid
        case bundleID = "bundle_id"
        case remotePath = "remote_path"
        case destDir = "dest_dir"
    }
}

private struct BackupRunParams: Encodable, Sendable {
    let udid: String?
    let deviceName: String?

    enum CodingKeys: String, CodingKey {
        case udid
        case deviceName = "device_name"
    }
}

private struct HistoryRecordParams: Encodable, Sendable {
    let udid: String
    let name: String
    let modelName: String
    let isDemo: Bool
    let snapshot: DeviceHealthSnapshot

    enum CodingKeys: String, CodingKey {
        case udid, name, snapshot
        case modelName = "model_name"
        case isDemo = "is_demo"
    }
}

private struct ClearQueueParams: Encodable, Sendable {
    let taskID: String

    enum CodingKeys: String, CodingKey {
        case taskID = "task_id"
    }
}

public struct ShutdownResult: Codable, Sendable, Equatable {
    public let shuttingDown: Bool

    enum CodingKeys: String, CodingKey {
        case shuttingDown = "shutting_down"
    }
}

/// High-level typed RPC client over Unix Domain Socket to `nestclean-daemon`.
public actor NestCleanClient {
    public let socketPath: String
    private let connection: UnixSocketConnection

    public init(socketPath: String = DaemonProcessManager.defaultSocketPath()) {
        self.socketPath = socketPath
        self.connection = UnixSocketConnection(socketPath: socketPath)
    }

    public func connect() async throws {
        try await connection.connect()
    }

    public func disconnect() async {
        await connection.disconnect()
    }

    public func isConnected() async -> Bool {
        await connection.isConnected
    }

    public func notifications() async -> AsyncStream<IPCNotification> {
        await connection.notifications()
    }

    public func ping() async throws -> DaemonPingResult {
        try await connection.call(
            method: "system.ping",
            params: Optional<EmptyParams>.none,
            as: DaemonPingResult.self
        )
    }

    public func shutdownDaemon() async throws -> ShutdownResult {
        try await connection.call(
            method: "system.shutdown",
            params: Optional<EmptyParams>.none,
            timeoutSeconds: 3.0,
            as: ShutdownResult.self
        )
    }

    public func getBackupConfig() async throws -> BackupConfig {
        try await connection.call(
            method: "backup.config.get",
            params: Optional<EmptyParams>.none,
            as: BackupConfig.self
        )
    }

    public func listDevices() async throws -> DeviceListResult {
        try await connection.call(
            method: "device.list",
            params: Optional<EmptyParams>.none,
            as: DeviceListResult.self
        )
    }

    public func deviceOverview(udid: String? = nil) async throws -> DeviceOverview {
        try await connection.call(
            method: "device.overview",
            params: OverviewParams(udid: udid),
            as: DeviceOverview.self
        )
    }

    public func setDemoMode(enabled: Bool) async throws -> SetDemoModeResult {
        try await connection.call(
            method: "device.set_demo_mode",
            params: SetDemoModeParams(enabled: enabled),
            as: SetDemoModeResult.self
        )
    }

    // MARK: - Step 4: Apps

    public func listApps(udid: String? = nil) async throws -> AppsListResult {
        try await connection.call(
            method: "apps.list",
            params: OverviewParams(udid: udid),
            as: AppsListResult.self
        )
    }

    public func fetchAppIcon(bundleID: String, udid: String? = nil) async throws -> AppIconResult {
        try await connection.call(
            method: "apps.icon",
            params: AppIconParams(udid: udid, bundleID: bundleID),
            as: AppIconResult.self
        )
    }

    public func indexDeviceMedia(udid: String? = nil, forceRefresh: Bool = false) async throws -> DeviceMediaIndexResult {
        try await connection.call(
            method: "media.index",
            params: MediaIndexParams(udid: udid, forceRefresh: forceRefresh),
            timeoutSeconds: 30.0,
            as: DeviceMediaIndexResult.self
        )
    }

    public func fetchMediaThumbnail(remotePath: String, udid: String? = nil) async throws -> MediaThumbnailResult {
        try await connection.call(
            method: "media.thumbnail",
            params: MediaThumbnailParams(udid: udid, remotePath: remotePath),
            timeoutSeconds: 20.0,
            as: MediaThumbnailResult.self
        )
    }

    public func exportDeviceMedia(remotePaths: [String], destDir: String? = nil, udid: String? = nil) async throws -> MediaExportResult {
        try await connection.call(
            method: "media.export",
            params: MediaExportParams(udid: udid, remotePaths: remotePaths, destDir: destDir),
            timeoutSeconds: 120.0,
            as: MediaExportResult.self
        )
    }

    public func uninstallApp(bundleID: String, udid: String? = nil) async throws -> UninstallAppResult {
        try await connection.call(
            method: "apps.uninstall",
            params: UninstallAppParams(udid: udid, bundleID: bundleID),
            as: UninstallAppResult.self
        )
    }

    // MARK: - Step 5: Home Screen

    public func getHomeScreenLayout(udid: String? = nil, forceRefresh: Bool = false) async throws -> HomeScreenLayout {
        try await connection.call(
            method: "homescreen.get",
            params: HomeScreenGetParams(udid: udid, forceRefresh: forceRefresh),
            as: HomeScreenLayout.self
        )
    }

    public func organizeHomeScreen(
        udid: String? = nil,
        mode: String = "category",
        customLayout: HomeScreenLayout? = nil,
        label: String? = nil
    ) async throws -> HomeScreenOrganizeResult {
        try await connection.call(
            method: "homescreen.organize",
            params: HomeScreenOrganizeParams(udid: udid, mode: mode, customLayout: customLayout, label: label),
            as: HomeScreenOrganizeResult.self
        )
    }

    public func listHomeScreenSnapshots(udid: String? = nil) async throws -> HomeScreenSnapshotsResult {
        try await connection.call(
            method: "homescreen.snapshots",
            params: OverviewParams(udid: udid),
            as: HomeScreenSnapshotsResult.self
        )
    }

    public func rollbackHomeScreen(snapshotID: String, udid: String? = nil) async throws -> HomeScreenLayout {
        try await connection.call(
            method: "homescreen.rollback",
            params: HomeScreenRollbackParams(udid: udid, snapshotID: snapshotID),
            as: HomeScreenLayout.self
        )
    }

    public func applyHomeScreenLayout(_ layout: HomeScreenLayout, udid: String? = nil) async throws -> HomeScreenApplyResult {
        try await connection.call(
            method: "homescreen.apply",
            params: HomeScreenApplyParams(udid: udid, layout: layout),
            timeoutSeconds: 20.0,
            as: HomeScreenApplyResult.self
        )
    }

    public func fetchHomeScreenWallpaper(udid: String? = nil, forceRefresh: Bool = false) async throws -> HomeScreenWallpaperResult {
        try await connection.call(
            method: "homescreen.wallpaper",
            params: HomeScreenGetParams(udid: udid, forceRefresh: forceRefresh),
            timeoutSeconds: 14.0,
            as: HomeScreenWallpaperResult.self
        )
    }

    public func uploadAFCFile(localPath: String, remoteDir: String = "/Downloads", udid: String? = nil) async throws -> FileUploadResult {
        try await connection.call(
            method: "files.upload",
            params: FileUploadParams(udid: udid, localPath: localPath, remoteDir: remoteDir),
            timeoutSeconds: 120.0,
            as: FileUploadResult.self
        )
    }

    public func uploadAppSharedFile(bundleID: String, localPath: String, udid: String? = nil) async throws -> FileUploadResult {
        try await connection.call(
            method: "apps.shared_file_upload",
            params: SharedFileUploadParams(udid: udid, bundleID: bundleID, localPath: localPath),
            timeoutSeconds: 120.0,
            as: FileUploadResult.self
        )
    }

    public func listConfigurationProfiles(udid: String? = nil) async throws -> ProfilesListResult {
        try await connection.call(
            method: "profiles.list",
            params: OverviewParams(udid: udid),
            timeoutSeconds: 12.0,
            as: ProfilesListResult.self
        )
    }

    public func removeConfigurationProfile(identifier: String, uuid: String? = nil, udid: String? = nil) async throws -> ProfileRemoveResult {
        try await connection.call(
            method: "profiles.remove",
            params: ProfileRemoveParams(udid: udid, identifier: identifier, uuid: uuid),
            timeoutSeconds: 15.0,
            as: ProfileRemoveResult.self
        )
    }

    public func setWifiSync(enabled: Bool, udid: String? = nil) async throws -> WifiSyncResult {
        try await connection.call(
            method: "device.set_wifi_sync",
            params: WifiSyncParams(udid: udid, enabled: enabled),
            timeoutSeconds: 10.0,
            as: WifiSyncResult.self
        )
    }

    public func restartDevice(udid: String? = nil) async throws -> DeviceRestartResult {
        try await connection.call(
            method: "device.restart",
            params: OverviewParams(udid: udid),
            timeoutSeconds: 10.0,
            as: DeviceRestartResult.self
        )
    }

    public func installLocalIPA(localPath: String, udid: String? = nil) async throws -> IPAInstallResult {
        try await connection.call(
            method: "apps.install_ipa",
            params: IPAInstallParams(udid: udid, localPath: localPath),
            timeoutSeconds: 120.0,
            as: IPAInstallResult.self
        )
    }

    public func listCrashReports(udid: String? = nil) async throws -> CrashReportsResult {
        try await connection.call(
            method: "diagnostics.crashes",
            params: OverviewParams(udid: udid),
            timeoutSeconds: 15.0,
            as: CrashReportsResult.self
        )
    }

    public func exportCrashReport(remotePath: String, destDir: String? = nil, udid: String? = nil) async throws -> CrashExportResult {
        try await connection.call(
            method: "diagnostics.crash_export",
            params: CrashExportParams(udid: udid, remotePath: remotePath, destDir: destDir),
            timeoutSeconds: 20.0,
            as: CrashExportResult.self
        )
    }

    public func startSyslogStream(udid: String? = nil) async throws -> SyslogToggleResult {
        try await connection.call(
            method: "diagnostics.syslog_start",
            params: OverviewParams(udid: udid),
            timeoutSeconds: 8.0,
            as: SyslogToggleResult.self
        )
    }

    public func stopSyslogStream() async throws -> SyslogToggleResult {
        try await connection.call(
            method: "diagnostics.syslog_stop",
            params: Optional<EmptyParams>.none,
            timeoutSeconds: 5.0,
            as: SyslogToggleResult.self
        )
    }

    // MARK: - Step 6: Files & Backup

    public func listFiles(path: String = "/", udid: String? = nil) async throws -> FilesListResult {
        try await connection.call(
            method: "files.list",
            params: FilesListParams(udid: udid, path: path),
            as: FilesListResult.self
        )
    }

    public func listBackups() async throws -> BackupListResult {
        try await connection.call(
            method: "backup.list",
            params: Optional<EmptyParams>.none,
            as: BackupListResult.self
        )
    }

    public func saveBackupConfig(_ config: BackupConfig) async throws -> BackupConfig {
        try await connection.call(
            method: "backup.config.set",
            params: config,
            as: BackupConfig.self
        )
    }

    public func runBackup(udid: String? = nil, deviceName: String? = nil) async throws -> BackupRecord {
        try await connection.call(
            method: "backup.run",
            params: BackupRunParams(udid: udid, deviceName: deviceName),
            as: BackupRecord.self
        )
    }

    public func deleteBackup(backupID: String) async throws -> BackupDeleteResult {
        try await connection.call(
            method: "backup.delete",
            params: BackupDeleteParams(backupID: backupID),
            as: BackupDeleteResult.self
        )
    }

    public func fetchAppSharedFiles(udid: String? = nil, bundleID: String) async throws -> FilesListResult {
        try await connection.call(
            method: "apps.shared_files",
            params: AppIconParams(udid: udid, bundleID: bundleID),
            as: FilesListResult.self
        )
    }

    public func exportAppSharedFile(udid: String? = nil, bundleID: String, remotePath: String, destDir: String? = nil) async throws -> SharedFileExportResult {
        try await connection.call(
            method: "apps.shared_file_export",
            params: SharedFileOpParams(udid: udid, bundleID: bundleID, remotePath: remotePath, destDir: destDir),
            timeoutSeconds: 30.0,
            as: SharedFileExportResult.self
        )
    }

    public func deleteAppSharedFile(udid: String? = nil, bundleID: String, remotePath: String) async throws -> SharedFileDeleteResult {
        try await connection.call(
            method: "apps.shared_file_delete",
            params: SharedFileOpParams(udid: udid, bundleID: bundleID, remotePath: remotePath, destDir: nil),
            timeoutSeconds: 15.0,
            as: SharedFileDeleteResult.self
        )
    }

    public func scanCleanables(udid: String? = nil) async throws -> CleanupScanResult {
        try await connection.call(
            method: "cleanup.scan",
            params: OverviewParams(udid: udid),
            as: CleanupScanResult.self
        )
    }

    public func executeCleanup(_ request: CleanupExecuteRequest) async throws -> CleanupExecuteResult {
        try await connection.call(
            method: "cleanup.execute",
            params: request,
            as: CleanupExecuteResult.self
        )
    }

    // MARK: - Lifecycle History & Resumable Queue

    public func historySummary(udid: String? = nil) async throws -> DeviceHistorySummary {
        try await connection.call(
            method: "history.summary",
            params: OverviewParams(udid: udid),
            as: DeviceHistorySummary.self
        )
    }

    public func recordHistory(
        udid: String,
        name: String,
        modelName: String,
        isDemo: Bool,
        snapshot: DeviceHealthSnapshot
    ) async throws -> DeviceHistorySummary {
        try await connection.call(
            method: "history.record",
            params: HistoryRecordParams(
                udid: udid,
                name: name,
                modelName: modelName,
                isDemo: isDemo,
                snapshot: snapshot
            ),
            as: DeviceHistorySummary.self
        )
    }

    public func rememberedDevices() async throws -> RememberedDevicesResult {
        try await connection.call(
            method: "history.devices",
            params: Optional<EmptyParams>.none,
            as: RememberedDevicesResult.self
        )
    }

    public func pendingResumeTasks(udid: String? = nil) async throws -> PendingQueueResult {
        try await connection.call(
            method: "queue.pending",
            params: OverviewParams(udid: udid),
            as: PendingQueueResult.self
        )
    }

    public func savePendingResumeTask(_ task: PendingResumeTask) async throws -> PendingResumeTask {
        try await connection.call(
            method: "queue.save",
            params: task,
            as: PendingResumeTask.self
        )
    }

    public func clearPendingResumeTask(taskID: String) async throws -> ClearQueueResult {
        try await connection.call(
            method: "queue.clear",
            params: ClearQueueParams(taskID: taskID),
            as: ClearQueueResult.self
        )
    }

    public func startDemoJob(steps: Int = 5, intervalMS: Int = 120) async throws -> JobStartResult {
        try await connection.call(
            method: "system.demo_job",
            params: DemoJobParams(steps: steps, intervalMS: intervalMS),
            as: JobStartResult.self
        )
    }

    public func cancelJob(jobID: String) async throws -> CancelJobResult {
        try await connection.call(
            method: "job.cancel",
            params: CancelJobParams(jobID: jobID),
            as: CancelJobResult.self
        )
    }

    public func callRawUnknownForTest(method: String) async throws -> DaemonPingResult {
        try await connection.call(
            method: method,
            params: Optional<EmptyParams>.none,
            as: DaemonPingResult.self
        )
    }
}
