import Foundation

/// Full-lifecycle connection handshake state machine (Stage 0 -> Stage 1).
public enum DeviceHandshakePhase: String, Codable, Sendable, Equatable {
    case welcomePledge        // First-ever launch: 10s local privacy & safe-delete contract
    case waitingForCable      // Live usbmuxd radar waiting for USB/Wi-Fi attachment
    case detectedLocked       // USB device attached, waiting for user to unlock iPhone
    case detectedUntrusted    // Unlocked, waiting for user to tap "Trust This Computer"
    case ready                // Authenticated & telemetry loaded (or explicit Sandbox Preview)
}

public enum AppAppearanceMode: String, CaseIterable, Codable, Sendable {
    case darkGlass = "石墨暗玻璃"
    case lightGlass = "雾白浅玻璃"
    case system = "跟随系统"
}

/// Three-stage safe cleanup transaction progress (Stage 1 execution closure).
public enum TransactionStage: String, Sendable, Equatable {
    case idle
    case exportingOriginals
    case verifyingChecksums
    case awaitingDeleteConfirm
    case completed
    case failed
}

public struct CleanupMissionItem: Identifiable, Sendable, Equatable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let symbol: String
    public let reclaimableBytes: Int64
    public let itemCount: Int
    public let requiresExportFirst: Bool
    public var isSelected: Bool

    public init(
        id: String,
        title: String,
        subtitle: String,
        symbol: String,
        reclaimableBytes: Int64,
        itemCount: Int,
        requiresExportFirst: Bool,
        isSelected: Bool
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.symbol = symbol
        self.reclaimableBytes = reclaimableBytes
        self.itemCount = itemCount
        self.requiresExportFirst = requiresExportFirst
        self.isSelected = isSelected
    }
}

public struct DeviceHealthSnapshot: Codable, Sendable, Equatable, Identifiable {
    public var id: String { timestamp }
    public let timestamp: String
    public let usedBytes: Int64
    public let availableBytes: Int64
    public let batteryHealthPct: Int
    public let batteryCycleCount: Int
    public let reclaimedBytes: Int64
    public let archivedPhotoCount: Int

    enum CodingKeys: String, CodingKey {
        case timestamp
        case usedBytes = "used_bytes"
        case availableBytes = "available_bytes"
        case batteryHealthPct = "battery_health_pct"
        case batteryCycleCount = "battery_cycle_count"
        case reclaimedBytes = "reclaimed_bytes"
        case archivedPhotoCount = "archived_photo_count"
    }

    public init(
        timestamp: String = ISO8601DateFormatter().string(from: Date()),
        usedBytes: Int64,
        availableBytes: Int64,
        batteryHealthPct: Int,
        batteryCycleCount: Int,
        reclaimedBytes: Int64,
        archivedPhotoCount: Int
    ) {
        self.timestamp = timestamp
        self.usedBytes = usedBytes
        self.availableBytes = availableBytes
        self.batteryHealthPct = batteryHealthPct
        self.batteryCycleCount = batteryCycleCount
        self.reclaimedBytes = reclaimedBytes
        self.archivedPhotoCount = archivedPhotoCount
    }
}

public struct RememberedDevice: Codable, Sendable, Equatable, Identifiable {
    public var id: String { udid }
    public let udid: String
    public let name: String
    public let modelName: String
    public let lastSeenAt: String
    public let totalReclaimedBytes: Int64
    public let totalArchivedPhotos: Int
    public let isDemo: Bool

    enum CodingKeys: String, CodingKey {
        case udid, name
        case modelName = "model_name"
        case lastSeenAt = "last_seen_at"
        case totalReclaimedBytes = "total_reclaimed_bytes"
        case totalArchivedPhotos = "total_archived_photos"
        case isDemo = "is_demo"
    }
}

public struct RememberedDevicesResult: Codable, Sendable, Equatable {
    public let devices: [RememberedDevice]
}

public struct DeviceHistorySummary: Codable, Sendable, Equatable {
    public let udid: String
    public let totalReclaimedBytes: Int64
    public let totalArchivedPhotos: Int
    public let sessionCount: Int
    public let snapshots: [DeviceHealthSnapshot]

    enum CodingKeys: String, CodingKey {
        case udid, snapshots
        case totalReclaimedBytes = "total_reclaimed_bytes"
        case totalArchivedPhotos = "total_archived_photos"
        case sessionCount = "session_count"
    }
}

public struct PendingResumeTask: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let udid: String
    public let kind: String
    public let totalItems: Int
    public let remainingItems: Int
    public let targetDirectory: String
    public let reason: String
    public let updatedAt: String

    enum CodingKeys: String, CodingKey {
        case id, udid, kind, reason
        case totalItems = "total_items"
        case remainingItems = "remaining_items"
        case targetDirectory = "target_directory"
        case updatedAt = "updated_at"
    }

    public init(
        id: String = "",
        udid: String,
        kind: String,
        totalItems: Int,
        remainingItems: Int,
        targetDirectory: String,
        reason: String,
        updatedAt: String = ""
    ) {
        self.id = id
        self.udid = udid
        self.kind = kind
        self.totalItems = totalItems
        self.remainingItems = remainingItems
        self.targetDirectory = targetDirectory
        self.reason = reason
        self.updatedAt = updatedAt
    }
}

public struct PendingQueueResult: Codable, Sendable, Equatable {
    public let tasks: [PendingResumeTask]
}

public struct ClearQueueResult: Codable, Sendable, Equatable {
    public let taskID: String
    public let cleared: Bool

    enum CodingKeys: String, CodingKey {
        case taskID = "task_id"
        case cleared
    }
}

/// Checks whether a target archive/backup path lives on an unmounted external `/Volumes/<Name>` disk.
public enum ExternalVolumeGuard {
    public static func missingVolumeName(for path: String) -> String? {
        let components = URL(fileURLWithPath: path).pathComponents
        guard components.count >= 3, components[1] == "Volumes" else {
            return nil
        }
        let volumeRoot = "/Volumes/\(components[2])"
        return FileManager.default.fileExists(atPath: volumeRoot) ? nil : components[2]
    }
}
