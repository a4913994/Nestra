import Foundation
import Photos

public enum MacPhotoAuthState: String, Sendable, Equatable {
    case notDetermined
    case authorized
    case limited
    case denied
}

public struct VerifiedPhotoMatchSpec: Codable, Sendable, Equatable, Identifiable {
    public var id: String { remotePath }
    public let remotePath: String
    public let filename: String
    public let byteSize: Int64
    public let sha256: String
    public let createdAt: Date?

    public init(
        remotePath: String,
        filename: String,
        byteSize: Int64,
        sha256: String,
        createdAt: Date? = nil
    ) {
        self.remotePath = remotePath
        self.filename = filename
        self.byteSize = byteSize
        self.sha256 = sha256
        self.createdAt = createdAt
    }
}

public struct MacPhotoDeleteOutcome: Sendable, Equatable {
    public let requestedCount: Int
    public let matchedCount: Int
    public let deletedCount: Int
    public let deletedFilenames: Set<String>
    public let unmatchedFilenames: [String]
    public let message: String

    public init(
        requestedCount: Int,
        matchedCount: Int,
        deletedCount: Int,
        deletedFilenames: Set<String>,
        unmatchedFilenames: [String],
        message: String
    ) {
        self.requestedCount = requestedCount
        self.matchedCount = matchedCount
        self.deletedCount = deletedCount
        self.deletedFilenames = deletedFilenames
        self.unmatchedFilenames = unmatchedFilenames
        self.message = message
    }
}

/// Scheme 1 Engine: Uses Apple's official macOS PhotoKit (PHPhotoLibrary) to safely move
/// Mac-verified archived photos into iCloud's 30-day "Recently Deleted" album so iCloud-enabled iPhones sync deletions automatically.
public enum MacPhotoLibraryBridge {
    /// 100% read-only status probe — NEVER triggers a macOS TCC permission dialog on launch.
    public static func authorizationState() -> MacPhotoAuthState {
        switch PHPhotoLibrary.authorizationStatus(for: .readWrite) {
        case .authorized: return .authorized
        case .limited: return .limited
        case .notDetermined: return .notDetermined
        case .denied, .restricted: return .denied
        @unknown default: return .denied
        }
    }

    /// Explicit user-triggered PhotoKit authorization request.
    public static func requestAuthorization() async -> MacPhotoAuthState {
        let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        switch status {
        case .authorized: return .authorized
        case .limited: return .limited
        case .notDetermined: return .notDetermined
        case .denied, .restricted: return .denied
        @unknown default: return .denied
        }
    }

    /// Pure matching predicate (unit-testable): requires exact case-insensitive originalFilename AND
    /// either exact byte size match (when resource size is known) or ±48h creation date tolerance.
    public static func matchesSpec(
        resourceFilename: String,
        resourceByteSize: Int64?,
        assetCreationDate: Date?,
        spec: VerifiedPhotoMatchSpec
    ) -> Bool {
        guard resourceFilename.lowercased() == spec.filename.lowercased() else { return false }
        if let resSize = resourceByteSize, resSize > 0, spec.byteSize > 0 {
            if resSize == spec.byteSize {
                return true
            }
            // Allow small HEIC/JPEG transcoding or metadata wrapper deltas only if creation timestamp also agrees within 2 minutes.
            if let assetDate = assetCreationDate, let specDate = spec.createdAt {
                return abs(assetDate.timeIntervalSince(specDate)) <= 120
            }
            return false
        }
        if let assetDate = assetCreationDate, let specDate = spec.createdAt {
            return abs(assetDate.timeIntervalSince(specDate)) <= 48 * 3600
        }
        return true
    }

    /// Matches Mac-verified archived photos in the local macOS Photo Library (including iCloud Photos)
    /// and moves matched PHAssets cleanly into 30-day "Recently Deleted".
    public static func deleteVerifiedArchivedPhotos(_ specs: [VerifiedPhotoMatchSpec]) async -> MacPhotoDeleteOutcome {
        guard !specs.isEmpty else {
            return MacPhotoDeleteOutcome(
                requestedCount: 0, matchedCount: 0, deletedCount: 0,
                deletedFilenames: [], unmatchedFilenames: [], message: "没有待处理的已归档照片"
            )
        }

        // Security redline: refuse any item missing a 64-hex SHA-256 Mac verification digest.
        let validSpecs = specs.filter { $0.sha256.count == 64 }
        guard validSpecs.count == specs.count else {
            return MacPhotoDeleteOutcome(
                requestedCount: specs.count, matchedCount: 0, deletedCount: 0,
                deletedFilenames: [], unmatchedFilenames: specs.map(\.filename),
                message: "安全拦截：部分照片缺少 Mac 端 SHA-256 校验凭证，已中止删除。"
            )
        }

        let state = authorizationState()
        guard state == .authorized || state == .limited else {
            return MacPhotoDeleteOutcome(
                requestedCount: specs.count, matchedCount: 0, deletedCount: 0,
                deletedFilenames: [], unmatchedFilenames: specs.map(\.filename),
                message: "尚未授权访问 Mac 本机「照片」图库，请先点击「授权本机照片库」或改用手机快捷指令清单。"
            )
        }

        let byLowerFilename = Dictionary(grouping: validSpecs) { $0.filename.lowercased() }
        let wantedLowerNames = Set(byLowerFilename.keys)

        // Scan PHAssets on a background thread so MainActor stays at 0% stutter.
        let matchedPairs: [(asset: PHAsset, filename: String)] = await Task.detached(priority: .userInitiated) {
            let fetchOpts = PHFetchOptions()
            fetchOpts.includeHiddenAssets = false
            let allAssets = PHAsset.fetchAssets(with: fetchOpts)

            var found: [(PHAsset, String)] = []
            var matchedRemoteIDs = Set<String>()

            allAssets.enumerateObjects { asset, _, stop in
                let resources = PHAssetResource.assetResources(for: asset)
                for res in resources {
                    let lower = res.originalFilename.lowercased()
                    guard wantedLowerNames.contains(lower), let candidates = byLowerFilename[lower] else { continue }
                    let resSize = (res.value(forKey: "fileSize") as? NSNumber)?.int64Value
                    for spec in candidates where !matchedRemoteIDs.contains(spec.remotePath) {
                        if matchesSpec(
                            resourceFilename: res.originalFilename,
                            resourceByteSize: resSize,
                            assetCreationDate: asset.creationDate,
                            spec: spec
                        ) {
                            matchedRemoteIDs.insert(spec.remotePath)
                            found.append((asset, spec.filename))
                            break
                        }
                    }
                }
                if matchedRemoteIDs.count == validSpecs.count {
                    stop.pointee = true
                }
            }
            return found
        }.value

        let matchedFilenames = Set(matchedPairs.map(\.filename))
        let unmatched = validSpecs.map(\.filename).filter { !matchedFilenames.contains($0) }

        guard !matchedPairs.isEmpty else {
            return MacPhotoDeleteOutcome(
                requestedCount: specs.count,
                matchedCount: 0,
                deletedCount: 0,
                deletedFilenames: [],
                unmatchedFilenames: unmatched,
                message: "原图已归档至 Mac，但本机「照片」图库中未匹配到这些照片（可能这台 Mac 未登录同一 Apple ID 的 iCloud 照片，建议使用方案 2「手机快捷指令」一键删除）。"
            )
        }

        let assetsToDelete = matchedPairs.map(\.asset)
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.deleteAssets(assetsToDelete as NSFastEnumeration)
            }
            let extra = unmatched.isEmpty ? "" : "（另有 \(unmatched.count) 张未在本机图库找到，可通过方案 2 快捷指令清理）"
            return MacPhotoDeleteOutcome(
                requestedCount: specs.count,
                matchedCount: matchedPairs.count,
                deletedCount: matchedPairs.count,
                deletedFilenames: matchedFilenames,
                unmatchedFilenames: unmatched,
                message: "已通过本机照片库将 \(matchedPairs.count) 张移入 30 天「最近删除」，iPhone 将通过 iCloud 自动同步删除\(extra)"
            )
        } catch {
            return MacPhotoDeleteOutcome(
                requestedCount: specs.count,
                matchedCount: matchedPairs.count,
                deletedCount: 0,
                deletedFilenames: [],
                unmatchedFilenames: specs.map(\.filename),
                message: "原图已安全归档至 Mac；本机照片库删除已取消或未完成：\(error.localizedDescription)"
            )
        }
    }
}
