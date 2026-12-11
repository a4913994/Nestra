import AppKit
import AVFoundation
import ImageIO
import SwiftUI

public struct MediaPreviewResult: @unchecked Sendable {
    public let image: NSImage
    public let durationSeconds: Double?

    public init(image: NSImage, durationSeconds: Double? = nil) {
        self.image = image
        self.durationSeconds = durationSeconds
    }
}

/// Bounded, off-main-thread image + video thumbnail decoder & NSCache.
/// Uses CGImageSource for photos/HEIC and AVAssetImageGenerator for .MOV/.MP4 videos.
public final class ThumbnailCache: @unchecked Sendable {
    public static let shared = ThumbnailCache()
    private let cache: NSCache<NSString, NSImage>
    private let durationCache: NSCache<NSString, NSNumber>

    private static let videoExtensions: Set<String> = ["mov", "mp4", "m4v"]

    private init() {
        let c = NSCache<NSString, NSImage>()
        c.countLimit = 400
        self.cache = c
        let d = NSCache<NSString, NSNumber>()
        d.countLimit = 400
        self.durationCache = d
    }

    @MainActor
    public func thumbnail(for url: URL, maxPixelSize: Int = 360) async -> NSImage? {
        await preview(for: url, maxPixelSize: maxPixelSize)?.image
    }

    public func preview(for url: URL, maxPixelSize: Int = 360) async -> MediaPreviewResult? {
        let key = "\(url.path)#\(maxPixelSize)" as NSString
        if let hit = cache.object(forKey: key) {
            let dur = durationCache.object(forKey: key)?.doubleValue
            return MediaPreviewResult(image: hit, durationSeconds: dur)
        }

        let ext = url.pathExtension.lowercased()
        if Self.videoExtensions.contains(ext) {
            return await decodeVideoPreview(url: url, maxPixelSize: maxPixelSize, key: key)
        }

        return await Task.detached(priority: .utility) { [cache] in
            guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
            let opts: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true,
            ]
            guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
            let image = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
            cache.setObject(image, forKey: key)
            return MediaPreviewResult(image: image, durationSeconds: nil)
        }.value
    }

    private func decodeVideoPreview(url: URL, maxPixelSize: Int, key: NSString) async -> MediaPreviewResult? {
        let asset = AVURLAsset(url: url)
        let durationVal: Double? = await {
            if let cm = try? await asset.load(.duration), cm.isNumeric && !cm.isIndefinite {
                let sec = CMTimeGetSeconds(cm)
                return sec > 0 ? sec : nil
            }
            return nil
        }()

        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: maxPixelSize, height: maxPixelSize)
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.5, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = CMTime(seconds: 0.5, preferredTimescale: 600)

        // Grab a crisp frame slightly past t=0 to avoid black fade-in frames.
        let targetSec = min(0.6, max(0.0, (durationVal ?? 0) * 0.12))
        let targetTime = CMTime(seconds: targetSec, preferredTimescale: 600)

        let cgImage: CGImage? = await withCheckedContinuation { cont in
            generator.generateCGImageAsynchronously(for: targetTime) { cg, _, _ in
                cont.resume(returning: cg)
            }
        }
        guard let cgImage else { return nil }
        let image = NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
        cache.setObject(image, forKey: key)
        if let durationVal {
            durationCache.setObject(NSNumber(value: durationVal), forKey: key)
        }
        return MediaPreviewResult(image: image, durationSeconds: durationVal)
    }

    public static func formatDuration(_ seconds: Double) -> String {
        let total = max(1, Int(seconds.rounded()))
        let mins = total / 60
        let secs = total % 60
        return String(format: "%d:%02d", mins, secs)
    }
}

public struct AsyncThumbnailImage: View {
    let url: URL
    let maxPixelSize: Int

    @State private var image: NSImage?

    public init(url: URL, maxPixelSize: Int = 360) {
        self.url = url
        self.maxPixelSize = maxPixelSize
    }

    public var body: some View {
        Group {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Rectangle()
                    .fill(.quaternary.opacity(0.45))
                    .overlay {
                        Image(systemName: "photo")
                            .foregroundStyle(.tertiary)
                    }
            }
        }
        .task(id: url) {
            image = await ThumbnailCache.shared.thumbnail(for: url, maxPixelSize: maxPixelSize)
        }
    }
}
