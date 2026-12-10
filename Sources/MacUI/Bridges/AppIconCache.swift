import AppKit
import DesignTokens
import IPCClient
import SwiftUI

/// Bounded in-memory + disk-backed cache for real iOS application PNG icons fetched via springboardservices.
/// Throttles concurrent USB fetches to <= 3 to keep USB 2.0 responsive during scrolling.
public actor AppIconLoader {
    public static let shared = AppIconLoader()

    private let memoryCache = NSCache<NSString, NSImage>()
    private var inFlight: [String: Task<NSImage?, Never>] = [:]
    private var activeCount = 0
    private let maxConcurrent = 3
    private var waiters: [CheckedContinuation<Void, Never>] = []

    public init() {
        memoryCache.countLimit = 200
    }

    public func icon(bundleID: String, udid: String?, client: NestCleanClient) async -> NSImage? {
        let key = "\(udid ?? "demo")::\(bundleID)"
        if let hit = memoryCache.object(forKey: key as NSString) {
            return hit
        }
        if let existing = inFlight[key] {
            return await existing.value
        }

        let task = Task<NSImage?, Never> {
            await self.acquireSlot()
            defer { self.releaseSlot() }
            guard let res = try? await client.fetchAppIcon(bundleID: bundleID, udid: udid),
                  !res.iconPath.isEmpty,
                  let img = NSImage(contentsOfFile: res.iconPath) else {
                return nil
            }
            self.memoryCache.setObject(img, forKey: key as NSString)
            return img
        }
        inFlight[key] = task
        let result = await task.value
        inFlight[key] = nil
        return result
    }

    private func acquireSlot() async {
        if activeCount < maxConcurrent {
            activeCount += 1
            return
        }
        await withCheckedContinuation { cont in
            waiters.append(cont)
        }
    }

    private func releaseSlot() {
        if let next = waiters.first {
            waiters.removeFirst()
            next.resume()
        } else {
            activeCount = max(0, activeCount - 1)
        }
    }
}

/// Displays a real iOS App PNG icon with crisp iOS squircle corners and a quiet fallback initial.
public struct DeviceAppIconView: View {
    @Environment(\.colorScheme) private var scheme
    let bundleID: String
    let appName: String
    let udid: String?
    let client: NestCleanClient
    let size: CGFloat

    @State private var image: NSImage?

    public init(bundleID: String, appName: String, udid: String?, client: NestCleanClient, size: CGFloat = 32) {
        self.bundleID = bundleID
        self.appName = appName
        self.udid = udid
        self.client = client
        self.size = size
    }

    public var body: some View {
        Group {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
            } else {
                RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
                    .fill(NestColors.elevatedSurface(for: scheme))
                    .overlay(
                        Text(String(appName.prefix(1)))
                            .font(NestFont.rowTitle)
                            .foregroundStyle(NestColors.textSecondary)
                    )
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.225, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
                .strokeBorder(NestColors.hairline(for: scheme), lineWidth: 0.5)
        )
        .task(id: "\(udid ?? "")::\(bundleID)") {
            image = await AppIconLoader.shared.icon(bundleID: bundleID, udid: udid, client: client)
        }
    }
}
