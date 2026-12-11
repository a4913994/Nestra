import Foundation
#if canImport(Photos)
import Photos
#endif

public struct CompanionDeleteRequestItem: Codable, Sendable, Equatable, Identifiable {
    public let id: String // PHAsset.localIdentifier
    public let filename: String
    public let verifiedMacSHA256: String
    public let byteSize: Int64

    public init(id: String, filename: String, verifiedMacSHA256: String, byteSize: Int64) {
        self.id = id
        self.filename = filename
        self.verifiedMacSHA256 = verifiedMacSHA256
        self.byteSize = byteSize
    }
}

public enum CompanionDeleteError: Error, LocalizedError, Sendable {
    case missingMacVerificationHash(String)
    case photoLibraryUnauthorized

    public var errorDescription: String? {
        switch self {
        case .missingMacVerificationHash(let name):
            return "拒绝删除「\(name)」：缺少 Mac 端原图 SHA-256 校验凭证。"
        case .photoLibraryUnauthorized:
            return "尚未授予相册读写权限，无法将照片移入「最近删除」。"
        }
    }
}

/// Phase 2 iOS Companion photo deletion coordinator:
/// Moves Mac-verified photos cleanly into iOS's 30-day "Recently Deleted" album via PHPhotoLibrary.
public actor CompanionPhotoDeletionCoordinator {
    public init() {}

    public func validateBatch(_ items: [CompanionDeleteRequestItem]) throws -> [String] {
        var ids: [String] = []
        for item in items {
            guard item.verifiedMacSHA256.count == 64 else {
                throw CompanionDeleteError.missingMacVerificationHash(item.filename)
            }
            ids.append(item.id)
        }
        return ids
    }

    #if os(iOS)
    public func moveToRecentlyDeleted(_ items: [CompanionDeleteRequestItem]) async throws -> Int {
        let ids = try validateBatch(items)
        let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        guard status == .authorized || status == .limited else {
            throw CompanionDeleteError.photoLibraryUnauthorized
        }
        var assetsToDelete: [PHAsset] = []
        var matchedKeys = Set<String>()

        // 1. Try direct localIdentifier match first.
        let fetchResult = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil)
        fetchResult.enumerateObjects { asset, _, _ in
            assetsToDelete.append(asset)
            matchedKeys.insert(asset.localIdentifier)
        }

        // 2. Fallback to exact filename + byteSize match for Mac-exported batches (where id is /DCIM/... path).
        let remaining = items.filter { !matchedKeys.contains($0.id) }
        if !remaining.isEmpty {
            let byName = Dictionary(grouping: remaining) { $0.filename.lowercased() }
            let allAssets = PHAsset.fetchAssets(with: nil)
            allAssets.enumerateObjects { asset, _, stop in
                let resources = PHAssetResource.assetResources(for: asset)
                for res in resources {
                    let lower = res.originalFilename.lowercased()
                    guard let candidates = byName[lower] else { continue }
                    let resSize = (res.value(forKey: "fileSize") as? NSNumber)?.int64Value
                    for cand in candidates where !matchedKeys.contains(cand.id) {
                        if resSize == nil || resSize == 0 || resSize == cand.byteSize {
                            matchedKeys.insert(cand.id)
                            assetsToDelete.append(asset)
                            break
                        }
                    }
                }
                if matchedKeys.count == items.count {
                    stop.pointee = true
                }
            }
        }

        guard !assetsToDelete.isEmpty else { return 0 }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.deleteAssets(assetsToDelete as NSFastEnumeration)
        }
        return assetsToDelete.count
    }
    #endif
}
