import Foundation

public struct InstalledApp: Codable, Sendable, Equatable, Identifiable {
    public var id: String { bundleID }
    public let bundleID: String
    public let name: String
    public let version: String
    public let buildVersion: String
    public let minimumOSVersion: String
    public let builtWithSDK: String
    public let signerIdentity: String
    public let isDemotedApp: Bool
    public let hasICloudSync: Bool
    public let groupContainerCount: Int
    public let category: String
    public let staticDiskBytes: Int64
    public let dynamicDiskBytes: Int64
    public let totalDiskBytes: Int64
    public let daysSinceLastOpened: Int?
    public let appStoreDelisted: Bool
    public let staleUpdateOverYear: Bool
    public let fileSharingEnabled: Bool
    public let cleanupReason: String
    public let priorityScore: Int
    public let evidence: [EvidenceItem]

    enum CodingKeys: String, CodingKey {
        case bundleID = "bundle_id"
        case name, version, category
        case buildVersion = "build_version"
        case minimumOSVersion = "minimum_os_version"
        case builtWithSDK = "built_with_sdk"
        case signerIdentity = "signer_identity"
        case isDemotedApp = "is_demoted_app"
        case hasICloudSync = "has_icloud_sync"
        case groupContainerCount = "group_container_count"
        case staticDiskBytes = "static_disk_bytes"
        case dynamicDiskBytes = "dynamic_disk_bytes"
        case totalDiskBytes = "total_disk_bytes"
        case daysSinceLastOpened = "days_since_last_opened"
        case appStoreDelisted = "app_store_delisted"
        case staleUpdateOverYear = "stale_update_over_year"
        case fileSharingEnabled = "file_sharing_enabled"
        case cleanupReason = "cleanup_reason"
        case priorityScore = "priority_score"
        case evidence
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        bundleID = try c.decode(String.self, forKey: .bundleID)
        name = try c.decode(String.self, forKey: .name)
        version = try c.decodeIfPresent(String.self, forKey: .version) ?? ""
        buildVersion = try c.decodeIfPresent(String.self, forKey: .buildVersion) ?? ""
        minimumOSVersion = try c.decodeIfPresent(String.self, forKey: .minimumOSVersion) ?? ""
        builtWithSDK = try c.decodeIfPresent(String.self, forKey: .builtWithSDK) ?? ""
        signerIdentity = try c.decodeIfPresent(String.self, forKey: .signerIdentity) ?? ""
        isDemotedApp = try c.decodeIfPresent(Bool.self, forKey: .isDemotedApp) ?? false
        hasICloudSync = try c.decodeIfPresent(Bool.self, forKey: .hasICloudSync) ?? false
        groupContainerCount = try c.decodeIfPresent(Int.self, forKey: .groupContainerCount) ?? 0
        category = try c.decodeIfPresent(String.self, forKey: .category) ?? "实用工具"
        staticDiskBytes = try c.decodeIfPresent(Int64.self, forKey: .staticDiskBytes) ?? 0
        dynamicDiskBytes = try c.decodeIfPresent(Int64.self, forKey: .dynamicDiskBytes) ?? 0
        totalDiskBytes = try c.decodeIfPresent(Int64.self, forKey: .totalDiskBytes) ?? 0
        daysSinceLastOpened = try c.decodeIfPresent(Int.self, forKey: .daysSinceLastOpened)
        appStoreDelisted = try c.decodeIfPresent(Bool.self, forKey: .appStoreDelisted) ?? false
        staleUpdateOverYear = try c.decodeIfPresent(Bool.self, forKey: .staleUpdateOverYear) ?? false
        fileSharingEnabled = try c.decodeIfPresent(Bool.self, forKey: .fileSharingEnabled) ?? false
        cleanupReason = try c.decodeIfPresent(String.self, forKey: .cleanupReason) ?? ""
        priorityScore = try c.decodeIfPresent(Int.self, forKey: .priorityScore) ?? 0
        evidence = try c.decodeIfPresent([EvidenceItem].self, forKey: .evidence) ?? []
    }
}

public struct AppsListResult: Codable, Sendable, Equatable {
    public let apps: [InstalledApp]
}

public struct AppsProgressEvent: Codable, Sendable, Equatable {
    public let udid: String
    public let apps: [InstalledApp]
    public let scannedCount: Int
    public let totalCount: Int
    public let done: Bool

    enum CodingKeys: String, CodingKey {
        case udid, apps, done
        case scannedCount = "scanned_count"
        case totalCount = "total_count"
    }
}

public struct UninstallAppResult: Codable, Sendable, Equatable {
    public let bundleID: String
    public let removed: Bool

    enum CodingKeys: String, CodingKey {
        case bundleID = "bundle_id"
        case removed
    }
}

public struct HomeScreenNode: Codable, Sendable, Equatable {
    public let type: String
    public let bundleID: String?
    public let displayName: String
    public let category: String?
    public let children: [HomeScreenNode]?

    public init(
        type: String,
        bundleID: String? = nil,
        displayName: String,
        category: String? = nil,
        children: [HomeScreenNode]? = nil
    ) {
        self.type = type
        self.bundleID = bundleID
        self.displayName = displayName
        self.category = category
        self.children = children
    }

    enum CodingKeys: String, CodingKey {
        case type
        case bundleID = "bundle_id"
        case displayName = "display_name"
        case category
        case children
    }
}

public struct HomeScreenLayout: Codable, Sendable, Equatable {
    public let udid: String
    public let dock: [HomeScreenNode]
    public let pages: [[HomeScreenNode]]
    public let updatedAt: String

    public init(
        udid: String,
        dock: [HomeScreenNode],
        pages: [[HomeScreenNode]],
        updatedAt: String = ISO8601DateFormatter().string(from: Date())
    ) {
        self.udid = udid
        self.dock = dock
        self.pages = pages
        self.updatedAt = updatedAt
    }

    enum CodingKeys: String, CodingKey {
        case udid, dock, pages
        case updatedAt = "updated_at"
    }
}

public struct HomeScreenSnapshot: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let label: String
    public let createdAt: String
    public let layout: HomeScreenLayout

    enum CodingKeys: String, CodingKey {
        case id, label, layout
        case createdAt = "created_at"
    }
}

public struct HomeScreenOrganizeResult: Codable, Sendable, Equatable {
    public let layout: HomeScreenLayout
    public let snapshot: HomeScreenSnapshot
}

public struct HomeScreenApplyResult: Codable, Sendable, Equatable {
    public let applied: Bool
    public let layout: HomeScreenLayout
    public let backupSnapshot: HomeScreenSnapshot?
    public let note: String

    enum CodingKeys: String, CodingKey {
        case applied, layout, note
        case backupSnapshot = "backup_snapshot"
    }
}

public struct HomeScreenWallpaperResult: Codable, Sendable, Equatable {
    public let udid: String
    public let localPath: String
    public let byteSize: Int64
    public let cached: Bool

    enum CodingKeys: String, CodingKey {
        case udid, cached
        case localPath = "local_path"
        case byteSize = "byte_size"
    }
}

public struct FileUploadResult: Codable, Sendable, Equatable {
    public let localPath: String
    public let remotePath: String
    public let byteSize: Int64
    public let sha256: String

    enum CodingKeys: String, CodingKey {
        case sha256
        case localPath = "local_path"
        case remotePath = "remote_path"
        case byteSize = "byte_size"
    }
}

public struct ConfigurationProfile: Codable, Sendable, Equatable, Identifiable {
    public var id: String { identifier.isEmpty ? uuid : identifier }
    public let uuid: String
    public let identifier: String
    public let displayName: String
    public let organization: String?
    public let description: String?
    public let isManaged: Bool
    public let isEncrypted: Bool
    public let version: Int

    enum CodingKeys: String, CodingKey {
        case uuid, identifier, organization, description, version
        case displayName = "display_name"
        case isManaged = "is_managed"
        case isEncrypted = "is_encrypted"
    }
}

public struct ProfilesListResult: Codable, Sendable, Equatable {
    public let profiles: [ConfigurationProfile]
}

public struct ProfileRemoveResult: Codable, Sendable, Equatable {
    public let removed: Bool
    public let identifier: String
}

public struct WifiSyncResult: Codable, Sendable, Equatable {
    public let wifiSyncEnabled: Bool

    enum CodingKeys: String, CodingKey {
        case wifiSyncEnabled = "wifi_sync_enabled"
    }
}

public struct DeviceRestartResult: Codable, Sendable, Equatable {
    public let restarting: Bool
}

public struct CrashReportEntry: Codable, Sendable, Equatable, Identifiable {
    public var id: String { path }
    public let path: String
    public let filename: String
    public let processName: String
    public let kind: String
    public let byteSize: Int64
    public let modifiedAt: String

    enum CodingKeys: String, CodingKey {
        case path, filename, kind
        case processName = "process_name"
        case byteSize = "byte_size"
        case modifiedAt = "modified_at"
    }
}

public struct CrashSummaryGroup: Codable, Sendable, Equatable, Identifiable {
    public var id: String { processName }
    public let processName: String
    public let kind: String
    public let count: Int
    public let totalBytes: Int64
    public let latestAt: String

    enum CodingKeys: String, CodingKey {
        case kind, count
        case processName = "process_name"
        case totalBytes = "total_bytes"
        case latestAt = "latest_at"
    }
}

public struct CrashReportsResult: Codable, Sendable, Equatable {
    public let entries: [CrashReportEntry]
    public let groups: [CrashSummaryGroup]
    public let totalCount: Int
    public let totalBytes: Int64

    enum CodingKeys: String, CodingKey {
        case entries, groups
        case totalCount = "total_count"
        case totalBytes = "total_bytes"
    }
}

public struct CrashExportResult: Codable, Sendable, Equatable {
    public let remotePath: String
    public let localPath: String
    public let byteSize: Int64

    enum CodingKeys: String, CodingKey {
        case remotePath = "remote_path"
        case localPath = "local_path"
        case byteSize = "byte_size"
    }
}

public struct SyslogLineEvent: Codable, Sendable, Equatable, Identifiable {
    public var id: String { "\(ts)-\(line.hashValue)" }
    public let udid: String
    public let line: String
    public let ts: String
}

public struct SyslogToggleResult: Codable, Sendable, Equatable {
    public let streaming: Bool
}

public struct IPAInstallResult: Codable, Sendable, Equatable {
    public let installed: Bool
    public let packageName: String
    public let note: String

    enum CodingKeys: String, CodingKey {
        case installed, note
        case packageName = "package_name"
    }
}

public struct HomeScreenSnapshotsResult: Codable, Sendable, Equatable {
    public let snapshots: [HomeScreenSnapshot]
}

public struct DeviceFileEntry: Codable, Sendable, Equatable {
    public let path: String
    public let name: String
    public let isDirectory: Bool
    public let byteSize: Int64
    public let modifiedAt: String
    public let domain: String

    enum CodingKeys: String, CodingKey {
        case path, name, domain
        case isDirectory = "is_directory"
        case byteSize = "byte_size"
        case modifiedAt = "modified_at"
    }
}

public struct FilesListResult: Codable, Sendable, Equatable {
    public let path: String
    public let entries: [DeviceFileEntry]
}

public struct BackupConfig: Codable, Sendable, Equatable {
    public let destinationPath: String
    public let encrypted: Bool
    public let autoOnPlugIn: Bool

    enum CodingKeys: String, CodingKey {
        case destinationPath = "destination_path"
        case encrypted
        case autoOnPlugIn = "auto_on_plug_in"
    }

    public init(destinationPath: String, encrypted: Bool, autoOnPlugIn: Bool) {
        self.destinationPath = destinationPath
        self.encrypted = encrypted
        self.autoOnPlugIn = autoOnPlugIn
    }
}

public struct BackupRecord: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let udid: String
    public let deviceName: String
    public let destinationPath: String
    public let encrypted: Bool
    public let incremental: Bool
    public let totalBytes: Int64
    public let createdAt: String
    public let evidence: [EvidenceItem]

    enum CodingKeys: String, CodingKey {
        case id, udid, encrypted, incremental, evidence
        case deviceName = "device_name"
        case destinationPath = "destination_path"
        case totalBytes = "total_bytes"
        case createdAt = "created_at"
    }
}

public struct BackupListResult: Codable, Sendable, Equatable {
    public let config: BackupConfig
    public let backups: [BackupRecord]
}

public struct AppIconResult: Codable, Sendable, Equatable {
    public let bundleID: String
    public let iconPath: String
    public let cached: Bool

    enum CodingKeys: String, CodingKey {
        case bundleID = "bundle_id"
        case iconPath = "icon_path"
        case cached
    }
}

public struct DeviceMediaItem: Codable, Sendable, Equatable, Identifiable {
    public var id: String { path }
    public let path: String
    public let filename: String
    public let folder: String
    public let kind: String // "photo" | "video"
    public let byteSize: Int64
    public let modifiedAt: String
    public let isLargeVideo: Bool

    enum CodingKeys: String, CodingKey {
        case path, filename, folder, kind
        case byteSize = "byte_size"
        case modifiedAt = "modified_at"
        case isLargeVideo = "is_large_video"
    }

    public init(
        path: String,
        filename: String,
        folder: String,
        kind: String,
        byteSize: Int64,
        modifiedAt: String,
        isLargeVideo: Bool
    ) {
        self.path = path
        self.filename = filename
        self.folder = folder
        self.kind = kind
        self.byteSize = byteSize
        self.modifiedAt = modifiedAt
        self.isLargeVideo = isLargeVideo
    }
}

public struct DeviceMediaIndexResult: Codable, Sendable, Equatable {
    public let udid: String
    public let items: [DeviceMediaItem]
    public let totalBytes: Int64
    public let photoCount: Int
    public let photoBytes: Int64
    public let videoCount: Int
    public let videoBytes: Int64
    public let largeVideoCount: Int
    public let largeVideoBytes: Int64
    public let indexedAt: String

    enum CodingKeys: String, CodingKey {
        case udid, items
        case totalBytes = "total_bytes"
        case photoCount = "photo_count"
        case photoBytes = "photo_bytes"
        case videoCount = "video_count"
        case videoBytes = "video_bytes"
        case largeVideoCount = "large_video_count"
        case largeVideoBytes = "large_video_bytes"
        case indexedAt = "indexed_at"
    }

    public init(
        udid: String,
        items: [DeviceMediaItem],
        totalBytes: Int64,
        photoCount: Int,
        photoBytes: Int64,
        videoCount: Int,
        videoBytes: Int64,
        largeVideoCount: Int,
        largeVideoBytes: Int64,
        indexedAt: String
    ) {
        self.udid = udid
        self.items = items
        self.totalBytes = totalBytes
        self.photoCount = photoCount
        self.photoBytes = photoBytes
        self.videoCount = videoCount
        self.videoBytes = videoBytes
        self.largeVideoCount = largeVideoCount
        self.largeVideoBytes = largeVideoBytes
        self.indexedAt = indexedAt
    }
}

public struct MediaThumbnailResult: Codable, Sendable, Equatable {
    public let remotePath: String
    public let localPath: String
    public let cached: Bool

    enum CodingKeys: String, CodingKey {
        case remotePath = "remote_path"
        case localPath = "local_path"
        case cached
    }
}

public struct MediaExportReceipt: Codable, Sendable, Equatable {
    public let remotePath: String
    public let localPath: String
    public let byteSize: Int64
    public let sha256: String

    enum CodingKeys: String, CodingKey {
        case remotePath = "remote_path"
        case localPath = "local_path"
        case byteSize = "byte_size"
        case sha256
    }
}

public struct MediaExportResult: Codable, Sendable, Equatable {
    public let exported: [MediaExportReceipt]
    public let totalBytes: Int64
    public let destinationDir: String

    enum CodingKeys: String, CodingKey {
        case exported
        case totalBytes = "total_bytes"
        case destinationDir = "destination_dir"
    }
}

public struct CleanableItem: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let scope: String       // "iphone" | "mac"
    public let category: String    // "crash_logs" | "afc_residue" | "house_arrest" | "mac_ios_backup" | "mac_ipsw" | "mac_xcode" | "mac_caches"
    public let title: String
    public let detail: String
    public let path: String
    public let bundleID: String?
    public let byteSize: Int64
    public let itemCount: Int
    public let reversible: Bool
    public let recommended: Bool

    enum CodingKeys: String, CodingKey {
        case id, scope, category, title, detail, path
        case bundleID = "bundle_id"
        case byteSize = "byte_size"
        case itemCount = "item_count"
        case reversible, recommended
    }
}

public struct CleanupScanResult: Codable, Sendable, Equatable {
    public let udid: String
    public let scannedAt: String
    public let phoneItems: [CleanableItem]
    public let macItems: [CleanableItem]
    public let phoneTotalBytes: Int64
    public let macTotalBytes: Int64

    enum CodingKeys: String, CodingKey {
        case udid
        case scannedAt = "scanned_at"
        case phoneItems = "phone_items"
        case macItems = "mac_items"
        case phoneTotalBytes = "phone_total_bytes"
        case macTotalBytes = "mac_total_bytes"
    }
}

public struct CleanupExecuteRequest: Codable, Sendable, Equatable {
    public let udid: String?
    public let dryRun: Bool
    public let items: [CleanableItem]

    enum CodingKeys: String, CodingKey {
        case udid
        case dryRun = "dry_run"
        case items
    }

    public init(udid: String?, dryRun: Bool, items: [CleanableItem]) {
        self.udid = udid
        self.dryRun = dryRun
        self.items = items
    }
}

public struct CleanupReceipt: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let path: String
    public let scope: String
    public let freedBytes: Int64
    public let status: String
    public let message: String?

    enum CodingKeys: String, CodingKey {
        case id, path, scope
        case freedBytes = "freed_bytes"
        case status, message
    }
}

public struct CleanupExecuteResult: Codable, Sendable, Equatable {
    public let dryRun: Bool
    public let freedBytes: Int64
    public let deletedCount: Int
    public let skippedCount: Int
    public let receipts: [CleanupReceipt]
    public let completedAt: String

    enum CodingKeys: String, CodingKey {
        case dryRun = "dry_run"
        case freedBytes = "freed_bytes"
        case deletedCount = "deleted_count"
        case skippedCount = "skipped_count"
        case receipts
        case completedAt = "completed_at"
    }
}

public struct SharedFileExportResult: Codable, Sendable, Equatable {
    public let bundleID: String
    public let remotePath: String
    public let localPath: String
    public let byteSize: Int64
    public let sha256: String

    enum CodingKeys: String, CodingKey {
        case bundleID = "bundle_id"
        case remotePath = "remote_path"
        case localPath = "local_path"
        case byteSize = "byte_size"
        case sha256
    }
}

public struct SharedFileDeleteResult: Codable, Sendable, Equatable {
    public let bundleID: String
    public let remotePath: String
    public let deleted: Bool
    public let freedBytes: Int64

    enum CodingKeys: String, CodingKey {
        case bundleID = "bundle_id"
        case remotePath = "remote_path"
        case deleted
        case freedBytes = "freed_bytes"
    }
}

public struct BackupDeleteResult: Codable, Sendable, Equatable {
    public let backupID: String
    public let deleted: Bool

    enum CodingKeys: String, CodingKey {
        case backupID = "backup_id"
        case deleted
    }
}
