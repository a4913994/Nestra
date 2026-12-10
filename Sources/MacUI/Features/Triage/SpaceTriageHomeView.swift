import AppKit
import DesignTokens
import DeviceModels
import SwiftUI

/// Flagship Overview Canvas ("Obsidian Ink & Celadon"):
/// - Left: Living 3D-feel iPhone displaying your real 20 installed App PNG icons
/// - Right: Quiet Bento matrix (Device Metadata + Honest USB Popover, Storage, Battery -> Hardware Report, Backup, Heavy Apps)
public struct SpaceTriageHomeView: View {
    @Environment(\.colorScheme) private var scheme
    let store: NestCleanAppStore
    let onSwitchTab: (WorkspaceTab) -> Void
    @State private var showCablePopover = false

    public init(store: NestCleanAppStore, onSwitchTab: @escaping (WorkspaceTab) -> Void) {
        self.store = store
        self.onSwitchTab = onSwitchTab
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let pending = store.pendingResumeTasks.first {
                    inlineNoticeStrip(
                        tone: NestColors.amber,
                        text: "上次归档未完成（剩余 \(pending.remainingItems) / \(pending.totalItems) 项）",
                        actionLabel: "继续",
                        onAction: {
                            Task {
                                await store.clearResumeTask(pending.id)
                                store.startRescueTransaction()
                            }
                        },
                        secondaryLabel: "忽略",
                        onSecondary: { Task { await store.clearResumeTask(pending.id) } }
                    )
                }

                if let ov = store.overview {
                    HStack(alignment: .center, spacing: 36) {
                        // Left: Living Physical iPhone Mirror (20 real installed App icons!)
                        LiveiPhoneDeviceView(
                            overview: ov,
                            topApps: store.apps.sorted { $0.totalDiskBytes > $1.totalDiskBytes },
                            client: store.client,
                            isWaitingMode: false
                        )

                        // Right: Serene Bento Information Matrix
                        VStack(alignment: .leading, spacing: 14) {
                            deviceHeaderStrip(ov)
                            storageBentoTile(ov)

                            HStack(spacing: 14) {
                                batteryBentoTile(ov)
                                topAppsBentoTile
                            }

                            HStack(spacing: 14) {
                                backupBentoTile
                                autoPilotBentoTile
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.vertical, 16)
                }
            }
            .padding(.horizontal, 40)
            .padding(.bottom, 28)
        }
    }

    // MARK: - 1. Device Identity & Honest USB Capability Header

    private func deviceHeaderStrip(_ ov: DeviceOverview) -> some View {
        let usbShort = store.usbCable?.speedLabel.components(separatedBy: " ").prefix(2).joined(separator: " ") ?? "USB 2.0"

        return VStack(alignment: .leading, spacing: 12) {
            Text(ov.device.modelName)
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(NestColors.textPrimary)

            HStack(spacing: 28) {
                metaColumn("设备名称", ov.device.name)
                metaColumn("系统版本", "iOS \(ov.device.productVersion)")
                metaColumn("总容量", ByteFormat.gbString(ov.storage.totalBytes))

                VStack(alignment: .leading, spacing: 3) {
                    Text("连接方式")
                        .font(NestFont.caption)
                        .foregroundStyle(NestColors.textTertiary)
                    Button {
                        showCablePopover.toggle()
                    } label: {
                        HStack(spacing: 3) {
                            Text(usbShort)
                                .font(NestFont.bodyMedium)
                                .foregroundStyle(NestColors.textPrimary)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(NestColors.textTertiary)
                        }
                    }
                    .buttonStyle(.plain)
                    .popover(isPresented: $showCablePopover, arrowEdge: .bottom) {
                        usbCapabilityPopover(ov)
                    }
                }
                Spacer()
            }
        }
        .padding(.bottom, 4)
    }

    private func usbCapabilityPopover(_ ov: DeviceOverview) -> some View {
        let supportsUSB3 = ov.device.supportsUSB3 ?? false
        return VStack(alignment: .leading, spacing: 10) {
            Text("数据线与接口")
                .font(NestFont.rowTitle)
                .foregroundStyle(NestColors.textPrimary)
            Text(
                supportsUSB3
                    ? "这台 \(ov.device.modelName) 支持 USB 3（最高 10 Gb/s），换用 USB 3 数据线可大幅提速大视频导出。"
                    : "这台 \(ov.device.modelName) 机身接口最快 480 Mb/s（USB 2.0），换 USB 3 线不会更快。"
            )
            .font(NestFont.caption)
            .foregroundStyle(NestColors.textSecondary)
            .lineSpacing(3)

            NestHairlineDivider()

            HStack {
                Text("当前协商速率")
                    .font(NestFont.caption)
                    .foregroundStyle(NestColors.textTertiary)
                Spacer()
                Text(store.usbCable?.speedLabel ?? "480 Mb/s")
                    .font(NestFont.captionMedium)
                    .foregroundStyle(NestColors.textPrimary)
            }
            HStack {
                Text("机身接口上限")
                    .font(NestFont.caption)
                    .foregroundStyle(NestColors.textTertiary)
                Spacer()
                Text(supportsUSB3 ? "10 Gb/s" : "480 Mb/s")
                    .font(NestFont.captionMedium)
                    .foregroundStyle(NestColors.textPrimary)
            }
        }
        .padding(16)
        .frame(width: 270)
    }

    // MARK: - 2. Storage Bento Tile

    private func storageBentoTile(_ ov: DeviceOverview) -> some View {
        let total = max(1.0, Double(ov.storage.totalBytes))
        let measuredApps = store.apps.reduce(Int64(0)) { $0 + $1.totalDiskBytes }
        let appsBytes = measuredApps > 0 ? measuredApps : ov.storage.appsBytes
        let photosBytes = (store.deviceMediaIndex?.totalBytes ?? 0) > 0 ? (store.deviceMediaIndex?.totalBytes ?? 0) : ov.storage.photosBytes
        let otherBytes = max(0, ov.storage.usedBytes - appsBytes - photosBytes)

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                HStack(spacing: 8) {
                    Image(systemName: "internaldrive")
                        .font(.system(size: 12.5))
                        .foregroundStyle(NestColors.textTertiary)
                    Text("存储")
                        .font(NestFont.captionMedium)
                        .foregroundStyle(NestColors.textSecondary)
                    if let reclaimed = store.historySummary?.totalReclaimedBytes, reclaimed > 0 {
                        Text("累计清理 \(ByteFormat.gbString(reclaimed))")
                            .font(NestFont.caption)
                            .monospacedDigit()
                            .foregroundStyle(NestColors.textTertiary)
                    }
                }
                Spacer()
                Button {
                    store.router.navigate(to: .cleanup)
                } label: {
                    HStack(spacing: 3) {
                        Text("去清理")
                        Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold))
                    }
                    .font(NestFont.captionMedium)
                    .foregroundStyle(NestColors.celadon)
                }
                .buttonStyle(.plain)
            }

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(ByteFormat.gbString(ov.storage.availableBytes))
                    .font(.system(size: 26, weight: .medium).monospacedDigit())
                    .foregroundStyle(NestColors.textPrimary)
                Text("可用")
                    .font(NestFont.body)
                    .foregroundStyle(NestColors.textSecondary)
                Spacer()
                Text("已用 \(ByteFormat.gbString(ov.storage.usedBytes)) / \(ByteFormat.gbString(ov.storage.totalBytes))")
                    .font(NestFont.caption)
                    .monospacedDigit()
                    .foregroundStyle(NestColors.textTertiary)
            }

            GeometryReader { geo in
                let w = geo.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(NestColors.barTrack)
                    HStack(spacing: 2) {
                        if appsBytes > 0 {
                            RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                                .fill(NestColors.sand)
                                .frame(width: max(6, w * CGFloat(Double(appsBytes) / total)))
                        }
                        if photosBytes > 0 {
                            RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                                .fill(NestColors.cobalt)
                                .frame(width: max(5, w * CGFloat(Double(photosBytes) / total)))
                        }
                        if otherBytes > 0 {
                            RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                                .fill(NestColors.systemSlate.opacity(0.65))
                                .frame(width: max(6, w * CGFloat(Double(otherBytes) / total)))
                        }
                    }
                }
            }
            .frame(height: 7)
            .clipShape(Capsule())

            HStack(spacing: 18) {
                if appsBytes > 0 {
                    legendDot(NestColors.sand, "App \(ByteFormat.gbString(appsBytes))")
                }
                if photosBytes > 0 {
                    legendDot(NestColors.cobalt, "照片 \(ByteFormat.gbString(photosBytes))")
                }
                legendDot(NestColors.systemSlate.opacity(0.8), "其他 \(ByteFormat.gbString(otherBytes))")
                Spacer()
            }
        }
        .nestBentoTile()
    }

    // MARK: - 3. Battery & Top Apps Bento Row

    private func batteryBentoTile(_ ov: DeviceOverview) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: ov.battery.isCharging ? "battery.100.bolt" : "battery.100")
                        .font(.system(size: 12))
                        .foregroundStyle(NestColors.textTertiary)
                    Text("电池")
                        .font(NestFont.captionMedium)
                        .foregroundStyle(NestColors.textSecondary)
                }
                Spacer()
                Button {
                    store.showHardwareReport = true
                } label: {
                    HStack(spacing: 3) {
                        Text("硬件检测")
                        Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold))
                    }
                    .font(NestFont.captionMedium)
                    .foregroundStyle(NestColors.textSecondary)
                }
                .buttonStyle(.plain)
            }

            Text("\(ov.battery.levelPercent)%")
                .font(.system(size: 24, weight: .medium).monospacedDigit())
                .foregroundStyle(NestColors.textPrimary)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(NestColors.barTrack)
                    Capsule()
                        .fill(NestColors.celadon)
                        .frame(width: max(8, geo.size.width * CGFloat(Double(ov.battery.levelPercent) / 100.0)))
                }
            }
            .frame(height: 6)

            HStack {
                if let h = ov.battery.healthPercent {
                    Text("最大容量 \(h)%，循环 \(ov.battery.cycleCount ?? 0) 次")
                        .font(NestFont.caption)
                        .monospacedDigit()
                        .foregroundStyle(NestColors.textTertiary)
                } else {
                    Text("已连接 USB 电源")
                        .font(NestFont.caption)
                        .foregroundStyle(NestColors.textTertiary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .nestBentoTile()
    }

    private var topAppsBentoTile: some View {
        let top3 = Array(store.apps.sorted { $0.totalDiskBytes > $1.totalDiskBytes }.prefix(3))
        let maxB = Double(max(1, top3.first?.totalDiskBytes ?? 1))

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("空间占用排行")
                    .font(NestFont.captionMedium)
                    .foregroundStyle(NestColors.textSecondary)
                Spacer()
                Button {
                    store.router.navigate(to: .apps(.all))
                } label: {
                    HStack(spacing: 3) {
                        Text("全部 \(store.apps.count) 个")
                        Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold))
                    }
                    .font(NestFont.captionMedium)
                    .foregroundStyle(NestColors.textSecondary)
                }
                .buttonStyle(.plain)
            }

            if top3.isEmpty {
                Text("正在读取应用体积…")
                    .font(NestFont.caption)
                    .foregroundStyle(NestColors.textTertiary)
                    .frame(maxHeight: .infinity)
            } else {
                VStack(spacing: 8) {
                    ForEach(top3) { app in
                        HStack(spacing: 8) {
                            DeviceAppIconView(
                                bundleID: app.bundleID,
                                appName: app.name,
                                udid: store.overview?.device.udid,
                                client: store.client,
                                size: 20
                            )
                            Text(app.name)
                                .font(NestFont.captionMedium)
                                .foregroundStyle(NestColors.textPrimary)
                                .lineLimit(1)
                                .frame(width: 64, alignment: .leading)

                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(NestColors.barTrack)
                                    Capsule()
                                        .fill(NestColors.sand)
                                        .frame(width: max(4, geo.size.width * CGFloat(Double(app.totalDiskBytes) / maxB)))
                                }
                            }
                            .frame(height: 5)

                            Text(app.totalDiskBytes > 0 ? ByteFormat.gbString(app.totalDiskBytes) : "—")
                                .font(NestFont.captionMedium)
                                .foregroundStyle(NestColors.textSecondary)
                                .frame(width: 48, alignment: .trailing)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .nestBentoTile()
    }

    // MARK: - 4. Backup & Auto-Pilot Bento Row

    private var backupBentoTile: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "externaldrive")
                    .font(.system(size: 12))
                    .foregroundStyle(NestColors.textTertiary)
                Text("备份")
                    .font(NestFont.captionMedium)
                    .foregroundStyle(NestColors.textSecondary)
            }

            if let latest = store.backups.first {
                Text("上次备份 \(String(latest.createdAt.prefix(10)))")
                    .font(NestFont.rowTitle)
                    .monospacedDigit()
                    .foregroundStyle(NestColors.textPrimary)
            } else {
                Text("尚未创建本机加密备份")
                    .font(NestFont.rowTitle)
                    .foregroundStyle(NestColors.textPrimary)
            }

            HStack(spacing: 8) {
                Button("管理") {
                    store.router.navigate(to: .vault)
                }
                .buttonStyle(NestSubtleGlassButtonStyle(compact: true))

                Button("开始备份") {
                    Task { await store.runIncrementalBackup() }
                }
                .buttonStyle(NestPrimaryButtonStyle(compact: true))
            }
            .padding(.top, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .nestBentoTile()
    }

    private var autoPilotBentoTile: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "folder")
                        .font(.system(size: 12))
                        .foregroundStyle(NestColors.textTertiary)
                    Text("自动归档")
                        .font(NestFont.captionMedium)
                        .foregroundStyle(NestColors.textSecondary)
                }
                Spacer()
                NestMinimalSwitch(isOn: Binding(
                    get: { store.autoArchiveOnPlugIn },
                    set: { store.autoArchiveOnPlugIn = $0 }
                ))
            }

            Text(store.autoArchiveOnPlugIn ? "插线后自动保存新增照片" : "手动整理模式")
                .font(NestFont.rowTitle)
                .foregroundStyle(NestColors.textPrimary)

            HStack(spacing: 6) {
                Text("位置：\(store.archiveDirectory.lastPathComponent)")
                    .font(NestFont.caption)
                    .foregroundStyle(NestColors.textTertiary)
                    .lineLimit(1)
                Button("更改") { pickArchiveDirectory() }
                    .buttonStyle(.plain)
                    .font(NestFont.captionMedium)
                    .foregroundStyle(NestColors.celadon)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .nestBentoTile()
    }

    // MARK: - Helpers

    private func metaColumn(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(NestFont.caption)
                .foregroundStyle(NestColors.textTertiary)
            Text(value)
                .font(NestFont.bodyMedium)
                .foregroundStyle(NestColors.textPrimary)
        }
    }

    private func legendDot(_ color: Color, _ label: String) -> some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(label)
                .font(NestFont.caption)
                .monospacedDigit()
                .foregroundStyle(NestColors.textSecondary)
        }
    }

    private func inlineNoticeStrip(
        tone: Color,
        text: String,
        actionLabel: String,
        onAction: @escaping () -> Void,
        secondaryLabel: String?,
        onSecondary: (() -> Void)?
    ) -> some View {
        HStack(spacing: 10) {
            Circle().fill(tone).frame(width: 6, height: 6)
            Text(text)
                .font(NestFont.captionMedium)
                .foregroundStyle(NestColors.textPrimary)
            Spacer()
            if let sec = secondaryLabel, let onSec = onSecondary {
                Button(sec, action: onSec)
                    .buttonStyle(.plain)
                    .font(NestFont.caption)
                    .foregroundStyle(NestColors.textSecondary)
            }
            Button(actionLabel, action: onAction)
                .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(tone.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func pickArchiveDirectory() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "选择归档目录"
        if panel.runModal() == .OK, let url = panel.url {
            store.archiveDirectory = url
            store.showToast(.success, "原图归档位置已设为 \(url.lastPathComponent)")
        }
    }
}
