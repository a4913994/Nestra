import DesignTokens
import DeviceModels
import SwiftUI

/// Flagship Dedicated "主屏" Top-Level Tab (⌘4) — Visual Multi-Page iPhone Home Screen Studio.
/// - Preserves real springboardservices baseline permanently so users can ALWAYS revert 1-click to original multi-page layout
/// - Renders realistic miniature iPhone page cards side-by-side (4-column real HD App icons + 2×2 folder previews + widget blocks + Dock)
/// - Non-destructive multi-strategy organizer: 原始多页 · 按分类收纳 · 大户靠前 · 平铺展开 + Rollback Timeline
public struct HomeScreenWorkspaceView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var hsStrategyNS
    let store: NestCleanAppStore
    @State private var isRefreshing = false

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

    public init(store: NestCleanAppStore) {
        self.store = store
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerToolbar
            NestHairlineDivider()

            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    if let layout = store.homeScreenLayout {
                        summaryMetricsBar(layout)

                        // Horizontal Multi-Page Visual iPhone Page Carousel (auto-scrolls to highlighted app!)
                        ScrollViewReader { proxy in
                            ScrollView(.horizontal, showsIndicators: true) {
                                HStack(alignment: .top, spacing: 18) {
                                    ForEach(Array(layout.pages.enumerated()), id: \.offset) { pageIdx, nodes in
                                        miniPhonePageCard(pageIndex: pageIdx, nodes: nodes)
                                            .id("hs-page-\(pageIdx)")
                                    }
                                }
                                .padding(.vertical, 4)
                            }
                            .onAppear {
                                if let target = store.highlightedHomeScreenBundleID,
                                   let pageIdx = store.homeScreenPageIndex(for: target) {
                                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.28)) {
                                        proxy.scrollTo("hs-page-\(pageIdx)", anchor: .center)
                                    }
                                }
                            }
                            .onChange(of: store.highlightedHomeScreenBundleID) { _, newVal in
                                if let target = newVal,
                                   let pageIdx = store.homeScreenPageIndex(for: target) {
                                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.28)) {
                                        proxy.scrollTo("hs-page-\(pageIdx)", anchor: .center)
                                    }
                                }
                            }
                        }

                        // Dedicated Persistent Dock Preview Bar
                        dockStripSection(layout.dock)
                    } else {
                        VStack(spacing: 10) {
                            ProgressView().controlSize(.small)
                            Text("正在从 iPhone 读取真实主屏幕多页布局…")
                                .font(NestFont.body)
                                .foregroundStyle(NestColors.textSecondary)
                        }
                        .frame(maxWidth: .infinity, minHeight: 260)
                    }

                    if !store.homeScreenSnapshots.isEmpty {
                        NestHairlineDivider()
                        snapshotsSection
                    }
                }
                .padding(.horizontal, 40)
                .padding(.vertical, 20)
            }
        }
        .task {
            if store.homeScreenLayout == nil {
                await store.refreshHomeScreenFromDevice()
            }
        }
    }

    // MARK: - Header & Non-Destructive Strategy Bar

    private var headerToolbar: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("主屏整理")
                        .font(NestFont.pageTitle)
                        .foregroundStyle(NestColors.textPrimary)
                    if let layout = store.homeScreenLayout {
                        Text("\(layout.pages.count) 页 · Dock \(layout.dock.count) 个固定图标")
                            .font(NestFont.caption)
                            .monospacedDigit()
                            .foregroundStyle(NestColors.textTertiary)
                    }
                }
                Text("切换下方方案实时预览重排效果，底部 Dock 与桌面小组件始终保持原位，随时一键恢复手机原始多页布局。")
                    .font(NestFont.caption)
                    .foregroundStyle(NestColors.textTertiary)
            }

            Spacer()

            // Strategy segmented bar with spring sliding thumb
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
                            .foregroundStyle(active ? NestColors.textPrimary : NestColors.textSecondary)
                            .padding(.horizontal, 11)
                            .frame(height: NestControlHeight.sm - 4)
                            .background {
                                if active {
                                    Capsule(style: .continuous)
                                        .fill(NestColors.elevatedSurface(for: scheme))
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
            .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.82), value: store.activeHomeScreenMode)

            if store.activeHomeScreenMode != "original" {
                Button("恢复原始布局") {
                    Task { await store.restoreOriginalHomeScreen() }
                }
                .buttonStyle(NestPrimaryButtonStyle(compact: true))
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
                        Image(systemName: "arrow.clockwise").font(.system(size: 11))
                    }
                    Text("从手机重读")
                }
            }
            .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
            .disabled(isRefreshing)
        }
        .padding(.horizontal, 40)
        .padding(.vertical, 16)
    }

    private func summaryMetricsBar(_ layout: HomeScreenLayout) -> some View {
        let totalFolders = layout.pages.flatMap { $0 }.filter { $0.type == "folder" }.count
        let totalWidgets = layout.pages.flatMap { $0 }.filter { $0.type == "widget" }.count
        let totalApps = layout.pages.flatMap { $0 }.reduce(0) { acc, node in
            if node.type == "folder" { return acc + (node.children?.count ?? 0) }
            if node.type == "app" { return acc + 1 }
            return acc
        }

        return HStack(spacing: 14) {
            Circle()
                .fill(store.activeHomeScreenMode == "original" ? NestColors.celadon : NestColors.persimmon)
                .frame(width: 7, height: 7)
            Text(store.activeHomeScreenMode == "original"
                 ? "当前展示：手机原始主屏幕基线（共 \(layout.pages.count) 页 · \(totalApps) 个应用 · \(totalFolders) 个文件夹 · \(totalWidgets) 个小组件）"
                 : "当前展示：方案预览（已缩减至 \(layout.pages.count) 页 · \(totalFolders) 个文件夹 · 所有小组件与 Dock 保持不动 · 点击右上角可随时恢复原始多页）")
                .font(NestFont.caption)
                .monospacedDigit()
                .foregroundStyle(NestColors.textSecondary)
            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(NestColors.bentoTileFill(for: scheme), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    // MARK: - Miniature Visual iPhone Page Card (4-Column Real HD Icons + Folder 2×2 Previews + Widgets)

    private func miniPhonePageCard(pageIndex: Int, nodes: [HomeScreenNode]) -> some View {
        let widgets = nodes.filter { $0.type == "widget" }
        let gridNodes = nodes.filter { $0.type != "widget" }

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("第 \(pageIndex + 1) 页")
                    .font(NestFont.rowTitle)
                    .foregroundStyle(NestColors.textPrimary)
                Spacer()
                Text("\(nodes.count) 项")
                    .font(NestFont.caption)
                    .monospacedDigit()
                    .foregroundStyle(NestColors.textTertiary)
            }

            VStack(alignment: .leading, spacing: 10) {
                // Preserved widgets strip at top of page
                if !widgets.isEmpty {
                    VStack(spacing: 6) {
                        ForEach(Array(widgets.enumerated()), id: \.offset) { _, w in
                            HStack(spacing: 8) {
                                Image(systemName: "rectangle.3.group")
                                    .font(.system(size: 11))
                                    .foregroundStyle(NestColors.cobalt)
                                Text(w.displayName)
                                    .font(NestFont.captionMedium)
                                    .foregroundStyle(NestColors.textPrimary)
                                    .lineLimit(1)
                                Spacer()
                                Text("锁定")
                                    .font(.system(size: 9.5))
                                    .foregroundStyle(NestColors.textTertiary)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(NestColors.elevatedSurface(for: scheme), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                    }
                }

                // 4-Column realistic iOS icon grid
                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4),
                    spacing: 11
                ) {
                    ForEach(Array(gridNodes.enumerated()), id: \.offset) { _, item in
                        if item.type == "folder" {
                            folderTile(item)
                        } else {
                            appIconTile(item)
                        }
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(14)
            .frame(minWidth: 256, maxWidth: 256, minHeight: 332, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(NestColors.bentoTileFill(for: scheme))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(NestColors.hairline(for: scheme), lineWidth: 0.8)
            )
        }
    }

    private func appIconTile(_ item: HomeScreenNode) -> some View {
        let isHighlighted = item.bundleID != nil && item.bundleID == store.highlightedHomeScreenBundleID
        return VStack(spacing: 4) {
            if let bid = item.bundleID {
                DeviceAppIconView(
                    bundleID: bid,
                    appName: item.displayName,
                    udid: store.overview?.device.udid,
                    client: store.client,
                    size: 40
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(NestColors.persimmon, lineWidth: isHighlighted ? 2.5 : 0)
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
                .font(.system(size: 10, weight: isHighlighted ? .semibold : .regular))
                .foregroundStyle(isHighlighted ? NestColors.persimmon : NestColors.textSecondary)
                .lineLimit(1)
        }
    }

    private func folderTile(_ folder: HomeScreenNode) -> some View {
        let children = Array((folder.children ?? []).prefix(4))
        let containsHighlighted = store.highlightedHomeScreenBundleID != nil &&
            (folder.children?.contains(where: { $0.bundleID == store.highlightedHomeScreenBundleID }) == true)
        return VStack(spacing: 4) {
            LazyVGrid(columns: [GridItem(.fixed(15), spacing: 3), GridItem(.fixed(15), spacing: 3)], spacing: 3) {
                ForEach(Array(children.enumerated()), id: \.offset) { _, ch in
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
            .background(NestColors.elevatedSurface(for: scheme), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(containsHighlighted ? NestColors.persimmon : NestColors.hairline(for: scheme), lineWidth: containsHighlighted ? 2.2 : 0.6)
            )
            .shadow(color: containsHighlighted ? NestColors.persimmon.opacity(0.55) : .clear, radius: 8)
            .scaleEffect(!reduceMotion && containsHighlighted ? 1.10 : 1.0)
            .animation(reduceMotion ? nil : .spring(response: 0.30, dampingFraction: 0.72), value: containsHighlighted)

            Text("\(folder.displayName)(\(folder.children?.count ?? 0))")
                .font(.system(size: 9.5, weight: containsHighlighted ? .semibold : .regular))
                .foregroundStyle(containsHighlighted ? NestColors.persimmon : NestColors.textSecondary)
                .lineLimit(1)
        }
    }

    // MARK: - Persistent Dock Bar

    private func dockStripSection(_ dock: [HomeScreenNode]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("底部固定 Dock（整理时始终保持原位不动）")
                .font(NestFont.captionMedium)
                .foregroundStyle(NestColors.textTertiary)

            HStack(spacing: 14) {
                ForEach(Array(dock.enumerated()), id: \.offset) { _, app in
                    HStack(spacing: 9) {
                        if let bid = app.bundleID {
                            DeviceAppIconView(
                                bundleID: bid,
                                appName: app.displayName,
                                udid: store.overview?.device.udid,
                                client: store.client,
                                size: 28
                            )
                        }
                        Text(app.displayName)
                            .font(NestFont.body)
                            .foregroundStyle(NestColors.textPrimary)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(NestColors.elevatedSurface(for: scheme), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(NestColors.hairline(for: scheme), lineWidth: 0.75)
                    )
                }
                Spacer()
            }
        }
    }

    // MARK: - Snapshot Rollback Timeline

    private var snapshotsSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("还原点时间线")
                .font(NestFont.rowTitle)
                .foregroundStyle(NestColors.textPrimary)
                .padding(.bottom, 10)
            NestHairlineDivider()
            ForEach(store.homeScreenSnapshots) { snap in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 7) {
                            Text(snap.label)
                                .font(NestFont.bodyMedium)
                                .foregroundStyle(NestColors.textPrimary)
                            if snap.id == "baseline-original" {
                                Text("原始基线")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(NestColors.celadon)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 1.5)
                                    .background(NestColors.celadon.opacity(0.14), in: Capsule())
                            }
                        }
                        Text("\(String(snap.createdAt.prefix(19)).replacingOccurrences(of: "T", with: " ")) · 共 \(snap.layout.pages.count) 页")
                            .font(NestFont.caption)
                            .monospacedDigit()
                            .foregroundStyle(NestColors.textTertiary)
                    }
                    Spacer()
                    Button("还原此布局") {
                        Task { await store.rollbackHomeScreen(snapshotID: snap.id) }
                    }
                    .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                }
                .frame(height: 52)
                NestHairlineDivider()
            }
        }
    }
}
