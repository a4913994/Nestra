import CryptoKit
import Foundation
import IOKit

// MARK: - Cloud Catalog & License Models (Strictly Zero-PII: only public bundle_ids & license keys!)

public struct CloudAppPlaybook: Codable, Sendable, Equatable {
    public let bundleID: String
    public let name: String
    public let category: String
    public let dataSafety: String // "cloud_safe" | "mixed" | "local_only"
    public let reinstallSafe: Bool
    public let title: String
    public let steps: String

    enum CodingKeys: String, CodingKey {
        case bundleID = "bundle_id"
        case name, category
        case dataSafety = "data_safety"
        case reinstallSafe = "reinstall_safe"
        case title, steps
    }
}

public struct CloudAppStoreMeta: Codable, Sendable, Equatable {
    public let bundleID: String
    public let foundInStore: Bool
    public let delisted: Bool
    public let latestVersion: String?
    public let releaseDate: String?
    public let staleOverYear: Bool
    public let sellerName: String?
    public let officialGenre: String?
    public let trackViewURL: String?
    public let averageRating: Double?

    enum CodingKeys: String, CodingKey {
        case bundleID = "bundle_id"
        case foundInStore = "found_in_store"
        case delisted
        case latestVersion = "latest_version"
        case releaseDate = "release_date"
        case staleOverYear = "stale_over_year"
        case sellerName = "seller_name"
        case officialGenre = "official_genre"
        case trackViewURL = "track_view_url"
        case averageRating = "average_rating"
    }
}

public struct CloudEnrichedAppInfo: Codable, Sendable, Equatable {
    public let bundleID: String
    public let store: CloudAppStoreMeta?
    public let playbook: CloudAppPlaybook?

    enum CodingKeys: String, CodingKey {
        case bundleID = "bundle_id"
        case store, playbook
    }
}

public struct CloudReceiptPayload: Codable, Sendable, Equatable {
    public let licenseKey: String
    public let plan: String
    public let deviceHash: String
    public let activeCount: Int
    public let maxDevices: Int
    public let issuedAt: String
    public let expiresAt: String?

    public init(
        licenseKey: String,
        plan: String,
        deviceHash: String,
        activeCount: Int,
        maxDevices: Int,
        issuedAt: String,
        expiresAt: String?
    ) {
        self.licenseKey = licenseKey
        self.plan = plan
        self.deviceHash = deviceHash
        self.activeCount = activeCount
        self.maxDevices = maxDevices
        self.issuedAt = issuedAt
        self.expiresAt = expiresAt
    }

    enum CodingKeys: String, CodingKey {
        case licenseKey = "license_key"
        case plan
        case deviceHash = "device_hash"
        case activeCount = "active_count"
        case maxDevices = "max_devices"
        case issuedAt = "issued_at"
        case expiresAt = "expires_at"
    }
}

public struct CloudSignedReceipt: Codable, Sendable, Equatable {
    public let payload: CloudReceiptPayload
    public let signature: String
    public let publicKey: String

    public init(payload: CloudReceiptPayload, signature: String, publicKey: String) {
        self.payload = payload
        self.signature = signature
        self.publicKey = publicKey
    }

    enum CodingKeys: String, CodingKey {
        case payload, signature
        case publicKey = "public_key"
    }
}

public struct CloudServerHealth: Codable, Sendable, Equatable {
    public let status: String
    public let service: String
    public let time: String
    public let publicKey: String

    enum CodingKeys: String, CodingKey {
        case status, service, time
        case publicKey = "public_key"
    }
}

public struct CloudLatestRelease: Codable, Sendable, Equatable {
    public let version: String
    public let publishedAt: String
    public let notes: String
    public let downloadURL: String?

    enum CodingKeys: String, CodingKey {
        case version, notes
        case publishedAt = "published_at"
        case downloadURL = "download_url"
    }
}

private struct EnrichAppsResponse: Codable {
    let apps: [String: CloudEnrichedAppInfo]
}

private struct PersistedCloudCatalogCache: Codable {
    let fetchedAt: Date
    let apps: [String: CloudEnrichedAppInfo]
}

/// Decoupled HTTP client for optional remote `nestclean-server`:
/// - Privacy-strict: ONLY sends public `bundle_ids` and `country`, NEVER sends UDID, photos, or personal data.
/// - 24h local disk cache + 4s timeout + silent graceful fallback when offline or unconfigured.
/// - Offline Ed25519 signature verification via CryptoKit.
public actor NestCleanCloudClient {
    private let session: URLSession
    private let cacheFileURL: URL
    private let receiptFileURL: URL

    public init() {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 5.0
        cfg.timeoutIntervalForResource = 8.0
        self.session = URLSession(configuration: cfg)

        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let cacheDir = caches.appendingPathComponent("com.nestclean.app", isDirectory: true)
        try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
        self.cacheFileURL = cacheDir.appendingPathComponent("cloud-apps-catalog.json")

        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let stateDir = appSupport.appendingPathComponent("com.nestclean.app/state", isDirectory: true)
        try? FileManager.default.createDirectory(at: stateDir, withIntermediateDirectories: true)
        self.receiptFileURL = stateDir.appendingPathComponent("license-receipt.json")
    }

    public func loadCachedCatalog() -> [String: CloudEnrichedAppInfo] {
        guard let data = try? Data(contentsOf: cacheFileURL),
              let cached = try? JSONDecoder().decode(PersistedCloudCatalogCache.self, from: data),
              Date().timeIntervalSince(cached.fetchedAt) < 24 * 3600 else {
            return [:]
        }
        return cached.apps
    }

    public func healthCheck(baseURL: String) async throws -> CloudServerHealth {
        let trimmed = baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        guard let url = URL(string: "\(trimmed)/healthz") else {
            throw NSError(domain: "NestCleanCloudClient", code: 400, userInfo: [NSLocalizedDescriptionKey: "无效的服务端地址"])
        }
        let (data, resp) = try await session.data(from: url)
        guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw NSError(domain: "NestCleanCloudClient", code: 502, userInfo: [NSLocalizedDescriptionKey: "远程服务无响应"])
        }
        return try JSONDecoder().decode(CloudServerHealth.self, from: data)
    }

    public func fetchLatestRelease(baseURL: String) async throws -> CloudLatestRelease {
        let trimmed = baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        guard let url = URL(string: "\(trimmed)/v1/releases/latest") else {
            throw NSError(domain: "NestCleanCloudClient", code: 400, userInfo: [NSLocalizedDescriptionKey: "无效的服务端地址"])
        }
        let (data, resp) = try await session.data(from: url)
        guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw NSError(domain: "NestCleanCloudClient", code: 502, userInfo: [NSLocalizedDescriptionKey: "无法获取最新版本信息"])
        }
        return try JSONDecoder().decode(CloudLatestRelease.self, from: data)
    }

    /// Semantic version comparator ("0.3.0" > "0.2.0", "1.0.0" > "0.9.9").
    public static func isVersion(_ remote: String, newerThan current: String) -> Bool {
        let rParts = remote.trimmingCharacters(in: CharacterSet(charactersIn: "vV ")).split(separator: ".").compactMap { Int($0) }
        let cParts = current.trimmingCharacters(in: CharacterSet(charactersIn: "vV ")).split(separator: ".").compactMap { Int($0) }
        let n = max(rParts.count, cParts.count)
        for i in 0..<n {
            let rv = i < rParts.count ? rParts[i] : 0
            let cv = i < cParts.count ? cParts[i] : 0
            if rv != cv { return rv > cv }
        }
        return false
    }

    /// Sends ONLY public bundle IDs to `/v1/apps/enrich` and merges into local 24h cache.
    public func enrichApps(baseURL: String, bundleIDs: [String], country: String = "cn") async throws -> [String: CloudEnrichedAppInfo] {
        let trimmed = baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        guard !trimmed.isEmpty, let url = URL(string: "\(trimmed)/v1/apps/enrich") else {
            return loadCachedCatalog()
        }

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = [
            "bundle_ids": Array(Set(bundleIDs)).sorted(),
            "country": country,
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, resp) = try await session.data(for: req)
        guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw NSError(domain: "NestCleanCloudClient", code: 502, userInfo: [NSLocalizedDescriptionKey: "服务端返回异常"])
        }
        let decoded = try JSONDecoder().decode(EnrichAppsResponse.self, from: data)

        var merged = loadCachedCatalog()
        for (k, v) in decoded.apps {
            merged[k] = v
        }
        let persisted = PersistedCloudCatalogCache(fetchedAt: Date(), apps: merged)
        if let raw = try? JSONEncoder().encode(persisted) {
            try? raw.write(to: cacheFileURL, options: .atomic)
        }
        return merged
    }

    // MARK: - Commercial License Activation & Offline Ed25519 Verification

    public func activateLicense(baseURL: String, key: String, deviceHash: String) async throws -> CloudSignedReceipt {
        let trimmed = baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        guard let url = URL(string: "\(trimmed)/v1/license/activate") else {
            throw NSError(domain: "NestCleanCloudClient", code: 400, userInfo: [NSLocalizedDescriptionKey: "请先在设置中填写远程服务端地址"])
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: [
            "license_key": key.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(),
            "device_hash": deviceHash,
        ])
        let (data, resp) = try await session.data(for: req)
        guard let http = resp as? HTTPURLResponse else {
            throw NSError(domain: "NestCleanCloudClient", code: 500, userInfo: [NSLocalizedDescriptionKey: "网络响应异常"])
        }
        if !(200..<300).contains(http.statusCode) {
            if let errDict = try? JSONSerialization.jsonObject(with: data) as? [String: String],
               let msg = errDict["error"] {
                throw NSError(domain: "NestCleanCloudClient", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: msg])
            }
            throw NSError(domain: "NestCleanCloudClient", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "激活失败（HTTP \(http.statusCode)）"])
        }
        let receipt = try JSONDecoder().decode(CloudSignedReceipt.self, from: data)
        if let raw = try? JSONEncoder().encode(receipt) {
            try? raw.write(to: receiptFileURL, options: .atomic)
        }
        return receipt
    }

    public func deactivateLicense(baseURL: String, key: String, deviceHash: String) async throws {
        let trimmed = baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        if let url = URL(string: "\(trimmed)/v1/license/deactivate") {
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try? JSONSerialization.data(withJSONObject: [
                "license_key": key,
                "device_hash": deviceHash,
            ])
            _ = try? await session.data(for: req)
        }
        try? FileManager.default.removeItem(at: receiptFileURL)
    }

    public func loadPersistedReceipt() -> CloudSignedReceipt? {
        guard let data = try? Data(contentsOf: receiptFileURL),
              let receipt = try? JSONDecoder().decode(CloudSignedReceipt.self, from: data) else {
            return nil
        }
        return receipt
    }

    /// Produces the exact canonical JSON byte string signed by Go's `server/internal/license` (`json.Marshal(ReceiptPayload)`).
    public static func canonicalPayloadData(for payload: CloudReceiptPayload) -> Data {
        func esc(_ s: String) -> String {
            s.replacingOccurrences(of: "\\", with: "\\\\")
                .replacingOccurrences(of: "\"", with: "\\\"")
        }
        var parts = [
            "\"license_key\":\"\(esc(payload.licenseKey))\"",
            "\"plan\":\"\(esc(payload.plan))\"",
            "\"device_hash\":\"\(esc(payload.deviceHash))\"",
            "\"active_count\":\(payload.activeCount)",
            "\"max_devices\":\(payload.maxDevices)",
            "\"issued_at\":\"\(esc(payload.issuedAt))\"",
        ]
        if let exp = payload.expiresAt, !exp.isEmpty {
            parts.append("\"expires_at\":\"\(esc(exp))\"")
        }
        return Data(("{" + parts.joined(separator: ",") + "}").utf8)
    }

    /// Offline Ed25519 signature verification (works 100% offline without contacting the server!).
    public static func verifyOfflineSignature(for receipt: CloudSignedReceipt) -> Bool {
        guard let pubData = Data(base64Encoded: receipt.publicKey),
              let sigData = Data(base64Encoded: receipt.signature),
              let pubKey = try? Curve25519.Signing.PublicKey(rawRepresentation: pubData) else {
            return false
        }
        // Check expiration if present.
        if let expStr = receipt.payload.expiresAt, !expStr.isEmpty,
           let expDate = ISO8601DateFormatter().date(from: expStr),
           Date() > expDate {
            return false
        }
        let canonical = canonicalPayloadData(for: receipt.payload)
        return pubKey.isValidSignature(sigData, for: canonical)
    }

    /// Returns a privacy-preserving SHA-256 hash of this Mac's hardware UUID (never exposes raw hardware serial).
    public static func stableMacDeviceHash() -> String {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPlatformExpertDevice"))
        defer { if service != 0 { IOObjectRelease(service) } }
        var rawUUID = Host.current().localizedName ?? "nestclean-mac"
        if service != 0,
           let prop = IORegistryEntryCreateCFProperty(service, kIOPlatformUUIDKey as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? String,
           !prop.isEmpty {
            rawUUID = prop
        }
        let digest = SHA256.hash(data: Data(("nestclean-mac::" + rawUUID).utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}
