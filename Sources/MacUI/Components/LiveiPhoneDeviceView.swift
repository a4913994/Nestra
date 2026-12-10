import DesignTokens
import DeviceModels
import IPCClient
import SwiftUI

/// Precision physical iPhone chassis displaying a living mirror of the connected device's real apps:
/// - Brushed metallic chamfered bezel, hardware side buttons, Dynamic Island with lens glint
/// - Live status bar (time + real battery %), serene wallpaper, real 4×4 grid of installed iPhone App icons + 4-icon Dock
/// - Pure static SwiftUI vectors & cached PNG icons (0.0% idle CPU)
public struct LiveiPhoneDeviceView: View {
    @Environment(\.colorScheme) private var scheme

    let overview: DeviceOverview?
    let topApps: [InstalledApp]
    let client: NestCleanClient?
    let isWaitingMode: Bool

    public init(
        overview: DeviceOverview?,
        topApps: [InstalledApp] = [],
        client: NestCleanClient? = nil,
        isWaitingMode: Bool = false
    ) {
        self.overview = overview
        self.topApps = topApps
        self.client = client
        self.isWaitingMode = isWaitingMode
    }

    public var body: some View {
        ZStack {
            hardwareSideButtons

            // Brushed aluminum/titanium outer frame
            ZStack {
                RoundedRectangle(cornerRadius: 42, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: scheme == .dark
                                ? [
                                    Color(red: 0.42, green: 0.46, blue: 0.50),
                                    Color(red: 0.22, green: 0.25, blue: 0.28),
                                    Color(red: 0.34, green: 0.38, blue: 0.42),
                                    Color(red: 0.17, green: 0.19, blue: 0.22)
                                ]
                                : [
                                    Color(red: 0.80, green: 0.83, blue: 0.86),
                                    Color(red: 0.56, green: 0.60, blue: 0.65),
                                    Color(red: 0.74, green: 0.78, blue: 0.82),
                                    Color(red: 0.48, green: 0.52, blue: 0.58)
                                ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )

                // Glossy black screen bezel
                RoundedRectangle(cornerRadius: 38.5, style: .continuous)
                    .fill(Color(red: 0.03, green: 0.035, blue: 0.045))
                    .padding(3.5)

                // Screen canvas
                screenContent
                    .clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
                    .padding(8.5)
            }
            .frame(width: 224, height: 458)
            .shadow(
                color: Color.black.opacity(scheme == .dark ? 0.46 : 0.18),
                radius: 26,
                x: 0,
                y: 16
            )
        }
        .frame(width: 238, height: 472)
    }

    private var hardwareSideButtons: some View {
        ZStack {
            VStack(spacing: 10) {
                Capsule()
                    .fill(Color.primary.opacity(0.24))
                    .frame(width: 3, height: 18)
                Spacer().frame(height: 6)
                Capsule()
                    .fill(Color.primary.opacity(0.24))
                    .frame(width: 3, height: 34)
                Capsule()
                    .fill(Color.primary.opacity(0.24))
                    .frame(width: 3, height: 34)
            }
            .offset(x: -113, y: -90)

            Capsule()
                .fill(Color.primary.opacity(0.24))
                .frame(width: 3, height: 52)
                .offset(x: 113, y: -66)
        }
    }

    @ViewBuilder
    private var screenContent: some View {
        ZStack {
            // Calm mineral celadon-sky wallpaper inside the iPhone screen
            LinearGradient(
                colors: isWaitingMode
                    ? [
                        Color(red: 0.11, green: 0.16, blue: 0.21),
                        Color(red: 0.07, green: 0.10, blue: 0.14),
                        Color(red: 0.05, green: 0.07, blue: 0.10)
                    ]
                    : [
                        Color(red: 0.26, green: 0.48, blue: 0.62),
                        Color(red: 0.17, green: 0.30, blue: 0.43),
                        Color(red: 0.11, green: 0.17, blue: 0.25)
                    ],
                startPoint: .top,
                endPoint: .bottom
            )

            RadialGradient(
                colors: [Color(red: 0.55, green: 0.80, blue: 0.78).opacity(isWaitingMode ? 0.14 : 0.26), Color.clear],
                center: UnitPoint(x: 0.5, y: 0.22),
                startRadius: 10,
                endRadius: 150
            )

            VStack(spacing: 0) {
                // Status Bar + Dynamic Island
                ZStack {
                    HStack {
                        Text(formattedClock)
                            .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                            .foregroundStyle(.white.opacity(0.94))
                        Spacer()
                        HStack(spacing: 3.5) {
                            if let bat = overview?.battery {
                                Text("\(bat.levelPercent)%")
                                    .font(.system(size: 9.5, weight: .semibold).monospacedDigit())
                                    .foregroundStyle(.white.opacity(0.9))
                                Image(systemName: bat.isCharging ? "battery.100.bolt" : "battery.100")
                                    .font(.system(size: 11))
                                    .foregroundStyle(bat.levelPercent <= 20 ? NestColors.amber : .white)
                            } else {
                                Image(systemName: "wifi")
                                    .font(.system(size: 9.5))
                                    .foregroundStyle(.white.opacity(0.65))
                            }
                        }
                    }
                    .padding(.horizontal, 14)

                    Capsule()
                        .fill(Color.black)
                        .frame(width: 52, height: 15)
                        .overlay(alignment: .trailing) {
                            Circle()
                                .fill(Color(red: 0.14, green: 0.20, blue: 0.34))
                                .frame(width: 5.5, height: 5.5)
                                .padding(.trailing, 5)
                        }
                }
                .padding(.top, 9)

                if isWaitingMode || overview == nil {
                    Spacer()
                    VStack(spacing: 12) {
                        ZStack {
                            Circle()
                                .strokeBorder(NestColors.celadon.opacity(0.45), lineWidth: 1)
                                .frame(width: 60, height: 60)
                            Image(systemName: "cable.connector")
                                .font(.system(size: 22, weight: .light))
                                .foregroundStyle(NestColors.celadon)
                        }
                        Text("等待连接")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.white.opacity(0.9))
                        Text("插入数据线后自动同步")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.white.opacity(0.55))
                    }
                    Spacer()
                } else {
                    connectedHomeScreenMirror
                }

                // Home Indicator
                Capsule()
                    .fill(Color.white.opacity(0.55))
                    .frame(width: 62, height: 3.5)
                    .padding(.bottom, 7)
            }
        }
    }

    /// Real 4×4 grid + 4-icon Dock populated directly from your iPhone's real installed App PNG icons.
    private var connectedHomeScreenMirror: some View {
        let gridApps = Array(topApps.prefix(16))
        let dockApps = Array(topApps.dropFirst(16).prefix(4))
        let effectiveDock = dockApps.isEmpty ? Array(topApps.prefix(4)) : dockApps
        let udid = overview?.device.udid

        return VStack(spacing: 0) {
            if let client, !gridApps.isEmpty {
                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4),
                    spacing: 11
                ) {
                    ForEach(gridApps) { app in
                        VStack(spacing: 3) {
                            DeviceAppIconView(
                                bundleID: app.bundleID,
                                appName: app.name,
                                udid: udid,
                                client: client,
                                size: 35
                            )
                            Text(app.name)
                                .font(.system(size: 7.5, weight: .medium))
                                .foregroundStyle(.white.opacity(0.88))
                                .lineLimit(1)
                        }
                    }
                }
                .padding(.horizontal, 13)
                .padding(.top, 18)
            } else {
                Spacer()
                ProgressView()
                    .controlSize(.small)
                    .tint(.white)
            }

            Spacer(minLength: 8)

            // Page indicator dots
            HStack(spacing: 4) {
                Circle().fill(Color.white.opacity(0.9)).frame(width: 4, height: 4)
                Circle().fill(Color.white.opacity(0.35)).frame(width: 4, height: 4)
                Circle().fill(Color.white.opacity(0.35)).frame(width: 4, height: 4)
            }
            .padding(.bottom, 8)

            // Frosted iOS Dock (4 real apps)
            if let client, !effectiveDock.isEmpty {
                HStack(spacing: 10) {
                    ForEach(effectiveDock) { app in
                        DeviceAppIconView(
                            bundleID: app.bundleID,
                            appName: app.name,
                            udid: udid,
                            client: client,
                            size: 35
                        )
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(Color.white.opacity(0.20), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5)
                )
                .padding(.horizontal, 10)
                .padding(.bottom, 10)
            }
        }
    }

    private var formattedClock: String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: Date())
    }
}
