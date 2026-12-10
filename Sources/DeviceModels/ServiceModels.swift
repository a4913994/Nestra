import Foundation

public struct InstalledApp: Codable, Sendable, Equatable, Identifiable {
    public var id: String { bundleID }
    public let bundleID: String
    public let name: String
    public let version: String
    public let category: String
    public let staticDiskBytes: Int64
    public let dynamicDiskBytes: Int64
    public let totalDiskBytes: Int64
    public let daysSinceLastOpened: Int?
    public let appStoreDelisted: Bool
    public let staleUpdateOverYear: Bool
    public let cleanupReason: String
    public let priorityScore: Int
    public let evidence: [EvidenceItem]

    enum CodingKeys: String, CodingKey {
        case bundleID = "bundle_id"
        case name, version, category
        case staticDiskBytes = "static_disk_bytes"
        case dynamicDiskBytes = "dynamic_disk_bytes"
        case totalDiskBytes = "total_disk_bytes"
        case daysSinceLastOpened = "days_since_last_opened"
        case appStoreDelisted = "app_store_delisted"
        case staleUpdateOverYear = "stale_update_over_year"
        case cleanupReason = "cleanup_reason"
        case priorityScore = "priority_score"
        case evidence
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
