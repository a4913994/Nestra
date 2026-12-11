import DesignTokens
import DeviceModels
import IPCClient
import SwiftUI

/// Living physical iPhone chassis with bidirectional direct-manipulation linkage:
/// - Hovering a block in the Space Map highlights the exact App icon inside this iPhone screen with a Signal Persimmon ring
/// - Clicking any App icon inside the iPhone screen stages/focuses it in the Space Map
/// - Clicking the top-right battery indicator opens the 2-column Hardware Diagnostics report
public struct LiveiPhoneDeviceView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let overview: DeviceOverview?
    let topApps: [InstalledApp]
    let client: NestCleanClient?
    let isWaitingMode: Bool
    let highlightedBundleID: String?
    let stagedBundleIDs: Set<String>
    let wallpaperImage: NSImage?
    let wallpaperIsLight: Bool
    let onHoverApp: ((InstalledApp?) -> Void)?
    let onTapApp: ((InstalledApp) -> Void)?
    let onTapBattery: (() -> Void)?

    public init(
        overview: DeviceOverview?,
        topApps: [InstalledApp] = [],
        client: NestCleanClient? = nil,
        isWaitingMode: Bool = false,
        highlightedBundleID: String? = nil,
        stagedBundleIDs: Set<String> = [],
        wallpaperImage: NSImage? = nil,
        wallpaperIsLight: Bool = false,
        onHoverApp: ((InstalledApp?) -> Void)? = nil,
        onTapApp: ((InstalledApp) -> Void)? = nil,
        onTapBattery: (() -> Void)? = nil
    ) {
        self.overview = overview
        self.topApps = topApps
        self.client = client
        self.isWaitingMode = isWaitingMode
        self.highlightedBundleID = highlightedBundleID
        self.stagedBundleIDs = stagedBundleIDs
        self.wallpaperImage = wallpaperImage
        self.wallpaperIsLight = wallpaperIsLight
        self.onHoverApp = onHoverApp
        self.onTapApp = onTapApp
        self.onTapBattery = onTapBattery
    }

    public var body: some View {
        ZStack {
            hardwareSideButtons

            ZStack {
                RoundedRectangle(cornerRadius: 40, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: scheme == .dark
                                ? [
                                    Color(red: 0.42, green: 0.44, blue: 0.47),
                                    Color(red: 0.22, green: 0.24, blue: 0.26),
                                    Color(red: 0.34, green: 0.36, blue: 0.39),
                                    Color(red: 0.17, green: 0.18, blue: 0.20)
                                ]
                                : [
                                    Color(red: 0.80, green: 0.81, blue: 0.83),
                                    Color(red: 0.56, green: 0.58, blue: 0.62),
                                    Color(red: 0.74, green: 0.76, blue: 0.79),
                                    Color(red: 0.48, green: 0.50, blue: 0.54)
                                ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )

                RoundedRectangle(cornerRadius: 36.5, style: .continuous)
                    .fill(Color(red: 0.03, green: 0.035, blue: 0.04))
                    .padding(3.5)

                screenContent
                    .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
                    .padding(8)
            }
            .frame(width: 196, height: 398)
            .shadow(
                color: Color.black.opacity(scheme == .dark ? 0.46 : 0.17),
                radius: 22,
                x: 0,
                y: 12
            )
        }
        .frame(width: 208, height: 406)
    }

    private var hardwareSideButtons: some View {
        ZStack {
            VStack(spacing: 9) {
                Capsule().fill(Color.primary.opacity(0.24)).frame(width: 3, height: 16)
                Spacer().frame(height: 5)
                Capsule().fill(Color.primary.opacity(0.24)).frame(width: 3, height: 30)
                Capsule().fill(Color.primary.opacity(0.24)).frame(width: 3, height: 30)
            }
            .offset(x: -99, y: -76)

            Capsule().fill(Color.primary.opacity(0.24)).frame(width: 3, height: 42)
                .offset(x: 99, y: -56)
        }
    }

    @ViewBuilder
    private var screenContent: some View {
        ZStack {
            if !isWaitingMode, let wp = wallpaperImage {
                Image(nsImage: wp)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 212, height: 422)
                    .clipped()
                    .overlay(
                        LinearGradient(
                            colors: wallpaperIsLight
                                ? [Color.black.opacity(0.08), Color.black.opacity(0.02), Color.black.opacity(0.14)]
                                : [Color.black.opacity(0.22), Color.black.opacity(0.08), Color.black.opacity(0.32)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            } else {
                LinearGradient(
                    colors: isWaitingMode
                        ? [
                            Color(red: 0.12, green: 0.14, blue: 0.17),
                            Color(red: 0.07, green: 0.08, blue: 0.10)
                        ]
                        : [
                            Color(red: 0.21, green: 0.29, blue: 0.36),
                            Color(red: 0.13, green: 0.18, blue: 0.24),
                            Color(red: 0.08, green: 0.10, blue: 0.14)
                        ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }

            VStack(spacing: 0) {
                // Status bar + Dynamic Island
                ZStack {
                    HStack {
                        Text(formattedClock)
                            .font(.system(size: 10, weight: .semibold).monospacedDigit())
                            .foregroundStyle((!isWaitingMode && wallpaperImage != nil && wallpaperIsLight) ? Color(white: 0.12) : .white.opacity(0.92))
                        Spacer()
                        Button {
                            onTapBattery?()
                        } label: {
                            HStack(spacing: 3) {
                                let statusInk: Color = (!isWaitingMode && wallpaperImage != nil && wallpaperIsLight) ? Color(white: 0.12) : .white
                                if let bat = overview?.battery {
                                    Text("\(bat.levelPercent)%")
                                        .font(.system(size: 9, weight: .semibold).monospacedDigit())
                                        .foregroundStyle(statusInk.opacity(0.9))
                                    Image(systemName: bat.isCharging ? "battery.100.bolt" : "battery.100")
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(bat.levelPercent <= 20 ? NestColors.amber : statusInk)
                                } else {
                                    Image(systemName: "wifi")
                                        .font(.system(size: 9))
                                        .foregroundStyle(statusInk.opacity(0.6))
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .help("点击查看硬件检测报告")
                    }
                    .padding(.horizontal, 13)

                    Capsule()
                        .fill(Color.black)
                        .frame(width: 48, height: 14)
                        .overlay(alignment: .trailing) {
                            Circle()
                                .fill(Color(red: 0.14, green: 0.20, blue: 0.34))
                                .frame(width: 5, height: 5)
                                .padding(.trailing, 4.5)
                        }
                }
                .padding(.top, 8)

                if isWaitingMode || overview == nil {
                    Spacer()
                    VStack(spacing: 10) {
                        ZStack {
                            Circle()
                                .strokeBorder(NestColors.persimmon.opacity(0.45), lineWidth: 1)
                                .frame(width: 54, height: 54)
                            Image(systemName: "cable.connector")
                                .font(.system(size: 20, weight: .light))
                                .foregroundStyle(.white.opacity(0.88))
                        }
                        Text("等待连接")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(.white.opacity(0.9))
                        Text("插上数据线即自动识别")
                            .font(.system(size: 10))
                            .foregroundStyle(.white.opacity(0.55))
                    }
                    Spacer()
                } else {
                    connectedHomeScreenMirror
                }

                Capsule()
                    .fill(Color.white.opacity(0.5))
                    .frame(width: 56, height: 3)
                    .padding(.bottom, 6)
            }
        }
    }

    private var connectedHomeScreenMirror: some View {
        let gridApps = Array(topApps.prefix(16))
        let dockApps = Array(topApps.dropFirst(16).prefix(4))
        let effectiveDock = dockApps.isEmpty ? Array(topApps.prefix(4)) : dockApps
        let udid = overview?.device.udid

        return VStack(spacing: 0) {
            if let client, !gridApps.isEmpty {
                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 4),
                    spacing: 10
                ) {
                    ForEach(gridApps) { app in
                        interactiveAppIcon(app: app, udid: udid, client: client, showLabel: true)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 16)
            } else {
                Spacer()
                ProgressView()
                    .controlSize(.small)
                    .tint(.white)
            }

            Spacer(minLength: 6)

            HStack(spacing: 4) {
                Circle().fill(Color.white.opacity(0.9)).frame(width: 3.5, height: 3.5)
                Circle().fill(Color.white.opacity(0.35)).frame(width: 3.5, height: 3.5)
                Circle().fill(Color.white.opacity(0.35)).frame(width: 3.5, height: 3.5)
            }
            .padding(.bottom, 7)

            if let client, !effectiveDock.isEmpty {
                HStack(spacing: 9) {
                    ForEach(effectiveDock) { app in
                        interactiveAppIcon(app: app, udid: udid, client: client, showLabel: false)
                    }
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 8)
                .background(Color.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.5)
                )
                .padding(.horizontal, 10)
                .padding(.bottom, 9)
            }
        }
    }

    private func interactiveAppIcon(app: InstalledApp, udid: String?, client: NestCleanClient, showLabel: Bool) -> some View {
        let isHighlighted = highlightedBundleID == app.bundleID
        let isStaged = stagedBundleIDs.contains(app.bundleID)

        return VStack(spacing: 2.5) {
            ZStack(alignment: .topTrailing) {
                DeviceAppIconView(
                    bundleID: app.bundleID,
                    appName: app.name,
                    udid: udid,
                    client: client,
                    size: 32
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 32 * 0.225, style: .continuous)
                        .strokeBorder(
                            isHighlighted || isStaged ? NestColors.persimmon : Color.clear,
                            lineWidth: isHighlighted ? 2.2 : 1.5
                        )
                )
                .scaleEffect(!reduceMotion && isHighlighted ? 1.10 : 1.0)
                .animation(reduceMotion ? nil : NestMotion.snappy, value: isHighlighted)

                if isStaged {
                    Circle()
                        .fill(NestColors.persimmon)
                        .frame(width: 8, height: 8)
                        .offset(x: 2, y: -2)
                }
            }

            if showLabel {
                let onLightWP = !isWaitingMode && wallpaperImage != nil && wallpaperIsLight
                Text(app.name)
                    .font(.system(size: 7.5, weight: isHighlighted || onLightWP ? .semibold : .medium))
                    .foregroundStyle(onLightWP ? Color(white: 0.12) : (isHighlighted ? .white : .white.opacity(0.86)))
                    .shadow(color: onLightWP ? Color.white.opacity(0.75) : Color.black.opacity(0.45), radius: 1.5, y: 0.5)
                    .lineLimit(1)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { onTapApp?(app) }
        .onHover { h in onHoverApp?(h ? app : nil) }
    }

    private var formattedClock: String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: Date())
    }
}
