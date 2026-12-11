import AppKit
import DesignTokens
import DeviceModels
import SwiftUI

/// Flagship Master-Detail App Manager (aligned with Photos' 40pt/28pt Liquid Glass & spring-gliding design system):
/// - Top bar: spring-gliding filter pills (全部 · 大户 · 缓存偏重 · 可管文档) + Category + Sort + Search + Refresh
/// - Compact Binary vs Documents & Data proportional breakdown ribbon
/// - Master-Detail Split: Left crisp scannable app list (click row inspects; click checkbox or Space stages for batch uninstall!) + Right 340pt AppDetailInspectorView
/// - Unified Bottom 44pt Liquid Glass Batch Uninstall Floating Bar with full confirmation list
public struct AppManagerView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var appFilterNS
    let store: NestCleanAppStore
    let initialFilter: AppRouteFilter

    private enum AppSubFilter: String, CaseIterable, Identifiable {
        case all = "全部"
        case large = "大户 (>1GB)"
        case heavyData = "缓存偏重"
        case fileSharing = "可管文档"
        var id: String { rawValue }
    }

    private enum SortKey: String, CaseIterable, Identifiable {
        case total = "总占用"
        case dynamicData = "文稿缓存"
        case name = "名称"
        var id: String { rawValue }
    }

    @State private var subFilter: AppSubFilter = .all
    @State private var selectedCategory: String = "全部分类"
    @State private var sortKey: SortKey = .total
    @State private var query = ""
    @State private var showSearch = false
    @State private var hoveredID: String?
    @State private var showConfirmBatchUninstall = false
    @State private var pendingSingleUninstallApp: InstalledApp?
    @State private var isUninstalling = false

    public init(store: NestCleanAppStore, initialFilter: AppRouteFilter = .all) {
        self.store = store
        self.initialFilter = initialFilter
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

    public var body: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                topToolbarAndRibbon
                NestHairlineDivider()

                // Master-Detail Split View
                HStack(spacing: 0) {
                    // Left: Clean Scannable App List
                    if filteredApps.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: "square.stack.3d.up")
                                .font(.system(size: 28, weight: .light))
                                .foregroundStyle(NestColors.textTertiary)
                            Text("当前筛选下没有匹配的应用")
                                .font(NestFont.rowTitle)
                                .foregroundStyle(NestColors.textPrimary)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        ScrollView {
                            LazyVStack(spacing: 0) {
                                ForEach(filteredApps) { app in
                                    appRow(app)
                                    NestHairlineDivider()
                                        .padding(.leading, 40)
                                        .padding(.trailing, 20)
                                }
                            }
                            .padding(.bottom, 88)
                        }
                        .frame(maxWidth: .infinity)
                    }

                    // Right: 340pt Deep App Inspector
                    if let current = inspectedApp {
                        NestHairlineDivider(vertical: true)
                        AppDetailInspectorView(app: current, store: store) { target in
                            pendingSingleUninstallApp = target
                        }
                        .frame(width: 348)
                    }
                }
            }

            // Unified Bottom 44pt Liquid Glass Batch Uninstall Bar
            if !stagedAppsList.isEmpty {
                bottomBatchUninstallBar
                    .padding(.bottom, 20)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: stagedAppsList.isEmpty)
        .onAppear {
            if store.selectedAppBundleID == nil {
                store.selectedAppBundleID = filteredApps.first?.bundleID
            }
            if !store.cloudServerURL.isEmpty {
                Task { await store.enrichAppsFromCloudServer() }
            }
        }
        .onChange(of: initialFilter) { _, newVal in
            switch newVal {
            case .all: subFilter = .all
            case .large: subFilter = .large
            case .heavyData: subFilter = .heavyData
            }
        }
        .onKeyPress(.upArrow) { moveInspector(delta: -1); return .handled }
        .onKeyPress(.downArrow) { moveInspector(delta: 1); return .handled }
        .onKeyPress(.space) {
            if let cur = inspectedApp {
                store.toggleStagedApp(cur.bundleID)
                return .handled
            }
            return .ignored
        }
        .onKeyPress(.escape) {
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
            let names = stagedAppsList.prefix(8).map(\.name).joined(separator: "、")
            let tail = stagedAppsList.count > 8 ? " 等 \(stagedAppsList.count) 个应用" : ""
            Text("将从 iPhone 永久卸载：\(names)\(tail)（同时清除其本地文稿与缓存，共释放约 \(ByteFormat.gbString(stagedAppsBytes))）。请确认重要数据已备份或同步云端。")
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
                Text("将从 iPhone 卸载「\(target.name)」，连带清除其 \(ByteFormat.gbString(target.dynamicDiskBytes)) 文稿与缓存（共释放 \(ByteFormat.gbString(target.totalDiskBytes))）。")
            }
        }
    }

    // MARK: - Top Toolbar + Binary vs Data Storage Breakdown Ribbon

    private var topToolbarAndRibbon: some View {
        VStack(spacing: 11) {
            // Row 1: Title + Live Streaming Status + Search & Refresh
            HStack(spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("应用")
                        .font(NestFont.pageTitle)
                        .foregroundStyle(NestColors.textPrimary)
                    Text(totalAllAppsBytes > 0 ? "\(store.apps.count) 个 · 共 \(ByteFormat.gbString(totalAllAppsBytes))" : "\(store.apps.count) 个 · 正在统计体积…")
                        .font(NestFont.caption)
                        .monospacedDigit()
                        .foregroundStyle(NestColors.textTertiary)

                    if let prog = store.appsScanProgress {
                        HStack(spacing: 5) {
                            ProgressView().controlSize(.mini)
                            Text("实时核对 \(prog.scanned)/\(prog.total)")
                                .font(NestFont.caption)
                                .monospacedDigit()
                                .foregroundStyle(NestColors.persimmon)
                        }
                    }
                }

                Spacer()

                NestGlassGroup(spacing: 8) {
                    HStack(spacing: 8) {
                        if showSearch || !query.isEmpty {
                            HStack(spacing: 5) {
                                Image(systemName: "magnifyingglass")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(NestColors.textTertiary)
                                TextField("搜索应用 / 分类…", text: $query)
                                    .textFieldStyle(.plain)
                                    .font(NestFont.caption)
                                    .frame(width: 120)
                                Button {
                                    query = ""
                                    showSearch = false
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(NestColors.textTertiary)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 10)
                            .frame(height: NestControlHeight.sm)
                            .nestLiquidGlassCapsule()
                        } else {
                            Button { showSearch = true } label: {
                                Image(systemName: "magnifyingglass")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(NestColors.textSecondary)
                                    .frame(width: NestControlHeight.sm, height: NestControlHeight.sm)
                                    .nestLiquidGlassCircle(interactive: true)
                            }
                            .buttonStyle(.plain)
                            .help("搜索应用")
                        }

                        Button {
                            store.showLicenseModal = true
                        } label: {
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(store.isProLicenseActive ? NestColors.celadon : (store.cloudServerURL.isEmpty ? NestColors.textTertiary.opacity(0.5) : NestColors.cobalt))
                                    .frame(width: 6, height: 6)
                                Text(store.isProLicenseActive ? "Pro" : "云端攻略")
                                    .font(NestFont.caption)
                                    .foregroundStyle(NestColors.textSecondary)
                            }
                            .padding(.horizontal, 10)
                            .frame(height: NestControlHeight.sm)
                            .nestLiquidGlassCapsule(interactive: true)
                        }
                        .buttonStyle(.plain)
                        .help("配置远程 nestclean-server 获取下架预警、热更新清理攻略与 Pro 授权")

                        Button {
                            Task { await store.refreshAppsList() }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(NestColors.textSecondary)
                                .frame(width: NestControlHeight.sm, height: NestControlHeight.sm)
                                .nestLiquidGlassCircle(interactive: true)
                        }
                        .buttonStyle(.plain)
                        .help("刷新应用列表")
                    }
                }
            }

            // Row 2: Spring-Gliding Filter Pills + Category & Sort Menus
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
                            Text(f.rawValue)
                                .font(active ? NestFont.captionMedium : NestFont.caption)
                            if cnt > 0 {
                                Text("\(cnt)")
                                    .font(.system(size: 10.5).monospacedDigit())
                                    .foregroundStyle(NestColors.textTertiary)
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
                        Text(selectedCategory).font(NestFont.caption)
                        Image(systemName: "chevron.down").font(.system(size: 8.5, weight: .semibold))
                    }
                    .foregroundStyle(selectedCategory == "全部分类" ? NestColors.textSecondary : NestColors.persimmon)
                    .padding(.horizontal, 10)
                    .frame(height: NestControlHeight.sm)
                    .background(NestColors.bentoTileFill(for: scheme), in: Capsule(style: .continuous))
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()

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
                        Text(sortKey.rawValue).font(NestFont.caption)
                    }
                    .foregroundStyle(NestColors.textSecondary)
                    .padding(.horizontal, 10)
                    .frame(height: NestControlHeight.sm)
                    .background(NestColors.bentoTileFill(for: scheme), in: Capsule(style: .continuous))
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
            }

            // Row 3: Compact Binary vs Documents & Data Storage Breakdown Micro-Ribbon
            if totalAllAppsBytes > 0 {
                let staticFrac = Double(totalStaticBytes) / Double(max(1, totalAllAppsBytes))
                let dynFrac = Double(totalDynamicBytes) / Double(max(1, totalAllAppsBytes))
                let dynPct = Int((dynFrac * 100.0).rounded())

                HStack(spacing: 14) {
                    GeometryReader { geo in
                        let w = geo.size.width
                        HStack(spacing: 2) {
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(NestColors.systemSlate.opacity(0.7))
                                .frame(width: max(4, w * CGFloat(staticFrac)))
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(NestColors.sand)
                                .frame(width: max(4, w * CGFloat(dynFrac)))
                        }
                    }
                    .frame(width: 180, height: 6)
                    .clipShape(Capsule())

                    HStack(spacing: 14) {
                        miniLegendDot(NestColors.systemSlate.opacity(0.7), "程序本体 \(ByteFormat.gbString(totalStaticBytes))")
                        miniLegendDot(NestColors.sand, "文稿与缓存 \(ByteFormat.gbString(totalDynamicBytes))（占 \(dynPct)%）")
                    }
                    Spacer()
                }
            }
        }
        .padding(.horizontal, 40)
        .padding(.top, 14)
        .padding(.bottom, 12)
    }

    private func miniLegendDot(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(text)
                .font(NestFont.caption)
                .monospacedDigit()
                .foregroundStyle(NestColors.textTertiary)
        }
    }

    // MARK: - App List Row (Click row inspects; Click checkbox stages for uninstall!)

    private func appRow(_ app: InstalledApp) -> some View {
        let isChecked = store.stagedBundleIDs.contains(app.bundleID)
        let isInspected = inspectedApp?.bundleID == app.bundleID
        let isHovered = hoveredID == app.bundleID
        let frac = CGFloat(Double(app.totalDiskBytes) / maxFilteredAppBytes)

        return HStack(spacing: 12) {
            // Left: Explicit uninstall checkbox (never triggered accidentally by inspecting!)
            Button {
                store.toggleStagedApp(app.bundleID)
            } label: {
                NestCheckCircle(isSelected: isChecked)
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            DeviceAppIconView(
                bundleID: app.bundleID,
                appName: app.name,
                udid: store.overview?.device.udid,
                client: store.client,
                size: 34
            )

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(app.name)
                        .font(NestFont.rowTitle)
                        .foregroundStyle(NestColors.textPrimary)
                        .lineLimit(1)
                    if app.fileSharingEnabled {
                        Text("共享文档")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(NestColors.cobalt)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(NestColors.cobalt.opacity(0.11), in: Capsule())
                    }
                    if store.cloudAppMetadata[app.bundleID]?.store?.delisted == true || app.appStoreDelisted {
                        Text("已下架")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(NestColors.amber)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(NestColors.amber.opacity(0.15), in: Capsule())
                    } else if let latest = store.cloudAppMetadata[app.bundleID]?.store?.latestVersion,
                              !latest.isEmpty, !app.version.isEmpty, latest != app.version {
                        Text("可升级")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(NestColors.celadon)
                    }
                    if app.isDemotedApp {
                        Text("云端空壳")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(NestColors.amber)
                    }
                }
                Text(subtitleLine(for: app))
                    .font(NestFont.caption)
                    .monospacedDigit()
                    .foregroundStyle(NestColors.textTertiary)
                    .lineLimit(1)

                if app.totalDiskBytes > 0 {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(NestColors.barTrack.opacity(0.55))
                            Capsule()
                                .fill(NestColors.sand.opacity(0.78))
                                .frame(width: max(3, geo.size.width * frac))
                        }
                    }
                    .frame(maxWidth: 190)
                    .frame(height: 2.5)
                    .padding(.top, 1)
                }
            }

            Spacer()

            Text(app.totalDiskBytes > 0 ? ByteFormat.gbString(app.totalDiskBytes) : "统计中")
                .font(NestFont.rowMetric)
                .foregroundStyle(NestColors.textPrimary)
        }
        .padding(.leading, 40)
        .padding(.trailing, 20)
        .frame(height: 60)
        .background(
            isInspected
                ? NestColors.selectionFill(for: scheme)
                : (isHovered ? NestColors.hoverFill(for: scheme) : Color.clear)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            store.selectedAppBundleID = app.bundleID
        }
        .onHover { hovering in
            hoveredID = hovering ? app.bundleID : (hoveredID == app.bundleID ? nil : hoveredID)
        }
        .contextMenu {
            Button("查看详情与瘦身指引") {
                store.selectedAppBundleID = app.bundleID
            }
            Button(isChecked ? "取消勾选卸载" : "勾选加入批量卸载") {
                store.toggleStagedApp(app.bundleID)
            }
            Divider()
            Button("拷贝 Bundle ID") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(app.bundleID, forType: .string)
            }
            Divider()
            Button("卸载「\(app.name)」", role: .destructive) {
                pendingSingleUninstallApp = app
            }
        }
    }

    // MARK: - Unified Bottom 44pt Liquid Glass Batch Uninstall Bar

    private var bottomBatchUninstallBar: some View {
        NestGlassGroup(spacing: 10) {
            HStack(spacing: 14) {
                HStack(spacing: 8) {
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

                Rectangle()
                    .fill(NestColors.hairline(for: scheme))
                    .frame(width: 0.5, height: 18)

                if isUninstalling {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.mini)
                        Text("正在卸载…").font(NestFont.captionMedium).foregroundStyle(NestColors.textSecondary)
                    }
                } else {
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
                }
            }
            .padding(.horizontal, 18)
            .frame(height: NestControlHeight.lg)
            .nestLiquidGlassCapsule()
            .shadow(color: .black.opacity(scheme == .dark ? 0.42 : 0.14), radius: 22, y: 10)
        }
    }

    private func subtitleLine(for app: InstalledApp) -> String {
        var parts = [app.category]
        if app.dynamicDiskBytes > 0 {
            parts.append("文稿 \(ByteFormat.gbString(app.dynamicDiskBytes))")
        }
        if app.staticDiskBytes > 0 {
            parts.append("本体 \(ByteFormat.gbString(app.staticDiskBytes))")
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
