import AppKit
import DesignTokens
import DeviceModels
import IPCClient
import SwiftUI

/// Flagship Master-Detail App Manager strictly adhering to Duoasa/Liquid-Glass-Design-Spec & Apple Design:
/// - Compact 2-row Liquid Glass header (reclaiming ~36pt vertical canvas):
///   Row 1: Title + inline Binary vs Data proportional micro-bar + grouped Liquid Glass controls (`NestGlassGroup`)
///   Row 2: Spring-gliding filter pills + Select-All + Liquid Glass Category & Sort menus
/// - Master-Detail Split:
///   Left: Scannable app list with 2-segment Binary (`systemSlate`) vs Data (`sand`) micro-bars,
///         inset rounded `10pt` selection + `2.5pt` Persimmon indicator, idle-receded checkboxes,
///         `NestGlassMicroBadge` high-signal tags, `ScrollViewReader` ↑/↓ keyboard tracking, `Shift+Click` range selection
///   Right: `360pt` `AppDetailInspectorView` (single-layer `14pt` `NestInsetCard`, soft scroll edge fade, no glass-on-glass)
/// - Unified `44pt` Liquid Glass Batch Uninstall Bar (`separatesTint` dark split-composition + `NestGlassGroup`)
public enum AppSurfaceMode: String, CaseIterable, Identifiable, Sendable {
    case list = "应用列表"
    case homeScreen = "主屏布局"
    public var id: String { rawValue }

    @MainActor
    public var localizedLabel: String {
        switch self {
        case .list: return L("应用列表", "Apps List")
        case .homeScreen: return L("主屏布局", "Home Screen")
        }
    }
}

public struct AppManagerView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var appFilterNS
    @Namespace private var appSurfaceNS
    @FocusState private var isSearchFocused: Bool
    let store: NestCleanAppStore
    let initialFilter: AppRouteFilter
    let initialSurfaceMode: AppSurfaceMode

    private enum AppSubFilter: String, CaseIterable, Identifiable {
        case all = "全部"
        case large = "大户 (>1GB)"
        case heavyData = "缓存偏重"
        case fileSharing = "可管文档"
        var id: String { rawValue }

        @MainActor
        var localizedLabel: String {
            switch self {
            case .all: return L("全部", "All")
            case .large: return L("大户 (>1GB)", "Large (>1GB)")
            case .heavyData: return L("缓存偏重", "Heavy Cache")
            case .fileSharing: return L("可管文档", "Shared Docs")
            }
        }
    }

    private enum SortKey: String, CaseIterable, Identifiable {
        case total = "总占用"
        case dynamicData = "文稿缓存"
        case name = "名称"
        var id: String { rawValue }

        @MainActor
        var localizedLabel: String {
            switch self {
            case .total: return L("总占用", "Total Size")
            case .dynamicData: return L("文稿缓存", "Data & Cache")
            case .name: return L("名称", "Name")
            }
        }
    }

    @State private var surfaceMode: AppSurfaceMode = .list
    @State private var subFilter: AppSubFilter = .all
    @State private var selectedCategory: String = "全部分类"
    @State private var sortKey: SortKey = .total
    @State private var query = ""
    @State private var showSearch = false
    @State private var lastAnchorBundleID: String?
    @State private var showConfirmBatchUninstall = false
    @State private var pendingSingleUninstallApp: InstalledApp?
    @State private var isUninstalling = false

    public init(
        store: NestCleanAppStore,
        initialFilter: AppRouteFilter = .all,
        initialSurfaceMode: AppSurfaceMode = .list
    ) {
        self.store = store
        self.initialFilter = initialFilter
        self.initialSurfaceMode = initialSurfaceMode
        self._surfaceMode = State(initialValue: initialSurfaceMode)
        switch initialFilter {
        case .all: _subFilter = State(initialValue: .all)
        case .large: _subFilter = State(initialValue: .large)
        case .heavyData: _subFilter = State(initialValue: .heavyData)
        }
    }

    private var totalAllAppsBytes: Int64 {
        store.apps.reduce(0) { $0 + $1.totalDiskBytes }
    }

    private var totalStaticBytes: Int64 {
        store.apps.reduce(0) { $0 + $1.staticDiskBytes }
    }

    private var totalDynamicBytes: Int64 {
        store.apps.reduce(0) { $0 + $1.dynamicDiskBytes }
    }

    private var availableCategories: [String] {
        let cats = Set(store.apps.map(\.category)).filter { !$0.isEmpty }
        return ["全部分类"] + cats.sorted()
    }

    private var filteredApps: [InstalledApp] {
        var list = store.apps
        switch subFilter {
        case .all: break
        case .large: list = list.filter { $0.totalDiskBytes >= 1_000_000_000 }
        case .heavyData: list = list.filter { $0.dynamicDiskBytes >= 500_000_000 && $0.dynamicDiskBytes > $0.staticDiskBytes }
        case .fileSharing: list = list.filter(\.fileSharingEnabled)
        }
        if selectedCategory != "全部分类" {
            list = list.filter { $0.category == selectedCategory }
        }
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !q.isEmpty {
            list = list.filter {
                $0.name.lowercased().contains(q)
                    || $0.bundleID.lowercased().contains(q)
                    || $0.category.lowercased().contains(q)
            }
        }
        switch sortKey {
        case .total: list.sort { $0.totalDiskBytes > $1.totalDiskBytes }
        case .dynamicData: list.sort { $0.dynamicDiskBytes > $1.dynamicDiskBytes }
        case .name: list.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        }
        return list
    }

    private var inspectedApp: InstalledApp? {
        if let id = store.selectedAppBundleID, let found = filteredApps.first(where: { $0.bundleID == id }) {
            return found
        }
        return filteredApps.first
    }

    private var maxFilteredAppBytes: Double {
        Double(max(1, filteredApps.map(\.totalDiskBytes).max() ?? 1))
    }

    private var stagedAppsList: [InstalledApp] {
        store.stagedApps
    }

    private var stagedAppsBytes: Int64 {
        stagedAppsList.reduce(0) { $0 + $1.totalDiskBytes }
    }

    private var isAllFilteredSelected: Bool {
        !filteredApps.isEmpty && filteredApps.allSatisfy { store.stagedBundleIDs.contains($0.bundleID) }
    }

    public var body: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                compactTwoRowHeader
                ZStack(alignment: .bottom) {
                    NestHairlineDivider()
                    if let frac = store.appsScanFraction {
                        NestLiquidProgressHairline(progress: frac, isCompleting: false)
                            .transition(.opacity)
                    } else if store.appsSyncJustFinished {
                        NestLiquidProgressHairline(progress: 1.0, isCompleting: true)
                            .transition(.opacity)
                    }
                }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: store.appsScanFraction != nil || store.appsSyncJustFinished)

                // Master-Detail Split in List mode; 100% Uninterrupted Full-Width Organizing Canvas in Home Screen mode!
                HStack(spacing: 0) {
                    if surfaceMode == .homeScreen {
                        HomeScreenWorkspaceView(store: store) { bundleID in
                            store.selectedAppBundleID = bundleID
                            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) {
                                surfaceMode = .list
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .transition(.opacity)
                    } else if filteredApps.isEmpty {
                        emptyFilterView
                    } else {
                        ScrollViewReader { scrollProxy in
                            ScrollView {
                                LazyVStack(spacing: 2) {
                                    ForEach(filteredApps) { app in
                                        appRow(app)
                                            .id(app.bundleID)
                                    }
                                }
                                .padding(.horizontal, 28)
                                .padding(.top, 8)
                                .padding(.bottom, 96)
                            }
                            .frame(maxWidth: .infinity)
                            .onChange(of: store.selectedAppBundleID) { _, newID in
                                guard let id = newID else { return }
                                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.16)) {
                                    scrollProxy.scrollTo(id, anchor: .center)
                                }
                            }
                        }
                    }

                    // Right: 360pt Liquid-Glass-Spec Inset Inspector (ONLY in List mode — never interrupts Home Screen organizing!)
                    if surfaceMode == .list, let current = inspectedApp {
                        NestHairlineDivider(vertical: true)
                        AppDetailInspectorView(
                            app: current,
                            store: store,
                            onRequestUninstall: { target in
                                pendingSingleUninstallApp = target
                            }
                        )
                        .frame(width: 360)
                    }
                }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: surfaceMode)
            }

            // Unified Bottom 44pt Liquid Glass Batch Uninstall Bar (only in List mode)
            if surfaceMode == .list && !stagedAppsList.isEmpty {
                bottomBatchUninstallBar
                    .padding(.bottom, 20)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            // Hidden ⌘F Shortcut Button for instant search focus
            Button("") {
                showSearch = true
                DispatchQueue.main.async { isSearchFocused = true }
            }
            .keyboardShortcut("f", modifiers: .command)
            .opacity(0)
            .frame(width: 0, height: 0)
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: stagedAppsList.isEmpty)
        .onAppear {
            if store.selectedAppBundleID == nil {
                store.selectedAppBundleID = filteredApps.first?.bundleID
            }
        }
        .onChange(of: initialSurfaceMode) { _, newMode in
            surfaceMode = newMode
        }
        .onChange(of: store.highlightedHomeScreenBundleID) { _, newVal in
            if newVal != nil && surfaceMode != .homeScreen {
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) {
                    surfaceMode = .homeScreen
                }
            }
        }
        .onChange(of: initialFilter) { _, newVal in
            switch newVal {
            case .all: subFilter = .all
            case .large: subFilter = .large
            case .heavyData: subFilter = .heavyData
            }
        }
        .onKeyPress(.upArrow) {
            guard !isSearchFocused else { return .ignored }
            moveInspector(delta: -1)
            return .handled
        }
        .onKeyPress(.downArrow) {
            guard !isSearchFocused else { return .ignored }
            moveInspector(delta: 1)
            return .handled
        }
        .onKeyPress(.space) {
            // Never intercept Space while typing in the search field!
            guard !isSearchFocused else { return .ignored }
            if let cur = inspectedApp {
                store.toggleStagedApp(cur.bundleID)
                lastAnchorBundleID = cur.bundleID
                return .handled
            }
            return .ignored
        }
        .onKeyPress(.escape) {
            if isSearchFocused || !query.isEmpty || showSearch {
                query = ""
                showSearch = false
                isSearchFocused = false
                return .handled
            }
            if !store.stagedBundleIDs.isEmpty {
                store.stagedBundleIDs.removeAll()
                return .handled
            }
            return .ignored
        }
        .alert("确认批量卸载这 \(stagedAppsList.count) 个应用？", isPresented: $showConfirmBatchUninstall) {
            Button("取消", role: .cancel) {}
            Button("确认卸载（释放 \(ByteFormat.gbString(stagedAppsBytes))）", role: .destructive) {
                isUninstalling = true
                Task {
                    await store.batchUninstallStagedApps()
                    isUninstalling = false
                }
            }
        } message: {
            Text(batchUninstallWarningMessage)
        }
        .alert("确认从 iPhone 卸载此应用？", isPresented: Binding(
            get: { pendingSingleUninstallApp != nil },
            set: { if !$0 { pendingSingleUninstallApp = nil } }
        )) {
            Button("取消", role: .cancel) { pendingSingleUninstallApp = nil }
            Button("确认卸载", role: .destructive) {
                if let target = pendingSingleUninstallApp {
                    pendingSingleUninstallApp = nil
                    Task { await store.uninstallApp(target) }
                }
            }
        } message: {
            if let target = pendingSingleUninstallApp {
                Text(singleUninstallWarningMessage(for: target))
            }
        }
    }

    // MARK: - Compact 2-Row Liquid Glass Header

    private var compactTwoRowHeader: some View {
        VStack(spacing: 10) {
            // Row 1: Title + Spring-Gliding Mode Switcher (应用列表 | 主屏布局) + Inline Summary + Grouped Glass Controls
            HStack(spacing: 12) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(L("应用", "Apps"))
                        .font(NestFont.pageTitle)
                        .foregroundStyle(NestColors.textPrimary)
                    if totalAllAppsBytes > 0 {
                        Text(L("\(store.apps.count) 个 · \(ByteFormat.gbString(totalAllAppsBytes))", "\(store.apps.count) apps · \(ByteFormat.gbString(totalAllAppsBytes))"))
                            .font(NestFont.caption)
                            .monospacedDigit()
                            .contentTransition(.numericText())
                            .foregroundStyle(NestColors.textTertiary)
                    } else {
                        HStack(spacing: 6) {
                            Text(L("\(store.apps.count) 个", "\(store.apps.count) apps"))
                                .font(NestFont.caption)
                                .monospacedDigit()
                                .foregroundStyle(NestColors.textTertiary)
                            NestStreamingWaveIndicator()
                        }
                    }
                }

                // Inline Mode Switcher mirroring Photos (`时间轴 | 时光机 | 智能去重`)
                HStack(spacing: 2) {
                    ForEach(AppSurfaceMode.allCases) { mode in
                        let active = surfaceMode == mode
                        Button {
                            withAnimation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.82)) {
                                surfaceMode = mode
                            }
                        } label: {
                            Text(mode.localizedLabel)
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
                                            .matchedGeometryEffect(id: "appSurfaceThumb", in: appSurfaceNS)
                                    }
                                }
                                .contentShape(Capsule(style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(2)
                .frame(height: NestControlHeight.sm)
                .nestLiquidGlassCapsule()

                // Inline compact Binary vs Documents breakdown (in List mode)
                if surfaceMode == .list && totalAllAppsBytes > 0 {
                    let staticFrac = Double(totalStaticBytes) / Double(max(1, totalAllAppsBytes))
                    let dynFrac = Double(totalDynamicBytes) / Double(max(1, totalAllAppsBytes))
                    let dynPct = Int((dynFrac * 100.0).rounded())

                    HStack(spacing: 8) {
                        GeometryReader { geo in
                            let w = geo.size.width
                            HStack(spacing: 1.5) {
                                RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                                    .fill(NestColors.systemSlate.opacity(0.72))
                                    .frame(width: max(3, w * CGFloat(staticFrac)))
                                RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                                    .fill(NestColors.sand)
                                    .frame(width: max(3, w * CGFloat(dynFrac)))
                            }
                        }
                        .frame(width: 64, height: 5)
                        .clipShape(Capsule())

                        Text(L("本体 \(ByteFormat.gbString(totalStaticBytes)) · 文稿 \(ByteFormat.gbString(totalDynamicBytes)) (\(dynPct)%)", "App \(ByteFormat.gbString(totalStaticBytes)) · Data \(ByteFormat.gbString(totalDynamicBytes)) (\(dynPct)%)"))
                            .font(.system(size: 11))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                            .foregroundStyle(NestColors.textTertiary)
                            .lineLimit(1)
                    }
                    .padding(.leading, 4)
                }

                Spacer(minLength: 8)

                // Optical Glass Group (`GlassEffectContainer(spacing: 10)`)
                NestGlassGroup(spacing: 10) {
                    HStack(spacing: 10) {
                        if surfaceMode == .list {
                            if showSearch || !query.isEmpty {
                                HStack(spacing: 6) {
                                    Image(systemName: "magnifyingglass")
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(NestColors.textTertiary)
                                    TextField("搜索应用 / 分类 (⌘F)", text: $query)
                                        .textFieldStyle(.plain)
                                        .focused($isSearchFocused)
                                        .font(NestFont.caption)
                                        .frame(width: 136)
                                    Button {
                                        query = ""
                                        showSearch = false
                                        isSearchFocused = false
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .font(.system(size: 11))
                                            .foregroundStyle(NestColors.textTertiary)
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.horizontal, 10)
                                .frame(height: NestControlHeight.sm)
                                .nestLiquidGlassCapsule(darkOverlay: scheme == .dark)
                            } else {
                                Button {
                                    showSearch = true
                                    DispatchQueue.main.async { isSearchFocused = true }
                                } label: {
                                    Image(systemName: "magnifyingglass")
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundStyle(NestColors.textSecondary)
                                        .frame(width: NestControlHeight.sm, height: NestControlHeight.sm)
                                        .nestLiquidGlassCircle(interactive: true)
                                }
                                .buttonStyle(.plain)
                                .help("搜索应用（⌘F）")
                            }
                        }

                        // Optional zero-server direct Apple Store check (public bundle IDs only, 24h local cache)
                        if surfaceMode == .list {
                            Button {
                                Task { await store.refreshLocalAppStoreMetadata(force: true) }
                            } label: {
                                HStack(spacing: 5) {
                                    if store.isCheckingAppStoreStatus {
                                        ProgressView().controlSize(.mini)
                                    } else {
                                        Image(systemName: "checkmark.seal")
                                            .font(.system(size: 10.5))
                                            .foregroundStyle(store.localAppStoreMeta.isEmpty ? NestColors.textSecondary : NestColors.celadon)
                                    }
                                    Text(L("核对商店", "Check Store"))
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundStyle(NestColors.textSecondary)
                                        .lineLimit(1)
                                        .fixedSize()
                                }
                                .padding(.horizontal, 10)
                                .frame(height: NestControlHeight.sm)
                                .nestLiquidGlassCapsule(interactive: !store.isCheckingAppStoreStatus)
                            }
                            .buttonStyle(.plain)
                            .fixedSize()
                            .disabled(store.isCheckingAppStoreStatus)
                            .help(L("直连苹果官方商店接口核对下架与最新版本（仅发送公开 Bundle ID，无需第三方服务器）", "Check App Store availability & latest versions directly from Apple (public bundle IDs only, zero private server)"))
                        }

                        if surfaceMode == .list {
                            Button {
                                pickAndInstallIPA()
                            } label: {
                                HStack(spacing: 4) {
                                    if store.isInstallingIPA {
                                        ProgressView().controlSize(.mini)
                                    } else {
                                        Image(systemName: "plus.app").font(.system(size: 10.5))
                                    }
                                    Text(store.isInstallingIPA ? L("安装中…", "Installing…") : L("装 IPA", "Install IPA"))
                                        .font(.system(size: 11, weight: .medium))
                                        .lineLimit(1)
                                        .fixedSize()
                                }
                                .foregroundStyle(NestColors.textSecondary)
                                .padding(.horizontal, 9)
                                .frame(height: NestControlHeight.sm)
                                .nestLiquidGlassCapsule(interactive: !store.isInstallingIPA)
                            }
                            .buttonStyle(.plain)
                            .fixedSize()
                            .disabled(store.isInstallingIPA)
                            .help("选择本地已签名的 .ipa 文件安装到 iPhone")

                            let isSyncing = store.appsScanFraction != nil
                            let justDone = store.appsSyncJustFinished
                            Button {
                                Task { await store.refreshAppsList() }
                            } label: {
                                ZStack {
                                    Image(systemName: justDone ? "checkmark" : "arrow.clockwise")
                                        .font(.system(size: 11, weight: justDone ? .bold : .medium))
                                        .foregroundStyle(justDone ? NestColors.celadon : (isSyncing ? NestColors.persimmon : NestColors.textSecondary))
                                        .contentTransition(.symbolEffect(.replace))
                                        .rotationEffect(.degrees(!reduceMotion && isSyncing ? 360 : 0))
                                        .animation(
                                            !reduceMotion && isSyncing
                                                ? .linear(duration: 1.6).repeatForever(autoreverses: false)
                                                : .default,
                                            value: isSyncing
                                        )
                                }
                                .frame(width: NestControlHeight.sm, height: NestControlHeight.sm)
                                .nestLiquidGlassCircle(interactive: true)
                                .overlay {
                                    if let frac = store.appsScanFraction {
                                        NestCircularProgressRing(progress: frac, isCompleted: false)
                                    } else if justDone {
                                        NestCircularProgressRing(progress: 1.0, isCompleted: true)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                            .help(isSyncing ? "正在实时同步应用体积" : "刷新应用列表")
                        }
                    }
                }
            }

            // Row 2: Spring-Gliding Filter Pills + Grouped Liquid Glass Category / Sort / Select-All Controls (List mode only)
            if surfaceMode == .list {
                HStack(spacing: 4) {
                ForEach(AppSubFilter.allCases) { f in
                    let active = subFilter == f
                    let cnt = countForSubFilter(f)
                    Button {
                        withAnimation(reduceMotion ? nil : .spring(response: 0.26, dampingFraction: 0.84)) {
                            subFilter = f
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(f.localizedLabel)
                                .font(active ? NestFont.captionMedium : NestFont.caption)
                                .lineLimit(1)
                                .fixedSize()
                            if cnt > 0 {
                                Text("\(cnt)")
                                    .font(.system(size: 10.5).monospacedDigit())
                                    .foregroundStyle(active ? NestColors.textSecondary : NestColors.textTertiary)
                            }
                        }
                        .foregroundStyle(active ? NestColors.textPrimary : NestColors.textTertiary)
                        .padding(.horizontal, 10)
                        .frame(height: NestControlHeight.sm)
                        .background {
                            if active {
                                Capsule(style: .continuous)
                                    .fill(NestColors.selectionFill(for: scheme))
                                    .matchedGeometryEffect(id: "appFilterThumb", in: appFilterNS)
                            }
                        }
                        .contentShape(Capsule(style: .continuous))
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                // All right-hand pills unified in native Liquid Glass `NestGlassGroup(spacing: 10)`!
                NestGlassGroup(spacing: 10) {
                    HStack(spacing: 8) {
                        if !filteredApps.isEmpty {
                            Button {
                                if isAllFilteredSelected {
                                    for a in filteredApps { store.stagedBundleIDs.remove(a.bundleID) }
                                } else {
                                    for a in filteredApps { store.stagedBundleIDs.insert(a.bundleID) }
                                }
                            } label: {
                                Text(isAllFilteredSelected ? L("取消全选", "Deselect All") : L("全选本页", "Select All"))
                                    .font(.system(size: 11, weight: .medium))
                                    .lineLimit(1)
                                    .fixedSize()
                                    .foregroundStyle(isAllFilteredSelected ? NestColors.persimmon : NestColors.textSecondary)
                                    .padding(.horizontal, 10)
                                    .frame(height: NestControlHeight.sm)
                                    .nestLiquidGlassCapsule(interactive: true)
                            }
                            .buttonStyle(.plain)
                            .fixedSize()
                        }

                        Menu {
                            ForEach(availableCategories, id: \.self) { cat in
                                Button {
                                    selectedCategory = cat
                                } label: {
                                    HStack {
                                        Text(cat)
                                        if selectedCategory == cat { Image(systemName: "checkmark") }
                                    }
                                }
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Text(selectedCategory == "全部分类" ? L("全部分类", "All Categories") : selectedCategory).font(.system(size: 11, weight: .medium))
                                Image(systemName: "chevron.down").font(.system(size: 8.5, weight: .semibold))
                            }
                            .foregroundStyle(selectedCategory == "全部分类" ? NestColors.textSecondary : NestColors.persimmon)
                        }
                        .menuStyle(.borderlessButton)
                        .menuIndicator(.hidden)
                        .fixedSize()
                        .padding(.horizontal, 10)
                        .frame(height: NestControlHeight.sm)
                        .nestLiquidGlassCapsule(interactive: true)

                        Menu {
                            ForEach(SortKey.allCases) { key in
                                Button {
                                    sortKey = key
                                } label: {
                                    HStack {
                                        Text("按\(key.rawValue)")
                                        if sortKey == key { Image(systemName: "checkmark") }
                                    }
                                }
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.up.arrow.down").font(.system(size: 9.5))
                                Text(sortKey.localizedLabel).font(.system(size: 11, weight: .medium))
                            }
                            .foregroundStyle(NestColors.textSecondary)
                        }
                        .menuStyle(.borderlessButton)
                        .menuIndicator(.hidden)
                        .fixedSize()
                        .padding(.horizontal, 10)
                        .frame(height: NestControlHeight.sm)
                        .nestLiquidGlassCapsule(interactive: true)
                    }
                }
            }
            } // end if surfaceMode == .list
        }
        .padding(.horizontal, 40)
        .padding(.top, 14)
        .padding(.bottom, 11)
    }

    // MARK: - Empty Filter State with Reset Action

    private var emptyFilterView: some View {
        VStack(spacing: 12) {
            Image(systemName: "square.stack.3d.up")
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(NestColors.textTertiary)
            Text("当前筛选下没有匹配的应用")
                .font(NestFont.rowTitle)
                .foregroundStyle(NestColors.textPrimary)
            if subFilter != .all || selectedCategory != "全部分类" || !query.isEmpty {
                Button("清空筛选条件") {
                    subFilter = .all
                    selectedCategory = "全部分类"
                    query = ""
                    showSearch = false
                }
                .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - App List Row (Isolated Per-Row Hover for 120fps Scrolling!)

    private func appRow(_ app: InstalledApp) -> some View {
        let isChecked = store.stagedBundleIDs.contains(app.bundleID)
        let isInspected = inspectedApp?.bundleID == app.bundleID
        let storeMeta = store.localAppStoreMeta[app.bundleID]
        let isDelisted = storeMeta?.delisted == true || app.appStoreDelisted
        let isStale = storeMeta?.staleOverYear == true

        return AppListRowView(
            app: app,
            udid: store.overview?.device.udid,
            client: store.client,
            isChecked: isChecked,
            isInspected: isInspected,
            hasAnyStaged: !store.stagedBundleIDs.isEmpty,
            isDelisted: isDelisted,
            isStale: isStale,
            isScanningSizes: store.appsScanFraction != nil,
            maxBytes: maxFilteredAppBytes,
            subtitle: subtitleLine(for: app),
            isVisibleOnHomeScreen: store.isAppVisibleOnHomeScreen(app.bundleID),
            onToggleCheck: { handleCheckboxClick(for: app) },
            onSelectRow: {
                if NSEvent.modifierFlags.contains(.shift) {
                    handleCheckboxClick(for: app)
                }
                store.selectedAppBundleID = app.bundleID
            },
            onFocusHomeScreen: { store.focusAppOnHomeScreen(app.bundleID) },
            onCopyBundleID: {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(app.bundleID, forType: .string)
                store.showToast(.info, "已拷贝 \(app.bundleID)")
            },
            onRequestUninstall: { pendingSingleUninstallApp = app }
        )
    }

    // MARK: - Unified Bottom 44pt Liquid Glass Batch Uninstall Bar (`separatesTint` + `NestGlassGroup`)

    private var bottomBatchUninstallBar: some View {
        NestGlassGroup(spacing: 10) {
            HStack(spacing: 14) {
                HStack(spacing: 8) {
                    if let appName = store.batchUninstallCurrentAppName {
                        NestStreamingWaveIndicator(tint: NestColors.coral)
                        Text("正在卸载「\(appName)」")
                            .font(NestFont.captionMedium)
                            .foregroundStyle(NestColors.textPrimary)
                    } else {
                        Text("已勾选 \(stagedAppsList.count) 个应用")
                            .font(NestFont.bodyMedium)
                            .monospacedDigit()
                            .foregroundStyle(NestColors.textPrimary)
                        Text("预计释放 \(ByteFormat.gbString(stagedAppsBytes))")
                            .font(NestFont.caption)
                            .monospacedDigit()
                            .foregroundStyle(NestColors.textTertiary)
                        Button("取消") {
                            store.stagedBundleIDs.removeAll()
                        }
                        .buttonStyle(.plain)
                        .font(NestFont.caption)
                        .foregroundStyle(NestColors.textTertiary)
                    }
                }

                Rectangle()
                    .fill(NestColors.hairline(for: scheme))
                    .frame(width: 0.5, height: 18)

                Button {
                    showConfirmBatchUninstall = true
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "trash").font(.system(size: 11))
                        Text("批量卸载所选")
                    }
                    .font(NestFont.captionMedium)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .frame(height: NestControlHeight.sm)
                    .background(NestColors.coral, in: Capsule(style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(isUninstalling)
            }
            .padding(.horizontal, 18)
            .frame(height: NestControlHeight.lg)
            .overlay(alignment: .bottom) {
                if let frac = store.batchUninstallFraction {
                    NestLiquidProgressHairline(progress: frac, isCompleting: false, tint: NestColors.coral)
                        .padding(.horizontal, 16)
                }
            }
            .nestLiquidGlassCapsule(darkOverlay: scheme == .dark)
            .shadow(color: .black.opacity(scheme == .dark ? 0.44 : 0.14), radius: 22, y: 10)
        }
    }

    // MARK: - Selection, Warnings & Helpers

    private func handleCheckboxClick(for app: InstalledApp) {
        if NSEvent.modifierFlags.contains(.shift),
           let anchorID = lastAnchorBundleID,
           let i1 = filteredApps.firstIndex(where: { $0.bundleID == anchorID }),
           let i2 = filteredApps.firstIndex(where: { $0.bundleID == app.bundleID }) {
            let lo = min(i1, i2)
            let hi = max(i1, i2)
            let shouldSelect = !store.stagedBundleIDs.contains(app.bundleID)
            for idx in lo...hi {
                if shouldSelect {
                    store.stagedBundleIDs.insert(filteredApps[idx].bundleID)
                } else {
                    store.stagedBundleIDs.remove(filteredApps[idx].bundleID)
                }
            }
        } else {
            store.toggleStagedApp(app.bundleID)
            lastAnchorBundleID = app.bundleID
        }
    }

    private func singleUninstallWarningMessage(for target: InstalledApp) -> String {
        var warnings: [String] = []
        let storeMeta = store.localAppStoreMeta[target.bundleID]
        let kb = LocalAppKnowledgeBase.lookup(bundleID: target.bundleID, appName: target.name)
        if storeMeta?.delisted == true || target.appStoreDelisted {
            warnings.append(L("⚠️ 高危提醒：此应用已从当前区 App Store 下架，卸载后可能无法重新下载！", "⚠️ Warning: This app appears delisted from the App Store and may not be re-downloadable!"))
        }
        if kb?.dataSafety == .localOnly || (!target.hasICloudSync && target.dynamicDiskBytes >= 1_000_000_000) {
            warnings.append(L("⚠️ 本地数据提醒：此应用数据主要保存在本机沙盒（未检测到 iCloud 容器同步），卸载将永久清除 \(ByteFormat.gbString(target.dynamicDiskBytes)) 本地文稿与记录。", "⚠️ Local Data Warning: Data is stored primarily on-device. Uninstalling will permanently erase \(ByteFormat.gbString(target.dynamicDiskBytes)) of local data."))
        }
        let base = L(
            "将从 iPhone 卸载「\(target.name)」，连带清除其 \(ByteFormat.gbString(target.dynamicDiskBytes)) 文稿与缓存（共释放 \(ByteFormat.gbString(target.totalDiskBytes))）。",
            "Uninstall \"\(target.name)\" from iPhone along with \(ByteFormat.gbString(target.dynamicDiskBytes)) of documents & cache (reclaiming \(ByteFormat.gbString(target.totalDiskBytes)))."
        )
        return warnings.isEmpty ? base : (warnings.joined(separator: "\n") + "\n\n" + base)
    }

    private var batchUninstallWarningMessage: String {
        let names = stagedAppsList.prefix(8).map(\.name).joined(separator: "、")
        let tail = stagedAppsList.count > 8 ? L(" 等 \(stagedAppsList.count) 个应用", " and \(stagedAppsList.count) apps") : ""
        let riskyNames = stagedAppsList.filter { app in
            let storeMeta = store.localAppStoreMeta[app.bundleID]
            let kb = LocalAppKnowledgeBase.lookup(bundleID: app.bundleID, appName: app.name)
            return storeMeta?.delisted == true || app.appStoreDelisted || kb?.dataSafety == .localOnly
        }.map(\.name)
        let riskPrefix = riskyNames.isEmpty
            ? ""
            : L("⚠️ 注意：包含高风险/本地数据应用（\(riskyNames.joined(separator: "、"))），请务必确认已备份！\n\n", "⚠️ Includes local-data or delisted apps (\(riskyNames.joined(separator: ", "))). Please confirm backups first!\n\n")
        return "\(riskPrefix)\(L("将从 iPhone 永久卸载：\(names)\(tail)（同时清除其本地文稿与缓存，共释放约 \(ByteFormat.gbString(stagedAppsBytes))）。", "Permanently uninstall from iPhone: \(names)\(tail) (reclaiming ~\(ByteFormat.gbString(stagedAppsBytes)))."))"
    }

    private func pickAndInstallIPA() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.prompt = "安装到 iPhone"
        if panel.runModal() == .OK, let url = panel.url {
            Task { await store.installLocalIPA(url: url) }
        }
    }

    private func subtitleLine(for app: InstalledApp) -> String {
        var parts = [app.category]
        if app.dynamicDiskBytes > 0 {
            parts.append(L("文稿 \(ByteFormat.gbString(app.dynamicDiskBytes))", "Data \(ByteFormat.gbString(app.dynamicDiskBytes))"))
        }
        if app.staticDiskBytes > 0 {
            parts.append(L("本体 \(ByteFormat.gbString(app.staticDiskBytes))", "App \(ByteFormat.gbString(app.staticDiskBytes))"))
        }
        return parts.joined(separator: " · ")
    }

    private func countForSubFilter(_ f: AppSubFilter) -> Int {
        switch f {
        case .all: return store.apps.count
        case .large: return store.apps.filter { $0.totalDiskBytes >= 1_000_000_000 }.count
        case .heavyData: return store.apps.filter { $0.dynamicDiskBytes >= 500_000_000 && $0.dynamicDiskBytes > $0.staticDiskBytes }.count
        case .fileSharing: return store.apps.filter(\.fileSharingEnabled).count
        }
    }

    private func moveInspector(delta: Int) {
        let list = filteredApps
        guard !list.isEmpty else { return }
        let idx = list.firstIndex { $0.bundleID == inspectedApp?.bundleID } ?? 0
        let next = max(0, min(list.count - 1, idx + delta))
        store.selectedAppBundleID = list[next].bundleID
    }
}

/// Isolated per-row view so hovering over 40+ apps NEVER triggers a parent `AppManagerView` redraw (120fps silky!).
private struct AppListRowView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let app: InstalledApp
    let udid: String?
    let client: NestCleanClient
    let isChecked: Bool
    let isInspected: Bool
    let hasAnyStaged: Bool
    let isDelisted: Bool
    let isStale: Bool
    let isScanningSizes: Bool
    let maxBytes: Double
    let subtitle: String
    let isVisibleOnHomeScreen: Bool
    let onToggleCheck: () -> Void
    let onSelectRow: () -> Void
    let onFocusHomeScreen: () -> Void
    let onCopyBundleID: () -> Void
    let onRequestUninstall: () -> Void

    @State private var isHovered = false

    var body: some View {
        let showCheckboxProminent = isChecked || isHovered || hasAnyStaged
        let totalFrac = CGFloat(Double(app.totalDiskBytes) / maxBytes)
        let staticFrac = CGFloat(Double(app.staticDiskBytes) / maxBytes)
        let dynFrac = CGFloat(Double(app.dynamicDiskBytes) / maxBytes)

        HStack(spacing: 12) {
            Capsule(style: .continuous)
                .fill(isInspected ? NestColors.persimmon : Color.clear)
                .frame(width: 2.5, height: 24)

            Button(action: onToggleCheck) {
                NestCheckCircle(isSelected: isChecked)
                    .frame(width: 22, height: 22)
                    .opacity(showCheckboxProminent ? 1.0 : 0.32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            DeviceAppIconView(
                bundleID: app.bundleID,
                appName: app.name,
                udid: udid,
                client: client,
                size: 34
            )

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(app.name)
                        .font(NestFont.rowTitle)
                        .foregroundStyle(NestColors.textPrimary)
                        .lineLimit(1)
                    if app.fileSharingEnabled {
                        NestGlassMicroBadge("共享文档", tint: NestColors.cobalt)
                    }
                    if isDelisted {
                        NestGlassMicroBadge("已下架", tint: NestColors.amber)
                    } else if isStale {
                        NestGlassMicroBadge("超1年未更", tint: NestColors.amber)
                    }
                    if app.isDemotedApp {
                        NestGlassMicroBadge("云端空壳", tint: NestColors.amber)
                    }
                }

                Text(subtitle)
                    .font(NestFont.caption)
                    .monospacedDigit()
                    .foregroundStyle(NestColors.textTertiary)
                    .lineLimit(1)

                if app.totalDiskBytes > 0 {
                    GeometryReader { geo in
                        let w = geo.size.width
                        ZStack(alignment: .leading) {
                            Capsule().fill(NestColors.barTrack.opacity(0.45))
                            HStack(spacing: 1) {
                                if app.staticDiskBytes > 0 {
                                    Capsule()
                                        .fill(NestColors.systemSlate.opacity(0.75))
                                        .frame(width: max(2.5, w * staticFrac))
                                }
                                if app.dynamicDiskBytes > 0 {
                                    Capsule()
                                        .fill(NestColors.sand.opacity(0.88))
                                        .frame(width: max(2.5, w * dynFrac))
                                }
                            }
                            .frame(maxWidth: max(4, w * totalFrac), alignment: .leading)
                            .animation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.86), value: app.totalDiskBytes)
                        }
                    }
                    .frame(maxWidth: 196)
                    .frame(height: 3)
                    .padding(.top, 1)
                } else if isScanningSizes {
                    NestShimmerBar(width: 112, height: 3)
                        .padding(.top, 1)
                }
            }

            Spacer()

            if app.totalDiskBytes > 0 {
                Text(ByteFormat.gbString(app.totalDiskBytes))
                    .font(NestFont.rowMetric)
                    .contentTransition(.numericText())
                    .foregroundStyle(NestColors.textPrimary)
            } else if isScanningSizes {
                NestShimmerBar(width: 48, height: 12)
            } else {
                Text("—")
                    .font(NestFont.rowMetric)
                    .foregroundStyle(NestColors.textTertiary)
            }
        }
        .padding(.leading, 8)
        .padding(.trailing, 14)
        .frame(height: 60)
        .background(
            RoundedRectangle(cornerRadius: NestGlassRadius.sm, style: .continuous)
                .fill(
                    isInspected
                        ? NestColors.selectionFill(for: scheme)
                        : (isHovered ? NestColors.hoverFill(for: scheme) : Color.clear)
                )
        )
        .contentShape(RoundedRectangle(cornerRadius: NestGlassRadius.sm, style: .continuous))
        .onTapGesture(perform: onSelectRow)
        .onHover { isHovered = $0 }
        .contextMenu {
            Button("查看详情与瘦身指引", action: onSelectRow)
            Button(isChecked ? "取消勾选卸载" : "勾选加入批量卸载", action: onToggleCheck)
            if isVisibleOnHomeScreen {
                Button("在主屏高亮定位", action: onFocusHomeScreen)
            }
            Divider()
            Button("拷贝 Bundle ID", action: onCopyBundleID)
            Divider()
            Button("卸载「\(app.name)」", role: .destructive, action: onRequestUninstall)
        }
    }
}
