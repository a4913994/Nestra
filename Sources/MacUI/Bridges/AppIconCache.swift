import AppKit
import DesignTokens
import IPCClient
import NativeBridges
import SwiftUI

/// Bounded in-memory + disk-backed cache for real iOS application PNG icons fetched via springboardservices.
/// Throttles concurrent USB fetches to <= 3 to keep USB 2.0 responsive during scrolling.
public actor AppIconLoader {
    public static let shared = AppIconLoader()

    private let memoryCache = NSCache<NSString, NSImage>()
    private var inFlight: [String: Task<SendableImageBox, Never>] = [:]
    private var activeCount = 0
    private let maxConcurrent = 3
    private var waiters: [CheckedContinuation<Void, Never>] = []

    public init() {
        memoryCache.countLimit = 200
    }

    public func icon(bundleID: String, udid: String?, client: NestraClient) async -> SendableImageBox {
        let key = "\(udid ?? "demo")::\(bundleID)"
        if let hit = memoryCache.object(forKey: key as NSString) {
            return SendableImageBox(hit)
        }
        if let existing = inFlight[key] {
            return await existing.value
        }

        let task = Task<SendableImageBox, Never> {
            await self.acquireSlot()
            defer { self.releaseSlot() }
            guard let res = try? await client.fetchAppIcon(bundleID: bundleID, udid: udid),
                  !res.iconPath.isEmpty,
                  let img = NSImage(contentsOfFile: res.iconPath) else {
                return SendableImageBox(nil)
            }
            self.memoryCache.setObject(img, forKey: key as NSString)
            return SendableImageBox(img)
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
    let client: NestraClient
    let size: CGFloat

    @State private var image: NSImage?

    public init(bundleID: String, appName: String, udid: String?, client: NestraClient, size: CGFloat = 32) {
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
                syntheticBrandIcon
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.225, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
                .strokeBorder(Color.white.opacity(scheme == .dark ? 0.14 : 0.22), lineWidth: 0.5)
        )
        .task(id: "\(udid ?? "")::\(bundleID)") {
            image = await AppIconLoader.shared.icon(bundleID: bundleID, udid: udid, client: client).image
        }
    }

    private var syntheticBrandIcon: some View {
        let spec = Self.brandSpec(for: bundleID, name: appName)
        return ZStack {
            LinearGradient(colors: spec.colors, startPoint: .topLeading, endPoint: .bottomTrailing)
            // Subtle glossy top specular sheen matching iOS App Icon depth
            LinearGradient(
                colors: [Color.white.opacity(0.22), Color.clear],
                startPoint: .top,
                endPoint: .center
            )
            Image(systemName: spec.symbol)
                .font(.system(size: size * 0.46, weight: .semibold))
                .foregroundStyle(spec.foreground)
                .shadow(color: .black.opacity(0.18), radius: 2, y: 1)
        }
    }

    private struct BrandIconSpec {
        let colors: [Color]
        let symbol: String
        let foreground: Color
    }

    private static func brandSpec(for bundleID: String, name: String) -> BrandIconSpec {
        let key = bundleID.lowercased()
        switch key {
        case "com.tencent.xin":
            return .init(colors: [Color(red: 0.13, green: 0.78, blue: 0.35), Color(red: 0.05, green: 0.62, blue: 0.24)], symbol: "message.fill", foreground: .white)
        case "com.mihoyo.yuanshen":
            return .init(colors: [Color(red: 0.24, green: 0.35, blue: 0.78), Color(red: 0.46, green: 0.28, blue: 0.74)], symbol: "sparkles", foreground: .white)
        case "com.zhiliaoapp.musically", "com.ss.iphone.ugc.aweme":
            return .init(colors: [Color(red: 0.10, green: 0.11, blue: 0.14), Color(red: 0.18, green: 0.14, blue: 0.24)], symbol: "music.note", foreground: Color(red: 0.24, green: 0.92, blue: 0.88))
        case "com.dji.go.v5":
            return .init(colors: [Color(red: 0.18, green: 0.22, blue: 0.28), Color(red: 0.09, green: 0.11, blue: 0.15)], symbol: "airplane", foreground: .white)
        case "com.spotify.client":
            return .init(colors: [Color(red: 0.14, green: 0.82, blue: 0.40), Color(red: 0.07, green: 0.58, blue: 0.26)], symbol: "waveform", foreground: .white)
        case "com.google.ios.youtube":
            return .init(colors: [Color(red: 0.96, green: 0.18, blue: 0.18), Color(red: 0.76, green: 0.07, blue: 0.10)], symbol: "play.fill", foreground: .white)
        case "ph.telegra.telegraph":
            return .init(colors: [Color(red: 0.20, green: 0.68, blue: 0.95), Color(red: 0.10, green: 0.50, blue: 0.85)], symbol: "paperplane.fill", foreground: .white)
        case "com.burbn.instagram":
            return .init(colors: [Color(red: 0.95, green: 0.46, blue: 0.22), Color(red: 0.82, green: 0.18, blue: 0.55), Color(red: 0.45, green: 0.22, blue: 0.78)], symbol: "camera.aperture", foreground: .white)
        case "com.google.maps":
            return .init(colors: [Color(red: 0.22, green: 0.68, blue: 0.44), Color(red: 0.18, green: 0.52, blue: 0.88)], symbol: "map.fill", foreground: .white)
        case "md.obsidian":
            return .init(colors: [Color(red: 0.46, green: 0.28, blue: 0.84), Color(red: 0.24, green: 0.14, blue: 0.52)], symbol: "diamond.fill", foreground: .white)
        case "com.google.chrome.ios":
            return .init(colors: [Color(red: 0.20, green: 0.56, blue: 0.96), Color(red: 0.14, green: 0.42, blue: 0.84)], symbol: "globe", foreground: .white)
        case "com.google.drive":
            return .init(colors: [Color(red: 0.18, green: 0.66, blue: 0.52), Color(red: 0.22, green: 0.48, blue: 0.86)], symbol: "externaldrive.fill.badge.icloud", foreground: .white)
        case "com.ideasoncanvas.mindnode":
            return .init(colors: [Color(red: 0.92, green: 0.36, blue: 0.28), Color(red: 0.78, green: 0.22, blue: 0.34)], symbol: "point.3.connected.trianglepath.dotted", foreground: .white)
        case "com.apple.mobilephone":
            return .init(colors: [Color(red: 0.22, green: 0.84, blue: 0.38), Color(red: 0.10, green: 0.68, blue: 0.25)], symbol: "phone.fill", foreground: .white)
        case "com.apple.mobilesafari":
            return .init(colors: [Color(red: 0.22, green: 0.72, blue: 0.98), Color(red: 0.10, green: 0.46, blue: 0.92)], symbol: "safari.fill", foreground: .white)
        case "com.apple.mobilesms":
            return .init(colors: [Color(red: 0.26, green: 0.86, blue: 0.42), Color(red: 0.12, green: 0.70, blue: 0.28)], symbol: "bubble.left.fill", foreground: .white)
        case "com.apple.camera":
            return .init(colors: [Color(red: 0.72, green: 0.74, blue: 0.77), Color(red: 0.46, green: 0.48, blue: 0.52)], symbol: "camera.fill", foreground: Color(white: 0.12))
        case "com.apple.mobileslideshow":
            return .init(colors: [Color(red: 0.96, green: 0.56, blue: 0.30), Color(red: 0.86, green: 0.34, blue: 0.58), Color(red: 0.34, green: 0.58, blue: 0.94)], symbol: "photo.fill", foreground: .white)
        case "com.apple.mobilecal":
            return .init(colors: [Color(red: 0.94, green: 0.28, blue: 0.26), Color(red: 0.80, green: 0.16, blue: 0.18)], symbol: "calendar", foreground: .white)
        case "com.apple.mobilenotes":
            return .init(colors: [Color(red: 0.96, green: 0.76, blue: 0.22), Color(red: 0.86, green: 0.60, blue: 0.12)], symbol: "note.text", foreground: .white)
        case "com.apple.preferences":
            return .init(colors: [Color(red: 0.58, green: 0.61, blue: 0.65), Color(red: 0.38, green: 0.40, blue: 0.44)], symbol: "gearshape.fill", foreground: .white)
        case "com.atebits.tweetie2":
            return .init(colors: [Color(red: 0.12, green: 0.13, blue: 0.16), Color(red: 0.05, green: 0.06, blue: 0.08)], symbol: "at", foreground: .white)
        case "notion.id":
            return .init(colors: [Color(red: 0.18, green: 0.18, blue: 0.20), Color(red: 0.10, green: 0.10, blue: 0.12)], symbol: "doc.text.fill", foreground: .white)
        case "com.tinyspeck.chatlyio":
            return .init(colors: [Color(red: 0.36, green: 0.14, blue: 0.42), Color(red: 0.22, green: 0.08, blue: 0.30)], symbol: "number", foreground: .white)
        case "com.github.stormcolor":
            return .init(colors: [Color(red: 0.14, green: 0.16, blue: 0.20), Color(red: 0.07, green: 0.08, blue: 0.11)], symbol: "chevron.left.forwardslash.chevron.right", foreground: .white)
        case "com.airbnb.app":
            return .init(colors: [Color(red: 0.98, green: 0.35, blue: 0.38), Color(red: 0.86, green: 0.22, blue: 0.34)], symbol: "house.fill", foreground: .white)
        case "com.ubercab.uberclient":
            return .init(colors: [Color(red: 0.11, green: 0.12, blue: 0.14), Color(red: 0.04, green: 0.05, blue: 0.06)], symbol: "car.fill", foreground: .white)
        case "com.booking.bookingapp":
            return .init(colors: [Color(red: 0.08, green: 0.28, blue: 0.64), Color(red: 0.04, green: 0.18, blue: 0.46)], symbol: "bed.double.fill", foreground: .white)
        default:
            let palettes: [[Color]] = [
                [Color(red: 0.26, green: 0.56, blue: 0.88), Color(red: 0.16, green: 0.38, blue: 0.72)],
                [Color(red: 0.24, green: 0.68, blue: 0.58), Color(red: 0.14, green: 0.48, blue: 0.44)],
                [Color(red: 0.86, green: 0.44, blue: 0.32), Color(red: 0.68, green: 0.28, blue: 0.22)],
                [Color(red: 0.54, green: 0.42, blue: 0.82), Color(red: 0.36, green: 0.26, blue: 0.64)],
            ]
            let idx = abs(bundleID.hashValue) % palettes.count
            return .init(colors: palettes[idx], symbol: "app.fill", foreground: .white)
        }
    }
}
