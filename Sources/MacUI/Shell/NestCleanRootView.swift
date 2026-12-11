import AppKit
import DesignTokens
import DeviceModels
import SwiftUI

public struct FocusedWorkspaceTabKey: FocusedValueKey {
    public typealias Value = Binding<WorkspaceTab>
}

public extension FocusedValues {
    var activeWorkspaceTab: Binding<WorkspaceTab>? {
        get { self[FocusedWorkspaceTabKey.self] }
        set { self[FocusedWorkspaceTabKey.self] = newValue }
    }
}

/// Pure, unified native macOS glass window ("Obsidian Ink & Celadon"):
/// - Original left-aligned top text tab strip (`概览 · 清理 · 照片 · 应用 · 备份`) with crisp 2pt Celadon underline
/// - 100% full-width 1120pt canvas (no bulky sidebar stealing viewport space, no CleanMyMac overhang clone, no Yado centered pill clone)
/// - Native ‹ / › (⌘[ / ⌘]) navigation history, Safari-style task progress Popover, and centered Hardware Diagnostics modal sheet
public struct NestCleanRootView: View {
    @Environment(\.colorScheme) private var systemScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var topTabNamespace
    @State private var store: NestCleanAppStore
    @State private var hoveredTab: WorkspaceTab?
    @State private var showConfirmRestartDevice = false

    public init(store: NestCleanAppStore) {
        self._store = State(initialValue: store)
    }

    private var activeTab: WorkspaceTab {
        store.router.current.workspaceTab
    }

    private var tabBinding: Binding<WorkspaceTab> {
        Binding(
            get: { store.router.current.workspaceTab },
            set: { store.router.switchTab($0) }
        )
    }

    private var effectiveColorScheme: ColorScheme? {
        switch store.appearanceMode {
        case .system: return nil
        case .darkGlass: return .dark
        case .lightGlass: return .light
        }
    }

    private var resolvedScheme: ColorScheme {
        effectiveColorScheme ?? systemScheme
    }

    public var body: some View {
        ZStack {
            NestWindowGlassCanvas()
                .ignoresSafeArea()
            AmbientBackdropView()
                .ignoresSafeArea()
            FramelessWindowConfigurator(appearanceMode: store.appearanceMode)
                .frame(width: 0, height: 0)

            if store.handshakePhase != .ready {
                VStack(spacing: 0) {
                    onboardingTopStrip
                    if store.showStandaloneMacCleaner {
                        SmartCleanupView(store: store)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        OnboardingFlowView(store: store)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            } else {
                ZStack(alignment: .bottomTrailing) {
                    VStack(spacing: 0) {
                        topNavigationBar
                        NestHairlineDivider()
                        ZStack {
                            activeRouteView
                                .id(store.router.current)
                                .transition(.opacity)
                        }
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: store.router.current)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }

                    // Cross-page floating Staging Tray (hidden on Photos & Apps tabs where each has its own dedicated Bottom Action Bar!)
                    if store.router.current.workspaceTab != .media && store.router.current.workspaceTab != .apps {
                        StagingTrayView(store: store)
                            .padding(.trailing, 28)
                            .padding(.bottom, 22)
                    }
                }
            }

            // Centered Hardware Diagnostics Modal (unified critically damped spring + scale(0.96))
            if store.showHardwareReport {
                Color.black.opacity(resolvedScheme == .dark ? 0.48 : 0.22)
                    .ignoresSafeArea()
                    .transition(.opacity)
                    .onTapGesture {
                        withAnimation(reduceMotion ? nil : .spring(response: 0.26, dampingFraction: 1.0)) {
                            store.showHardwareReport = false
                        }
                    }
                HardwareDiagnosticsModalView(store: store) {
                    withAnimation(reduceMotion ? nil : .spring(response: 0.26, dampingFraction: 1.0)) {
                        store.showHardwareReport = false
                    }
                }
                .transition(reduceMotion ? .opacity : .scale(scale: 0.96).combined(with: .opacity))
            }

            // Dedicated Deep Battery & Power Telemetry Modal (unified critically damped spring + scale(0.96))
            if store.showBatteryHealthModal {
                Color.black.opacity(resolvedScheme == .dark ? 0.48 : 0.22)
                    .ignoresSafeArea()
                    .transition(.opacity)
                    .onTapGesture {
                        withAnimation(reduceMotion ? nil : .spring(response: 0.26, dampingFraction: 1.0)) {
                            store.showBatteryHealthModal = false
                        }
                    }
                BatteryHealthModalView(
                    store: store,
                    onOpenHardware: { store.showHardwareReport = true },
                    onClose: {
                        withAnimation(reduceMotion ? nil : .spring(response: 0.26, dampingFraction: 1.0)) {
                            store.showBatteryHealthModal = false
                        }
                    }
                )
                .transition(reduceMotion ? .opacity : .scale(scale: 0.96).combined(with: .opacity))
            }

            // Scheme 1 + Scheme 2 iCloud Photo Deletion Bridge Modal (critically damped spring + scale(0.96))
            if store.showPhotoDeleteHandoffModal {
                Color.black.opacity(resolvedScheme == .dark ? 0.48 : 0.22)
                    .ignoresSafeArea()
                    .transition(.opacity)
                    .onTapGesture {
                        withAnimation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 1.0)) {
                            store.showPhotoDeleteHandoffModal = false
                        }
                    }
                PhotoDeleteHandoffModalView(store: store) {
                    withAnimation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 1.0)) {
                        store.showPhotoDeleteHandoffModal = false
                    }
                }
                .transition(.scale(scale: 0.96).combined(with: .opacity))
            }

            if store.showLicenseModal {
                Color.black.opacity(resolvedScheme == .dark ? 0.48 : 0.22)
                    .ignoresSafeArea()
                    .transition(.opacity)
                    .onTapGesture {
                        withAnimation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 1.0)) {
                            store.showLicenseModal = false
                        }
                    }
                LicenseModalView(store: store) {
                    withAnimation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 1.0)) {
                        store.showLicenseModal = false
                    }
                }
                .transition(.scale(scale: 0.96).combined(with: .opacity))
            }

            if store.showUpdateNoticeModal {
                Color.black.opacity(resolvedScheme == .dark ? 0.48 : 0.22)
                    .ignoresSafeArea()
                    .transition(.opacity)
                    .onTapGesture {
                        withAnimation(reduceMotion ? nil : .spring(response: 0.26, dampingFraction: 1.0)) {
                            store.showUpdateNoticeModal = false
                        }
                    }
                UpdateNoticeModalView(store: store) {
                    withAnimation(reduceMotion ? nil : .spring(response: 0.26, dampingFraction: 1.0)) {
                        store.showUpdateNoticeModal = false
                    }
                }
                .transition(reduceMotion ? .opacity : .scale(scale: 0.96).combined(with: .opacity))
            }

            // Instant 0ms ⌘K Command Palette
            if store.showCommandPalette {
                Color.black.opacity(resolvedScheme == .dark ? 0.42 : 0.20)
                    .ignoresSafeArea()
                    .onTapGesture { store.showCommandPalette = false }
                VStack {
                    CommandPaletteView(
                        store: store,
                        onSelectTab: { tab in store.router.switchTab(tab) },
                        onClose: { store.showCommandPalette = false }
                    )
                    .padding(.top, 84)
                    Spacer()
                }
            }

            if let lbPath = store.lightboxMediaPath {
                PhotoLightboxOverlayView(
                    store: store,
                    items: store.activeDeviceMediaItems,
                    initialPath: lbPath
                ) {
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) {
                        store.lightboxMediaPath = nil
                    }
                }
                .transition(reduceMotion ? .opacity : .scale(scale: 0.98).combined(with: .opacity))
            }
        }
        .animation(reduceMotion ? nil : .spring(response: 0.26, dampingFraction: 1.0), value: store.showHardwareReport)
        .animation(reduceMotion ? nil : .spring(response: 0.26, dampingFraction: 1.0), value: store.showBatteryHealthModal)
        .animation(reduceMotion ? nil : .spring(response: 0.26, dampingFraction: 1.0), value: store.showUpdateNoticeModal)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: store.lightboxMediaPath != nil)
        .preferredColorScheme(effectiveColorScheme)
        .alert("确认安全重启此 iPhone？", isPresented: $showConfirmRestartDevice) {
            Button("取消", role: .cancel) {}
            Button("立即重启", role: .destructive) {
                Task { await store.restartConnectedDevice() }
            }
        } message: {
            Text("将通过 Apple 原生诊断协议安全重启「\(store.overview?.device.name ?? "iPhone")」，重启期间 USB 连接会短暂断开约 30 秒。")
        }
        .focusedSceneValue(\.activeWorkspaceTab, tabBinding)
        .onKeyPress(.escape) {
            if store.showCommandPalette {
                store.showCommandPalette = false
                return .handled
            }
            if store.showHardwareReport {
                store.showHardwareReport = false
                return .handled
            }
            if store.showBatteryHealthModal {
                store.showBatteryHealthModal = false
                return .handled
            }
            if store.showPhotoDeleteHandoffModal {
                store.showPhotoDeleteHandoffModal = false
                return .handled
            }
            if store.showUpdateNoticeModal {
                store.showUpdateNoticeModal = false
                return .handled
            }
            if store.showLicenseModal {
                store.showLicenseModal = false
                return .handled
            }
            if store.lightboxMediaPath != nil {
                store.lightboxMediaPath = nil
                return .handled
            }
            if store.showProgressPopover {
                store.showProgressPopover = false
                return .handled
            }
            return .ignored
        }
        .onOpenURL { url in
            store.handleIncomingURL(url)
        }
        .task {
            await applyLaunchOverridesIfPresent()
        }
    }

    @ViewBuilder
    private var activeRouteView: some View {
        switch store.router.current {
        case .overview:
            SpaceTriageHomeView(store: store) { tab in
                store.router.switchTab(tab)
            }
        case .cleanup:
            SmartCleanupView(store: store)
        case .photos(let filter):
            PhotoLibraryView(store: store, initialFilter: filter)
        case .apps(let filter):
            AppManagerView(store: store, initialFilter: filter, initialSurfaceMode: .list)
        case .homeScreen:
            AppManagerView(store: store, initialFilter: .all, initialSurfaceMode: .homeScreen)
        case .vault:
            VaultWorkspaceView(store: store)
        }
    }

    private var onboardingTopStrip: some View {
        ZStack {
            WindowDragRegion()
            HStack {
                if store.showStandaloneMacCleaner {
                    Button {
                        store.showStandaloneMacCleaner = false
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "chevron.left").font(.system(size: 11, weight: .semibold))
                            Text("返回连接引导")
                        }
                    }
                    .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                    .padding(.leading, 74)
                }
                Spacer()
                if !store.isDaemonConnected {
                    Button("重新连接服务") {
                        Task { await store.restartDaemon() }
                    }
                    .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                }
                appearanceToggleButton
            }
            .padding(.horizontal, 20)
        }
        .frame(height: 46)
    }

    // MARK: - Original Left-Aligned Top Tab Strip (Distinct from CleanMyMac sidebar & Yado centered pill)

    private var topNavigationBar: some View {
        ZStack {
            WindowDragRegion()

            HStack(spacing: 0) {
                // Leave clean room for native macOS traffic lights
                Spacer().frame(width: 78)

                // Subtle ‹ › Back/Forward History
                HStack(spacing: 2) {
                    Button {
                        store.router.goBack()
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(store.router.canGoBack ? NestColors.textPrimary : NestColors.textTertiary.opacity(0.4))
                            .frame(width: 24, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!store.router.canGoBack)
                    .keyboardShortcut("[", modifiers: .command)
                    .help("后退（⌘[）")

                    Button {
                        store.router.goForward()
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(store.router.canGoForward ? NestColors.textPrimary : NestColors.textTertiary.opacity(0.4))
                            .frame(width: 24, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!store.router.canGoForward)
                    .keyboardShortcut("]", modifiers: .command)
                    .help("前进（⌘]）")
                }
                .padding(.trailing, 18)

                // Fluid Spring-Gliding Workspace Tabs (matchedGeometryEffect pill + Signal Persimmon dot)
                HStack(spacing: 4) {
                    ForEach(WorkspaceTab.allCases) { tab in
                        let isSelected = activeTab == tab
                        let isHovered = hoveredTab == tab
                        Button {
                            withAnimation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.82)) {
                                store.router.switchTab(tab)
                            }
                        } label: {
                            HStack(spacing: 5.5) {
                                Text(tab.title)
                                    .font(isSelected ? NestFont.bodyMedium : NestFont.body)
                                    .foregroundStyle(
                                        isSelected
                                            ? NestColors.textPrimary
                                            : (isHovered ? NestColors.textPrimary.opacity(0.84) : NestColors.textSecondary)
                                    )
                                if isSelected {
                                    Circle()
                                        .fill(NestColors.persimmon)
                                        .frame(width: 4.5, height: 4.5)
                                        .matchedGeometryEffect(id: "topTabDot", in: topTabNamespace)
                                }
                            }
                            .padding(.horizontal, 12)
                            .frame(height: NestControlHeight.sm)
                            .background {
                                if isSelected {
                                    Capsule(style: .continuous)
                                        .fill(NestColors.elevatedSurface(for: resolvedScheme))
                                        .overlay(
                                            Capsule(style: .continuous)
                                                .strokeBorder(NestColors.hairline(for: resolvedScheme), lineWidth: 0.5)
                                        )
                                        .matchedGeometryEffect(id: "topTabPill", in: topTabNamespace)
                                } else if isHovered {
                                    Capsule(style: .continuous)
                                        .fill(NestColors.hoverFill(for: resolvedScheme))
                                }
                            }
                            .contentShape(Capsule(style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .onHover { h in
                            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.14)) {
                                hoveredTab = h ? tab : (hoveredTab == tab ? nil : hoveredTab)
                            }
                        }
                        .keyboardShortcut(KeyEquivalent(tab.shortcutDigit), modifiers: .command)
                    }
                }
                .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.82), value: activeTab)

                Spacer(minLength: 16)

                // Ephemeral inline notice + Safari-style task progress popover
                HeaderStatusObserverView(
                    notice: store.notice,
                    transaction: store.transaction,
                    showPopover: Binding(
                        get: { store.showProgressPopover },
                        set: { store.showProgressPopover = $0 }
                    ),
                    archiveDirectory: store.archiveDirectory,
                    onCancel: { store.cancelActiveTransaction() }
                )

                // Quiet right-side device menu + ⌘K + appearance toggle
                HStack(spacing: 12) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(store.isSandboxPreview ? NestColors.amber : NestColors.celadon)
                            .frame(width: 6, height: 6)

                        Menu {
                            let physicalDevices = store.connectedDevices
                            if physicalDevices.count > 1 {
                                Section("切换已连接设备") {
                                    ForEach(physicalDevices, id: \.udid) { dev in
                                        Button {
                                            Task { await store.switchActiveDevice(udid: dev.udid) }
                                        } label: {
                                            HStack {
                                                Text("\(dev.name)（\(dev.modelName)）")
                                                if store.overview?.device.udid == dev.udid {
                                                    Image(systemName: "checkmark")
                                                }
                                            }
                                        }
                                    }
                                }
                                Divider()
                            }

                            Button("硬件验机与描述文件审计…") {
                                store.showHardwareReport = true
                            }
                            Button("电池深度健康档案…") {
                                store.showBatteryHealthModal = true
                            }
                            Button(store.hasNewerVersionAvailable ? "发现新版本 — 查看更新…" : "检查客户端更新…") {
                                Task { await store.checkForUpdates(silent: false) }
                            }
                            Button("重新检测连接") {
                                Task { await store.evaluateConnectionState() }
                            }
                            if let ov = store.overview, !ov.device.isDemo {
                                Divider()
                                let wifiOn = ov.device.wifiSyncEnabled ?? false
                                Button(wifiOn ? "关闭 Wi-Fi 无线连接" : "开启 Wi-Fi 无线连接（免线可读）") {
                                    Task { await store.toggleWifiSync(!wifiOn) }
                                }
                                Button("安全重启 iPhone…", role: .destructive) {
                                    showConfirmRestartDevice = true
                                }
                            }
                            if !store.rememberedDevices.isEmpty {
                                Divider()
                                Section("历史设备") {
                                    ForEach(store.rememberedDevices.prefix(4)) { dev in
                                        Text("\(dev.name)（已清理 \(ByteFormat.gbString(dev.totalReclaimedBytes))）")
                                    }
                                }
                            }
                            Divider()
                            if store.isSandboxPreview {
                                Button("退出体验模式") {
                                    Task { await store.exitSandboxPreview() }
                                }
                            } else {
                                Button("进入体验模式") {
                                    Task { await store.enterSandboxPreview() }
                                }
                            }
                        } label: {
                            Text(store.overview?.device.name ?? "未连接")
                                .font(NestFont.captionMedium)
                                .foregroundStyle(NestColors.textSecondary)
                        }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                    }

                    Button {
                        store.showCommandPalette.toggle()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 11.5))
                            Text("⌘K")
                                .font(NestFont.mono)
                        }
                        .foregroundStyle(NestColors.textTertiary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4.5)
                        .background(NestColors.elevatedSurface(for: resolvedScheme), in: Capsule())
                        .overlay(Capsule().strokeBorder(NestColors.hairline(for: resolvedScheme), lineWidth: 0.75))
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut("k", modifiers: .command)

                    appearanceToggleButton
                }
                .padding(.trailing, 20)
            }
        }
        .frame(height: 48)
    }

    private var appearanceToggleButton: some View {
        Button {
            store.appearanceMode = (resolvedScheme == .dark) ? .lightGlass : .darkGlass
        } label: {
            Image(systemName: resolvedScheme == .dark ? "sun.max" : "moon")
                .font(.system(size: 13))
                .foregroundStyle(NestColors.textSecondary)
                .frame(width: 26, height: 26)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("切换深色 / 浅色外观")
    }

    private func applyLaunchOverridesIfPresent() async {
        let env = ProcessInfo.processInfo.environment
        if let theme = env["NESTCLEAN_THEME"] {
            if theme == "light" { store.appearanceMode = .lightGlass }
            if theme == "dark" { store.appearanceMode = .darkGlass }
            if theme == "system" { store.appearanceMode = .system }
        }
        if let stage = env["NESTCLEAN_STAGE"] {
            if stage != "welcome" && stage != "handshake" {
                for _ in 0..<40 where !store.isDaemonConnected {
                    try? await Task.sleep(for: .milliseconds(75))
                }
            }
            switch stage {
            case "welcome":
                store.resetOnboardingForDemo()
            case "triage":
                if store.overview == nil { await store.enterSandboxPreview() }
                store.router.navigate(to: .overview)
            case "cleanup":
                if store.overview == nil { await store.enterSandboxPreview() }
                store.router.navigate(to: .cleanup)
            case "apps":
                if store.overview == nil { await store.enterSandboxPreview() }
                store.router.navigate(to: .apps(.all))
            case "photos":
                if store.overview == nil { await store.enterSandboxPreview() }
                store.router.navigate(to: .photos(.all))
            case "hardware":
                if store.overview == nil { await store.enterSandboxPreview() }
                store.showHardwareReport = true
            default:
                break
            }
        }
    }
}

private struct HeaderStatusObserverView: View {
    let notice: StatusNoticeState
    let transaction: TransactionProgressState
    @Binding var showPopover: Bool
    let archiveDirectory: URL
    let onCancel: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            if let current = notice.current {
                HStack(spacing: 6) {
                    Circle()
                        .fill(dotColor(for: current.level))
                        .frame(width: 5.5, height: 5.5)
                    Text(current.text)
                        .font(NestFont.caption)
                        .foregroundStyle(NestColors.textSecondary)
                        .lineLimit(1)
                }
            }

            if transaction.stage != .idle {
                Button {
                    showPopover.toggle()
                } label: {
                    HStack(spacing: 6) {
                        if transaction.stage == .completed {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(NestColors.celadon)
                            Text("整理完成")
                                .font(NestFont.captionMedium)
                                .foregroundStyle(NestColors.textPrimary)
                        } else if transaction.stage == .failed {
                            Image(systemName: "exclamationmark.circle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(NestColors.coral)
                            Text("已中止")
                                .font(NestFont.captionMedium)
                                .foregroundStyle(NestColors.textPrimary)
                        } else {
                            ProgressView()
                                .controlSize(.mini)
                            Text("整理中 \(Int(transaction.progress * 100))%")
                                .font(NestFont.captionMedium)
                                .foregroundStyle(NestColors.textPrimary)
                        }
                    }
                }
                .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                .popover(isPresented: $showPopover, arrowEdge: .bottom) {
                    TaskProgressPopoverView(
                        transaction: transaction,
                        archiveDirectory: archiveDirectory,
                        onCancel: onCancel,
                        onClose: { showPopover = false }
                    )
                }
            }
        }
        .padding(.trailing, 12)
    }

    private func dotColor(for level: ToastMessage.Level) -> Color {
        switch level {
        case .info: return NestColors.celadon
        case .success: return NestColors.celadon
        case .warning: return NestColors.amber
        case .error: return NestColors.coral
        }
    }
}
