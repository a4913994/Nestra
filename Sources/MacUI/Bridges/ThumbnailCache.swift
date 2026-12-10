import AppKit
import ImageIO
import SwiftUI

/// Bounded, off-main-thread thumbnail decoder + NSCache to keep LazyVGrid smooth on 50k+ photo libraries.
public final class ThumbnailCache: @unchecked Sendable {
    public static let shared = ThumbnailCache()
    private let cache: NSCache<NSString, NSImage>

    private init() {
        let c = NSCache<NSString, NSImage>()
        c.countLimit = 400
        self.cache = c
    }

    public func thumbnail(for url: URL, maxPixelSize: Int = 360) async -> NSImage? {
        let key = "\(url.path)#\(maxPixelSize)" as NSString
        if let hit = cache.object(forKey: key) {
            return hit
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
            return image
        }.value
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
