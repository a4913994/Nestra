import Foundation

public struct DaemonPingResult: Codable, Sendable, Equatable {
    public let status: String
    public let pid: Int
    public let version: String
    public let protocolVersion: String
    public let uptimeSeconds: Int64
    public let socketPath: String

    enum CodingKeys: String, CodingKey {
        case status
        case pid
        case version
        case protocolVersion = "protocol_version"
        case uptimeSeconds = "uptime_seconds"
        case socketPath = "socket_path"
    }
}

public struct JobStartResult: Codable, Sendable, Equatable {
    public let jobID: String

    enum CodingKeys: String, CodingKey {
        case jobID = "job_id"
    }
}

public struct JobProgressEvent: Codable, Sendable, Equatable {
    public let jobID: String
    public let stage: String
    public let progress: Double
    public let message: String
    public let done: Bool
    public let canceled: Bool?
    public let error: String?

    enum CodingKeys: String, CodingKey {
        case jobID = "job_id"
        case stage
        case progress
        case message
        case done
        case canceled
        case error
    }
}

public struct CancelJobResult: Codable, Sendable, Equatable {
    public let jobID: String
    public let canceled: Bool

    enum CodingKeys: String, CodingKey {
        case jobID = "job_id"
        case canceled
    }
}

/// Provenance level borrowed from REA's Evidence discipline so cleanup recommendations
/// distinguish hard facts from heuristics.
public enum EvidenceKind: String, Codable, Sendable {
    case observation
    case derivation
    case inference
    case unknown
}

public struct EvidenceItem: Codable, Sendable, Equatable {
    public let kind: EvidenceKind
    public let summary: String
    public let source: String

    public init(kind: EvidenceKind, summary: String, source: String) {
        self.kind = kind
        self.summary = summary
        self.source = source
    }
}

public struct DeviceSummary: Codable, Sendable, Equatable {
    public let udid: String
    public let name: String
    public let productType: String
    public let modelName: String
    public let productVersion: String
    public let buildVersion: String
    public let serialNumber: String?
    public let hardwareModel: String?
    public let modelNumber: String?
    public let regionInfo: String?
    public let salesChannel: String?
    public let activationState: String?
    public let isSupervised: Bool?
    public let organizationName: String?
    public let wifiSyncEnabled: Bool?
    public let supportsUSB3: Bool?
    public let connectionType: String
    public let paired: Bool
    public let isDemo: Bool

    enum CodingKeys: String, CodingKey {
        case udid
        case name
        case productType = "product_type"
        case modelName = "model_name"
        case productVersion = "product_version"
        case buildVersion = "build_version"
        case serialNumber = "serial_number"
        case hardwareModel = "hardware_model"
        case modelNumber = "model_number"
        case regionInfo = "region_info"
        case salesChannel = "sales_channel"
        case activationState = "activation_state"
        case isSupervised = "is_supervised"
        case organizationName = "organization_name"
        case wifiSyncEnabled = "wifi_sync_enabled"
        case supportsUSB3 = "supports_usb3"
        case connectionType = "connection_type"
        case paired
        case isDemo = "is_demo"
    }

    public init(
        udid: String,
        name: String,
        productType: String,
        modelName: String,
        productVersion: String,
        buildVersion: String,
        serialNumber: String? = nil,
        hardwareModel: String? = nil,
        modelNumber: String? = nil,
        regionInfo: String? = nil,
        salesChannel: String? = nil,
        activationState: String? = nil,
        isSupervised: Bool? = nil,
        organizationName: String? = nil,
        wifiSyncEnabled: Bool? = nil,
        supportsUSB3: Bool? = nil,
        connectionType: String,
        paired: Bool,
        isDemo: Bool
    ) {
        self.udid = udid
        self.name = name
        self.productType = productType
        self.modelName = modelName
        self.productVersion = productVersion
        self.buildVersion = buildVersion
        self.serialNumber = serialNumber
        self.hardwareModel = hardwareModel
        self.modelNumber = modelNumber
        self.regionInfo = regionInfo
        self.salesChannel = salesChannel
        self.activationState = activationState
        self.isSupervised = isSupervised
        self.organizationName = organizationName
        self.wifiSyncEnabled = wifiSyncEnabled
        self.supportsUSB3 = supportsUSB3
        self.connectionType = connectionType
        self.paired = paired
        self.isDemo = isDemo
    }
}

public struct DeviceListResult: Codable, Sendable, Equatable {
    public let devices: [DeviceSummary]
    public let demoMode: Bool

    enum CodingKeys: String, CodingKey {
        case devices
        case demoMode = "demo_mode"
    }
}

public struct SetDemoModeResult: Codable, Sendable, Equatable {
    public let demoMode: Bool

    enum CodingKeys: String, CodingKey {
        case demoMode = "demo_mode"
    }
}

public struct StorageBreakdown: Codable, Sendable, Equatable {
    public let totalBytes: Int64
    public let availableBytes: Int64
    public let usedBytes: Int64
    public let photosBytes: Int64
    public let appsBytes: Int64
    public let systemBytes: Int64
    public let otherBytes: Int64

    enum CodingKeys: String, CodingKey {
        case totalBytes = "total_bytes"
        case availableBytes = "available_bytes"
        case usedBytes = "used_bytes"
        case photosBytes = "photos_bytes"
        case appsBytes = "apps_bytes"
        case systemBytes = "system_bytes"
        case otherBytes = "other_bytes"
    }

    public init(
        totalBytes: Int64,
        availableBytes: Int64,
        usedBytes: Int64,
        photosBytes: Int64,
        appsBytes: Int64,
        systemBytes: Int64,
        otherBytes: Int64
    ) {
        self.totalBytes = totalBytes
        self.availableBytes = availableBytes
        self.usedBytes = usedBytes
        self.photosBytes = photosBytes
        self.appsBytes = appsBytes
        self.systemBytes = systemBytes
        self.otherBytes = otherBytes
    }
}

public struct BatteryInfo: Codable, Sendable, Equatable {
    public let levelPercent: Int
    public let cycleCount: Int?
    public let ratedCycleCount: Int?
    public let healthPercent: Int?
    public let designCapacityMah: Int?
    public let nominalCapacityMah: Int?
    public let rawCurrentCapacityMah: Int?
    public let temperatureC: Double?
    public let voltageMv: Int?
    public let instantAmperageMa: Int?
    public let adapterWatts: Int?
    public let adapterVoltageMv: Int?
    public let adapterCurrentMa: Int?
    public let isWirelessCharging: Bool?
    public let batterySerial: String?
    public let batteryVendor: String?
    public let lifetimeMaxTempC: Double?
    public let lifetimeMinTempC: Double?
    public let lifetimeAvgTempC: Double?
    public let totalOperatingHours: Int?
    public let timeAtHighSocHours: Int?
    public let isCharging: Bool
    public let externalConnected: Bool

    enum CodingKeys: String, CodingKey {
        case levelPercent = "level_percent"
        case cycleCount = "cycle_count"
        case ratedCycleCount = "rated_cycle_count"
        case healthPercent = "health_percent"
        case designCapacityMah = "design_capacity_mah"
        case nominalCapacityMah = "nominal_capacity_mah"
        case rawCurrentCapacityMah = "raw_current_capacity_mah"
        case temperatureC = "temperature_c"
        case voltageMv = "voltage_mv"
        case instantAmperageMa = "instant_amperage_ma"
        case adapterWatts = "adapter_watts"
        case adapterVoltageMv = "adapter_voltage_mv"
        case adapterCurrentMa = "adapter_current_ma"
        case isWirelessCharging = "is_wireless_charging"
        case batterySerial = "battery_serial"
        case batteryVendor = "battery_vendor"
        case lifetimeMaxTempC = "lifetime_max_temp_c"
        case lifetimeMinTempC = "lifetime_min_temp_c"
        case lifetimeAvgTempC = "lifetime_avg_temp_c"
        case totalOperatingHours = "total_operating_hours"
        case timeAtHighSocHours = "time_at_high_soc_hours"
        case isCharging = "is_charging"
        case externalConnected = "external_connected"
    }

    public init(
        levelPercent: Int,
        cycleCount: Int?,
        ratedCycleCount: Int? = nil,
        healthPercent: Int?,
        designCapacityMah: Int? = nil,
        nominalCapacityMah: Int? = nil,
        rawCurrentCapacityMah: Int? = nil,
        temperatureC: Double?,
        voltageMv: Int? = nil,
        instantAmperageMa: Int? = nil,
        adapterWatts: Int? = nil,
        adapterVoltageMv: Int? = nil,
        adapterCurrentMa: Int? = nil,
        isWirelessCharging: Bool? = nil,
        batterySerial: String? = nil,
        batteryVendor: String? = nil,
        lifetimeMaxTempC: Double? = nil,
        lifetimeMinTempC: Double? = nil,
        lifetimeAvgTempC: Double? = nil,
        totalOperatingHours: Int? = nil,
        timeAtHighSocHours: Int? = nil,
        isCharging: Bool,
        externalConnected: Bool
    ) {
        self.levelPercent = levelPercent
        self.cycleCount = cycleCount
        self.ratedCycleCount = ratedCycleCount
        self.healthPercent = healthPercent
        self.designCapacityMah = designCapacityMah
        self.nominalCapacityMah = nominalCapacityMah
        self.rawCurrentCapacityMah = rawCurrentCapacityMah
        self.temperatureC = temperatureC
        self.voltageMv = voltageMv
        self.instantAmperageMa = instantAmperageMa
        self.adapterWatts = adapterWatts
        self.adapterVoltageMv = adapterVoltageMv
        self.adapterCurrentMa = adapterCurrentMa
        self.isWirelessCharging = isWirelessCharging
        self.batterySerial = batterySerial
        self.batteryVendor = batteryVendor
        self.lifetimeMaxTempC = lifetimeMaxTempC
        self.lifetimeMinTempC = lifetimeMinTempC
        self.lifetimeAvgTempC = lifetimeAvgTempC
        self.totalOperatingHours = totalOperatingHours
        self.timeAtHighSocHours = timeAtHighSocHours
        self.isCharging = isCharging
        self.externalConnected = externalConnected
    }
}

public struct BackupSummary: Codable, Sendable, Equatable {
    public let hasBackup: Bool
    public let lastBackupAt: String?
    public let encrypted: Bool
    public let totalBytes: Int64
    public let destination: String?

    enum CodingKeys: String, CodingKey {
        case hasBackup = "has_backup"
        case lastBackupAt = "last_backup_at"
        case encrypted
        case totalBytes = "total_bytes"
        case destination
    }
}

public struct DeviceOverview: Codable, Sendable, Equatable {
    public let device: DeviceSummary
    public let storage: StorageBreakdown
    public let battery: BatteryInfo
    public let backup: BackupSummary
    public let appCount: Int
    public let evidence: [EvidenceItem]
    public let fetchedAt: String

    enum CodingKeys: String, CodingKey {
        case device
        case storage
        case battery
        case backup
        case appCount = "app_count"
        case evidence
        case fetchedAt = "fetched_at"
    }
}

public struct USBCableInfo: Codable, Sendable, Equatable {
    public let productName: String
    public let serialNumber: String?
    public let linkSpeedMbps: Int
    public let speedLabel: String
    public let maxBusPowerMa: Int?
    public let advice: String

    public init(
        productName: String,
        serialNumber: String? = nil,
        linkSpeedMbps: Int,
        speedLabel: String,
        maxBusPowerMa: Int? = nil,
        advice: String
    ) {
        self.productName = productName
        self.serialNumber = serialNumber
        self.linkSpeedMbps = linkSpeedMbps
        self.speedLabel = speedLabel
        self.maxBusPowerMa = maxBusPowerMa
        self.advice = advice
    }
}

public struct RPCError: Error, Codable, Sendable, Equatable, LocalizedError {
    public let code: Int
    public let message: String
    public let data: String?

    public init(code: Int, message: String, data: String? = nil) {
        self.code = code
        self.message = message
        self.data = data
    }

    public var errorDescription: String? {
        if let data, !data.isEmpty {
            return "RPC \(code): \(message) (\(data))"
        }
        return "RPC \(code): \(message)"
    }
}

public enum IPCClientError: Error, LocalizedError, Sendable {
    case socketPathTooLong(String)
    case connectionFailed(String)
    case notConnected
    case disconnected
    case invalidResponse(String)
    case daemonBinaryNotFound([String])
    case daemonFailedToStart(String)
    case timeout(method: String, seconds: Double)
    case protocolVersionMismatch(expected: String, actual: String)
    case rpc(RPCError)

    public var errorDescription: String? {
        switch self {
        case .socketPathTooLong(let path):
            return "Unix socket path exceeds macOS 103-byte limit: \(path)"
        case .connectionFailed(let reason):
            return "Failed to connect to daemon socket: \(reason)"
        case .notConnected:
            return "Not connected to nestclean-daemon."
        case .disconnected:
            return "Connection to nestclean-daemon was closed."
        case .invalidResponse(let detail):
            return "Invalid IPC response: \(detail)"
        case .daemonBinaryNotFound(let paths):
            return "Could not locate nestclean-daemon binary. Checked: \(paths.joined(separator: ", "))"
        case .daemonFailedToStart(let reason):
            return "nestclean-daemon failed to become ready: \(reason)"
        case .timeout(let method, let seconds):
            return "RPC request '\(method)' timed out after \(Int(seconds))s."
        case .protocolVersionMismatch(let expected, let actual):
            return "IPC schema mismatch: app expects v\(expected), daemon speaks v\(actual)."
        case .rpc(let err):
            return err.errorDescription
        }
    }
}

public enum ByteFormat {
    public static func gbString(_ bytes: Int64) -> String {
        let gb = Double(bytes) / 1_000_000_000.0
        if gb >= 100 {
            return String(format: "%.0f GB", gb)
        }
        if gb >= 1.0 {
            return String(format: "%.1f GB", gb)
        }
        let mb = Double(bytes) / 1_000_000.0
        if mb >= 1.0 {
            return String(format: "%.0f MB", mb)
        }
        if bytes > 0 {
            let kb = max(1.0, Double(bytes) / 1_000.0)
            return String(format: "%.0f KB", kb)
        }
        return "0 MB"
    }
}
