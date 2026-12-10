import DesignTokens
import DeviceModels
import SwiftUI

/// Ultra-clean, de-cluttered App Manager:
/// - ZERO repeated "Uninstall" buttons on 40 rows; ZERO noisy rainbow bars
/// - Each row: [34pt Real iOS App Icon] + Name › + terse human subtitle (v8.0.80 · 数据 6.8 GB) + right-aligned GB + single checkbox
/// - Top bar: Sort ▾ | 整理主屏幕 ▾ | Compact Search
/// - Bottom settlement bar activates cleanly on multi-select for batch uninstall
public struct AppManagerView: View {
    @Environment(\.colorScheme) private var scheme
    let store: NestCleanAppStore
    let initialFilter: AppRouteFilter

    enum SortKey: String, CaseIterable {
        case total = "大小"
        case dynamicData = "数据量"
        case name = "名称"
    }

    @State private var filter: AppRouteFilter
    @State private var sortKey: SortKey = .total
    @State private var query = ""
    @State private var hoveredID: String?
    @State private var showSearch = false

    public init(store: NestCleanAppStore, initialFilter: AppRouteFilter = .all) {
        self.store = store
        self.initialFilter = initialFilter
        self._filter = State(initialValue: initialFilter)
    }

    private var totalAllAppsBytes: Int64 {
        store.apps.reduce(0) { $0 + $1.totalDiskBytes }
    }

    private var filteredApps: [InstalledApp] {
        var list = store.apps
        switch filter {
        case .all: break
        case .large: list = list.filter { $0.totalDiskBytes >= 1_000_000_000 }
        case .heavyData: list = list.filter { $0.dynamicDiskBytes >= 500_000_000 && $0.dynamicDiskBytes > $0.staticDiskBytes }
        }
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !q.isEmpty {
            list = list.filter { $0.name.lowercased().contains(q) || $0.bundleID.lowercased().contains(q) }
        }
        switch sortKey {
        case .total: list.sort { $0.totalDiskBytes > $1.totalDiskBytes }
        case .dynamicData: list.sort { $0.dynamicDiskBytes > $1.dynamicDiskBytes }
        case .name: list.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        }
        return list
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Minimal, breathable top bar
            HStack(alignment: .center, spacing: 10) {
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
                            Text("流式更新 \(prog.scanned)/\(prog.total)")
                                .font(NestFont.caption)
                                .monospacedDigit()
                                .foregroundStyle(NestColors.persimmon)
                        }
                    }
                }

                Spacer()

                // Quiet sort menu
                Menu {
                    ForEach(SortKey.allCases, id: \.self) { key in
                        Button {
                            sortKey = key
                        } label: {
                            HStack {
                                Text("按\(key.rawValue)")
                                if sortKey == key { Image(systemName: "checkmark") }
                            }
                        }
                    }
                    Divider()
                    ForEach(AppRouteFilter.allCases, id: \.self) { f in
                        Button {
                            filter = f
                        } label: {
                            HStack {
                                Text("筛选：\(f.rawValue)")
                                if filter == f { Image(systemName: "checkmark") }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(sortKey.rawValue)
                        Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
                    }
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .padding(.horizontal, 11)
                .padding(.vertical, 5.5)
                .background(NestColors.elevatedSurface(for: scheme), in: Capsule())
                .overlay(Capsule().strokeBorder(NestColors.hairline(for: scheme), lineWidth: 0.75))
                .fixedSize()

                // Quiet Home Screen menu (clean progressive disclosure)
                Menu {
                    Button("按用途放进文件夹") {
                        Task { await store.organizeHomeScreenByCategory() }
                    }
                    Button("打开主屏幕布局视图…") {
                        store.router.navigate(to: .homeScreen)
                    }
                    if let lastSnap = store.homeScreenSnapshots.first {
                        Divider()
                        Button("撤销上次主屏幕调整") {
                            Task { await store.rollbackHomeScreen(snapshotID: lastSnap.id) }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text("整理主屏幕")
                        Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
                    }
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .padding(.horizontal, 11)
                .padding(.vertical, 5.5)
                .background(NestColors.elevatedSurface(for: scheme), in: Capsule())
                .overlay(Capsule().strokeBorder(NestColors.hairline(for: scheme), lineWidth: 0.75))
                .fixedSize()

                if showSearch || !query.isEmpty {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 11.5))
                            .foregroundStyle(NestColors.textTertiary)
                        TextField("搜索应用…", text: $query)
                            .textFieldStyle(.plain)
                            .font(NestFont.caption)
                            .frame(width: 120)
                        if !query.isEmpty {
                            Button { query = "" } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 11))
                                    .foregroundStyle(NestColors.textTertiary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5.5)
                    .background(NestColors.elevatedSurface(for: scheme), in: Capsule())
                    .overlay(Capsule().strokeBorder(NestColors.hairline(for: scheme), lineWidth: 0.75))
                } else {
                    Button {
                        showSearch = true
                    } label: {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 12))
                            .foregroundStyle(NestColors.textSecondary)
                            .frame(width: 28, height: 28)
                            .background(NestColors.elevatedSurface(for: scheme), in: Circle())
                            .overlay(Circle().strokeBorder(NestColors.hairline(for: scheme), lineWidth: 0.75))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 40)
            .padding(.top, 20)
            .padding(.bottom, 14)

            NestHairlineDivider()
                .padding(.horizontal, 40)

            // Clean, noise-free App list
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(filteredApps) { app in
                        VStack(spacing: 0) {
                            appRow(app)
                            if store.selectedAppBundleID == app.bundleID {
                                sharedDocumentsDrawerRow(for: app)
                            }
                        }
                        NestHairlineDivider()
                            .padding(.horizontal, 40)
                    }
                }
                .padding(.bottom, 72)
            }
        }
        .onChange(of: initialFilter) { _, newVal in
            filter = newVal
        }
        .onKeyPress(.upArrow) { moveSelection(delta: -1); return .handled }
        .onKeyPress(.downArrow) { moveSelection(delta: 1); return .handled }
        .onKeyPress(.space) {
            if let id = store.selectedAppBundleID {
                toggleSelection(id)
                return .handled
            }
            return .ignored
        }
    }

    private var maxFilteredAppBytes: Double {
        Double(max(1, filteredApps.map(\.totalDiskBytes).max() ?? 1))
    }

    private func appRow(_ app: InstalledApp) -> some View {
        let isChecked = store.stagedBundleIDs.contains(app.bundleID)
        let isFocused = store.selectedAppBundleID == app.bundleID
        let isHovered = hoveredID == app.bundleID
        let frac = CGFloat(Double(app.totalDiskBytes) / maxFilteredAppBytes)

        return HStack(spacing: 14) {
            DeviceAppIconView(
                bundleID: app.bundleID,
                appName: app.name,
                udid: store.overview?.device.udid,
                client: store.client,
                size: 34
            )

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(app.name)
                        .font(NestFont.rowTitle)
                        .foregroundStyle(NestColors.textPrimary)
                        .lineLimit(1)
                    if app.appStoreDelisted {
                        Text("已下架")
                            .font(NestFont.caption)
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
                            Capsule().fill(NestColors.barTrack.opacity(0.6))
                            Capsule()
                                .fill(NestColors.sand.opacity(0.75))
                                .frame(width: max(3, geo.size.width * frac))
                        }
                    }
                    .frame(maxWidth: 220)
                    .frame(height: 2.5)
                    .padding(.top, 1)
                }
            }

            Spacer()

            Button {
                if store.selectedAppBundleID == app.bundleID {
                    store.selectedAppBundleID = nil
                } else {
                    store.selectedAppBundleID = app.bundleID
                    if store.appSharedFiles[app.bundleID] == nil {
                        Task { await store.loadAppSharedFiles(bundleID: app.bundleID) }
                    }
                }
            } label: {
                Text("共享文档")
                    .font(NestFont.caption)
                    .foregroundStyle(isFocused ? NestColors.persimmon : NestColors.textTertiary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(NestColors.bentoTileFill(for: scheme), in: Capsule())
            }
            .buttonStyle(.plain)
            .padding(.trailing, 8)

            Text(app.totalDiskBytes > 0 ? ByteFormat.gbString(app.totalDiskBytes) : "统计中")
                .font(NestFont.rowMetric)
                .foregroundStyle(NestColors.textPrimary)
                .padding(.trailing, 10)

            Button {
                toggleSelection(app.bundleID)
            } label: {
                NestCheckCircle(isSelected: isChecked)
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 40)
        .frame(height: 58)
        .background(
            isFocused
                ? NestColors.selectionFill(for: scheme)
                : (isHovered ? NestColors.hoverFill(for: scheme) : Color.clear)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            store.selectedAppBundleID = app.bundleID
            toggleSelection(app.bundleID)
        }
        .onHover { hovering in
            hoveredID = hovering ? app.bundleID : (hoveredID == app.bundleID ? nil : hoveredID)
        }
    }

    private func sharedDocumentsDrawerRow(for app: InstalledApp) -> some View {
        let files = store.appSharedFiles[app.bundleID]
        let isLoading = store.loadingSharedFilesBundleID == app.bundleID

        return HStack(spacing: 12) {
            if isLoading {
                ProgressView().controlSize(.mini)
                Text("正在探测 \(app.name) 是否开放文件共享目录…")
                    .font(NestFont.caption)
                    .foregroundStyle(NestColors.textTertiary)
            } else if let files, !files.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("已开放文件共享（\(files.count) 项，可在「双端清理」中直接清理）")
                        .font(NestFont.captionMedium)
                        .foregroundStyle(NestColors.cobalt)
                    ForEach(Array(files.prefix(4)), id: \.path) { entry in
                        HStack {
                            Text(entry.name)
                                .font(NestFont.caption)
                                .foregroundStyle(NestColors.textPrimary)
                                .lineLimit(1)
                            Spacer()
                            Text(ByteFormat.gbString(entry.byteSize))
                                .font(NestFont.caption)
                                .monospacedDigit()
                                .foregroundStyle(NestColors.textSecondary)
                        }
                    }
                }
            } else {
                Text("该应用未开放外部文件共享；如需释放其 \(ByteFormat.gbString(app.dynamicDiskBytes)) 文稿与缓存，请在手机应用内清理或勾选右侧从本机卸载。")
                    .font(NestFont.caption)
                    .foregroundStyle(NestColors.textTertiary)
            }
            Spacer()
        }
        .padding(.horizontal, 88)
        .padding(.vertical, 10)
        .background(NestColors.bentoTileFill(for: scheme))
    }

    private func subtitleLine(for app: InstalledApp) -> String {
        var parts = [app.version]
        if app.dynamicDiskBytes > 0 {
            parts.append("数据 \(ByteFormat.gbString(app.dynamicDiskBytes))")
        }
        if app.staticDiskBytes > 0 {
            parts.append("本体 \(ByteFormat.gbString(app.staticDiskBytes))")
        }
        return parts.joined(separator: " · ")
    }

    private func toggleSelection(_ id: String) {
        store.toggleStagedApp(id)
    }

    private func moveSelection(delta: Int) {
        let list = filteredApps
        guard !list.isEmpty else { return }
        let idx = list.firstIndex { $0.bundleID == store.selectedAppBundleID } ?? 0
        let next = (idx + delta + list.count) % list.count
        store.selectedAppBundleID = list[next].bundleID
    }
}
