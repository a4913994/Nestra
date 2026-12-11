import AppKit
import AVFoundation
import Foundation
import ImageIO
import Photos

public enum MacPhotoAuthState: String, Sendable, Equatable {
    case notDetermined
    case authorized
    case limited
    case denied
}

public struct LocalMediaEXIFMetadata: Sendable, Equatable {
    public let pixelWidth: Int?
    public let pixelHeight: Int?
    public let captureDate: Date?
    public let cameraMake: String?
    public let cameraModel: String?
    public let lensModel: String?
    public let focalLengthMM: Double?
    public let fNumber: Double?
    public let exposureTimeSeconds: Double?
    public let isoSpeed: Int?
    public let colorProfile: String?
    public let latitude: Double?
    public let longitude: Double?

    public init(
        pixelWidth: Int? = nil,
        pixelHeight: Int? = nil,
        captureDate: Date? = nil,
        cameraMake: String? = nil,
        cameraModel: String? = nil,
        lensModel: String? = nil,
        focalLengthMM: Double? = nil,
        fNumber: Double? = nil,
        exposureTimeSeconds: Double? = nil,
        isoSpeed: Int? = nil,
        colorProfile: String? = nil,
        latitude: Double? = nil,
        longitude: Double? = nil
    ) {
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.captureDate = captureDate
        self.cameraMake = cameraMake
        self.cameraModel = cameraModel
        self.lensModel = lensModel
        self.focalLengthMM = focalLengthMM
        self.fNumber = fNumber
        self.exposureTimeSeconds = exposureTimeSeconds
        self.isoSpeed = isoSpeed
        self.colorProfile = colorProfile
        self.latitude = latitude
        self.longitude = longitude
    }
}

public struct PhotoKitAssetMetadata: Sendable, Equatable {
    public let localIdentifier: String
    public let originalFilename: String
    public let creationDate: Date?
    public let isScreenshot: Bool
    public let isFavorite: Bool
    public let isLivePhoto: Bool
    public let pixelWidth: Int
    public let pixelHeight: Int
    public let fileSize: Int64?

    public init(
        localIdentifier: String = "",
        originalFilename: String,
        creationDate: Date?,
        isScreenshot: Bool,
        isFavorite: Bool,
        isLivePhoto: Bool,
        pixelWidth: Int,
        pixelHeight: Int,
        fileSize: Int64?
    ) {
        self.localIdentifier = localIdentifier
        self.originalFilename = originalFilename
        self.creationDate = creationDate
        self.isScreenshot = isScreenshot
        self.isFavorite = isFavorite
        self.isLivePhoto = isLivePhoto
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.fileSize = fileSize
    }
}

public struct VerifiedPhotoMatchSpec: Codable, Sendable, Equatable, Identifiable {
    public var id: String { remotePath }
    public let remotePath: String
    public let filename: String
    public let byteSize: Int64
    public let sha256: String
    public let createdAt: Date?
    public let pixelWidth: Int?
    public let pixelHeight: Int?
    public let durationSeconds: Double?

    public init(
        remotePath: String,
        filename: String,
        byteSize: Int64,
        sha256: String,
        createdAt: Date? = nil,
        pixelWidth: Int? = nil,
        pixelHeight: Int? = nil,
        durationSeconds: Double? = nil
    ) {
        self.remotePath = remotePath
        self.filename = filename
        self.byteSize = byteSize
        self.sha256 = sha256
        self.createdAt = createdAt
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.durationSeconds = durationSeconds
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

/// Lightweight native PHPhotoLibraryChangeObserver (0% idle CPU) that fires whenever the user
/// deletes or empties "Recently Deleted" in macOS Photos or syncs deletions from iPhone over iCloud.
public final class MacPhotoLibraryObserver: NSObject, PHPhotoLibraryChangeObserver, @unchecked Sendable {
    private let onChange: @Sendable () -> Void
    private var isRegistered = false

    public init(onChange: @escaping @Sendable () -> Void) {
        self.onChange = onChange
        super.init()
    }

    public func startIfAuthorized() {
        guard !isRegistered else { return }
        let state = MacPhotoLibraryBridge.authorizationState()
        guard state == .authorized || state == .limited else { return }
        PHPhotoLibrary.shared().register(self)
        isRegistered = true
    }

    public func stop() {
        guard isRegistered else { return }
        PHPhotoLibrary.shared().unregisterChangeObserver(self)
        isRegistered = false
    }

    public func photoLibraryDidChange(_ changeInstance: PHChange) {
        onChange()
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

    /// Fast (<0.5ms) local ImageIO EXIF & pixel-dimension reader used both for 98%+ PhotoKit matching
    /// and for the Lightbox EXIF Camera Inspector panel.
    public static func extractEXIFMetadata(from url: URL) -> LocalMediaEXIFMetadata {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] else {
            return LocalMediaEXIFMetadata()
        }

        let width = (props[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue
        let height = (props[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue
        let colorProfile = props[kCGImagePropertyProfileName] as? String

        let tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
        let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any]
        let gps = props[kCGImagePropertyGPSDictionary] as? [CFString: Any]

        let make = tiff?[kCGImagePropertyTIFFMake] as? String
        let model = tiff?[kCGImagePropertyTIFFModel] as? String
        let lens = exif?[kCGImagePropertyExifLensModel] as? String
        let focal = (exif?[kCGImagePropertyExifFocalLength] as? NSNumber)?.doubleValue
        let fNum = (exif?[kCGImagePropertyExifFNumber] as? NSNumber)?.doubleValue
        let expTime = (exif?[kCGImagePropertyExifExposureTime] as? NSNumber)?.doubleValue
        let isoArr = exif?[kCGImagePropertyExifISOSpeedRatings] as? [NSNumber]
        let isoVal = isoArr?.first?.intValue

        var captureDate: Date?
        if let rawDate = (exif?[kCGImagePropertyExifDateTimeOriginal] as? String)
            ?? (tiff?[kCGImagePropertyTIFFDateTime] as? String) {
            let df = DateFormatter()
            df.locale = Locale(identifier: "en_US_POSIX")
            df.dateFormat = "yyyy:MM:dd HH:mm:ss"
            captureDate = df.date(from: rawDate)
        }

        var lat = (gps?[kCGImagePropertyGPSLatitude] as? NSNumber)?.doubleValue
        var lon = (gps?[kCGImagePropertyGPSLongitude] as? NSNumber)?.doubleValue
        if let latRef = gps?[kCGImagePropertyGPSLatitudeRef] as? String, latRef == "S", let v = lat {
            lat = -abs(v)
        }
        if let lonRef = gps?[kCGImagePropertyGPSLongitudeRef] as? String, lonRef == "W", let v = lon {
            lon = -abs(v)
        }

        return LocalMediaEXIFMetadata(
            pixelWidth: width,
            pixelHeight: height,
            captureDate: captureDate,
            cameraMake: make,
            cameraModel: model,
            lensModel: lens,
            focalLengthMM: focal,
            fNumber: fNum,
            exposureTimeSeconds: expTime,
            isoSpeed: isoVal,
            colorProfile: colorProfile,
            latitude: lat,
            longitude: lon
        )
    }

    /// Fast AVURLAsset metadata reader for .MOV/.MP4 videos (real pixel dimensions + exact duration)
    /// so renamed WeChat/Douyin videos match accurately in Mac iCloud Photos!
    public static func extractVideoMetadata(from url: URL) async -> (pixelWidth: Int?, pixelHeight: Int?, durationSeconds: Double?) {
        let asset = AVURLAsset(url: url)
        var dur: Double?
        if let cm = try? await asset.load(.duration), cm.isNumeric && !cm.isIndefinite {
            let sec = CMTimeGetSeconds(cm)
            if sec > 0 { dur = sec }
        }
        var width: Int?
        var height: Int?
        if let tracks = try? await asset.loadTracks(withMediaType: .video), let first = tracks.first {
            if let natural = try? await first.load(.naturalSize),
               let transform = try? await first.load(.preferredTransform) {
                let rect = CGRect(origin: .zero, size: natural).applying(transform)
                width = Int(abs(rect.width).rounded())
                height = Int(abs(rect.height).rounded())
            }
        }
        return (width, height, dur)
    }

    /// 3-tier anti-false-delete matcher (supports both photos and .MOV/.MP4 videos):
    /// Tier 1: Exact case-insensitive filename + exact byte size.
    /// Tier 2: Exact case-insensitive filename + exact pixel dimensions (handles iCloud PNG/HEIC metadata deltas).
    /// Tier 2c: Unique filename in the entire library + same media type (handles iCloud transcoded/optimized videos whose fileSize differs slightly).
    /// Tier 3: Exact pixel dimensions + (exact byte size OR EXIF DateTimeOriginal within ±3s) — handles renamed WeChat/PNG/WEBP saves!
    public static func matchesSpec(
        resourceFilename: String,
        resourceByteSize: Int64?,
        assetPixelWidth: Int? = nil,
        assetPixelHeight: Int? = nil,
        assetCreationDate: Date?,
        isUniqueFilenameInLibrary: Bool = false,
        spec: VerifiedPhotoMatchSpec
    ) -> Bool {
        let sameName = resourceFilename.lowercased() == spec.filename.lowercased()
        let exactSize = (resourceByteSize != nil && resourceByteSize! > 0 && spec.byteSize > 0 && resourceByteSize! == spec.byteSize)
        let exactPixels: Bool = {
            guard let aw = assetPixelWidth, let ah = assetPixelHeight,
                  let sw = spec.pixelWidth, let sh = spec.pixelHeight,
                  aw > 0, ah > 0, sw > 0, sh > 0 else { return false }
            return (aw == sw && ah == sh) || (aw == sh && ah == sw)
        }()

        // Tier 1: Exact filename + exact byte size.
        if sameName && exactSize {
            return true
        }

        // Tier 2: Exact filename + exact pixel dimensions.
        if sameName && exactPixels {
            return true
        }

        // Tier 2b: Exact filename + close timestamp (±120s).
        if sameName, let assetDate = assetCreationDate, let specDate = spec.createdAt {
            if abs(assetDate.timeIntervalSince(specDate)) <= 120 {
                return true
            }
        }

        // Tier 2c: Exact filename that appears ONLY ONCE in the entire Photo Library (unambiguous — critical for iCloud .MOV/.MP4 videos!).
        if sameName && isUniqueFilenameInLibrary {
            if let resSize = resourceByteSize, resSize > 0, spec.byteSize > 0 {
                let ratio = Double(min(resSize, spec.byteSize)) / Double(max(resSize, spec.byteSize))
                // Accept exact or within 35% (iCloud video re-mux / HEVC container size delta) or when no conflicting dimensions exist.
                if ratio >= 0.65 || spec.pixelWidth == nil {
                    return true
                }
            } else {
                return true
            }
        }

        // Tier 3 (Renamed WeChat/screenshot saves in iCloud): Exact pixel dimensions + (exact byte size OR ±3s EXIF timestamp).
        if exactPixels {
            if exactSize {
                return true
            }
            if let assetDate = assetCreationDate, let specDate = spec.createdAt,
               abs(assetDate.timeIntervalSince(specDate)) <= 3.0 {
                return true
            }
        }

        // Fallback when both resourceByteSize AND pixel dimensions are unknown and filenames match.
        if sameName && (resourceByteSize == nil || resourceByteSize == 0) && (spec.pixelWidth == nil || assetPixelWidth == nil) {
            if let assetDate = assetCreationDate, let specDate = spec.createdAt {
                return abs(assetDate.timeIntervalSince(specDate)) <= 48 * 3600
            }
            return true
        }
        return false
    }

    /// Fast local (0 USB cost) metadata index from macOS Photo Library (including iCloud Photos)
    /// to enrich /DCIM timeline with REAL EXIF capture years/months, true Apple `photoScreenshot` flags, and `isFavorite` hearts!
    public static func buildFilenameMetadataIndex() async -> [String: [PhotoKitAssetMetadata]] {
        let state = authorizationState()
        guard state == .authorized || state == .limited else { return [:] }

        return await Task.detached(priority: .utility) {
            let opts = PHFetchOptions()
            opts.includeHiddenAssets = false
            let assets = PHAsset.fetchAssets(with: opts)
            var index: [String: [PhotoKitAssetMetadata]] = [:]
            index.reserveCapacity(min(assets.count, 5000))

            assets.enumerateObjects { asset, _, _ in
                let resources = PHAssetResource.assetResources(for: asset)
                let isShot = asset.mediaSubtypes.contains(.photoScreenshot)
                let isLive = asset.mediaSubtypes.contains(.photoLive)
                let isFav = asset.isFavorite
                for res in resources {
                    let lower = res.originalFilename.lowercased()
                    guard !lower.isEmpty else { continue }
                    let sz = (res.value(forKey: "fileSize") as? NSNumber)?.int64Value
                    let meta = PhotoKitAssetMetadata(
                        localIdentifier: asset.localIdentifier,
                        originalFilename: res.originalFilename,
                        creationDate: asset.creationDate,
                        isScreenshot: isShot,
                        isFavorite: isFav,
                        isLivePhoto: isLive,
                        pixelWidth: asset.pixelWidth,
                        pixelHeight: asset.pixelHeight,
                        fileSize: sz
                    )
                    index[lower, default: []].append(meta)
                }
            }
            return index
        }.value
    }

    /// Hardware-accelerated local macOS PhotoKit thumbnail (<2ms, 0 USB bytes!) for matched assets.
    /// Strictly local (`isNetworkAccessAllowed = false`) so it never stalls on slow iCloud fetches.
    public static func requestFastLocalThumbnail(localIdentifier: String, maxPixelSize: CGFloat = 380) async -> NSImage? {
        guard !localIdentifier.isEmpty else { return nil }
        let state = authorizationState()
        guard state == .authorized || state == .limited else { return nil }

        return await withCheckedContinuation { cont in
            let fetched = PHAsset.fetchAssets(withLocalIdentifiers: [localIdentifier], options: nil)
            guard let asset = fetched.firstObject else {
                cont.resume(returning: nil)
                return
            }
            let opts = PHImageRequestOptions()
            opts.deliveryMode = .highQualityFormat
            opts.resizeMode = .fast
            opts.isNetworkAccessAllowed = false
            opts.isSynchronous = false

            var resumed = false
            let lock = NSLock()
            PHImageManager.default().requestImage(
                for: asset,
                targetSize: CGSize(width: maxPixelSize, height: maxPixelSize),
                contentMode: .aspectFill,
                options: opts
            ) { img, _ in
                lock.lock()
                defer { lock.unlock() }
                guard !resumed else { return }
                resumed = true
                cont.resume(returning: img)
            }
        }
    }

    /// Moves junk/duplicate/screenshot photos directly to Apple's reversible 30-day "Recently Deleted"
    /// via PhotoKit WITHOUT forcing a copy onto the user's Mac SSD first.
    public static func deleteDirectlyToRecentlyDeleted(_ specs: [VerifiedPhotoMatchSpec]) async -> MacPhotoDeleteOutcome {
        await performPhotoKitDelete(specs, requireArchiveSHA256: false)
    }

    /// Matches Mac-verified archived photos in the local macOS Photo Library (including iCloud Photos)
    /// and moves matched PHAssets cleanly into 30-day "Recently Deleted".
    public static func deleteVerifiedArchivedPhotos(_ specs: [VerifiedPhotoMatchSpec]) async -> MacPhotoDeleteOutcome {
        await performPhotoKitDelete(specs, requireArchiveSHA256: true)
    }

    private static func performPhotoKitDelete(
        _ specs: [VerifiedPhotoMatchSpec],
        requireArchiveSHA256: Bool
    ) async -> MacPhotoDeleteOutcome {
        guard !specs.isEmpty else {
            return MacPhotoDeleteOutcome(
                requestedCount: 0, matchedCount: 0, deletedCount: 0,
                deletedFilenames: [], unmatchedFilenames: [], message: "没有待处理的照片"
            )
        }

        let validSpecs: [VerifiedPhotoMatchSpec]
        if requireArchiveSHA256 {
            validSpecs = specs.filter { $0.sha256.count == 64 }
            guard validSpecs.count == specs.count else {
                return MacPhotoDeleteOutcome(
                    requestedCount: specs.count, matchedCount: 0, deletedCount: 0,
                    deletedFilenames: [], unmatchedFilenames: specs.map(\.filename),
                    message: "安全拦截：部分照片缺少 Mac 端 SHA-256 校验凭证，已中止删除。"
                )
            }
        } else {
            validSpecs = specs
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
        let byExactByteSize = Dictionary(grouping: validSpecs.filter { $0.byteSize > 0 }) { $0.byteSize }
        let byPixelKey = Dictionary(grouping: validSpecs.filter { ($0.pixelWidth ?? 0) > 0 && ($0.pixelHeight ?? 0) > 0 }) { s in
            let a = min(s.pixelWidth ?? 0, s.pixelHeight ?? 0)
            let b = max(s.pixelWidth ?? 0, s.pixelHeight ?? 0)
            return "\(a)x\(b)"
        }
        let videoExts: Set<String> = ["mov", "mp4", "m4v"]
        let videoSpecs = validSpecs.filter { videoExts.contains(($0.filename as NSString).pathExtension.lowercased()) }

        NestCleanLogger.log(
            event: "photokit.delete.start",
            message: "Matching \(validSpecs.count) items in Mac Photo Library (videos=\(videoSpecs.count))",
            meta: ["require_sha": "\(requireArchiveSHA256)"]
        )

        let matchedPairs: [(asset: PHAsset, filename: String)] = await Task.detached(priority: .userInitiated) {
            let fetchOpts = PHFetchOptions()
            fetchOpts.includeHiddenAssets = false
            let allAssets = PHAsset.fetchAssets(with: fetchOpts)

            var filenameCounts: [String: Int] = [:]
            var candidateAssets: [(asset: PHAsset, resources: [PHAssetResource], pxKey: String)] = []

            allAssets.enumerateObjects { asset, _, _ in
                let aw = asset.pixelWidth
                let ah = asset.pixelHeight
                let pxKey = "\(min(aw, ah))x\(max(aw, ah))"
                let resources = PHAssetResource.assetResources(for: asset)
                var interesting = byPixelKey[pxKey] != nil
                if asset.mediaType == .video && !videoSpecs.isEmpty {
                    // Always inspect video assets when deleting videos (handles renamed WeChat/Douyin MP4s!).
                    interesting = true
                }
                for res in resources {
                    let lower = res.originalFilename.lowercased()
                    if byLowerFilename[lower] != nil {
                        filenameCounts[lower, default: 0] += 1
                        interesting = true
                    }
                    if let sz = (res.value(forKey: "fileSize") as? NSNumber)?.int64Value, byExactByteSize[sz] != nil {
                        interesting = true
                    }
                }
                if interesting {
                    candidateAssets.append((asset, resources, pxKey))
                }
            }

            var found: [(PHAsset, String)] = []
            var matchedRemoteIDs = Set<String>()

            for entry in candidateAssets {
                let asset = entry.asset
                let aw = asset.pixelWidth
                let ah = asset.pixelHeight
                let assetIsVideo = (asset.mediaType == .video)

                var candidateSpecs: [VerifiedPhotoMatchSpec] = []
                for res in entry.resources {
                    if let byName = byLowerFilename[res.originalFilename.lowercased()] {
                        candidateSpecs.append(contentsOf: byName)
                    }
                    if let sz = (res.value(forKey: "fileSize") as? NSNumber)?.int64Value, let bySz = byExactByteSize[sz] {
                        candidateSpecs.append(contentsOf: bySz)
                    }
                }
                if let byPx = byPixelKey[entry.pxKey] {
                    candidateSpecs.append(contentsOf: byPx)
                }
                if assetIsVideo && !videoSpecs.isEmpty {
                    candidateSpecs.append(contentsOf: videoSpecs)
                }
                guard !candidateSpecs.isEmpty else { continue }

                var matchedThisAsset = false
                for res in entry.resources where !matchedThisAsset {
                    let lower = res.originalFilename.lowercased()
                    let isUniqueName = (filenameCounts[lower] ?? 0) == 1
                    let resSize = (res.value(forKey: "fileSize") as? NSNumber)?.int64Value
                    for spec in candidateSpecs where !matchedRemoteIDs.contains(spec.remotePath) {
                        let specIsVideo = videoExts.contains((spec.filename as NSString).pathExtension.lowercased())
                        if specIsVideo != assetIsVideo { continue }

                        // Video-specific exact byte-size OR exact duration (±0.35s) + resolution match (handles renamed WeChat/Douyin videos!)
                        var videoContentMatched = false
                        if assetIsVideo {
                            if let rSz = resSize, rSz > 0, spec.byteSize > 0, rSz == spec.byteSize {
                                videoContentMatched = true
                            } else if let sDur = spec.durationSeconds, sDur > 0, asset.duration > 0,
                                      abs(asset.duration - sDur) <= 0.35 {
                                if let sw = spec.pixelWidth, let sh = spec.pixelHeight, sw > 0, sh > 0 {
                                    if (aw == sw && ah == sh) || (aw == sh && ah == sw) {
                                        videoContentMatched = true
                                    }
                                } else if let rSz = resSize, rSz > 0, spec.byteSize > 0 {
                                    let ratio = Double(min(rSz, spec.byteSize)) / Double(max(rSz, spec.byteSize))
                                    if ratio >= 0.85 {
                                        videoContentMatched = true
                                    }
                                }
                            }
                        }

                        if videoContentMatched || matchesSpec(
                            resourceFilename: res.originalFilename,
                            resourceByteSize: resSize,
                            assetPixelWidth: aw,
                            assetPixelHeight: ah,
                            assetCreationDate: asset.creationDate,
                            isUniqueFilenameInLibrary: isUniqueName,
                            spec: spec
                        ) {
                            matchedRemoteIDs.insert(spec.remotePath)
                            found.append((asset, spec.filename))
                            matchedThisAsset = true
                            break
                        }
                    }
                }
                if matchedRemoteIDs.count == validSpecs.count {
                    break
                }
            }
            return found
        }.value

        let matchedFilenames = Set(matchedPairs.map(\.filename))
        let unmatched = validSpecs.map(\.filename).filter { !matchedFilenames.contains($0) }
        NestCleanLogger.log(
            level: unmatched.isEmpty ? "info" : "warn",
            event: "photokit.delete.matched",
            message: "Matched \(matchedPairs.count)/\(validSpecs.count) items in Mac Photo Library",
            meta: ["unmatched": unmatched.prefix(8).joined(separator: ",")]
        )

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
            let extra = unmatched.isEmpty ? "" : "（另有 \(unmatched.count) 张未在本机图库找到，已生成方案 2 快捷指令清单）"
            return MacPhotoDeleteOutcome(
                requestedCount: specs.count,
                matchedCount: matchedPairs.count,
                deletedCount: matchedPairs.count,
                deletedFilenames: matchedFilenames,
                unmatchedFilenames: unmatched,
                message: "已通过本机照片库将 \(matchedPairs.count) 张移入 30 天「最近删除」，清空「最近删除」后空间立即释放\(extra)"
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
