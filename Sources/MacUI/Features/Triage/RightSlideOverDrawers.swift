import AppKit
import DesignTokens
import DeviceModels
import SwiftUI

/// Native macOS collapsible right Inspector pane (like Finder / Keynote / Xcode, toggled via ⌥⌘I).
/// Sits side-by-side with the main workspace separated by a 0.5pt hairline — ZERO dark scrim overlays.
public struct DeviceInspectorView: View {
    let store: NestCleanAppStore
    let onClose: () -> Void
    @State private var showTechnicalDiagnostics = false

    public init(store: NestCleanAppStore, onClose: @escaping () -> Void) {
        self.store = store
        self.onClose = onClose
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("设备信息")
                    .font(NestFont.rowTitle)
                    .foregroundStyle(NestColors.textPrimary)
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(NestColors.textTertiary)
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("关闭检查器（⌥⌘I）")
            }
            .padding(.horizontal, 18)
            .frame(height: 48)

            NestHairlineDivider()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if let ov = store.overview {
                        VStack(alignment: .leading, spacing: 9) {
                            Text("硬件与电池")
                                .font(NestFont.captionMedium)
                                .foregroundStyle(NestColors.textTertiary)
                            detailRow("名称", ov.device.name)
                            detailRow("型号", ov.device.modelName)
                            detailRow("系统", "iOS \(ov.device.productVersion)")
                            detailRow("总容量", ByteFormat.gbString(ov.storage.totalBytes))
                            detailRow("可用空间", ByteFormat.gbString(ov.storage.availableBytes))
                            detailRow("电量", "\(ov.battery.levelPercent)%")
                            if let health = ov.battery.healthPercent {
                                detailRow("电池健康度", "\(health)%")
                            }
                            if let cycles = ov.battery.cycleCount {
                                detailRow("充电循环", "\(cycles) 次")
                            }
                        }

                        NestHairlineDivider()

                        VStack(alignment: .leading, spacing: 9) {
                            Text("连接线缆")
                                .font(NestFont.captionMedium)
                                .foregroundStyle(NestColors.textTertiary)
                            if let cable = store.usbCable {
                                detailRow("协商速率", cable.speedLabel)
                                if cable.linkSpeedMbps < 5000 {
                                    Text("当前为 USB 2.0 速率，导大视频时换 USB 3 线可提速 10 倍。")
                                        .font(NestFont.caption)
                                        .foregroundStyle(NestColors.amber)
                                        .lineSpacing(2)
                                }
                            } else {
                                Text("未检测到高速数据线。")
                                    .font(NestFont.caption)
                                    .foregroundStyle(NestColors.textTertiary)
                            }
                        }

                        if !store.rememberedDevices.isEmpty {
                            NestHairlineDivider()
                            VStack(alignment: .leading, spacing: 9) {
                                Text("历史设备")
                                    .font(NestFont.captionMedium)
                                    .foregroundStyle(NestColors.textTertiary)
                                ForEach(store.rememberedDevices.prefix(4)) { dev in
                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack {
                                            Text(dev.name)
                                                .font(NestFont.bodyMedium)
                                                .foregroundStyle(NestColors.textPrimary)
                                            Spacer()
                                            Text(ByteFormat.gbString(dev.totalReclaimedBytes))
                                                .font(NestFont.captionMedium)
                                                .foregroundStyle(NestColors.textSecondary)
                                        }
                                        Text("\(dev.modelName) · 上次 \(String(dev.lastSeenAt.prefix(10)))")
                                            .font(NestFont.caption)
                                            .monospacedDigit()
                                            .foregroundStyle(NestColors.textTertiary)
                                    }
                                }
                            }
                        }

                        NestHairlineDivider()

                        DisclosureGroup("技术诊断", isExpanded: $showTechnicalDiagnostics) {
                            VStack(alignment: .leading, spacing: 8) {
                                detailRow("设备标识", String(ov.device.udid.prefix(16)))
                                if let ping = store.daemonPing {
                                    detailRow("本地服务", "v\(ping.version) · PID \(ping.pid)")
                                }
                                detailRow("服务状态", store.isDaemonConnected ? "已就绪" : "未连接")
                                if let src = ov.evidence.first?.source {
                                    detailRow("数据来源", src)
                                }

                                Button("重新启动本地服务") {
                                    Task { await store.restartDaemon() }
                                }
                                .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                                .padding(.top, 4)
                            }
                            .padding(.top, 8)
                        }
                        .font(NestFont.bodyMedium)
                        .foregroundStyle(NestColors.textSecondary)
                    }
                }
                .padding(18)
            }
        }
        .frame(width: 276)
        .frame(maxHeight: .infinity)
    }

    private func detailRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(NestFont.caption)
                .foregroundStyle(NestColors.textTertiary)
            Spacer()
            Text(value)
                .font(NestFont.captionMedium)
                .foregroundStyle(NestColors.textPrimary)
                .lineLimit(1)
        }
    }
}

/// Native macOS Safari/Finder-style top-bar task progress popover (non-blocking, zero full-window scrim).
public struct TaskProgressPopoverView: View {
    let transaction: TransactionProgressState
    let archiveDirectory: URL
    let onCancel: () -> Void
    let onClose: () -> Void
    @State private var showDigest = false

    public init(
        transaction: TransactionProgressState,
        archiveDirectory: URL,
        onCancel: @escaping () -> Void,
        onClose: @escaping () -> Void
    ) {
        self.transaction = transaction
        self.archiveDirectory = archiveDirectory
        self.onCancel = onCancel
        self.onClose = onClose
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(stageHeadline)
                    .font(NestFont.rowTitle)
                    .foregroundStyle(NestColors.textPrimary)
                Spacer()
                Text("\(Int(transaction.progress * 100))%")
                    .font(NestFont.rowMetric)
                    .foregroundStyle(NestColors.textSecondary)
            }

            ProgressView(value: transaction.progress)
                .tint(transaction.stage == .failed ? NestColors.coral : NestColors.accent)

            Text(transaction.statusLine)
                .font(NestFont.caption)
                .foregroundStyle(NestColors.textSecondary)
                .lineSpacing(2)

            NestHairlineDivider()

            VStack(alignment: .leading, spacing: 10) {
                stageRow(step: 1, title: "将原图与视频存到 Mac", done: transaction.progress >= 0.45, active: transaction.stage == .exportingOriginals)
                stageRow(step: 2, title: "逐项核对文件完整性与可读性", done: transaction.progress >= 0.80, active: transaction.stage == .verifyingChecksums)
                stageRow(step: 3, title: "完成整理（移入 30 天最近删除）", done: transaction.stage == .completed, active: transaction.stage == .awaitingDeleteConfirm)
            }

            if transaction.stage == .completed {
                NestHairlineDivider()
                VStack(alignment: .leading, spacing: 6) {
                    Text("已腾出 \(ByteFormat.gbString(transaction.lastReclaimedBytes))")
                        .font(NestFont.rowTitle)
                        .monospacedDigit()
                        .foregroundStyle(NestColors.textPrimary)
                    Text("已核对保存 \(transaction.lastVerifiedCount) 项至「\(archiveDirectory.lastPathComponent)」。")
                        .font(NestFont.caption)
                        .foregroundStyle(NestColors.textSecondary)

                    if !transaction.lastVerificationDigest.isEmpty {
                        DisclosureGroup("校验指纹", isExpanded: $showDigest) {
                            Text(transaction.lastVerificationDigest)
                                .font(NestFont.mono)
                                .foregroundStyle(NestColors.textTertiary)
                                .textSelection(.enabled)
                                .padding(.top, 4)
                        }
                        .font(NestFont.captionMedium)
                        .foregroundStyle(NestColors.textTertiary)
                    }

                    HStack(spacing: 8) {
                        Button("在访达中查看") {
                            NSWorkspace.shared.activateFileViewerSelecting([archiveDirectory])
                        }
                        .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                        Spacer()
                        Button("完成", action: onClose)
                            .buttonStyle(NestPrimaryButtonStyle(compact: true))
                    }
                    .padding(.top, 4)
                }
            } else if transaction.stage != .idle && transaction.stage != .failed {
                HStack {
                    Spacer()
                    Button("暂停整理", action: onCancel)
                        .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                }
            }
        }
        .padding(16)
        .frame(width: 330)
    }

    private var stageHeadline: String {
        switch transaction.stage {
        case .idle: return "任务队列"
        case .exportingOriginals: return "正在导出原图"
        case .verifyingChecksums: return "正在核对完整性"
        case .awaitingDeleteConfirm: return "正在完成整理"
        case .completed: return "整理完成"
        case .failed: return "整理已中止"
        }
    }

    private func stageRow(step: Int, title: String, done: Bool, active: Bool) -> some View {
        HStack(spacing: 8) {
            ZStack {
                Circle()
                    .fill(done ? NestColors.emerald : Color.clear)
                    .frame(width: 16, height: 16)
                    .overlay(
                        Circle().strokeBorder(
                            done ? Color.clear : (active ? NestColors.accent : NestColors.textTertiary.opacity(0.45)),
                            lineWidth: 1.1
                        )
                    )
                if done {
                    Image(systemName: "checkmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white)
                } else {
                    Text("\(step)")
                        .font(NestFont.caption)
                        .foregroundStyle(active ? NestColors.textPrimary : NestColors.textTertiary)
                }
            }
            Text(title)
                .font(NestFont.caption)
                .foregroundStyle(done || active ? NestColors.textPrimary : NestColors.textTertiary)
        }
    }
}
