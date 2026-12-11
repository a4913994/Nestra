import CoreGraphics
import CoreImage
import CoreML
import DeviceModels
import Foundation
import ImageIO
import Metal
import Vision

/// Immutable Vision feature-print observation safely passed across concurrency boundaries.
private struct FeaturePrintBox: @unchecked Sendable {
    let observation: VNFeaturePrintObservation
}

/// Offline Apple Silicon media analyzer with strict concurrency bounding (Risk #17).
public final class VisionMediaAnalyzer: Sendable {
    public struct Configuration: Sendable {
        public let maxConcurrentTasks: Int
        public let similarityDistanceThreshold: Float
        public let largeVideoThresholdBytes: Int64
        public let oldScreenshotAgeDays: Int
        public let blurSharpnessThreshold: Double
        public let thumbnailMaxPixelSize: Int

        public init(
            maxConcurrentTasks: Int = 4,
            similarityDistanceThreshold: Float = 0.58,
            largeVideoThresholdBytes: Int64 = 100 * 1000 * 1000,
            oldScreenshotAgeDays: Int = 30,
            blurSharpnessThreshold: Double = 0.04,
            thumbnailMaxPixelSize: Int = 512
        ) {
            self.maxConcurrentTasks = max(1, maxConcurrentTasks)
            self.similarityDistanceThreshold = similarityDistanceThreshold
            self.largeVideoThresholdBytes = largeVideoThresholdBytes
            self.oldScreenshotAgeDays = oldScreenshotAgeDays
            self.blurSharpnessThreshold = blurSharpnessThreshold
            self.thumbnailMaxPixelSize = thumbnailMaxPixelSize
        }
    }

    private let config: Configuration

    public init(config: Configuration = Configuration()) {
        self.config = config
    }

    /// Scans a local folder (or mounted/exported DCIM directory) into MediaAssets with EXIF metadata.
    public static func discoverAssets(in directory: URL) throws -> [MediaAsset] {
        let fm = FileManager.default
        let imageExts: Set<String> = ["jpg", "jpeg", "png", "heic", "heif", "webp", "tiff"]
        let videoExts: Set<String> = ["mov", "mp4", "m4v"]

        guard let enumerator = fm.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey, .creationDateKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var assets: [MediaAsset] = []
        while let url = enumerator.nextObject() as? URL {
            guard let vals = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey, .creationDateKey, .contentModificationDateKey]),
                  vals.isRegularFile == true else {
                continue
            }
            let ext = url.pathExtension.lowercased()
            let isImage = imageExts.contains(ext)
            let isVideo = videoExts.contains(ext)
            guard isImage || isVideo else { continue }

            let size = Int64(vals.fileSize ?? 0)
            var created = vals.creationDate ?? vals.contentModificationDate ?? Date()
            var width = 0
            var height = 0
            var cameraModel: String?
            var geo: GeoCoordinate?

            if isImage, let meta = extractImageMetadata(url: url) {
                width = meta.width
                height = meta.height
                cameraModel = meta.cameraModel
                geo = meta.location
                if let exifDate = meta.captureDate {
                    created = exifDate
                }
            }

            let lowerName = url.lastPathComponent.lowercased()
            let kind: MediaKind
            if isVideo {
                kind = .video
            } else if ext == "png" && (lowerName.contains("screenshot") || lowerName.contains("截屏") || lowerName.hasPrefix("img_")) && cameraModel == nil {
                kind = .screenshot
            } else {
                kind = .photo
            }

            assets.append(
                MediaAsset(
                    id: url.path,
                    filename: url.lastPathComponent,
                    localURL: url,
                    kind: kind,
                    byteSize: size,
                    createdAt: created,
                    pixelWidth: width,
                    pixelHeight: height,
                    cameraModel: cameraModel,
                    location: geo
                )
            )
        }
        return assets.sorted { $0.createdAt > $1.createdAt }
    }

    /// Runs bounded-concurrency Vision analysis, similarity clustering, clutter/blur bucketing, and offline place grouping.
    public func analyze(assets: [MediaAsset]) async -> MediaScanSummary {
        let startTime = Date()
        let localConfig = self.config
        let maxConcurrency = localConfig.maxConcurrentTasks

        var analyzedPairs: [(AnalyzedMediaItem, FeaturePrintBox?)] = []
        analyzedPairs.reserveCapacity(assets.count)

        await withTaskGroup(of: (AnalyzedMediaItem, FeaturePrintBox?)?.self) { group in
            var index = 0
            while index < min(maxConcurrency, assets.count) {
                let asset = assets[index]
                index += 1
                group.addTask {
                    Self.analyzeSingle(asset: asset, config: localConfig)
                }
            }

            while let result = await group.next() {
                if let pair = result {
                    analyzedPairs.append(pair)
                }
                if index < assets.count {
                    let asset = assets[index]
                    index += 1
                    group.addTask {
                        Self.analyzeSingle(asset: asset, config: localConfig)
                    }
                }
            }
        }

        let allItems = analyzedPairs.map(\.0)
        let similarityGroups = clusterSimilar(pairs: analyzedPairs, threshold: config.similarityDistanceThreshold)

        var buckets: [CleanupBucket: [AnalyzedMediaItem]] = [:]
        for bucket in CleanupBucket.allCases {
            buckets[bucket] = []
        }
        for group in similarityGroups {
            buckets[.similarPhotos, default: []].append(contentsOf: group.candidatesToDelete)
        }
        for item in allItems {
            for b in item.buckets where b != .similarPhotos {
                buckets[b, default: []].append(item)
            }
        }

        let placeGroups = OfflinePlaceCatalog.groupByPlace(assets: assets)
        let elapsed = Date().timeIntervalSince(startTime)

        return MediaScanSummary(
            allItems: allItems,
            similarityGroups: similarityGroups,
            bucketItems: buckets,
            placeGroups: placeGroups,
            elapsedSeconds: elapsed
        )
    }

    private static func analyzeSingle(
        asset: MediaAsset,
        config: Configuration
    ) -> (AnalyzedMediaItem, FeaturePrintBox?)? {
        let sha256 = (try? SafeExportPipeline.sha256Hex(of: asset.localURL)) ?? ""
        var buckets: [CleanupBucket] = []
        var evidence: [EvidenceItem] = []

        if asset.kind == .video {
            if asset.byteSize >= config.largeVideoThresholdBytes {
                buckets.append(.largeVideos)
                evidence.append(EvidenceItem(
                    kind: .observation,
                    summary: "视频体积 \(ByteFormat.gbString(asset.byteSize))，超过 100 MB 阈值",
                    source: "filesystem.size"
                ))
            }
            let item = AnalyzedMediaItem(
                asset: asset,
                sha256: sha256,
                sharpnessScore: 1.0,
                faceQualityScore: nil,
                textRegionCount: 0,
                topLabels: ["video"],
                qualityScore: 1.0,
                buckets: buckets,
                evidence: evidence
            )
            return (item, nil)
        }

        // Old screenshot check
        if asset.kind == .screenshot {
            let ageDays = Int(Date().timeIntervalSince(asset.createdAt) / 86_400)
            if ageDays >= config.oldScreenshotAgeDays {
                buckets.append(.oldScreenshots)
                evidence.append(EvidenceItem(
                    kind: .observation,
                    summary: "截屏已超过 \(ageDays) 天（阈值 \(config.oldScreenshotAgeDays) 天）",
                    source: "metadata.createdAt"
                ))
            }
        }

        guard let cgImage = loadDownsampledCGImage(url: asset.localURL, maxPixelSize: config.thumbnailMaxPixelSize) else {
            let item = AnalyzedMediaItem(
                asset: asset,
                sha256: sha256,
                sharpnessScore: 0,
                faceQualityScore: nil,
                textRegionCount: 0,
                topLabels: [],
                qualityScore: 0,
                buckets: buckets,
                evidence: evidence
            )
            return (item, nil)
        }

        let sharpness = estimateEdgeSharpness(cgImage: cgImage)
        if sharpness < config.blurSharpnessThreshold {
            buckets.append(.blurryPhotos)
            evidence.append(EvidenceItem(
                kind: .derivation,
                summary: String(format: "边缘清晰度得分 %.3f 低于阈值 %.3f（疑似拍糊/失焦）", sharpness, config.blurSharpnessThreshold),
                source: "CoreImage.CIEdges"
            ))
        }

        let featureReq = VNGenerateImageFeaturePrintRequest()
        let faceReq = VNDetectFaceCaptureQualityRequest()
        let textReq = VNRecognizeTextRequest()
        textReq.recognitionLevel = .fast
        let classifyReq = VNClassifyImageRequest()

        let requests: [VNRequest] = [featureReq, faceReq, textReq, classifyReq]
        // Headless / virtualized macOS VMs (e.g. GitHub Actions) lack Metal/ANE hardware;
        // pin Vision requests to CPU when no Metal GPU is present or under CI to avoid ANE deadlock.
        if MTLCreateSystemDefaultDevice() == nil || ProcessInfo.processInfo.environment["CI"] != nil {
            if let cpuDevice = MLComputeDevice.allComputeDevices.first(where: {
                if case .cpu = $0 { return true }
                return false
            }) {
                for req in requests {
                    req.setComputeDevice(cpuDevice, for: .main)
                }
            }
        }

        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        try? handler.perform(requests)

        let featureBox = (featureReq.results?.first as? VNFeaturePrintObservation).map(FeaturePrintBox.init)
        let faceQualities = (faceReq.results ?? []).compactMap { $0.faceCaptureQuality }.map(Double.init)
        let avgFaceQuality: Double? = faceQualities.isEmpty ? nil : faceQualities.reduce(0, +) / Double(faceQualities.count)
        let textCount = textReq.results?.count ?? 0
        let labels = (classifyReq.results ?? [])
            .filter { $0.confidence >= 0.35 }
            .prefix(5)
            .map(\.identifier)

        // Clutter heuristic: receipts, whiteboards, documents, parking lots.
        let clutterKeywords: Set<String> = ["document", "receipt", "text", "whiteboard", "sign", "screenshot", "parking"]
        let matchedClutter = labels.first { lbl in
            clutterKeywords.contains { lbl.lowercased().contains($0) }
        }
        if textCount >= 8 || matchedClutter != nil {
            buckets.append(.clutterPhotos)
            let reason = matchedClutter != nil
                ? "端侧视觉分类命中「\(matchedClutter!)」，含 \(textCount) 处文字区域"
                : "检测到密集文字区域（\(textCount) 处），疑似收据/白板/临时拍图"
            evidence.append(EvidenceItem(
                kind: .inference,
                summary: reason,
                source: "Vision.VNClassify+OCR"
            ))
        }

        // Composite quality score for picking best shot in a similar group.
        let resolutionScore = min(1.0, Double(asset.pixelWidth * asset.pixelHeight) / 12_000_000.0)
        let faceComponent = avgFaceQuality ?? 0.5
        let qualityScore = min(1.0, sharpness * 4.0) * 0.5 + faceComponent * 0.3 + resolutionScore * 0.2

        let item = AnalyzedMediaItem(
            asset: asset,
            sha256: sha256,
            sharpnessScore: sharpness,
            faceQualityScore: avgFaceQuality,
            textRegionCount: textCount,
            topLabels: Array(labels),
            qualityScore: qualityScore,
            buckets: buckets,
            evidence: evidence
        )
        return (item, featureBox)
    }

    private func clusterSimilar(
        pairs: [(AnalyzedMediaItem, FeaturePrintBox?)],
        threshold: Float
    ) -> [SimilarityGroup] {
        let valid = pairs.compactMap { item, box -> (AnalyzedMediaItem, VNFeaturePrintObservation)? in
            guard let box else { return nil }
            return (item, box.observation)
        }

        var visited = Array(repeating: false, count: valid.count)
        var groups: [SimilarityGroup] = []

        for i in 0..<valid.count where !visited[i] {
            visited[i] = true
            var cluster: [AnalyzedMediaItem] = [valid[i].0]
            var minDist: Float = 1.0

            for j in (i + 1)..<valid.count where !visited[j] {
                var distance: Float = 1.0
                if valid[i].0.sha256 == valid[j].0.sha256 && !valid[i].0.sha256.isEmpty {
                    distance = 0.0
                } else {
                    try? valid[i].1.computeDistance(&distance, to: valid[j].1)
                }
                if distance <= threshold {
                    visited[j] = true
                    cluster.append(valid[j].0)
                    minDist = min(minDist, distance)
                }
            }

            if cluster.count >= 2 {
                let ranked = cluster.sorted { a, b in
                    if abs(a.qualityScore - b.qualityScore) > 0.01 {
                        return a.qualityScore > b.qualityScore
                    }
                    return a.asset.byteSize > b.asset.byteSize
                }
                let best = ranked[0]
                let rest = Array(ranked.dropFirst())
                let kind: EvidenceKind = minDist == 0 ? .observation : .derivation
                let summary = minDist == 0
                    ? "SHA-256 完全一致的重复照片；保留清晰度/体积最优项（\(ByteFormat.gbString(best.asset.byteSize))）"
                    : String(format: "Vision 特征距离 %.2f ≤ %.2f；推荐保留综合质量得分最高项（%.2f）", minDist, threshold, best.qualityScore)

                groups.append(
                    SimilarityGroup(
                        id: "sim-\(best.id)",
                        recommendedKeep: best,
                        candidatesToDelete: rest,
                        minDistance: minDist,
                        evidence: [
                            EvidenceItem(kind: kind, summary: summary, source: "Vision.FeaturePrint+QualityRanker")
                        ]
                    )
                )
            }
        }
        return groups.sorted { $0.reclaimableBytes > $1.reclaimableBytes }
    }

    private static func loadDownsampledCGImage(url: URL, maxPixelSize: Int) -> CGImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary)
    }

    /// Computes normalized edge energy using CoreImage CIEdges + CIAreaAverage (fast GPU/ANE path).
    private static func estimateEdgeSharpness(cgImage: CGImage) -> Double {
        let ciImage = CIImage(cgImage: cgImage)
        guard let edgesFilter = CIFilter(name: "CIEdges") else { return 0.5 }
        edgesFilter.setValue(ciImage, forKey: kCIInputImageKey)
        edgesFilter.setValue(2.0, forKey: kCIInputIntensityKey)
        guard let edgesOut = edgesFilter.outputImage,
              let avgFilter = CIFilter(name: "CIAreaAverage") else {
            return 0.5
        }
        avgFilter.setValue(edgesOut, forKey: kCIInputImageKey)
        avgFilter.setValue(CIVector(cgRect: edgesOut.extent), forKey: kCIInputExtentKey)
        guard let avgOut = avgFilter.outputImage else { return 0.5 }

        let useSoftware = (MTLCreateSystemDefaultDevice() == nil || ProcessInfo.processInfo.environment["CI"] != nil)
        let context = CIContext(options: [.useSoftwareRenderer: useSoftware])
        var pixel = [UInt8](repeating: 0, count: 4)
        context.render(
            avgOut,
            toBitmap: &pixel,
            rowBytes: 4,
            bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
            format: .RGBA8,
            colorSpace: CGColorSpaceCreateDeviceRGB()
        )
        let luminance = (0.299 * Double(pixel[0]) + 0.587 * Double(pixel[1]) + 0.114 * Double(pixel[2])) / 255.0
        return luminance
    }

    private struct ExtractedImageMeta {
        let width: Int
        let height: Int
        let cameraModel: String?
        let captureDate: Date?
        let location: GeoCoordinate?
    }

    private static func extractImageMetadata(url: URL) -> ExtractedImageMeta? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] else {
            return nil
        }

        let width = (props[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue ?? 0
        let height = (props[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue ?? 0

        let tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
        let cameraModel = tiff?[kCGImagePropertyTIFFModel] as? String

        var captureDate: Date?
        if let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any],
           let rawDate = exif[kCGImagePropertyExifDateTimeOriginal] as? String {
            let df = DateFormatter()
            df.locale = Locale(identifier: "en_US_POSIX")
            df.dateFormat = "yyyy:MM:dd HH:mm:ss"
            captureDate = df.date(from: rawDate)
        }

        var location: GeoCoordinate?
        if let gps = props[kCGImagePropertyGPSDictionary] as? [CFString: Any],
           let latVal = (gps[kCGImagePropertyGPSLatitude] as? NSNumber)?.doubleValue,
           let lonVal = (gps[kCGImagePropertyGPSLongitude] as? NSNumber)?.doubleValue {
            let latRef = (gps[kCGImagePropertyGPSLatitudeRef] as? String) ?? "N"
            let lonRef = (gps[kCGImagePropertyGPSLongitudeRef] as? String) ?? "E"
            let lat = latRef.uppercased() == "S" ? -abs(latVal) : abs(latVal)
            let lon = lonRef.uppercased() == "W" ? -abs(lonVal) : abs(lonVal)
            location = GeoCoordinate(latitude: lat, longitude: lon)
        }

        return ExtractedImageMeta(
            width: width,
            height: height,
            cameraModel: cameraModel,
            captureDate: captureDate,
            location: location
        )
    }
}

/// Lightweight 100% offline city/country reverse-geocoding catalog for grouping photos by place without uploading coordinates.
public enum OfflinePlaceCatalog {
    private struct CityEntry {
        let city: String
        let country: String
        let lat: Double
        let lon: Double
        let radiusKm: Double
    }

    private static let cities: [CityEntry] = [
        CityEntry(city: "杭州市", country: "中国", lat: 30.2741, lon: 120.1551, radiusKm: 80),
        CityEntry(city: "湖州市", country: "中国", lat: 30.8943, lon: 120.0868, radiusKm: 55),
        CityEntry(city: "上海市", country: "中国", lat: 31.2304, lon: 121.4737, radiusKm: 80),
        CityEntry(city: "北京市", country: "中国", lat: 39.9042, lon: 116.4074, radiusKm: 90),
        CityEntry(city: "深圳市", country: "中国", lat: 22.5431, lon: 114.0579, radiusKm: 60),
        CityEntry(city: "广州市", country: "中国", lat: 23.1291, lon: 113.2644, radiusKm: 70),
        CityEntry(city: "成都市", country: "中国", lat: 30.5728, lon: 104.0668, radiusKm: 80),
        CityEntry(city: "南京市", country: "中国", lat: 32.0603, lon: 118.7969, radiusKm: 70),
        CityEntry(city: "苏州市", country: "中国", lat: 31.2989, lon: 120.5853, radiusKm: 60),
        CityEntry(city: "香港", country: "中国", lat: 22.3193, lon: 114.1694, radiusKm: 35),
        CityEntry(city: "东京", country: "日本", lat: 35.6762, lon: 139.6503, radiusKm: 90),
        CityEntry(city: "大阪", country: "日本", lat: 34.6937, lon: 135.5023, radiusKm: 70),
        CityEntry(city: "京都", country: "日本", lat: 35.0116, lon: 135.7681, radiusKm: 50),
        CityEntry(city: "新加坡", country: "新加坡", lat: 1.3521, lon: 103.8198, radiusKm: 40),
        CityEntry(city: "旧金山", country: "美国", lat: 37.7749, lon: -122.4194, radiusKm: 80),
        CityEntry(city: "纽约", country: "美国", lat: 40.7128, lon: -74.0060, radiusKm: 80),
        CityEntry(city: "伦敦", country: "英国", lat: 51.5072, lon: -0.1276, radiusKm: 80),
    ]

    public static func resolve(_ coord: GeoCoordinate) -> (city: String, country: String) {
        var best: (entry: CityEntry, dist: Double)?
        for c in cities {
            let d = haversineKm(lat1: coord.latitude, lon1: coord.longitude, lat2: c.lat, lon2: c.lon)
            if d <= c.radiusKm, best == nil || d < best!.dist {
                best = (c, d)
            }
        }
        if let best {
            return (best.entry.city, best.entry.country)
        }
        return (String(format: "%.1f°, %.1f°", coord.latitude, coord.longitude), "其他地区")
    }

    public static func groupByPlace(assets: [MediaAsset]) -> [PlaceGroup] {
        var grouped: [String: (city: String, country: String, assets: [MediaAsset])] = [:]
        for asset in assets {
            guard let loc = asset.location else { continue }
            let resolved = resolve(loc)
            let key = "\(resolved.country)::\(resolved.city)"
            var bucket = grouped[key] ?? (resolved.city, resolved.country, [])
            bucket.assets.append(asset)
            grouped[key] = bucket
        }
        return grouped.values
            .map { PlaceGroup(city: $0.city, country: $0.country, assets: $0.assets) }
            .sorted { $0.assets.count > $1.assets.count }
    }

    private static func haversineKm(lat1: Double, lon1: Double, lat2: Double, lon2: Double) -> Double {
        let r = 6371.0
        let dLat = (lat2 - lat1) * .pi / 180.0
        let dLon = (lon2 - lon1) * .pi / 180.0
        let a = sin(dLat / 2) * sin(dLat / 2)
            + cos(lat1 * .pi / 180.0) * cos(lat2 * .pi / 180.0) * sin(dLon / 2) * sin(dLon / 2)
        return 2 * r * atan2(sqrt(a), sqrt(1 - a))
    }
}
