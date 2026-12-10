import Foundation

public enum MediaKind: String, Codable, Sendable {
    case photo
    case livePhoto
    case video
    case screenshot
}

public enum CleanupBucket: String, Codable, Sendable, CaseIterable {
    case similarPhotos = "similar_photos"
    case largeVideos = "large_videos"
    case blurryPhotos = "blurry_photos"
    case clutterPhotos = "clutter_photos"
    case oldScreenshots = "old_screenshots"

    public var displayTitle: String {
        switch self {
        case .similarPhotos: return "相似照片"
        case .largeVideos: return "大视频 (>100 MB)"
        case .blurryPhotos: return "拍糊 / 低清晰度"
        case .clutterPhotos: return "杂图（收据 / 白板 / 停车位）"
        case .oldScreenshots: return "旧截屏 (>30 天)"
        }
    }
}

public struct GeoCoordinate: Codable, Sendable, Equatable {
    public let latitude: Double
    public let longitude: Double

    public init(latitude: Double, longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude
    }
}

public struct MediaAsset: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let filename: String
    public let localURL: URL
    public let sidecarAAEURL: URL?
    public let livePhotoVideoURL: URL?
    public let kind: MediaKind
    public let byteSize: Int64
    public let createdAt: Date
    public let pixelWidth: Int
    public let pixelHeight: Int
    public let cameraModel: String?
    public let location: GeoCoordinate?
    public let isCloudPlaceholderOnly: Bool

    public init(
        id: String,
        filename: String,
        localURL: URL,
        sidecarAAEURL: URL? = nil,
        livePhotoVideoURL: URL? = nil,
        kind: MediaKind,
        byteSize: Int64,
        createdAt: Date,
        pixelWidth: Int = 0,
        pixelHeight: Int = 0,
        cameraModel: String? = nil,
        location: GeoCoordinate? = nil,
        isCloudPlaceholderOnly: Bool = false
    ) {
        self.id = id
        self.filename = filename
        self.localURL = localURL
        self.sidecarAAEURL = sidecarAAEURL
        self.livePhotoVideoURL = livePhotoVideoURL
        self.kind = kind
        self.byteSize = byteSize
        self.createdAt = createdAt
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.cameraModel = cameraModel
        self.location = location
        self.isCloudPlaceholderOnly = isCloudPlaceholderOnly
    }
}

public struct AnalyzedMediaItem: Sendable, Equatable, Identifiable {
    public var id: String { asset.id }
    public let asset: MediaAsset
    public let sha256: String
    public let sharpnessScore: Double
    public let faceQualityScore: Double?
    public let textRegionCount: Int
    public let topLabels: [String]
    public let qualityScore: Double
    public let buckets: [CleanupBucket]
    public let evidence: [EvidenceItem]

    public init(
        asset: MediaAsset,
        sha256: String,
        sharpnessScore: Double,
        faceQualityScore: Double?,
        textRegionCount: Int,
        topLabels: [String],
        qualityScore: Double,
        buckets: [CleanupBucket],
        evidence: [EvidenceItem]
    ) {
        self.asset = asset
        self.sha256 = sha256
        self.sharpnessScore = sharpnessScore
        self.faceQualityScore = faceQualityScore
        self.textRegionCount = textRegionCount
        self.topLabels = topLabels
        self.qualityScore = qualityScore
        self.buckets = buckets
        self.evidence = evidence
    }
}

public struct SimilarityGroup: Sendable, Equatable, Identifiable {
    public let id: String
    public let recommendedKeep: AnalyzedMediaItem
    public let candidatesToDelete: [AnalyzedMediaItem]
    public let minDistance: Float
    public let evidence: [EvidenceItem]

    public var reclaimableBytes: Int64 {
        candidatesToDelete.reduce(0) { $0 + $1.asset.byteSize }
    }

    public init(
        id: String,
        recommendedKeep: AnalyzedMediaItem,
        candidatesToDelete: [AnalyzedMediaItem],
        minDistance: Float,
        evidence: [EvidenceItem]
    ) {
        self.id = id
        self.recommendedKeep = recommendedKeep
        self.candidatesToDelete = candidatesToDelete
        self.minDistance = minDistance
        self.evidence = evidence
    }
}

public struct PlaceGroup: Sendable, Equatable, Identifiable {
    public var id: String { "\(country)::\(city)" }
    public let city: String
    public let country: String
    public let assets: [MediaAsset]

    public init(city: String, country: String, assets: [MediaAsset]) {
        self.city = city
        self.country = country
        self.assets = assets
    }
}

public struct MediaScanSummary: Sendable {
    public let allItems: [AnalyzedMediaItem]
    public let similarityGroups: [SimilarityGroup]
    public let bucketItems: [CleanupBucket: [AnalyzedMediaItem]]
    public let placeGroups: [PlaceGroup]
    public let elapsedSeconds: Double

    public var totalReclaimableBytes: Int64 {
        var seen = Set<String>()
        var total: Int64 = 0
        for group in similarityGroups {
            for item in group.candidatesToDelete where seen.insert(item.id).inserted {
                total += item.asset.byteSize
            }
        }
        for bucket in [CleanupBucket.largeVideos, .blurryPhotos, .clutterPhotos, .oldScreenshots] {
            for item in bucketItems[bucket] ?? [] where seen.insert(item.id).inserted {
                total += item.asset.byteSize
            }
        }
        return total
    }

    public init(
        allItems: [AnalyzedMediaItem],
        similarityGroups: [SimilarityGroup],
        bucketItems: [CleanupBucket: [AnalyzedMediaItem]],
        placeGroups: [PlaceGroup],
        elapsedSeconds: Double
    ) {
        self.allItems = allItems
        self.similarityGroups = similarityGroups
        self.bucketItems = bucketItems
        self.placeGroups = placeGroups
        self.elapsedSeconds = elapsedSeconds
    }
}

public struct ArchiveRecord: Codable, Sendable, Equatable {
    public let assetID: String
    public let deviceUDID: String
    public let relativeDestinationPath: String
    public let byteSize: Int64
    public let sha256: String
    public let archivedAt: Date
    public let verifiedDecode: Bool

    public init(
        assetID: String,
        deviceUDID: String,
        relativeDestinationPath: String,
        byteSize: Int64,
        sha256: String,
        archivedAt: Date,
        verifiedDecode: Bool
    ) {
        self.assetID = assetID
        self.deviceUDID = deviceUDID
        self.relativeDestinationPath = relativeDestinationPath
        self.byteSize = byteSize
        self.sha256 = sha256
        self.archivedAt = archivedAt
        self.verifiedDecode = verifiedDecode
    }
}

public struct ExportVerificationReceipt: Sendable, Equatable {
    public let assetID: String
    public let destinationURL: URL
    public let sha256: String
    public let byteSize: Int64
    public let verifiedReadable: Bool
    public let skippedAlreadyArchived: Bool
    public let safeToDeleteFromPhone: Bool

    public init(
        assetID: String,
        destinationURL: URL,
        sha256: String,
        byteSize: Int64,
        verifiedReadable: Bool,
        skippedAlreadyArchived: Bool,
        safeToDeleteFromPhone: Bool
    ) {
        self.assetID = assetID
        self.destinationURL = destinationURL
        self.sha256 = sha256
        self.byteSize = byteSize
        self.verifiedReadable = verifiedReadable
        self.skippedAlreadyArchived = skippedAlreadyArchived
        self.safeToDeleteFromPhone = safeToDeleteFromPhone
    }
}

public enum MediaPipelineError: Error, LocalizedError, Sendable {
    case cloudPlaceholderNotOriginal(String)
    case sizeMismatch(expected: Int64, actual: Int64)
    case checksumMismatch(expected: String, actual: String)
    case unreadableExportedMedia(URL)
    case deletionBlockedUnverified(String)

    public var errorDescription: String? {
        switch self {
        case .cloudPlaceholderNotOriginal(let name):
            return "「\(name)」仅存在 iCloud 缩略图占位，不是完整原图，已拒绝导出并禁止删除。"
        case .sizeMismatch(let expected, let actual):
            return "导出文件大小校验失败（期望 \(expected) B，实际 \(actual) B），已自动清理半成品并阻止删除。"
        case .checksumMismatch:
            return "导出文件 SHA-256 完整性校验失败，已自动清理半成品并阻止删除。"
        case .unreadableExportedMedia(let url):
            return "导出文件无法通过系统解码校验（\(url.lastPathComponent)），已阻止删除原片。"
        case .deletionBlockedUnverified(let id):
            return "资产 \(id) 尚未通过完整原图导出校验，严格禁止执行删除。"
        }
    }
}
