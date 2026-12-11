import DesignTokens
import DeviceModels
import SwiftUI

/// Pure Real-Device iPhone Home Screen View embedded inside the unified "应用" tab (`应用列表 | 主屏布局`):
/// - Zero double-tab-bar clutter: by default ALWAYS displays the authentic real iPhone multi-page Home Screen!
/// - Organization proposals (`按分类自动收纳` / `按占用大户靠前` / `平铺展开文件夹`) are explicit actions
///   triggered from the `✨ 智能整理 ⌄` Liquid Glass action menu, opening a clear bottom `44pt` Liquid Glass
///   Proposal Preview Bar (`separatesTint` + `NestGlassGroup(spacing: 10)`) with 1-click `退出预览` (`Esc`).
/// - Interactive icons (syncs shared `360pt` `AppDetailInspectorView`), clickable Folders (Popover),
///   unified iOS Liquid Glass Dock bar, and compact Snapshots Popover.
public struct HomeScreenWorkspaceView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let store: NestCleanAppStore
    let inspectedBundleID: String?
    let onSelectApp: ((String) -> Void)?

    @State private var isRefreshing = false
    @State private var showSnapshotsPopover = false
    @State private var openedFolderKey: String?

    private struct OrganizeAction: Identifiable {
        let id: String
        let title: String
        let subtitle: String
        let icon: String
    }

    private let organizeActions: [OrganizeAction] = [
        OrganizeAction(id: "category", title: "按分类自动收纳", subtitle: "按中文类别折叠文件夹，保留小组件与 Dock", icon: "folder.badge.gearshape"),
        OrganizeAction(id: "heavy_first", title: "按占用大户靠前", subtitle: "把 GB 级应用排到前页，方便日常清理", icon: "arrow.up.right.square"),
        OrganizeAction(id: "flatten", title: "平铺展开文件夹", subtitle: "拆开零散文件夹，直观查找每个应用", icon: "square.grid.3x3"),
    ]

    public init(
        store: NestCleanAppStore,
        inspectedBundleID: String? = nil,
        onSelectApp: ((String) -> Void)? = nil
    ) {
        self.store = store
        self.inspectedBundleID = inspectedBundleID
        self.onSelectApp = onSelectApp
    }

    private var isPreviewingProposal: Bool {
        store.homeScreenPreviewLayout != nil
    }

    private var displayedLayout: HomeScreenLayout? {
        store.homeScreenPreviewLayout ?? store.homeScreenLayout
    }

    private var appSizesByBundleID: [String: Int64] {
        Dictionary(uniqueKeysWithValues: store.apps.map { ($0.bundleID, $0.totalDiskBytes) })
    }

    public var body: some View {
        ZStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 0) {
                singleCleanActionBar
                NestHairlineDivider()

                if let layout = displayedLayout {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 20) {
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
                        .padding(.top, 18)
                        .padding(.bottom, isPreviewingProposal ? 92 : 24)
                    }
                    .nestScrollEdgeFade(top: 6, bottom: 14)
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

            // Explicit Floating 44pt Liquid Glass Proposal Preview Bar (ONLY shown when previewing an organize action!)
            if isPreviewingProposal {
                bottomProposalPreviewBar
                    .padding(.bottom, 20)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: isPreviewingProposal)
        .onKeyPress(.escape) {
            if isPreviewingProposal {
                store.exitHomeScreenPreview()
                return .handled
            }
            return .ignored
        }
        .task {
            if store.homeScreenLayout == nil {
                await store.refreshHomeScreenFromDevice()
            }
        }
    }

    // MARK: - Single Serene Top Bar (NO 2nd Tab Bar — Pure Real Device Status + Action Menu!)

    private var singleCleanActionBar: some View {
        HStack(spacing: 10) {
            if let layout = displayedLayout {
                HStack(spacing: 7) {
                    NestStatusGlowDot(isPreviewingProposal ? NestColors.persimmon : NestColors.celadon)
                    Text(statusHeadline(for: layout))
                        .font(.system(size: 11.5, weight: isPreviewingProposal ? .medium : .regular))
                        .monospacedDigit()
                        .foregroundStyle(isPreviewingProposal ? NestColors.textPrimary : NestColors.textSecondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            // Optically Grouped Liquid Glass Action Controls (`NestGlassGroup(spacing: 10)`)
            NestGlassGroup(spacing: 10) {
                HStack(spacing: 8) {
                    // Explicit Action Menu (`✨ 智能整理 ⌄`) — cleanly separated from real-device state!
                    Menu {
                        ForEach(organizeActions) { act in
                            Button {
                                Task { await store.previewHomeScreenOrganization(mode: act.id) }
                            } label: {
                                HStack {
                                    Label(act.title, systemImage: act.icon)
                                    if store.homeScreenPreviewMode == act.id {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                        if isPreviewingProposal {
                            Divider()
                            Button("退出方案预览，回到真机原貌") {
                                store.exitHomeScreenPreview()
                            }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "sparkles")
                                .font(.system(size: 10.5))
                                .foregroundStyle(NestColors.persimmon)
                            Text(isPreviewingProposal ? "切换方案" : "智能整理")
                                .font(.system(size: 11.5, weight: .medium))
                                .lineLimit(1)
                                .fixedSize()
                            Image(systemName: "chevron.down")
                                .font(.system(size: 8.5, weight: .semibold))
                                .foregroundStyle(NestColors.textTertiary)
                        }
                        .foregroundStyle(NestColors.textPrimary)
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .padding(.horizontal, 11)
                    .frame(height: NestControlHeight.sm)
                    .nestLiquidGlassCapsule(interactive: true)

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
                        Group {
                            if isRefreshing {
                                ProgressView().controlSize(.mini)
                            } else {
                                Image(systemName: "arrow.clockwise")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(NestColors.textSecondary)
                            }
                        }
                        .frame(width: NestControlHeight.sm, height: NestControlHeight.sm)
                        .nestLiquidGlassCircle(interactive: !isRefreshing)
                    }
                    .buttonStyle(.plain)
                    .disabled(isRefreshing)
                    .help("从 iPhone 重新读取最新真实主屏布局")
                }
            }
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 10)
    }

    // MARK: - Explicit Floating 44pt Liquid Glass Proposal Preview Bar (`separatesTint` + `NestGlassGroup`)

    private var bottomProposalPreviewBar: some View {
        let origPages = store.homeScreenLayout?.pages.count ?? 0
        let prevPages = store.homeScreenPreviewLayout?.pages.count ?? 0
        let modeName: String = {
            switch store.homeScreenPreviewMode {
            case "category": return "按分类自动收纳"
            case "heavy_first": return "按占用大户靠前"
            case "flatten": return "平铺展开文件夹"
            case "snapshot": return "历史还原点"
            default: return "整理方案"
            }
        }()

        return NestGlassGroup(spacing: 10) {
            HStack(spacing: 12) {
                HStack(spacing: 8) {
                    NestStatusGlowDot(NestColors.persimmon)
                    Text("预览「\(modeName)」")
                        .font(NestFont.captionMedium)
                        .foregroundStyle(NestColors.textPrimary)
                        .lineLimit(1)
                    if origPages > 0 && prevPages > 0 {
                        Text("\(origPages) 页 → \(prevPages) 页 · 不改写手机小组件")
                            .font(.system(size: 11))
                            .monospacedDigit()
                            .foregroundStyle(NestColors.textTertiary)
                            .lineLimit(1)
                    }
                }

                Rectangle()
                    .fill(NestColors.hairline(for: scheme))
                    .frame(width: 0.5, height: 18)

                if store.homeScreenPreviewMode != "snapshot" {
                    Button("保存方案") {
                        Task { await store.saveCurrentHomeScreenPreview() }
                    }
                    .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                    .fixedSize()
                }

                Button("退出预览") {
                    store.exitHomeScreenPreview()
                }
                .buttonStyle(NestPrimaryButtonStyle(compact: true))
                .fixedSize()
            }
            .padding(.horizontal, 16)
            .frame(height: NestControlHeight.lg)
            .nestLiquidGlassCapsule(darkOverlay: scheme == .dark)
            .shadow(color: .black.opacity(scheme == .dark ? 0.44 : 0.14), radius: 22, y: 10)
        }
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

            NestInsetCard(
                padding: 14,
                accentStroke: isPreviewingProposal ? NestColors.persimmon.opacity(0.28) : nil
            ) {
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
        let isSelected = bid != nil && bid == inspectedBundleID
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

    // MARK: - Compact Snapshots Popover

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
                Text("暂无保存的方案。读取真机布局后会自动锁定「真机原始基线」。")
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
                                            NestGlassMicroBadge("真机基线", tint: NestColors.celadon)
                                        }
                                    }
                                    Text("\(String(snap.createdAt.prefix(19)).replacingOccurrences(of: "T", with: " ")) · \(snap.layout.pages.count) 页")
                                        .font(.system(size: 10.5))
                                        .monospacedDigit()
                                        .foregroundStyle(NestColors.textTertiary)
                                }
                                Spacer()
                                Button(snap.id == "baseline-original" ? "回真机" : "预览") {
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

    private func statusHeadline(for layout: HomeScreenLayout) -> String {
        let totalFolders = layout.pages.flatMap { $0 }.filter { $0.type == "folder" }.count
        let totalWidgets = layout.pages.flatMap { $0 }.filter { $0.type == "widget" }.count
        let totalApps = layout.pages.flatMap { $0 }.reduce(0) { acc, node in
            if node.type == "folder" { return acc + (node.children?.count ?? 0) }
            if node.type == "app" { return acc + 1 }
            return acc
        }
        if isPreviewingProposal {
            return "方案预览：\(layout.pages.count) 页 · \(totalApps) 个应用 · \(totalFolders) 个文件夹 · 点按图标可查看体积"
        }
        return "真机当前主屏：\(layout.pages.count) 页 · \(totalApps) 个应用 · \(totalFolders) 个文件夹 · \(totalWidgets) 个小组件"
    }
}
