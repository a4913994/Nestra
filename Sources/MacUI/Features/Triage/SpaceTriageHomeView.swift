import AppKit
import DesignTokens
import DeviceModels
import SwiftUI

/// Next-Generation Original "Space" Stage ("Warm Titanium & Signal Persimmon"):
/// - Top Editorial Space Declaration (44pt sculptural metric + contextual insight + honest USB Popover)
/// - Center Direct-Manipulation Dual Stage: Interactive Squarified Space Map <-> Bidirectional Living iPhone
/// - Bottom Frameless 3-Column Precision Telemetry Strip (zero Bento 5-box mimicry!)
public struct SpaceTriageHomeView: View {
    @Environment(\.colorScheme) private var scheme
    let store: NestCleanAppStore
    let onSwitchTab: (WorkspaceTab) -> Void

    @State private var highlightedBundleID: String?
    @State private var hoveredBlock: SpaceTreemapItem?
    @State private var showCablePopover = false

    public init(store: NestCleanAppStore, onSwitchTab: @escaping (WorkspaceTab) -> Void) {
        self.store = store
        self.onSwitchTab = onSwitchTab
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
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
                    editorialSpaceHeader(ov)
                    dualInteractiveStage(ov)
                    NestHairlineDivider()
                    bottomTelemetryStrip(ov)
                }
            }
            .padding(.horizontal, 40)
            .padding(.top, 16)
            .padding(.bottom, 22)
        }
    }

    // MARK: - 1. Editorial Open Space Declaration

    private func editorialSpaceHeader(_ ov: DeviceOverview) -> some View {
        let total = max(1.0, Double(ov.storage.totalBytes))
        let usedPct = Int((Double(ov.storage.usedBytes) / total * 100.0).rounded())
        let top6Bytes = store.apps.sorted { $0.totalDiskBytes > $1.totalDiskBytes }.prefix(6).reduce(Int64(0)) { $0 + $1.totalDiskBytes }
        let usbShort = store.usbCable?.speedLabel.components(separatedBy: " ").prefix(2).joined(separator: " ") ?? "USB 2.0"

        return HStack(alignment: .bottom, spacing: 20) {
            VStack(alignment: .leading, spacing: 4) {
                Text("可用空间")
                    .font(NestFont.captionMedium)
                    .foregroundStyle(NestColors.textTertiary)

                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    Text(ByteFormat.gbString(ov.storage.availableBytes))
                        .font(.system(size: 44, weight: .light).monospacedDigit())
                        .tracking(-1.0)
                        .foregroundStyle(NestColors.textPrimary)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(ov.device.modelName) 已用 \(usedPct)%（\(ByteFormat.gbString(ov.storage.usedBytes)) / \(ByteFormat.gbString(ov.storage.totalBytes))）")
                            .font(NestFont.bodyMedium)
                            .monospacedDigit()
                            .foregroundStyle(NestColors.textSecondary)
                        if top6Bytes > 0 {
                            Text("前 6 个常用应用占了 \(ByteFormat.gbString(top6Bytes)) · 点击下方任意区块加入整理托盘")
                                .font(NestFont.caption)
                                .monospacedDigit()
                                .foregroundStyle(NestColors.textTertiary)
                        } else {
                            Text("正在后台统计各应用占用体积，点击下方区块可交互查看")
                                .font(NestFont.caption)
                                .foregroundStyle(NestColors.textTertiary)
                        }
                    }
                }
            }

            Spacer()

            // Quiet hardware telemetry pills (Honest USB Popover + Hardware Report)
            HStack(spacing: 10) {
                Button {
                    showCablePopover.toggle()
                } label: {
                    HStack(spacing: 4) {
                        Text("iOS \(ov.device.productVersion) · \(usbShort)")
                        Image(systemName: "chevron.right").font(.system(size: 9.5, weight: .semibold))
                    }
                }
                .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                .popover(isPresented: $showCablePopover, arrowEdge: .bottom) {
                    usbCapabilityPopover(ov)
                }

                Button("硬件检测") {
                    store.showHardwareReport = true
                }
                .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
            }
        }
    }

    // MARK: - 2. Center Direct-Manipulation Dual Stage (Interactive Space Map <-> Bidirectional iPhone)

    private func dualInteractiveStage(_ ov: DeviceOverview) -> some View {
        let treemapItems = store.buildSpaceTreemapItems()
        let sortedApps = store.apps.sorted { $0.totalDiskBytes > $1.totalDiskBytes }

        return HStack(alignment: .top, spacing: 28) {
            // Left: Proportional Interactive Spatial Treemap + live precision focus bar
            VStack(alignment: .leading, spacing: 10) {
                InteractiveSpaceMapView(
                    items: treemapItems,
                    udid: ov.device.udid,
                    client: store.client,
                    stagedBundleIDs: store.stagedBundleIDs,
                    highlightedBundleID: $highlightedBundleID,
                    hoveredItem: $hoveredBlock
                ) { item in
                    handleBlockTap(item)
                }
                .frame(height: 364)

                // Single-line live instrument readout directly beneath the Treemap
                HStack(spacing: 8) {
                    Circle()
                        .fill(hoveredBlock != nil ? NestColors.persimmon : NestColors.textTertiary.opacity(0.4))
                        .frame(width: 6, height: 6)

                    Text(hoveredBlock?.detail ?? "移动光标悬停色块或右侧手机图标，查看精确占用；点击应用块直接放入整理托盘。")
                        .font(NestFont.caption)
                        .monospacedDigit()
                        .foregroundStyle(hoveredBlock != nil ? NestColors.textPrimary : NestColors.textTertiary)
                        .lineLimit(1)

                    Spacer()

                    Button("暗房对比照片") {
                        store.showCinemaReview = true
                    }
                    .buttonStyle(.plain)
                    .font(NestFont.captionMedium)
                    .foregroundStyle(NestColors.textSecondary)
                }
                .padding(.horizontal, 4)
            }
            .frame(maxWidth: .infinity)

            // Right: Bidirectional Living Physical iPhone
            LiveiPhoneDeviceView(
                overview: ov,
                topApps: sortedApps,
                client: store.client,
                isWaitingMode: false,
                highlightedBundleID: highlightedBundleID,
                stagedBundleIDs: store.stagedBundleIDs,
                onHoverApp: { app in
                    highlightedBundleID = app?.bundleID
                    if let app {
                        hoveredBlock = SpaceTreemapItem(
                            id: "app::\(app.bundleID)",
                            title: app.name,
                            detail: "\(app.name) · 共 \(ByteFormat.gbString(app.totalDiskBytes))（本体 \(ByteFormat.gbString(app.staticDiskBytes)) · 文稿 \(ByteFormat.gbString(app.dynamicDiskBytes))）",
                            bytes: app.totalDiskBytes,
                            category: .app,
                            bundleID: app.bundleID
                        )
                    } else {
                        hoveredBlock = nil
                    }
                },
                onTapApp: { app in
                    store.toggleStagedApp(app.bundleID)
                },
                onTapBattery: {
                    store.showHardwareReport = true
                }
            )
        }
    }

    // MARK: - 3. Bottom Frameless 3-Column Telemetry Strip (Zero Card Clutter!)

    private func bottomTelemetryStrip(_ ov: DeviceOverview) -> some View {
        HStack(alignment: .top, spacing: 0) {
            // Segment 1: Battery & Health
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("电池与健康")
                        .font(NestFont.caption)
                        .foregroundStyle(NestColors.textTertiary)
                    Spacer()
                    Button("检测报告 ›") {
                        store.showHardwareReport = true
                    }
                    .buttonStyle(.plain)
                    .font(NestFont.captionMedium)
                    .foregroundStyle(NestColors.textSecondary)
                }
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(ov.battery.levelPercent)%")
                        .font(NestFont.pageTitle.monospacedDigit())
                        .foregroundStyle(NestColors.textPrimary)
                    if let health = ov.battery.healthPercent {
                        Text("最大容量 \(health)% · \(ov.battery.cycleCount ?? 0) 次循环")
                            .font(NestFont.caption)
                            .monospacedDigit()
                            .foregroundStyle(NestColors.textSecondary)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.trailing, 24)

            NestHairlineDivider(vertical: true)
                .frame(height: 52)

            // Segment 2: Encrypted Local Backup
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("本机加密备份")
                        .font(NestFont.caption)
                        .foregroundStyle(NestColors.textTertiary)
                    Spacer()
                    Button("管理 ›") {
                        store.router.navigate(to: .vault)
                    }
                    .buttonStyle(.plain)
                    .font(NestFont.captionMedium)
                    .foregroundStyle(NestColors.textSecondary)
                }
                HStack(spacing: 10) {
                    Text(store.backups.first.map { "上次 \(String($0.createdAt.prefix(10)))" } ?? "尚未创建备份")
                        .font(NestFont.rowTitle)
                        .monospacedDigit()
                        .foregroundStyle(NestColors.textPrimary)
                    Spacer()
                    Button("开始备份") {
                        Task { await store.runIncrementalBackup() }
                    }
                    .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24)

            NestHairlineDivider(vertical: true)
                .frame(height: 52)

            // Segment 3: Auto-Archive & Archive Folder
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("插线自动归档照片")
                        .font(NestFont.caption)
                        .foregroundStyle(NestColors.textTertiary)
                    Spacer()
                    NestMinimalSwitch(isOn: Binding(
                        get: { store.autoArchiveOnPlugIn },
                        set: { store.autoArchiveOnPlugIn = $0 }
                    ))
                }
                HStack(spacing: 6) {
                    Text("归档至 \(store.archiveDirectory.lastPathComponent)")
                        .font(NestFont.body)
                        .foregroundStyle(NestColors.textSecondary)
                        .lineLimit(1)
                    Button("更改") { pickArchiveDirectory() }
                        .buttonStyle(.plain)
                        .font(NestFont.captionMedium)
                        .foregroundStyle(NestColors.persimmon)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 24)
        }
        .padding(.top, 2)
    }

    // MARK: - Actions & Popovers

    private func handleBlockTap(_ item: SpaceTreemapItem) {
        switch item.category {
        case .app:
            if let bid = item.bundleID {
                store.toggleStagedApp(bid)
            }
        case .otherApps:
            store.router.navigate(to: .apps(.all))
        case .photos:
            store.router.navigate(to: .photos(.all))
        case .system:
            store.showHardwareReport = true
        case .available:
            break
        }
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
            .fixedSize(horizontal: false, vertical: true)

            NestHairlineDivider()

            HStack {
                Text("当前协商速率").font(NestFont.caption).foregroundStyle(NestColors.textTertiary)
                Spacer()
                Text(store.usbCable?.speedLabel ?? "480 Mb/s").font(NestFont.captionMedium)
            }
            HStack {
                Text("机身接口上限").font(NestFont.caption).foregroundStyle(NestColors.textTertiary)
                Spacer()
                Text(supportsUSB3 ? "10 Gb/s" : "480 Mb/s").font(NestFont.captionMedium)
            }
        }
        .padding(16)
        .frame(width: 276)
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
            Text(text).font(NestFont.captionMedium).foregroundStyle(NestColors.textPrimary)
            Spacer()
            if let sec = secondaryLabel, let onSec = onSecondary {
                Button(sec, action: onSec).buttonStyle(.plain).font(NestFont.caption).foregroundStyle(NestColors.textSecondary)
            }
            Button(actionLabel, action: onAction).buttonStyle(NestSubtleGlassButtonStyle(compact: true))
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
