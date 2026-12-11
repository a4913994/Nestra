import AppKit
import DesignTokens
import DeviceModels
import SwiftUI

/// Flagship Liquid-Glass-Design-Spec 3-Tab Hardware Inspection, Crash Analyzer & Live Syslog Studio:
/// - Tab 1 (`验机与安全`): Genuine Sales Channel, MDM Supervision lock, Battery OEM, MCInstall Profiles & Markdown Export
/// - Tab 2 (`闪退分析`): Real `com.apple.crashreportcopymobile` .ips aggregation by App / JetsamEvent + 1-click export
/// - Tab 3 (`实时日志`): Real `com.apple.syslog_relay` live USB console stream (auto-stops on leave -> 0.0% idle CPU!)
public struct HardwareDiagnosticsModalView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var modalTabNS
    let store: NestCleanAppStore
    let onClose: () -> Void

    private enum ModalTab: String, CaseIterable, Identifiable {
        case inspection = "验机与安全"
        case crashes = "闪退分析"
        case syslog = "实时日志"
        var id: String { rawValue }
    }

    @State private var activeTab: ModalTab = .inspection
    @State private var pendingRemoveProfile: ConfigurationProfile?
    @State private var syslogFilter = ""

    public init(store: NestCleanAppStore, onClose: @escaping () -> Void) {
        self.store = store
        self.onClose = onClose
    }

    private var filteredSyslog: [SyslogLineEvent] {
        let q = syslogFilter.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return store.syslogLines }
        return store.syslogLines.filter { $0.line.lowercased().contains(q) }
    }

    public var body: some View {
        let shellShape = RoundedRectangle(cornerRadius: NestGlassRadius.xxl, style: .continuous)

        VStack(spacing: 0) {
            // Header with spring-gliding 3-tab switcher
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text("硬件验机与诊断")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(NestColors.textPrimary)
                        if let ov = store.overview {
                            if ov.device.isSupervised == true {
                                NestGlassMicroBadge("企业监管锁", tint: NestColors.coral)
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

                HStack(spacing: 2) {
                    ForEach(ModalTab.allCases) { tab in
                        let active = activeTab == tab
                        Button {
                            withAnimation(reduceMotion ? nil : .spring(response: 0.26, dampingFraction: 0.84)) {
                                activeTab = tab
                            }
                        } label: {
                            Text(tab.rawValue)
                                .font(active ? NestFont.captionMedium : NestFont.caption)
                                .lineLimit(1)
                                .fixedSize()
                                .foregroundStyle(active ? NestColors.textPrimary : NestColors.textSecondary)
                                .padding(.horizontal, 10)
                                .frame(height: NestControlHeight.sm - 4)
                                .background {
                                    if active {
                                        Capsule(style: .continuous)
                                            .fill(NestColors.selectionFill(for: scheme))
                                            .matchedGeometryEffect(id: "hwModalTabThumb", in: modalTabNS)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(2)
                .frame(height: NestControlHeight.sm)
                .nestLiquidGlassCapsule()

                NestGlassGroup(spacing: 8) {
                    HStack(spacing: 8) {
                        if activeTab == .inspection {
                            Button {
                                store.exportHardwareInspectionReport()
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "square.and.arrow.up").font(.system(size: 10.5))
                                    Text("导出报告")
                                }
                            }
                            .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                        }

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
            .padding(.top, 18)
            .padding(.bottom, 14)

            NestHairlineDivider()

            Group {
                switch activeTab {
                case .inspection:
                    inspectionTabContent
                case .crashes:
                    crashesTabContent
                case .syslog:
                    syslogTabContent
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 760, height: 560)
        .background(shellShape.fill(NestColors.cardFill(for: scheme)))
        .overlay(shellShape.strokeBorder(NestColors.rimStroke(for: scheme), lineWidth: 0.75))
        .shadow(color: .black.opacity(scheme == .dark ? 0.56 : 0.18), radius: 36, y: 16)
        .task {
            await store.loadConfigurationProfiles()
        }
        .onChange(of: activeTab) { oldTab, newTab in
            if oldTab == .syslog && newTab != .syslog {
                Task { await store.stopSyslogStream() }
            }
            if newTab == .crashes && store.crashReports == nil {
                Task { await store.loadCrashReports() }
            }
            if newTab == .syslog && !store.isSyslogStreaming {
                Task { await store.startSyslogStream() }
            }
        }
        .onDisappear {
            Task { await store.stopSyslogStream() }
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

    // MARK: - Tab 1: Genuine Inspection & MCInstall Profiles

    private var inspectionTabContent: some View {
        ScrollView {
            if let ov = store.overview {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(alignment: .top, spacing: 16) {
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
                                        Button("移除") { pendingRemoveProfile = prof }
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
        }
        .nestScrollEdgeFade(top: 8, bottom: 14)
    }

    // MARK: - Tab 2: Real `.ips` Crash Analyzer (`crashreportcopymobile`)

    private var crashesTabContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(store.crashReports.map { "共发现 \($0.totalCount) 份崩溃记录（\(ByteFormat.gbString($0.totalBytes))）" } ?? "正在读取真机崩溃目录…")
                        .font(NestFont.caption)
                        .foregroundStyle(NestColors.textSecondary)
                    Spacer()
                    Button("重新读取") {
                        Task { await store.loadCrashReports() }
                    }
                    .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                    .disabled(store.isLoadingCrashes)
                }

                if store.isLoadingCrashes {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("正在读取 crashreportcopymobile .ips 报告…").font(NestFont.caption).foregroundStyle(NestColors.textTertiary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 160)
                } else if let res = store.crashReports, !res.entries.isEmpty {
                    // Grouped Summary Chips
                    NestInsetCard(padding: 14) {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("高频闪退进程排行")
                                .font(NestFont.captionMedium)
                                .foregroundStyle(NestColors.textTertiary)
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 165), spacing: 8)], spacing: 8) {
                                ForEach(res.groups.prefix(12)) { g in
                                    HStack(spacing: 6) {
                                        NestStatusGlowDot(g.kind == "jetsam" ? NestColors.amber : (g.kind == "app_crash" ? NestColors.coral : NestColors.cobalt))
                                        Text(g.processName)
                                            .font(NestFont.captionMedium)
                                            .foregroundStyle(NestColors.textPrimary)
                                            .lineLimit(1)
                                        Spacer()
                                        Text("\(g.count) 次")
                                            .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                                            .foregroundStyle(NestColors.textSecondary)
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                                    .background(NestColors.elevatedSurface(for: scheme), in: RoundedRectangle(cornerRadius: NestGlassRadius.sm, style: .continuous))
                                }
                            }
                        }
                    }

                    // Individual Exportable .ips Reports
                    NestInsetCard(padding: 0) {
                        VStack(spacing: 0) {
                            ForEach(Array(res.entries.prefix(25).enumerated()), id: \.element.id) { idx, entry in
                                HStack(spacing: 10) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack(spacing: 6) {
                                            Text(entry.processName)
                                                .font(NestFont.captionMedium)
                                                .foregroundStyle(NestColors.textPrimary)
                                            NestGlassMicroBadge(
                                                entry.kind == "jetsam" ? "内存告急" : (entry.kind == "app_crash" ? "应用闪退" : "系统日志"),
                                                tint: entry.kind == "jetsam" ? NestColors.amber : (entry.kind == "app_crash" ? NestColors.coral : NestColors.cobalt)
                                            )
                                        }
                                        Text("\(entry.filename) · \(ByteFormat.gbString(entry.byteSize))")
                                            .font(.system(size: 10.5, design: .monospaced))
                                            .foregroundStyle(NestColors.textTertiary)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    Button("导出 .ips") {
                                        Task { await store.exportCrashReport(entry) }
                                    }
                                    .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 9)
                                if idx < min(res.entries.count, 25) - 1 {
                                    NestInsetHairline()
                                }
                            }
                        }
                    }
                } else {
                    NestInsetCard(padding: 28) {
                        VStack(spacing: 8) {
                            Image(systemName: "checkmark.shield")
                                .font(.system(size: 24, weight: .light))
                                .foregroundStyle(NestColors.celadon)
                            Text("未检测到近期崩溃报告")
                                .font(NestFont.bodyMedium)
                                .foregroundStyle(NestColors.textPrimary)
                            Text("你的 iPhone 当前无堆积的 .ips 应用闪退或 Jetsam 内存告急日志。")
                                .font(NestFont.caption)
                                .foregroundStyle(NestColors.textTertiary)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            .padding(22)
        }
        .nestScrollEdgeFade(top: 8, bottom: 14)
    }

    // MARK: - Tab 3: Live `com.apple.syslog_relay` Console Stream

    private var syslogTabContent: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    NestStatusGlowDot(store.isSyslogStreaming ? NestColors.celadon : NestColors.textTertiary)
                    Text(store.isSyslogStreaming ? "实时接收中（\(store.syslogLines.count) 条）" : "已暂停")
                        .font(NestFont.captionMedium)
                        .monospacedDigit()
                        .foregroundStyle(NestColors.textSecondary)
                }

                Spacer()

                HStack(spacing: 5) {
                    Image(systemName: "magnifyingglass").font(.system(size: 10)).foregroundStyle(NestColors.textTertiary)
                    TextField("过滤进程 / 关键词…", text: $syslogFilter)
                        .textFieldStyle(.plain)
                        .font(NestFont.caption)
                        .frame(width: 150)
                }
                .padding(.horizontal, 10)
                .frame(height: NestControlHeight.sm)
                .nestLiquidGlassCapsule(darkOverlay: scheme == .dark)

                NestGlassGroup(spacing: 8) {
                    HStack(spacing: 8) {
                        Button(store.isSyslogStreaming ? "暂停" : "继续") {
                            Task {
                                if store.isSyslogStreaming {
                                    await store.stopSyslogStream()
                                } else {
                                    await store.startSyslogStream()
                                }
                            }
                        }
                        .buttonStyle(NestSubtleGlassButtonStyle(compact: true))

                        Button("清空") { store.clearSyslog() }
                            .buttonStyle(NestSubtleGlassButtonStyle(compact: true))

                        Button("导出 .log") { store.exportSyslogToMac() }
                            .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                            .disabled(store.syslogLines.isEmpty)
                    }
                }
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 10)

            NestHairlineDivider()

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 3) {
                        ForEach(filteredSyslog) { ev in
                            Text(ev.line)
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(NestColors.textSecondary)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .id(ev.id)
                        }
                    }
                    .padding(16)
                }
                .onChange(of: store.syslogLines.count) { _, _ in
                    if let last = filteredSyslog.last {
                        proxy.scrollTo(last.id, anchor: .bottom)
                    }
                }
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
