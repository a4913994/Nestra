import AppKit
import DesignTokens
import DeviceModels
import SwiftUI

/// Flagship Liquid-Glass-Design-Spec 316pt MenuBarExtra Live iPhone Control Hub:
/// - Real 4-segment proportional storage ribbon + low-space Persimmon alert
/// - Real IOPMPowerSource battery telemetry (level, health %, cycles, live watts/temp) -> 1-click Battery Modal
/// - Real Top 3 Heavy Apps with real HD PNG icons -> 1-click jump straight to that app's cleanup playbook
/// - Real 2×2 Quick Actions (双端清理 · 照片去重 · 归档快照 · 验机与崩溃)
/// - Real lockdownd Wi-Fi Sync toggle + 1-click HD Wallpaper export
/// - Reliable Settings opener (`NSApp.activate` + `@Environment(\.openSettings)`)
public struct MenuBarPopoverView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.openSettings) private var openSettings
    let store: NestraAppStore
    let onOpenMainWindow: () -> Void

    public init(store: NestraAppStore, onOpenMainWindow: @escaping () -> Void) {
        self.store = store
        self.onOpenMainWindow = onOpenMainWindow
    }

    private var top3Apps: [InstalledApp] {
        Array(store.apps.sorted { $0.totalDiskBytes > $1.totalDiskBytes }.prefix(3))
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            // 1. Header: Real iPhone Identity + Live Status Glow Dot
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: NestGlassRadius.sm, style: .continuous)
                        .fill(NestColors.persimmon.opacity(0.14))
                        .frame(width: 34, height: 34)
                    Image(systemName: "iphone.gen3")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(NestColors.persimmon)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(store.overview != nil ? store.displayDeviceName : "Nestra")
                        .font(NestFont.rowTitle)
                        .foregroundStyle(NestColors.textPrimary)
                        .lineLimit(1)
                    if let ov = store.overview {
                        Text("\(ov.device.modelName) · iOS \(ov.device.productVersion)\(ov.device.isDemo ? " · 体验" : "")")
                            .font(.system(size: 10.5))
                            .foregroundStyle(NestColors.textTertiary)
                            .lineLimit(1)
                    } else {
                        Text("插上数据线或开启 Wi-Fi 无线连接")
                            .font(.system(size: 10.5))
                            .foregroundStyle(NestColors.textTertiary)
                    }
                }
                Spacer()
                HStack(spacing: 5) {
                    NestStatusGlowDot(store.overview != nil ? NestColors.celadon : NestColors.amber)
                    Text(store.overview != nil ? L("已连接", "Connected") : L("等待", "Waiting"))
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(NestColors.textSecondary)
                }
            }

            if let ov = store.overview {
                // 2. Real 4-Segment Storage + Live Power Telemetry Inset Card (`14pt`)
                storageAndBatteryCard(ov)

                // 3. Real Top 3 Heavy Apps Live Peek (click jumps directly to that App's Inspector!)
                if !top3Apps.isEmpty {
                    topHeavyAppsCard(udid: ov.device.udid)
                }

                // 4. Real 2×2 Quick Actions Grid (Zero Fake Buttons!)
                VStack(spacing: 7) {
                    HStack(spacing: 7) {
                        quickActionTile(icon: "sparkles", tint: NestColors.persimmon, title: L("双端清理", "Dual Cleaner"), subtitle: "iPhone + Mac") {
                            store.router.navigate(to: .cleanup)
                            onOpenMainWindow()
                        }
                        quickActionTile(icon: "photo.on.rectangle.angled", tint: NestColors.cobalt, title: L("照片去重", "Photo Dedupe"), subtitle: L("相似/连拍/大视频", "Similar & Videos")) {
                            store.router.navigate(to: .photos(.duplicates))
                            onOpenMainWindow()
                        }
                    }
                    HStack(spacing: 7) {
                        quickActionTile(
                            icon: store.isRunningBackup ? "arrow.triangle.2.circlepath" : "archivebox",
                            tint: NestColors.celadon,
                            title: store.isRunningBackup ? L("归档中…", "Archiving…") : L("资料快照", "Archive Data"),
                            subtitle: L("清单/主屏/诊断", "Apps & Layout")
                        ) {
                            Task { await store.runIncrementalBackup() }
                        }
                        quickActionTile(icon: "checkmark.shield", tint: NestColors.amber, title: L("验机与崩溃", "Diagnostics"), subtitle: L("MDM/闪退/日志", "MDM & Crashes")) {
                            store.showHardwareReport = true
                            onOpenMainWindow()
                        }
                    }
                }

                // 5. Real Wireless Sync & Wallpaper Strip
                if !ov.device.isDemo {
                    NestInsetCard(padding: 10) {
                        VStack(spacing: 8) {
                            HStack {
                                Image(systemName: "wifi")
                                    .font(.system(size: 11))
                                    .foregroundStyle((ov.device.wifiSyncEnabled ?? false) ? NestColors.celadon : NestColors.textTertiary)
                                Text("Wi-Fi 无线连接（免线可读）")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(NestColors.textSecondary)
                                Spacer()
                                NestMinimalSwitch(isOn: Binding(
                                    get: { ov.device.wifiSyncEnabled ?? false },
                                    set: { next in Task { await store.toggleWifiSync(next) } }
                                ))
                            }

                            if store.homeScreenWallpaperPath != nil {
                                NestInsetHairline()
                                HStack {
                                    Image(systemName: "photo")
                                        .font(.system(size: 11))
                                        .foregroundStyle(NestColors.cobalt)
                                    Text("真机高清主屏壁纸")
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(NestColors.textSecondary)
                                    Spacer()
                                    Button("导出原图") {
                                        store.exportHomeScreenWallpaperToMac()
                                    }
                                    .buttonStyle(.plain)
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(NestColors.persimmon)
                                }
                            }
                        }
                    }
                }
            } else {
                NestInsetCard(padding: 14) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("尚未检测到已解锁的 iPhone")
                            .font(NestFont.captionMedium)
                            .foregroundStyle(NestColors.textPrimary)
                        Text("接入 USB 数据线并在手机上点「信任」后，这里会实时呈现容量、电池健康、大户应用与一键清理入口。")
                            .font(.system(size: 11))
                            .foregroundStyle(NestColors.textTertiary)
                            .lineSpacing(2.5)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            // Primary Open Window CTA
            Button {
                onOpenMainWindow()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "macwindow").font(.system(size: 11))
                    Text(L("打开 Nestra 主窗口", "Open Nestra"))
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(NestPrimaryButtonStyle(compact: false))

            NestInsetHairline()

            // Reliable Footer Actions (Fixes Settings button via activate + openSettings!)
            HStack(spacing: 10) {
                Button {
                    NSApp.activate(ignoringOtherApps: true)
                    openSettings()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "gearshape").font(.system(size: 10.5))
                        Text(L("设置…", "Settings…"))
                    }
                    .font(NestFont.caption)
                    .foregroundStyle(NestColors.textSecondary)
                }
                .buttonStyle(.plain)

                Spacer()

                Button(L("刷新", "Refresh")) {
                    Task { await store.evaluateConnectionState() }
                }
                .buttonStyle(.plain)
                .font(NestFont.caption)
                .foregroundStyle(NestColors.textSecondary)

                Text("·").foregroundStyle(NestColors.textTertiary)

                Button(L("退出", "Quit")) {
                    NSApp.terminate(nil)
                }
                .buttonStyle(.plain)
                .font(NestFont.caption)
                .foregroundStyle(NestColors.textTertiary)
            }
        }
        .padding(14)
        .frame(width: 316)
    }

    // MARK: - Subcards

    private func storageAndBatteryCard(_ ov: DeviceOverview) -> some View {
        let total = max(1.0, Double(ov.storage.totalBytes))
        let measuredApps = store.apps.reduce(Int64(0)) { $0 + $1.totalDiskBytes }
        let appsBytes = measuredApps > 0 ? measuredApps : ov.storage.appsBytes
        let photosBytes = (store.deviceMediaIndex?.totalBytes ?? 0) > 0 ? (store.deviceMediaIndex?.totalBytes ?? 0) : ov.storage.photosBytes
        let sysBytes = max(0, ov.storage.usedBytes - appsBytes - photosBytes)
        let availFrac = Double(ov.storage.availableBytes) / total
        let isLow = availFrac < 0.15

        return NestInsetCard(padding: 12) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text("可用 \(ByteFormat.gbString(ov.storage.availableBytes))")
                        .font(.system(size: 15, weight: .semibold).monospacedDigit())
                        .foregroundStyle(isLow ? NestColors.persimmon : NestColors.textPrimary)
                    if isLow {
                        NestGlassMicroBadge("空间偏紧", tint: NestColors.amber)
                    }
                    Spacer()
                    Text("共 \(ByteFormat.gbString(ov.storage.totalBytes))")
                        .font(.system(size: 10.5).monospacedDigit())
                        .foregroundStyle(NestColors.textTertiary)
                }

                // 4-Segment Proportional Storage Bar (Apps · Photos · System · Free)
                GeometryReader { geo in
                    let w = geo.size.width
                    HStack(spacing: 1.5) {
                        if appsBytes > 0 {
                            Capsule().fill(NestColors.sand)
                                .frame(width: max(3, w * CGFloat(Double(appsBytes) / total)))
                        }
                        if photosBytes > 0 {
                            Capsule().fill(NestColors.cobalt)
                                .frame(width: max(2, w * CGFloat(Double(photosBytes) / total)))
                        }
                        if sysBytes > 0 {
                            Capsule().fill(NestColors.systemSlate.opacity(0.65))
                                .frame(width: max(3, w * CGFloat(Double(sysBytes) / total)))
                        }
                        Capsule().fill(NestColors.celadon.opacity(0.45))
                            .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: 6)
                .clipShape(Capsule())

                NestInsetHairline()

                Button {
                    store.showBatteryHealthModal = true
                    onOpenMainWindow()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: ov.battery.isCharging ? "battery.100.bolt" : "battery.100")
                            .font(.system(size: 11))
                            .foregroundStyle(NestColors.celadon)
                        Text("\(ov.battery.levelPercent)%")
                            .font(.system(size: 11, weight: .semibold).monospacedDigit())
                            .foregroundStyle(NestColors.textPrimary)
                        if let health = ov.battery.healthPercent {
                            Text("健康 \(health)%")
                                .font(.system(size: 10.5).monospacedDigit())
                                .foregroundStyle(NestColors.textSecondary)
                        }
                        if let cycles = ov.battery.cycleCount {
                            Text("· \(cycles) 次")
                                .font(.system(size: 10.5).monospacedDigit())
                                .foregroundStyle(NestColors.textTertiary)
                        }
                        if let temp = ov.battery.temperatureC, temp > 0 {
                            Text(String(format: "· %.1f°C", temp))
                                .font(.system(size: 10.5).monospacedDigit())
                                .foregroundStyle(NestColors.textTertiary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(NestColors.textTertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func topHeavyAppsCard(udid: String) -> some View {
        NestInsetCard(padding: 10) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("占用前三应用")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(NestColors.textTertiary)
                    Spacer()
                    Button("全部 \(store.apps.count) 个 ›") {
                        store.router.navigate(to: .apps(.all))
                        onOpenMainWindow()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(NestColors.textSecondary)
                }

                ForEach(top3Apps) { app in
                    Button {
                        store.selectedAppBundleID = app.bundleID
                        store.router.navigate(to: .apps(.all))
                        onOpenMainWindow()
                    } label: {
                        HStack(spacing: 8) {
                            DeviceAppIconView(
                                bundleID: app.bundleID,
                                appName: app.name,
                                udid: udid,
                                client: store.client,
                                size: 22
                            )
                            Text(app.name)
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(NestColors.textPrimary)
                                .lineLimit(1)
                            Spacer()
                            Text(ByteFormat.gbString(app.totalDiskBytes))
                                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                                .foregroundStyle(NestColors.textSecondary)
                        }
                        .padding(.vertical, 2)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func quickActionTile(
        icon: String,
        tint: Color,
        title: String,
        subtitle: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(tint)
                    .frame(width: 24, height: 24)
                    .background(tint.opacity(0.13), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(NestColors.textPrimary)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.system(size: 9.5))
                        .foregroundStyle(NestColors.textTertiary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: NestGlassRadius.md, style: .continuous)
                    .fill(scheme == .dark ? Color.white.opacity(0.05) : Color.black.opacity(0.035))
            )
            .overlay(
                RoundedRectangle(cornerRadius: NestGlassRadius.md, style: .continuous)
                    .strokeBorder(NestColors.hairline(for: scheme), lineWidth: 0.5)
            )
        }
        .buttonStyle(.plain)
    }
}
