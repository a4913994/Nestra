import DesignTokens
import DeviceModels
import SwiftUI

/// Clean, interactive iPhone Home Screen Studio embedded inside the unified "应用" tab (`应用列表 | 主屏布局`):
/// - Strictly aligned with Duoasa/Liquid-Glass-Design-Spec:
///   - Top preset bar & controls optically grouped in `NestGlassGroup(spacing: 10)` (`28pt` Liquid Glass capsules)
///   - Miniature iPhone page cards built on single-layer matte `NestInsetCard` (NEVER glass-on-glass)
///   - Interactive icons: tap any App icon to inspect it live in the shared 360pt `AppDetailInspectorView`
///   - Interactive folders: tap any Folder tile to open a crisp Popover with all child icons & real disk sizes
///   - Unified iOS-style Liquid Glass Dock bar centered beneath the pages (supports `highlightedHomeScreenBundleID`!)
///   - Snapshots tucked neatly inside a lightweight top-bar Popover instead of a sprawling bottom table
public struct HomeScreenWorkspaceView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var hsStrategyNS
    let store: NestCleanAppStore
    let onSelectApp: ((String) -> Void)?

    @State private var isRefreshing = false
    @State private var showSnapshotsPopover = false
    @State private var openedFolderKey: String?

    private struct StrategyOption: Identifiable {
        let id: String
        let label: String
    }

    private let strategies: [StrategyOption] = [
        StrategyOption(id: "original", label: "原始多页"),
        StrategyOption(id: "category", label: "按分类收纳"),
        StrategyOption(id: "heavy_first", label: "大户靠前"),
        StrategyOption(id: "flatten", label: "平铺展开"),
    ]

    public init(store: NestCleanAppStore, onSelectApp: ((String) -> Void)? = nil) {
        self.store = store
        self.onSelectApp = onSelectApp
    }

    private var appSizesByBundleID: [String: Int64] {
        Dictionary(uniqueKeysWithValues: store.apps.map { ($0.bundleID, $0.totalDiskBytes) })
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            compactStrategyBar
            NestHairlineDivider()

            if let layout = store.homeScreenLayout {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        // Quiet 1-line honest status line
                        HStack(spacing: 8) {
                            NestStatusGlowDot(store.activeHomeScreenMode == "original" ? NestColors.celadon : NestColors.persimmon)
                            Text(statusCaption(for: layout))
                                .font(.system(size: 11.5))
                                .monospacedDigit()
                                .foregroundStyle(NestColors.textSecondary)
                            Spacer()
                            Text("点按图标可在右侧查看体积与攻略")
                                .font(.system(size: 11))
                                .foregroundStyle(NestColors.textTertiary)
                        }
                        .padding(.horizontal, 28)

                        // Horizontal Multi-Page Visual iPhone Carousel (auto-scrolls to highlighted app!)
                        ScrollViewReader { proxy in
                            ScrollView(.horizontal, showsIndicators: true) {
                                HStack(alignment: .top, spacing: 18) {
                                    ForEach(Array(layout.pages.enumerated()), id: \.offset) { pageIdx, nodes in
                                        miniPhonePageCard(pageIndex: pageIdx, nodes: nodes)
                                            .id("hs-page-\(pageIdx)")
                                    }
                                }
                                .padding(.horizontal, 28)
                                .padding(.vertical, 4)
                            }
                            .onAppear { scrollToHighlightedIfNeeded(proxy) }
                            .onChange(of: store.highlightedHomeScreenBundleID) { _, _ in
                                scrollToHighlightedIfNeeded(proxy)
                            }
                        }

                        // Centered Unified iOS-style Liquid Glass Dock Capsule
                        unifiedGlassDockBar(layout.dock)
                            .padding(.horizontal, 28)
                            .padding(.top, 2)
                    }
                    .padding(.vertical, 18)
                }
                .nestScrollEdgeFade(top: 6, bottom: 12)
            } else {
                VStack(spacing: 10) {
                    ProgressView().controlSize(.small)
                    Text("正在从 iPhone 读取真实主屏幕多页布局…")
                        .font(NestFont.body)
                        .foregroundStyle(NestColors.textSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .task {
            if store.homeScreenLayout == nil {
                await store.refreshHomeScreenFromDevice()
            }
        }
    }

    // MARK: - Compact Liquid Glass Strategy & Snapshot Controls

    private var compactStrategyBar: some View {
        HStack(spacing: 10) {
            // 4-Mode Spring-Gliding Preview Switcher
            HStack(spacing: 2) {
                ForEach(strategies) { st in
                    let active = store.activeHomeScreenMode == st.id
                    Button {
                        withAnimation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.82)) {
                            store.activeHomeScreenMode = st.id
                        }
                        Task { await store.organizeHomeScreen(mode: st.id) }
                    } label: {
                        Text(st.label)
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
                                        .matchedGeometryEffect(id: "hsStrategyThumb", in: hsStrategyNS)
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

            Spacer(minLength: 8)

            // Right Actions Optically Grouped in `NestGlassGroup(spacing: 10)`
            NestGlassGroup(spacing: 10) {
                HStack(spacing: 8) {
                    if store.activeHomeScreenMode != "original" {
                        Button("保存方案") {
                            Task { await store.organizeHomeScreen(mode: "save_snapshot") }
                        }
                        .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                        .fixedSize()
                    }

                    Button {
                        showSnapshotsPopover.toggle()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "clock.arrow.circlepath")
                                .font(.system(size: 10.5))
                            Text("还原点")
                                .lineLimit(1)
                                .fixedSize()
                            if !store.homeScreenSnapshots.isEmpty {
                                Text("\(store.homeScreenSnapshots.count)")
                                    .font(.system(size: 10).monospacedDigit())
                                    .foregroundStyle(NestColors.textTertiary)
                            }
                        }
                    }
                    .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                    .fixedSize()
                    .popover(isPresented: $showSnapshotsPopover, arrowEdge: .bottom) {
                        snapshotsPopoverContent
                    }

                    Button {
                        isRefreshing = true
                        Task {
                            await store.refreshHomeScreenFromDevice()
                            isRefreshing = false
                        }
                    } label: {
                        HStack(spacing: 5) {
                            if isRefreshing {
                                ProgressView().controlSize(.mini)
                            } else {
                                Image(systemName: "arrow.clockwise").font(.system(size: 10.5))
                            }
                            Text("重读真机")
                                .lineLimit(1)
                                .fixedSize()
                        }
                    }
                    .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                    .fixedSize()
                    .disabled(isRefreshing)
                }
            }
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 10)
    }

    // MARK: - Miniature Visual iPhone Page Card (Single-Layer Matte `NestInsetCard`, Zero Glass-on-Glass)

    private func miniPhonePageCard(pageIndex: Int, nodes: [HomeScreenNode]) -> some View {
        let widgets = nodes.filter { $0.type == "widget" }
        let gridNodes = nodes.filter { $0.type != "widget" }

        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("第 \(pageIndex + 1) 页")
                    .font(NestFont.captionMedium)
                    .foregroundStyle(NestColors.textPrimary)
                Spacer()
                Text("\(nodes.count) 项")
                    .font(.system(size: 10.5))
                    .monospacedDigit()
                    .foregroundStyle(NestColors.textTertiary)
            }
            .padding(.horizontal, 4)

            NestInsetCard(padding: 14) {
                VStack(alignment: .leading, spacing: 11) {
                    if !widgets.isEmpty {
                        VStack(spacing: 6) {
                            ForEach(Array(widgets.enumerated()), id: \.offset) { _, w in
                                HStack(spacing: 7) {
                                    Image(systemName: "rectangle.3.group")
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(NestColors.cobalt)
                                    Text(w.displayName)
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundStyle(NestColors.textPrimary)
                                        .lineLimit(1)
                                    Spacer()
                                    Text("锁定")
                                        .font(.system(size: 9.5))
                                        .foregroundStyle(NestColors.textTertiary)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(NestColors.elevatedSurface(for: scheme), in: RoundedRectangle(cornerRadius: NestGlassRadius.sm, style: .continuous))
                            }
                        }
                    }

                    // 4-Column realistic iOS icon grid
                    LazyVGrid(
                        columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4),
                        spacing: 12
                    ) {
                        ForEach(Array(gridNodes.enumerated()), id: \.offset) { itemIdx, item in
                            if item.type == "folder" {
                                folderTile(item, key: "p\(pageIndex)-f\(itemIdx)-\(item.displayName)")
                            } else {
                                appIconTile(item)
                            }
                        }
                    }

                    Spacer(minLength: 0)
                }
                .frame(minWidth: 224, maxWidth: 224, minHeight: 312, alignment: .topLeading)
            }
        }
    }

    private func appIconTile(_ item: HomeScreenNode) -> some View {
        let bid = item.bundleID
        let isHighlighted = bid != nil && bid == store.highlightedHomeScreenBundleID
        let isSelected = bid != nil && bid == store.selectedAppBundleID
        let sizeBytes = bid.flatMap { appSizesByBundleID[$0] } ?? 0

        return Button {
            handleTapApp(bundleID: bid, displayName: item.displayName)
        } label: {
            VStack(spacing: 4) {
                if let bid {
                    DeviceAppIconView(
                        bundleID: bid,
                        appName: item.displayName,
                        udid: store.overview?.device.udid,
                        client: store.client,
                        size: 40
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: NestGlassRadius.sm, style: .continuous)
                            .strokeBorder(
                                isHighlighted ? NestColors.persimmon : (isSelected ? NestColors.persimmon.opacity(0.75) : Color.clear),
                                lineWidth: isHighlighted ? 2.5 : (isSelected ? 1.6 : 0)
                            )
                            .padding(-2)
                    )
                    .shadow(color: isHighlighted ? NestColors.persimmon.opacity(0.65) : .clear, radius: 8)
                    .scaleEffect(!reduceMotion && isHighlighted ? 1.12 : 1.0)
                    .animation(reduceMotion ? nil : .spring(response: 0.30, dampingFraction: 0.72), value: isHighlighted)
                } else {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(NestColors.elevatedSurface(for: scheme))
                        .frame(width: 40, height: 40)
                }

                Text(item.displayName)
                    .font(.system(size: 10, weight: (isHighlighted || isSelected) ? .semibold : .regular))
                    .foregroundStyle((isHighlighted || isSelected) ? NestColors.persimmon : NestColors.textSecondary)
                    .lineLimit(1)

                if sizeBytes >= 1_000_000_000 {
                    Text(ByteFormat.gbString(sizeBytes))
                        .font(.system(size: 8.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(NestColors.sand)
                        .lineLimit(1)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func folderTile(_ folder: HomeScreenNode, key: String) -> some View {
        let allChildren = folder.children ?? []
        let previewChildren = Array(allChildren.prefix(4))
        let containsHighlighted = store.highlightedHomeScreenBundleID != nil &&
            allChildren.contains(where: { $0.bundleID == store.highlightedHomeScreenBundleID })

        return Button {
            openedFolderKey = (openedFolderKey == key) ? nil : key
        } label: {
            VStack(spacing: 4) {
                LazyVGrid(columns: [GridItem(.fixed(15), spacing: 3), GridItem(.fixed(15), spacing: 3)], spacing: 3) {
                    ForEach(Array(previewChildren.enumerated()), id: \.offset) { _, ch in
                        if let bid = ch.bundleID {
                            DeviceAppIconView(
                                bundleID: bid,
                                appName: ch.displayName,
                                udid: store.overview?.device.udid,
                                client: store.client,
                                size: 15
                            )
                        } else {
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(NestColors.textTertiary.opacity(0.3))
                                .frame(width: 15, height: 15)
                        }
                    }
                }
                .frame(width: 40, height: 40)
                .background(NestColors.elevatedSurface(for: scheme), in: RoundedRectangle(cornerRadius: NestGlassRadius.sm, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: NestGlassRadius.sm, style: .continuous)
                        .strokeBorder(containsHighlighted ? NestColors.persimmon : NestColors.hairline(for: scheme), lineWidth: containsHighlighted ? 2.2 : 0.6)
                )
                .shadow(color: containsHighlighted ? NestColors.persimmon.opacity(0.55) : .clear, radius: 8)
                .scaleEffect(!reduceMotion && containsHighlighted ? 1.10 : 1.0)
                .animation(reduceMotion ? nil : .spring(response: 0.30, dampingFraction: 0.72), value: containsHighlighted)

                Text("\(folder.displayName)(\(allChildren.count))")
                    .font(.system(size: 9.5, weight: containsHighlighted ? .semibold : .regular))
                    .foregroundStyle(containsHighlighted ? NestColors.persimmon : NestColors.textSecondary)
                    .lineLimit(1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .popover(
            isPresented: Binding(
                get: { openedFolderKey == key },
                set: { if !$0 && openedFolderKey == key { openedFolderKey = nil } }
            ),
            arrowEdge: .bottom
        ) {
            folderPopoverContent(folder)
        }
    }

    private func folderPopoverContent(_ folder: HomeScreenNode) -> some View {
        let children = folder.children ?? []
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(folder.displayName)
                    .font(NestFont.rowTitle)
                    .foregroundStyle(NestColors.textPrimary)
                Spacer()
                Text("\(children.count) 个应用")
                    .font(NestFont.caption)
                    .monospacedDigit()
                    .foregroundStyle(NestColors.textTertiary)
            }
            NestInsetHairline()

            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(64), spacing: 10), count: 3), spacing: 12) {
                    ForEach(Array(children.enumerated()), id: \.offset) { _, ch in
                        Button {
                            openedFolderKey = nil
                            handleTapApp(bundleID: ch.bundleID, displayName: ch.displayName)
                        } label: {
                            VStack(spacing: 4) {
                                if let bid = ch.bundleID {
                                    DeviceAppIconView(
                                        bundleID: bid,
                                        appName: ch.displayName,
                                        udid: store.overview?.device.udid,
                                        client: store.client,
                                        size: 38
                                    )
                                }
                                Text(ch.displayName)
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(NestColors.textPrimary)
                                    .lineLimit(1)
                                if let bid = ch.bundleID, let sz = appSizesByBundleID[bid], sz > 0 {
                                    Text(ByteFormat.gbString(sz))
                                        .font(.system(size: 9.5).monospacedDigit())
                                        .foregroundStyle(NestColors.textTertiary)
                                }
                            }
                            .frame(width: 64)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 4)
            }
            .frame(maxHeight: 240)
        }
        .padding(16)
        .frame(width: 244)
    }

    // MARK: - Unified iOS-style Liquid Glass Dock Capsule

    private func unifiedGlassDockBar(_ dock: [HomeScreenNode]) -> some View {
        HStack {
            Spacer(minLength: 0)
            HStack(spacing: 18) {
                Text("Dock")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(NestColors.textTertiary)
                    .padding(.leading, 4)

                Rectangle()
                    .fill(NestColors.hairline(for: scheme))
                    .frame(width: 0.5, height: 22)

                ForEach(Array(dock.enumerated()), id: \.offset) { _, app in
                    let isHighlighted = app.bundleID != nil && app.bundleID == store.highlightedHomeScreenBundleID
                    Button {
                        handleTapApp(bundleID: app.bundleID, displayName: app.displayName)
                    } label: {
                        HStack(spacing: 8) {
                            if let bid = app.bundleID {
                                DeviceAppIconView(
                                    bundleID: bid,
                                    appName: app.displayName,
                                    udid: store.overview?.device.udid,
                                    client: store.client,
                                    size: 30
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .strokeBorder(isHighlighted ? NestColors.persimmon : Color.clear, lineWidth: 2)
                                )
                                .shadow(color: isHighlighted ? NestColors.persimmon.opacity(0.6) : .clear, radius: 6)
                            }
                            Text(app.displayName)
                                .font(.system(size: 12, weight: isHighlighted ? .semibold : .medium))
                                .foregroundStyle(isHighlighted ? NestColors.persimmon : NestColors.textPrimary)
                                .lineLimit(1)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .nestLiquidGlassCapsule(darkOverlay: scheme == .dark)
            Spacer(minLength: 0)
        }
    }

    // MARK: - Compact Snapshots Popover (replaces sprawling bottom table!)

    private var snapshotsPopoverContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("主屏还原点")
                    .font(NestFont.rowTitle)
                    .foregroundStyle(NestColors.textPrimary)
                Spacer()
                Text("共 \(store.homeScreenSnapshots.count) 个")
                    .font(NestFont.caption)
                    .foregroundStyle(NestColors.textTertiary)
            }
            NestInsetHairline()

            if store.homeScreenSnapshots.isEmpty {
                Text("暂无保存的还原点。读取真机布局后会自动锁定「原始基线」。")
                    .font(NestFont.caption)
                    .foregroundStyle(NestColors.textTertiary)
                    .padding(.vertical, 6)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(Array(store.homeScreenSnapshots.prefix(8).enumerated()), id: \.element.id) { idx, snap in
                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(snap.label)
                                            .font(NestFont.captionMedium)
                                            .foregroundStyle(NestColors.textPrimary)
                                            .lineLimit(1)
                                        if snap.id == "baseline-original" {
                                            NestGlassMicroBadge("原始基线", tint: NestColors.celadon)
                                        }
                                    }
                                    Text("\(String(snap.createdAt.prefix(19)).replacingOccurrences(of: "T", with: " ")) · \(snap.layout.pages.count) 页")
                                        .font(.system(size: 10.5))
                                        .monospacedDigit()
                                        .foregroundStyle(NestColors.textTertiary)
                                }
                                Spacer()
                                Button("还原") {
                                    showSnapshotsPopover = false
                                    Task { await store.rollbackHomeScreen(snapshotID: snap.id) }
                                }
                                .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                            }
                            .padding(.vertical, 8)
                            if idx < min(store.homeScreenSnapshots.count, 8) - 1 {
                                NestInsetHairline()
                            }
                        }
                    }
                }
                .frame(maxHeight: 260)
            }
        }
        .padding(16)
        .frame(width: 340)
    }

    // MARK: - Helpers

    private func handleTapApp(bundleID: String?, displayName: String) {
        guard let bid = bundleID else { return }
        if store.apps.contains(where: { $0.bundleID == bid }) {
            store.selectedAppBundleID = bid
            onSelectApp?(bid)
        } else {
            store.showToast(.info, "「\(displayName)」为 iOS 系统内置应用，不支持第三方卸载")
        }
    }

    private func scrollToHighlightedIfNeeded(_ proxy: ScrollViewProxy) {
        guard let target = store.highlightedHomeScreenBundleID,
              let pageIdx = store.homeScreenPageIndex(for: target) else { return }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.28)) {
            proxy.scrollTo("hs-page-\(pageIdx)", anchor: .center)
        }
    }

    private func statusCaption(for layout: HomeScreenLayout) -> String {
        let totalFolders = layout.pages.flatMap { $0 }.filter { $0.type == "folder" }.count
        let totalWidgets = layout.pages.flatMap { $0 }.filter { $0.type == "widget" }.count
        let totalApps = layout.pages.flatMap { $0 }.reduce(0) { acc, node in
            if node.type == "folder" { return acc + (node.children?.count ?? 0) }
            if node.type == "app" { return acc + 1 }
            return acc
        }
        if store.activeHomeScreenMode == "original" {
            return "真机实读基线：\(layout.pages.count) 页 · \(totalApps) 个应用 · \(totalFolders) 个文件夹 · \(totalWidgets) 个小组件（无损只读预览）"
        }
        return "推演方案预览：已整理为 \(layout.pages.count) 页 · \(totalFolders) 个文件夹（Dock 与小组件锁定不动，不修改物理手机）"
    }
}
