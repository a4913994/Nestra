import AppKit
import DesignTokens
import DeviceModels
import SwiftUI

/// Flagship Liquid-Glass-Design-Spec Hardware Inspection & MCInstall Profile Audit Modal:
/// - Real lockdownd inspection: Sales Channel (国行/港版/美版 + 零售/官换/官翻), MDM Supervision lock, Battery OEM vendor
/// - Real `com.apple.mobile.MCInstall` configuration profile audit + safe removal
/// - 1-click Markdown Inspection Report export
public struct HardwareDiagnosticsModalView: View {
    @Environment(\.colorScheme) private var scheme
    let store: NestCleanAppStore
    let onClose: () -> Void

    @State private var pendingRemoveProfile: ConfigurationProfile?

    public init(store: NestCleanAppStore, onClose: @escaping () -> Void) {
        self.store = store
        self.onClose = onClose
    }

    public var body: some View {
        let shellShape = RoundedRectangle(cornerRadius: NestGlassRadius.xxl, style: .continuous)

        VStack(spacing: 0) {
            // Header
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text("硬件验机与安全档案")
                            .font(NestFont.pageTitle)
                            .foregroundStyle(NestColors.textPrimary)
                        if let ov = store.overview {
                            if ov.device.isSupervised == true {
                                NestGlassMicroBadge("企业监管锁 (MDM)", tint: NestColors.coral)
                            } else {
                                NestGlassMicroBadge("无监管锁", tint: NestColors.celadon)
                            }
                        }
                    }
                    if let ov = store.overview {
                        Text("\(ov.device.modelName) · iOS \(ov.device.productVersion) (\(ov.device.buildVersion))")
                            .font(NestFont.caption)
                            .foregroundStyle(NestColors.textTertiary)
                    }
                }
                Spacer()
                NestGlassGroup(spacing: 10) {
                    HStack(spacing: 8) {
                        Button {
                            store.exportHardwareInspectionReport()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "square.and.arrow.up").font(.system(size: 10.5))
                                Text("导出验机报告")
                            }
                        }
                        .buttonStyle(NestSubtleGlassButtonStyle(compact: true))

                        Button(action: onClose) {
                            Image(systemName: "xmark")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(NestColors.textSecondary)
                                .frame(width: NestControlHeight.sm, height: NestControlHeight.sm)
                                .nestLiquidGlassCircle(interactive: true)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 20)
            .padding(.bottom, 14)

            NestHairlineDivider()

            if let ov = store.overview {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack(alignment: .top, spacing: 16) {
                            // Left Column: Real Authenticity & Hardware Specs
                            NestInsetCard(padding: 0) {
                                VStack(alignment: .leading, spacing: 0) {
                                    cardTitle("原装验机身份")
                                    NestInsetHairline()
                                    specRow("机型型号", "\(ov.device.modelName) (\(ov.device.productType))")
                                    if let channel = ov.device.salesChannel, !channel.isEmpty {
                                        NestInsetHairline()
                                        specRow("销售版本", channel, tint: NestColors.celadon)
                                    }
                                    if let mn = ov.device.modelNumber, !mn.isEmpty {
                                        NestInsetHairline()
                                        specRow("型号号码", "\(mn) \(ov.device.regionInfo ?? "")", mono: true)
                                    }
                                    if let sn = ov.device.serialNumber, !sn.isEmpty {
                                        NestInsetHairline()
                                        specRow("序列号", sn, mono: true)
                                    }
                                    NestInsetHairline()
                                    specRow(
                                        "监管锁 (MDM)",
                                        ov.device.isSupervised == true
                                            ? "已受监管（\(ov.device.organizationName ?? "企业")）"
                                            : "无监管锁（正常个人机）",
                                        tint: ov.device.isSupervised == true ? NestColors.coral : NestColors.celadon
                                    )
                                    if let act = ov.device.activationState, !act.isEmpty {
                                        NestInsetHairline()
                                        specRow("激活状态", act == "Activated" ? "官方已激活" : act)
                                    }
                                    NestInsetHairline()
                                    let usbCap = (ov.device.supportsUSB3 ?? false) ? "USB 3 (10 Gb/s)" : "USB 2.0 (480 Mb/s)"
                                    specRow("接口上限", usbCap)
                                }
                            }
                            .frame(maxWidth: .infinity)

                            // Right Column: Battery OEM + Storage + Wireless Sync
                            NestInsetCard(padding: 0) {
                                VStack(alignment: .leading, spacing: 0) {
                                    cardTitle("电池与连接状态")
                                    NestInsetHairline()
                                    specRow("当前电量", "\(ov.battery.levelPercent)%", tint: NestColors.celadon)
                                    if let health = ov.battery.healthPercent {
                                        NestInsetHairline()
                                        specRow("最大容量", "\(health)%", tint: health >= 80 ? NestColors.celadon : NestColors.amber)
                                    }
                                    if let cycles = ov.battery.cycleCount {
                                        NestInsetHairline()
                                        specRow("循环次数", "\(cycles) 次")
                                    }
                                    if let vendor = ov.battery.batteryVendor, !vendor.isEmpty {
                                        NestInsetHairline()
                                        specRow("电芯代工厂", vendor)
                                    }
                                    NestInsetHairline()
                                    specRow("Wi-Fi 无线连接", (ov.device.wifiSyncEnabled ?? false) ? "已开启" : "未开启")
                                    NestInsetHairline()
                                    specRow("存储可用", "\(ByteFormat.gbString(ov.storage.availableBytes)) / \(ByteFormat.gbString(ov.storage.totalBytes))")
                                    NestInsetHairline()
                                    Button {
                                        onClose()
                                        store.showBatteryHealthModal = true
                                    } label: {
                                        HStack {
                                            Text("打开电池深度档案（功率 · 温度 · 生涯记录）")
                                                .font(NestFont.captionMedium)
                                                .foregroundStyle(NestColors.persimmon)
                                            Spacer()
                                            Image(systemName: "chevron.right")
                                                .font(.system(size: 10, weight: .semibold))
                                                .foregroundStyle(NestColors.persimmon)
                                        }
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 10)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .frame(maxWidth: .infinity)
                        }

                        // Real `com.apple.mobile.MCInstall` Configuration Profiles & Certificates Audit
                        NestInsetCard(padding: 0) {
                            VStack(alignment: .leading, spacing: 0) {
                                HStack {
                                    HStack(spacing: 7) {
                                        NestStatusGlowDot(store.configurationProfiles.isEmpty ? NestColors.celadon : NestColors.amber)
                                        Text("已安装描述文件与证书审计（MCInstall）")
                                            .font(NestFont.captionMedium)
                                            .foregroundStyle(NestColors.textPrimary)
                                    }
                                    Spacer()
                                    if store.isLoadingProfiles {
                                        ProgressView().controlSize(.mini)
                                    } else {
                                        Text("\(store.configurationProfiles.count) 个")
                                            .font(NestFont.caption)
                                            .monospacedDigit()
                                            .foregroundStyle(NestColors.textTertiary)
                                        Button {
                                            Task { await store.loadConfigurationProfiles() }
                                        } label: {
                                            Image(systemName: "arrow.clockwise")
                                                .font(.system(size: 10.5))
                                                .foregroundStyle(NestColors.textSecondary)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 11)

                                NestInsetHairline()

                                if store.configurationProfiles.isEmpty {
                                    Text("当前设备未安装任何第三方配置描述文件、抓包证书或企业远程管理文件，状态纯净安全。")
                                        .font(NestFont.caption)
                                        .foregroundStyle(NestColors.textTertiary)
                                        .padding(14)
                                } else {
                                    ForEach(Array(store.configurationProfiles.enumerated()), id: \.element.id) { idx, prof in
                                        HStack(spacing: 10) {
                                            VStack(alignment: .leading, spacing: 2) {
                                                HStack(spacing: 6) {
                                                    Text(prof.displayName)
                                                        .font(NestFont.captionMedium)
                                                        .foregroundStyle(NestColors.textPrimary)
                                                    if prof.isManaged {
                                                        NestGlassMicroBadge("受监管", tint: NestColors.coral)
                                                    }
                                                }
                                                Text([prof.organization, prof.identifier].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                                                    .font(.system(size: 10.5, design: .monospaced))
                                                    .foregroundStyle(NestColors.textTertiary)
                                                    .lineLimit(1)
                                            }
                                            Spacer()
                                            Button("移除") {
                                                pendingRemoveProfile = prof
                                            }
                                            .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                                        }
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 9)
                                        if idx < store.configurationProfiles.count - 1 {
                                            NestInsetHairline()
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .padding(22)
                }
                .nestScrollEdgeFade(top: 8, bottom: 14)
            }
        }
        .frame(width: 720, height: 550)
        .background(shellShape.fill(NestColors.cardFill(for: scheme)))
        .overlay(shellShape.strokeBorder(NestColors.rimStroke(for: scheme), lineWidth: 0.75))
        .shadow(color: .black.opacity(scheme == .dark ? 0.56 : 0.18), radius: 36, y: 16)
        .task {
            await store.loadConfigurationProfiles()
        }
        .alert("确认移除此描述文件？", isPresented: Binding(
            get: { pendingRemoveProfile != nil },
            set: { if !$0 { pendingRemoveProfile = nil } }
        )) {
            Button("取消", role: .cancel) { pendingRemoveProfile = nil }
            Button("移除描述文件", role: .destructive) {
                if let p = pendingRemoveProfile {
                    pendingRemoveProfile = nil
                    Task { await store.removeConfigurationProfile(p) }
                }
            }
        } message: {
            if let p = pendingRemoveProfile {
                Text("将通过 iOS MCInstall 移除「\(p.displayName)」（\(p.identifier)），请确保 iPhone 处于解锁状态。")
            }
        }
    }

    private func cardTitle(_ text: String) -> some View {
        Text(text)
            .font(NestFont.captionMedium)
            .foregroundStyle(NestColors.textTertiary)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
    }

    private func specRow(_ label: String, _ value: String, mono: Bool = false, tint: Color? = nil) -> some View {
        HStack {
            Text(label)
                .font(NestFont.caption)
                .foregroundStyle(NestColors.textTertiary)
            Spacer(minLength: 8)
            Text(value)
                .font(mono ? .system(size: 11, design: .monospaced) : NestFont.captionMedium)
                .foregroundStyle(tint ?? NestColors.textPrimary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8.5)
    }
}
