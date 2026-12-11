import AppKit
import DesignTokens
import DeviceModels
import SwiftUI

/// Direct-Manipulation 100% Full-Width iPhone Home Screen Studio:
/// - Zero intrusive side inspector pop-ins when clicking/arranging icons!
/// - Native macOS Drag & Drop (`.draggable` / `.dropDestination`):
///   - Drag App onto another App → merges into a brand-new Folder & opens inline rename Popover!
///   - Drag App onto an existing Folder → moves inside that Folder!
///   - Drag App onto any Page Card → moves across pages!
///   - Drag App onto trailing `+ 新建一页` card → creates a new page with that App!
///   - Drag App onto the bottom Liquid Glass Dock → pins into Dock (4-icon guard)!
/// - `+ 新建文件夹` top-bar button + `⌘+Click` multi-select to pack scattered apps into a new Folder in 1 click!
/// - Interactive Folder Popover: inline rename, extract app, dissolve folder, drag apps out!
/// - Built-in `⌘Z` multi-step Undo + custom layout snapshot persistence (`save_custom`).
public struct HomeScreenWorkspaceView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let store: NestraAppStore
    let onInspectInList: ((String) -> Void)?

    @State private var isRefreshing = false
    @State private var showSnapshotsPopover = false
    @State private var openedFolderTarget: FolderIdentity?
    @State private var editingFolderName = ""
    @State private var selectedBundleIDs: Set<String> = []
    @State private var tooltipBundleID: String?
    @State private var showCreateFolderPopover = false
    @State private var newFolderNameInput = ""
    @State private var showSaveSchemePopover = false
    @State private var saveSchemeNameInput = ""
    @State private var isSavingScheme = false
    @State private var pendingApplyLayout: HomeScreenLayout?
    @State private var pendingApplyTitle = ""

    // Drop target visual feedback states
    @State private var dropTargetedPage: Int?
    @State private var dropTargetedNewPage = false
    @State private var dropTargetedDock = false
    @State private var dropTargetedAppBundleID: String?
    @State private var dropTargetedFolderKey: String?

    private struct FolderIdentity: Equatable {
        let pageIndex: Int
        let folderIndex: Int
    }

    private struct OrganizeAction: Identifiable {
        let id: String
        let title: String
        let icon: String
    }

    private let organizeActions: [OrganizeAction] = [
        OrganizeAction(id: "category", title: "按分类自动收纳", icon: "folder.badge.gearshape"),
        OrganizeAction(id: "heavy_first", title: "按占用大户靠前", icon: "arrow.up.right.square"),
        OrganizeAction(id: "flatten", title: "平铺展开文件夹", icon: "square.grid.3x3"),
    ]

    public init(store: NestraAppStore, onInspectInList: ((String) -> Void)? = nil) {
        self.store = store
        self.onInspectInList = onInspectInList
    }

    private var isEditingOrPreviewing: Bool {
        store.homeScreenPreviewLayout != nil
    }

    private var displayedLayout: HomeScreenLayout? {
        store.homeScreenPreviewLayout ?? store.homeScreenLayout
    }

    private func appInfo(for bundleID: String) -> InstalledApp? {
        store.apps.first { $0.bundleID == bundleID }
    }

    public var body: some View {
        ZStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 0) {
                singleCleanActionBar
                NestHairlineDivider()

                if let layout = displayedLayout {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 20) {
                            // Horizontal Multi-Page Visual iPhone Carousel + `+ 新建一页` Drop Target
                            ScrollViewReader { proxy in
                                ScrollView(.horizontal, showsIndicators: true) {
                                    HStack(alignment: .top, spacing: 18) {
                                        ForEach(Array(layout.pages.enumerated()), id: \.offset) { pageIdx, nodes in
                                            miniPhonePageCard(pageIndex: pageIdx, nodes: nodes, fullLayout: layout)
                                                .id("hs-page-\(pageIdx)")
                                        }

                                        addNewPageDropCard(currentLayout: layout)
                                    }
                                    .padding(.horizontal, 28)
                                    .padding(.vertical, 4)
                                }
                                .onAppear { scrollToHighlightedIfNeeded(proxy) }
                                .onChange(of: store.highlightedHomeScreenBundleID) { _, _ in
                                    scrollToHighlightedIfNeeded(proxy)
                                }
                            }

                            // Centered Unified iOS-style Liquid Glass Dock Capsule (also accepts drops!)
                            unifiedGlassDockBar(layout.dock, fullLayout: layout)
                                .padding(.horizontal, 28)
                                .padding(.top, 2)
                        }
                        .padding(.top, 18)
                        .padding(.bottom, (isEditingOrPreviewing || !selectedBundleIDs.isEmpty) ? 94 : 24)
                    }
                    .nestScrollEdgeFade(top: 6, bottom: 14)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        tooltipBundleID = nil
                        if !selectedBundleIDs.isEmpty {
                            selectedBundleIDs.removeAll()
                        }
                    }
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

            // Unified Bottom 44pt Liquid Glass Action Bar (Multi-Select Pack OR Edit/Undo/Save Bar)
            if !selectedBundleIDs.isEmpty {
                bottomSelectionPackBar
                    .padding(.bottom, 20)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            } else if isEditingOrPreviewing {
                bottomEditingPreviewBar
                    .padding(.bottom, 20)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            // Hidden ⌘Z Undo Shortcut
            Button("") {
                if store.canUndoHomeScreenEdit {
                    openedFolderTarget = nil
                    store.undoHomeScreenEdit()
                }
            }
            .keyboardShortcut("z", modifiers: .command)
            .opacity(0)
            .frame(width: 0, height: 0)
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: isEditingOrPreviewing)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: selectedBundleIDs.isEmpty)
        .onKeyPress(.escape) {
            if tooltipBundleID != nil {
                tooltipBundleID = nil
                return .handled
            }
            if !selectedBundleIDs.isEmpty {
                selectedBundleIDs.removeAll()
                return .handled
            }
            if openedFolderTarget != nil {
                openedFolderTarget = nil
                return .handled
            }
            if isEditingOrPreviewing {
                store.exitHomeScreenPreview()
                return .handled
            }
            return .ignored
        }
        .task {
            if store.homeScreenLayout == nil {
                await store.refreshHomeScreenFromDevice()
            }
            if store.homeScreenWallpaperImage == nil && store.overview?.device.isDemo == false {
                await store.loadHomeScreenWallpaper(forceRefresh: false, silent: true)
            }
        }
        .alert("将「\(pendingApplyTitle)」应用到真机？", isPresented: Binding(
            get: { pendingApplyLayout != nil },
            set: { if !$0 { pendingApplyLayout = nil } }
        )) {
            Button("取消", role: .cancel) { pendingApplyLayout = nil }
            Button("立即应用到 iPhone") {
                if let target = pendingApplyLayout {
                    pendingApplyLayout = nil
                    openedFolderTarget = nil
                    tooltipBundleID = nil
                    selectedBundleIDs.removeAll()
                    Task { _ = await store.applyHomeScreenLayoutToDevice(target) }
                }
            }
        } message: {
            let devName = store.overview?.device.name ?? "iPhone"
            Text("即将通过 USB 将新布局写入「\(devName)」主屏幕：\n1. 写入前会自动在「还原点」留存一份当前真机布局与小组件原始备份；\n2. 请确保 iPhone 屏幕处于解锁状态，写入后几秒内桌面会实时重排；\n3. 随时可在「还原点」点「写回 iPhone」一键恢复原貌。")
        }
    }

    // MARK: - Single Serene Top Bar (Real Status + `+ 新建文件夹` + `✨ 智能整理` + `还原点` + `↻`)

    private var singleCleanActionBar: some View {
        HStack(spacing: 10) {
            if let layout = displayedLayout {
                HStack(spacing: 7) {
                    NestStatusGlowDot(isEditingOrPreviewing ? NestColors.persimmon : NestColors.celadon)
                    Text(statusHeadline(for: layout))
                        .font(.system(size: 11.5, weight: isEditingOrPreviewing ? .medium : .regular))
                        .monospacedDigit()
                        .foregroundStyle(isEditingOrPreviewing ? NestColors.textPrimary : NestColors.textSecondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            NestGlassGroup(spacing: 10) {
                HStack(spacing: 8) {
                    // Toggle Real iPhone Wallpaper Background (`getHomeScreenWallpaperPNGData`)
                    Button {
                        if store.showHomeScreenWallpaper {
                            store.showHomeScreenWallpaper = false
                        } else if store.homeScreenWallpaperPath != nil {
                            store.showHomeScreenWallpaper = true
                        } else {
                            Task { await store.loadHomeScreenWallpaper() }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: store.showHomeScreenWallpaper ? "photo.fill" : "photo")
                                .font(.system(size: 10.5))
                                .foregroundStyle(store.showHomeScreenWallpaper ? NestColors.persimmon : NestColors.textSecondary)
                            Text(L("真机壁纸", "Wallpaper"))
                                .lineLimit(1)
                                .fixedSize()
                        }
                    }
                    .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                    .fixedSize()
                    .contextMenu {
                        Button("从 iPhone 重新读取壁纸") {
                            Task { await store.loadHomeScreenWallpaper(forceRefresh: true) }
                        }
                        if store.homeScreenWallpaperPath != nil {
                            Button("导出高清壁纸原图到 Mac") {
                                store.exportHomeScreenWallpaperToMac()
                            }
                        }
                    }
                    .help("显示或隐藏 iPhone 真实主屏壁纸（右键可导出原图）")

                    // Direct `+ 新建文件夹` button (creates a folder on page 1 or packs selected apps!)
                    Button {
                        newFolderNameInput = ""
                        showCreateFolderPopover.toggle()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "folder.badge.plus")
                                .font(.system(size: 10.5))
                                .foregroundStyle(NestColors.cobalt)
                            Text(L("新建文件夹", "New Folder"))
                                .lineLimit(1)
                                .fixedSize()
                        }
                    }
                    .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                    .fixedSize()
                    .popover(isPresented: $showCreateFolderPopover, arrowEdge: .bottom) {
                        createFolderPopoverContent
                    }

                    // Explicit Smart Organize Action Menu (`✨ 智能整理`)
                    Menu {
                        ForEach(organizeActions) { act in
                            Button {
                                openedFolderTarget = nil
                                selectedBundleIDs.removeAll()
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
                        if isEditingOrPreviewing {
                            Divider()
                            Button("放弃修改，回到真机原貌") {
                                openedFolderTarget = nil
                                selectedBundleIDs.removeAll()
                                store.exitHomeScreenPreview()
                            }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "sparkles")
                                .font(.system(size: 10.5))
                                .foregroundStyle(NestColors.persimmon)
                            Text(L("智能整理", "Organize"))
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
                            Image(systemName: store.homeScreenJustSavedPulse ? "checkmark.circle.fill" : "clock.arrow.circlepath")
                                .font(.system(size: 10.5))
                                .foregroundStyle(store.homeScreenJustSavedPulse ? NestColors.celadon : NestColors.textSecondary)
                            Text(L("还原点", "Snapshots"))
                                .lineLimit(1)
                                .fixedSize()
                            if !store.homeScreenSnapshots.isEmpty {
                                Text("\(store.homeScreenSnapshots.count)")
                                    .font(.system(size: 10, weight: store.homeScreenJustSavedPulse ? .semibold : .regular).monospacedDigit())
                                    .contentTransition(.numericText())
                                    .foregroundStyle(store.homeScreenJustSavedPulse ? NestColors.celadon : NestColors.textTertiary)
                            }
                        }
                    }
                    .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                    .fixedSize()
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(store.homeScreenJustSavedPulse ? NestColors.celadon.opacity(0.65) : Color.clear, lineWidth: 1)
                    )
                    .popover(isPresented: $showSnapshotsPopover, arrowEdge: .bottom) {
                        snapshotsPopoverContent
                    }

                    Button {
                        isRefreshing = true
                        openedFolderTarget = nil
                        selectedBundleIDs.removeAll()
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

    private var createFolderPopoverContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(selectedBundleIDs.isEmpty ? "新建空文件夹" : "将已选 \(selectedBundleIDs.count) 个应用打包为文件夹")
                .font(NestFont.rowTitle)
                .foregroundStyle(NestColors.textPrimary)

            TextField("输入文件夹名称（如：效率工具）", text: $newFolderNameInput)
                .textFieldStyle(.plain)
                .font(NestFont.body)
                .padding(.horizontal, 10)
                .frame(height: NestControlHeight.md)
                .background(
                    RoundedRectangle(cornerRadius: NestGlassRadius.sm, style: .continuous)
                        .fill(scheme == .dark ? Color.black.opacity(0.32) : Color.black.opacity(0.05))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: NestGlassRadius.sm, style: .continuous)
                        .strokeBorder(NestColors.hairline(for: scheme), lineWidth: 0.75)
                )
                .onSubmit { commitCreateFolder() }

            HStack {
                Spacer()
                Button("取消") { showCreateFolderPopover = false }
                    .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                Button("创建") { commitCreateFolder() }
                    .buttonStyle(NestPrimaryButtonStyle(compact: true))
            }
        }
        .padding(16)
        .frame(width: 276)
    }

    private func commitCreateFolder() {
        guard let cur = displayedLayout else { return }
        let name = newFolderNameInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "新建文件夹"
            : newFolderNameInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let bundleIDs = Array(selectedBundleIDs)
        let res = HomeScreenLayoutEditor.createFolder(name: name, bundleIDs: bundleIDs, onPage: 0, in: cur)
        store.applyManualHomeScreenLayout(res.layout)
        selectedBundleIDs.removeAll()
        showCreateFolderPopover = false
        openedFolderTarget = FolderIdentity(pageIndex: res.pageIndex, folderIndex: res.folderIndex)
        editingFolderName = name
    }

    // MARK: - Floating 44pt Liquid Glass Bottom Bars

    private var bottomSelectionPackBar: some View {
        NestGlassGroup(spacing: 10) {
            HStack(spacing: 12) {
                HStack(spacing: 7) {
                    NestStatusGlowDot(NestColors.cobalt)
                    Text("已选 \(selectedBundleIDs.count) 个应用")
                        .font(NestFont.captionMedium)
                        .monospacedDigit()
                        .foregroundStyle(NestColors.textPrimary)
                    Text("⌘+点击可多选")
                        .font(.system(size: 11))
                        .foregroundStyle(NestColors.textTertiary)
                }

                Rectangle()
                    .fill(NestColors.hairline(for: scheme))
                    .frame(width: 0.5, height: 18)

                Button("取消") {
                    selectedBundleIDs.removeAll()
                }
                .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                .fixedSize()

                Button {
                    newFolderNameInput = ""
                    showCreateFolderPopover = true
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "folder.badge.plus").font(.system(size: 10.5))
                        Text("打包成文件夹")
                    }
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

    private var bottomEditingPreviewBar: some View {
        let origPages = store.homeScreenLayout?.pages.count ?? 0
        let curPages = displayedLayout?.pages.count ?? 0
        let modeLabel: String = {
            switch store.homeScreenPreviewMode {
            case "category": return "按分类自动收纳"
            case "heavy_first": return "按占用大户靠前"
            case "flatten": return "平铺展开文件夹"
            case "snapshot": return "历史还原点"
            default: return "手动整理中"
            }
        }()

        return NestGlassGroup(spacing: 10) {
            HStack(spacing: 10) {
                HStack(spacing: 7) {
                    NestStatusGlowDot(NestColors.persimmon)
                    Text(modeLabel)
                        .font(NestFont.captionMedium)
                        .foregroundStyle(NestColors.textPrimary)
                        .lineLimit(1)
                    if origPages > 0 && curPages > 0 {
                        Text("\(origPages) 页 → \(curPages) 页")
                            .font(.system(size: 11))
                            .monospacedDigit()
                            .foregroundStyle(NestColors.textTertiary)
                            .lineLimit(1)
                    }
                }

                Rectangle()
                    .fill(NestColors.hairline(for: scheme))
                    .frame(width: 0.5, height: 18)

                if store.canUndoHomeScreenEdit {
                    Button {
                        openedFolderTarget = nil
                        store.undoHomeScreenEdit()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.uturn.backward").font(.system(size: 10))
                            Text("撤销")
                        }
                    }
                    .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                    .fixedSize()
                    .help("撤销上一步整理（⌘Z）")
                }

                if store.homeScreenPreviewMode != "snapshot" {
                    Button {
                        let pagesCnt = displayedLayout?.pages.count ?? 1
                        saveSchemeNameInput = defaultSaveSchemeName(pages: pagesCnt)
                        showSaveSchemePopover.toggle()
                    } label: {
                        HStack(spacing: 4) {
                            if isSavingScheme {
                                ProgressView().controlSize(.mini)
                            } else if store.homeScreenJustSavedPulse {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(NestColors.celadon)
                            }
                            Text(store.homeScreenJustSavedPulse ? "已保存" : "存为方案")
                                .foregroundStyle(store.homeScreenJustSavedPulse ? NestColors.celadon : NestColors.textPrimary)
                        }
                    }
                    .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                    .fixedSize()
                    .disabled(isSavingScheme || store.isApplyingHomeScreen)
                    .popover(isPresented: $showSaveSchemePopover, arrowEdge: .top) {
                        saveSchemePopoverContent
                    }
                }

                Button("放弃") {
                    openedFolderTarget = nil
                    selectedBundleIDs.removeAll()
                    store.exitHomeScreenPreview()
                }
                .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                .fixedSize()
                .disabled(store.isApplyingHomeScreen)

                Button {
                    if let target = displayedLayout {
                        pendingApplyTitle = modeLabel
                        pendingApplyLayout = target
                    }
                } label: {
                    HStack(spacing: 5) {
                        if store.isApplyingHomeScreen {
                            ProgressView().controlSize(.mini)
                        } else {
                            Image(systemName: "iphone.and.arrow.forward").font(.system(size: 10.5))
                        }
                        Text(store.isApplyingHomeScreen ? L("正在写入…", "Applying…") : L("应用到 iPhone", "Apply to iPhone"))
                    }
                }
                .buttonStyle(NestPrimaryButtonStyle(compact: true))
                .fixedSize()
                .disabled(store.isApplyingHomeScreen)
            }
            .padding(.horizontal, 16)
            .frame(height: NestControlHeight.lg)
            .nestLiquidGlassCapsule(darkOverlay: scheme == .dark)
            .shadow(color: .black.opacity(scheme == .dark ? 0.44 : 0.14), radius: 22, y: 10)
        }
    }

    private var isWallpaperRendered: Bool {
        (store.showHomeScreenWallpaper && store.homeScreenWallpaperImage != nil) || store.isSandboxPreview
    }

    private var iconLabelColorOnCard: Color {
        if store.isSandboxPreview && store.homeScreenWallpaperImage == nil {
            return Color.white.opacity(0.95)
        }
        if isWallpaperRendered {
            return store.wallpaperIsLight ? Color(white: 0.12) : Color.white.opacity(0.95)
        }
        return NestColors.textSecondary
    }

    private var iconLabelShadowOnCard: Color {
        guard isWallpaperRendered else { return .clear }
        return store.wallpaperIsLight ? Color.white.opacity(0.75) : Color.black.opacity(0.55)
    }

    // MARK: - Miniature Visual iPhone Page Card (Real Un-Occluded Wallpaper OR Matte `NestInsetCard`!)

    private func miniPhonePageCard(pageIndex: Int, nodes: [HomeScreenNode], fullLayout: HomeScreenLayout) -> some View {
        let widgets = nodes.filter { $0.type == "widget" }
        let gridItems = nodes.enumerated().filter { $0.element.type != "widget" }
        let isDropTarget = dropTargetedPage == pageIndex
        let cardShape = RoundedRectangle(cornerRadius: NestGlassRadius.lg, style: .continuous)

        let pageContent = VStack(alignment: .leading, spacing: 11) {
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
                        .background(
                            isWallpaperRendered
                                ? AnyShapeStyle(.ultraThinMaterial)
                                : AnyShapeStyle(NestColors.elevatedSurface(for: scheme)),
                            in: RoundedRectangle(cornerRadius: NestGlassRadius.sm, style: .continuous)
                        )
                    }
                }
            }

            if gridItems.isEmpty && widgets.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "arrow.down.to.line")
                        .font(.system(size: 18, weight: .light))
                        .foregroundStyle(iconLabelColorOnCard)
                    Text("拖拽应用图标到此处")
                        .font(.system(size: 11))
                        .foregroundStyle(iconLabelColorOnCard)
                }
                .frame(maxWidth: .infinity, minHeight: 240)
            } else {
                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: 4),
                    alignment: .leading,
                    spacing: 12
                ) {
                    ForEach(gridItems, id: \.offset) { nodeIndex, item in
                        if item.type == "folder" {
                            folderTile(item, pageIndex: pageIndex, folderIndex: nodeIndex, fullLayout: fullLayout)
                        } else {
                            appIconTile(item, pageIndex: pageIndex, fullLayout: fullLayout)
                        }
                    }
                }
            }

            Spacer(minLength: 0)
        }
        .frame(minWidth: 224, maxWidth: 224, minHeight: 312, alignment: .topLeading)

        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(L("第 \(pageIndex + 1) 页", "Page \(pageIndex + 1)"))
                    .font(NestFont.captionMedium)
                    .foregroundStyle(isDropTarget ? NestColors.persimmon : NestColors.textPrimary)
                Spacer()
                Text(isDropTarget ? L("松手移至本页", "Drop here") : L("\(nodes.count) 项", "\(nodes.count) items"))
                    .font(.system(size: 10.5, weight: isDropTarget ? .semibold : .regular))
                    .monospacedDigit()
                    .foregroundStyle(isDropTarget ? NestColors.persimmon : NestColors.textTertiary)
            }
            .padding(.horizontal, 4)

            Group {
                if let wp = store.homeScreenWallpaperImage, store.showHomeScreenWallpaper {
                    // Crisp, un-buried REAL iPhone wallpaper directly behind icons (`liquid-glass.md §1/§5`)!
                    pageContent
                        .padding(14)
                        .background {
                            Image(nsImage: wp)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .overlay(
                                    store.wallpaperIsLight
                                        ? Color.white.opacity(0.06)
                                        : Color.black.opacity(0.14)
                                )
                        }
                        .clipShape(cardShape)
                        .overlay(
                            cardShape.strokeBorder(
                                isDropTarget
                                    ? NestColors.persimmon.opacity(0.85)
                                    : (isEditingOrPreviewing ? NestColors.persimmon.opacity(0.35) : NestColors.hairline(for: scheme)),
                                lineWidth: isDropTarget ? 1.8 : 0.75
                            )
                        )
                        .shadow(color: .black.opacity(scheme == .dark ? 0.30 : 0.08), radius: 10, y: 4)
                } else if store.isSandboxPreview {
                    // Studio Desert Titanium / Midnight Aurora wallpaper for Experience Mode
                    pageContent
                        .padding(14)
                        .background {
                            ZStack {
                                LinearGradient(
                                    colors: [
                                        Color(red: 0.13, green: 0.19, blue: 0.29),
                                        Color(red: 0.22, green: 0.24, blue: 0.34),
                                        Color(red: 0.12, green: 0.13, blue: 0.18)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                                RadialGradient(
                                    colors: [Color(red: 0.88, green: 0.45, blue: 0.30).opacity(0.45), .clear],
                                    center: UnitPoint(x: 0.84, y: 0.22),
                                    startRadius: 10,
                                    endRadius: 210
                                )
                                RadialGradient(
                                    colors: [Color(red: 0.26, green: 0.62, blue: 0.66).opacity(0.42), .clear],
                                    center: UnitPoint(x: 0.18, y: 0.78),
                                    startRadius: 10,
                                    endRadius: 210
                                )
                            }
                        }
                        .clipShape(cardShape)
                        .overlay(
                            cardShape.strokeBorder(
                                isDropTarget
                                    ? NestColors.persimmon.opacity(0.85)
                                    : NestColors.hairline(for: scheme),
                                lineWidth: isDropTarget ? 1.8 : 0.75
                            )
                        )
                        .shadow(color: .black.opacity(scheme == .dark ? 0.30 : 0.10), radius: 10, y: 4)
                } else {
                    NestInsetCard(
                        padding: 14,
                        accentStroke: isDropTarget
                            ? NestColors.persimmon.opacity(0.75)
                            : (isEditingOrPreviewing ? NestColors.persimmon.opacity(0.22) : nil)
                    ) {
                        pageContent
                    }
                }
            }
            .dropDestination(for: String.self) { items, _ in
                guard let draggedBundleID = items.first, let cur = displayedLayout else { return false }
                let updated = HomeScreenLayoutEditor.moveApp(bundleID: draggedBundleID, toPage: pageIndex, in: cur)
                if updated != cur {
                    tooltipBundleID = nil
                    openedFolderTarget = nil
                    store.applyManualHomeScreenLayout(updated)
                }
                return true
            } isTargeted: { targeted in
                dropTargetedPage = targeted ? pageIndex : (dropTargetedPage == pageIndex ? nil : dropTargetedPage)
            }
        }
    }

    /// Trailing dashed `+ 新建一页` card: click to append a blank page OR drag an app icon straight onto it!
    private func addNewPageDropCard(currentLayout: HomeScreenLayout) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("新建页面", "New Page"))
                .font(NestFont.captionMedium)
                .foregroundStyle(dropTargetedNewPage ? NestColors.persimmon : NestColors.textTertiary)
                .padding(.horizontal, 4)

            Button {
                let updated = HomeScreenLayoutEditor.addEmptyPage(to: currentLayout)
                store.applyManualHomeScreenLayout(updated)
            } label: {
                VStack(spacing: 8) {
                    Image(systemName: "plus.rectangle.on.rectangle")
                        .font(.system(size: 20, weight: .light))
                        .foregroundStyle(dropTargetedNewPage ? NestColors.persimmon : NestColors.textTertiary)
                    Text(dropTargetedNewPage ? L("松手创建新页", "Drop to create") : L("拖拽到此处\n或点击新建一页", "Drag icon here\nor click to add"))
                        .font(.system(size: 11))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(dropTargetedNewPage ? NestColors.persimmon : NestColors.textTertiary)
                }
                .frame(width: 140, height: 340)
                .background(
                    RoundedRectangle(cornerRadius: NestGlassRadius.lg, style: .continuous)
                        .fill(dropTargetedNewPage ? NestColors.persimmon.opacity(0.08) : Color.clear)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: NestGlassRadius.lg, style: .continuous)
                        .strokeBorder(
                            dropTargetedNewPage ? NestColors.persimmon : NestColors.hairline(for: scheme),
                            style: StrokeStyle(lineWidth: dropTargetedNewPage ? 1.5 : 1, dash: [5, 4])
                        )
                )
            }
            .buttonStyle(.plain)
            .dropDestination(for: String.self) { items, _ in
                guard let draggedBundleID = items.first, let cur = displayedLayout else { return false }
                let updated = HomeScreenLayoutEditor.moveApp(bundleID: draggedBundleID, toPage: cur.pages.count, in: cur)
                openedFolderTarget = nil
                store.applyManualHomeScreenLayout(updated)
                return true
            } isTargeted: { targeted in
                dropTargetedNewPage = targeted
            }
        }
    }

    // MARK: - Draggable & Mergeable App Icon Tile (ZERO Sidebar Disruption!)

    private func appIconTile(_ item: HomeScreenNode, pageIndex: Int, fullLayout: HomeScreenLayout) -> some View {
        let bid = item.bundleID ?? ""
        let isHighlighted = !bid.isEmpty && bid == store.highlightedHomeScreenBundleID
        let isSelected = !bid.isEmpty && selectedBundleIDs.contains(bid)
        let isMergeTarget = !bid.isEmpty && dropTargetedAppBundleID == bid
        let allFolders = HomeScreenLayoutEditor.allFolders(in: fullLayout)

        return Button {
            handleSelectApp(bundleID: bid)
        } label: {
            VStack(spacing: 4) {
                ZStack {
                    if !bid.isEmpty {
                        DeviceAppIconView(
                            bundleID: bid,
                            appName: item.displayName,
                            udid: store.overview?.device.udid,
                            client: store.client,
                            size: 40
                        )
                    } else {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(NestColors.elevatedSurface(for: scheme))
                            .frame(width: 40, height: 40)
                    }

                    if isMergeTarget {
                        RoundedRectangle(cornerRadius: NestGlassRadius.sm, style: .continuous)
                            .fill(NestColors.persimmon.opacity(0.22))
                            .frame(width: 46, height: 46)
                            .overlay(
                                RoundedRectangle(cornerRadius: NestGlassRadius.sm, style: .continuous)
                                    .strokeBorder(NestColors.persimmon, lineWidth: 2)
                            )
                    }
                }
                .overlay(
                    RoundedRectangle(cornerRadius: NestGlassRadius.sm, style: .continuous)
                        .strokeBorder(
                            isHighlighted ? NestColors.persimmon : (isSelected ? NestColors.cobalt : Color.clear),
                            lineWidth: isHighlighted ? 2.5 : (isSelected ? 2.0 : 0)
                        )
                        .padding(-2)
                )
                .shadow(color: isHighlighted ? NestColors.persimmon.opacity(0.65) : .clear, radius: 8)
                .scaleEffect(!reduceMotion && (isHighlighted || isMergeTarget) ? 1.10 : 1.0)
                .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.74), value: isHighlighted || isMergeTarget)

                Text(isMergeTarget ? "合成文件夹" : item.displayName)
                    .font(.system(size: 10, weight: (isHighlighted || isSelected || isMergeTarget || isWallpaperRendered) ? .semibold : .regular))
                    .foregroundStyle(isMergeTarget || isHighlighted ? NestColors.persimmon : (isSelected ? NestColors.cobalt : iconLabelColorOnCard))
                    .shadow(color: iconLabelShadowOnCard, radius: 2, y: 0.5)
                    .lineLimit(1)
                    .frame(height: 14)
            }
            .frame(height: 58, alignment: .top)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .popover(
            isPresented: Binding(
                get: { !bid.isEmpty && tooltipBundleID == bid },
                set: { if !$0 && tooltipBundleID == bid { tooltipBundleID = nil } }
            ),
            arrowEdge: .bottom
        ) {
            appMetadataTooltipPopover(node: item, bundleID: bid)
        }
        .draggable(bid) {
            // Crisp drag preview
            HStack(spacing: 6) {
                DeviceAppIconView(
                    bundleID: bid,
                    appName: item.displayName,
                    udid: store.overview?.device.udid,
                    client: store.client,
                    size: 32
                )
                Text(item.displayName)
                    .font(NestFont.captionMedium)
                    .foregroundStyle(NestColors.textPrimary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(NestColors.cardFill(for: scheme), in: Capsule())
        }
        .dropDestination(for: String.self) { items, _ in
            guard let sourceID = items.first, !bid.isEmpty, sourceID != bid, let cur = displayedLayout else { return false }
            if let merged = HomeScreenLayoutEditor.mergeAppsIntoNewFolder(sourceBundleID: sourceID, targetBundleID: bid, in: cur) {
                selectedBundleIDs.removeAll()
                store.applyManualHomeScreenLayout(merged.layout)
                openedFolderTarget = FolderIdentity(pageIndex: merged.pageIndex, folderIndex: merged.folderIndex)
                editingFolderName = merged.folderName
                return true
            }
            return false
        } isTargeted: { targeted in
            dropTargetedAppBundleID = targeted ? bid : (dropTargetedAppBundleID == bid ? nil : dropTargetedAppBundleID)
        }
        .contextMenu {
            if !bid.isEmpty {
                Button("以此应用新建文件夹…") {
                    selectedBundleIDs = [bid]
                    newFolderNameInput = item.category ?? ""
                    showCreateFolderPopover = true
                }

                if !allFolders.isEmpty {
                    Menu("移入已有文件夹") {
                        ForEach(allFolders) { f in
                            Button("\(f.displayName)（第 \(f.pageIndex + 1) 页 · \(f.childCount) 个）") {
                                if let cur = displayedLayout {
                                    let updated = HomeScreenLayoutEditor.moveAppIntoFolder(bundleID: bid, targetPage: f.pageIndex, folderIndex: f.folderIndex, in: cur)
                                    store.applyManualHomeScreenLayout(updated)
                                }
                            }
                        }
                    }
                }

                Menu("移动到页面") {
                    ForEach(0..<fullLayout.pages.count, id: \.self) { p in
                        Button("第 \(p + 1) 页\(p == pageIndex ? "（当前）" : "")") {
                            if let cur = displayedLayout {
                                let updated = HomeScreenLayoutEditor.moveApp(bundleID: bid, toPage: p, in: cur)
                                store.applyManualHomeScreenLayout(updated)
                            }
                        }
                        .disabled(p == pageIndex)
                    }
                    Divider()
                    Button("移动到新建页（第 \(fullLayout.pages.count + 1) 页）") {
                        if let cur = displayedLayout {
                            let updated = HomeScreenLayoutEditor.moveApp(bundleID: bid, toPage: cur.pages.count, in: cur)
                            store.applyManualHomeScreenLayout(updated)
                        }
                    }
                }

                Button("移至底部 Dock") {
                    if let cur = displayedLayout {
                        if let updated = HomeScreenLayoutEditor.moveAppToDock(bundleID: bid, in: cur) {
                            store.applyManualHomeScreenLayout(updated)
                        } else {
                            store.showToast(.info, "底部 Dock 最多容纳 4 个应用，请先移出一个再放入")
                        }
                    }
                }

                if store.apps.contains(where: { $0.bundleID == bid }) {
                    Divider()
                    Button("在「应用列表」查看详情与瘦身指引") {
                        onInspectInList?(bid)
                    }
                }
            }
        }
    }

    // MARK: - Interactive Folder Tile (Accepts Drops + Inline Rename / Extract / Dissolve Popover!)

    private func folderTile(_ folder: HomeScreenNode, pageIndex: Int, folderIndex: Int, fullLayout: HomeScreenLayout) -> some View {
        let allChildren = folder.children ?? []
        let previewChildren = Array(allChildren.prefix(4))
        let identity = FolderIdentity(pageIndex: pageIndex, folderIndex: folderIndex)
        let folderKey = "\(pageIndex)-\(folderIndex)"
        let containsHighlighted = store.highlightedHomeScreenBundleID != nil &&
            allChildren.contains(where: { $0.bundleID == store.highlightedHomeScreenBundleID })
        let isDropTarget = dropTargetedFolderKey == folderKey

        return Button {
            if openedFolderTarget == identity {
                openedFolderTarget = nil
            } else {
                editingFolderName = folder.displayName
                openedFolderTarget = identity
            }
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
                .background(
                    (isDropTarget ? NestColors.persimmon.opacity(0.16) : NestColors.elevatedSurface(for: scheme)),
                    in: RoundedRectangle(cornerRadius: NestGlassRadius.sm, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: NestGlassRadius.sm, style: .continuous)
                        .strokeBorder(
                            (containsHighlighted || isDropTarget) ? NestColors.persimmon : NestColors.hairline(for: scheme),
                            lineWidth: (containsHighlighted || isDropTarget) ? 2.2 : 0.6
                        )
                )
                .shadow(color: (containsHighlighted || isDropTarget) ? NestColors.persimmon.opacity(0.55) : .clear, radius: 8)
                .scaleEffect(!reduceMotion && (containsHighlighted || isDropTarget) ? 1.10 : 1.0)
                .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.74), value: containsHighlighted || isDropTarget)

                Text(isDropTarget ? "松手放入" : "\(folder.displayName)(\(allChildren.count))")
                    .font(.system(size: 9.5, weight: (containsHighlighted || isDropTarget || isWallpaperRendered) ? .semibold : .regular))
                    .foregroundStyle((containsHighlighted || isDropTarget) ? NestColors.persimmon : iconLabelColorOnCard)
                    .shadow(color: iconLabelShadowOnCard, radius: 2, y: 0.5)
                    .lineLimit(1)
                    .frame(height: 14)
            }
            .frame(height: 58, alignment: .top)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .dropDestination(for: String.self) { items, _ in
            guard let sourceID = items.first, let cur = displayedLayout else { return false }
            let updated = HomeScreenLayoutEditor.moveAppIntoFolder(bundleID: sourceID, targetPage: pageIndex, folderIndex: folderIndex, in: cur)
            if updated != cur {
                store.applyManualHomeScreenLayout(updated)
            }
            return true
        } isTargeted: { targeted in
            dropTargetedFolderKey = targeted ? folderKey : (dropTargetedFolderKey == folderKey ? nil : dropTargetedFolderKey)
        }
        .popover(
            isPresented: Binding(
                get: { openedFolderTarget == identity },
                set: { if !$0 && openedFolderTarget == identity { openedFolderTarget = nil } }
            ),
            arrowEdge: .bottom
        ) {
            folderEditorPopover(folder: folder, pageIndex: pageIndex, folderIndex: folderIndex)
        }
    }

    private func folderEditorPopover(folder: HomeScreenNode, pageIndex: Int, folderIndex: Int) -> some View {
        let children = folder.children ?? []
        return VStack(alignment: .leading, spacing: 10) {
            // Inline Rename Header
            HStack(spacing: 8) {
                TextField("文件夹名称", text: $editingFolderName)
                    .textFieldStyle(.plain)
                    .font(NestFont.rowTitle)
                    .foregroundStyle(NestColors.textPrimary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(scheme == .dark ? Color.white.opacity(0.06) : Color.black.opacity(0.04))
                    )
                    .onSubmit {
                        if let cur = displayedLayout {
                            let renamed = HomeScreenLayoutEditor.renameFolder(pageIndex: pageIndex, folderIndex: folderIndex, newName: editingFolderName, in: cur)
                            if renamed != cur { store.applyManualHomeScreenLayout(renamed) }
                        }
                    }

                Text("\(children.count) 个")
                    .font(NestFont.caption)
                    .monospacedDigit()
                    .foregroundStyle(NestColors.textTertiary)
            }

            NestInsetHairline()

            if children.isEmpty {
                Text("空文件夹 — 拖动任意应用到文件夹图标上即可放入")
                    .font(NestFont.caption)
                    .foregroundStyle(NestColors.textTertiary)
                    .padding(.vertical, 8)
            } else {
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(72), spacing: 8), count: 3), spacing: 12) {
                        ForEach(Array(children.enumerated()), id: \.offset) { _, ch in
                            let cbid = ch.bundleID ?? ""
                            VStack(spacing: 4) {
                                ZStack(alignment: .topTrailing) {
                                    if !cbid.isEmpty {
                                        DeviceAppIconView(
                                            bundleID: cbid,
                                            appName: ch.displayName,
                                            udid: store.overview?.device.udid,
                                            client: store.client,
                                            size: 38
                                        )
                                        .draggable(cbid)
                                    }

                                    // Quick 1-click extract out of folder
                                    Button {
                                        if let cur = displayedLayout, !cbid.isEmpty {
                                            let updated = HomeScreenLayoutEditor.extractAppFromFolder(bundleID: cbid, pageIndex: pageIndex, folderIndex: folderIndex, in: cur)
                                            if children.count <= 1 { openedFolderTarget = nil }
                                            store.applyManualHomeScreenLayout(updated)
                                        }
                                    } label: {
                                        Image(systemName: "arrow.up.right.circle.fill")
                                            .font(.system(size: 13))
                                            .foregroundStyle(NestColors.textSecondary)
                                            .background(Circle().fill(NestColors.cardFill(for: scheme)))
                                    }
                                    .buttonStyle(.plain)
                                    .offset(x: 6, y: -4)
                                    .help("移出此文件夹")
                                }

                                Text(ch.displayName)
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(NestColors.textPrimary)
                                    .lineLimit(1)
                                if let sz = appInfo(for: cbid)?.totalDiskBytes, sz > 0 {
                                    Text(ByteFormat.gbString(sz))
                                        .font(.system(size: 9.5).monospacedDigit())
                                        .foregroundStyle(NestColors.textTertiary)
                                }
                            }
                            .frame(width: 72)
                        }
                    }
                    .padding(.vertical, 4)
                }
                .frame(maxHeight: 230)
            }

            NestInsetHairline()

            // Underlined Footer Strip (`components.md §5`)
            HStack {
                Button("拆散文件夹") {
                    if let cur = displayedLayout {
                        let updated = HomeScreenLayoutEditor.dissolveFolder(pageIndex: pageIndex, folderIndex: folderIndex, in: cur)
                        openedFolderTarget = nil
                        store.applyManualHomeScreenLayout(updated)
                    }
                }
                .buttonStyle(.plain)
                .font(.system(size: 11.5, weight: .medium))
                .underline()
                .foregroundStyle(NestColors.coral)

                Spacer()

                Button("保存名称") {
                    if let cur = displayedLayout {
                        let renamed = HomeScreenLayoutEditor.renameFolder(pageIndex: pageIndex, folderIndex: folderIndex, newName: editingFolderName, in: cur)
                        if renamed != cur { store.applyManualHomeScreenLayout(renamed) }
                    }
                    openedFolderTarget = nil
                }
                .buttonStyle(.plain)
                .font(.system(size: 11.5, weight: .medium))
                .underline()
                .foregroundStyle(NestColors.textPrimary)
            }
        }
        .padding(16)
        .frame(width: 268)
    }

    // MARK: - Unified iOS-style Liquid Glass Dock Capsule (Supports Drag In & Out!)

    private func unifiedGlassDockBar(_ dock: [HomeScreenNode], fullLayout: HomeScreenLayout) -> some View {
        HStack {
            Spacer(minLength: 0)
            HStack(spacing: 18) {
                Text(dropTargetedDock ? "松手放入 Dock" : "Dock")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(dropTargetedDock ? NestColors.persimmon : NestColors.textTertiary)
                    .padding(.leading, 4)

                Rectangle()
                    .fill(NestColors.hairline(for: scheme))
                    .frame(width: 0.5, height: 22)

                ForEach(Array(dock.enumerated()), id: \.offset) { _, app in
                    let bid = app.bundleID ?? ""
                    let isHighlighted = !bid.isEmpty && bid == store.highlightedHomeScreenBundleID
                    HStack(spacing: 8) {
                        if !bid.isEmpty {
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
                    .draggable(bid)
                    .contextMenu {
                        if !bid.isEmpty {
                            Button("移出 Dock 至第 1 页") {
                                if let cur = displayedLayout {
                                    let updated = HomeScreenLayoutEditor.moveApp(bundleID: bid, toPage: 0, in: cur)
                                    store.applyManualHomeScreenLayout(updated)
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .nestLiquidGlassCapsule(darkOverlay: scheme == .dark)
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(dropTargetedDock ? NestColors.persimmon : Color.clear, lineWidth: 1.5)
            )
            .dropDestination(for: String.self) { items, _ in
                guard let draggedID = items.first, let cur = displayedLayout else { return false }
                if let updated = HomeScreenLayoutEditor.moveAppToDock(bundleID: draggedID, in: cur) {
                    store.applyManualHomeScreenLayout(updated)
                    return true
                } else {
                    store.showToast(.info, "底部 Dock 最多容纳 4 个应用，请先移出一个再放入")
                    return false
                }
            } isTargeted: { targeted in
                dropTargetedDock = targeted
            }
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
                                HStack(spacing: 6) {
                                    Button(snap.id == "baseline-original" ? "看原貌" : "预览") {
                                        showSnapshotsPopover = false
                                        openedFolderTarget = nil
                                        Task { await store.rollbackHomeScreen(snapshotID: snap.id) }
                                    }
                                    .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                                    .fixedSize()

                                    Button("写回真机") {
                                        showSnapshotsPopover = false
                                        openedFolderTarget = nil
                                        pendingApplyTitle = snap.label
                                        pendingApplyLayout = snap.layout
                                    }
                                    .buttonStyle(NestPrimaryButtonStyle(compact: true))
                                    .fixedSize()
                                }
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
        .frame(width: 392)
    }

    // MARK: - Compact Save Scheme & Single-Click App Metadata Tooltip Popovers

    private func defaultSaveSchemeName(pages: Int) -> String {
        switch store.homeScreenPreviewMode {
        case "category": return "按分类收纳 · \(pages) 页"
        case "heavy_first": return "大户靠前 · \(pages) 页"
        case "flatten": return "平铺展开 · \(pages) 页"
        default: return "手动整理方案 · \(pages) 页"
        }
    }

    private var saveSchemePopoverContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("保存当前主屏方案")
                .font(NestFont.rowTitle)
                .foregroundStyle(NestColors.textPrimary)
            Text("保存到「还原点」后，随时可一键载入预览，不影响真机原始基线。")
                .font(NestFont.caption)
                .foregroundStyle(NestColors.textTertiary)
                .fixedSize(horizontal: false, vertical: true)

            TextField("输入方案名称", text: $saveSchemeNameInput)
                .textFieldStyle(.plain)
                .font(NestFont.body)
                .padding(.horizontal, 10)
                .frame(height: NestControlHeight.md)
                .background(
                    RoundedRectangle(cornerRadius: NestGlassRadius.sm, style: .continuous)
                        .fill(scheme == .dark ? Color.black.opacity(0.32) : Color.black.opacity(0.05))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: NestGlassRadius.sm, style: .continuous)
                        .strokeBorder(NestColors.hairline(for: scheme), lineWidth: 0.75)
                )
                .onSubmit { commitSaveScheme() }

            HStack {
                Spacer()
                Button("取消") { showSaveSchemePopover = false }
                    .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                Button("保存") { commitSaveScheme() }
                    .buttonStyle(NestPrimaryButtonStyle(compact: true))
                    .disabled(isSavingScheme)
            }
        }
        .padding(16)
        .frame(width: 280)
    }

    private func commitSaveScheme() {
        isSavingScheme = true
        showSaveSchemePopover = false
        let name = saveSchemeNameInput
        Task {
            _ = await store.saveCurrentHomeScreenPreview(customLabel: name)
            isSavingScheme = false
        }
    }

    private func appMetadataTooltipPopover(node: HomeScreenNode, bundleID: String) -> some View {
        let installed = appInfo(for: bundleID)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                DeviceAppIconView(
                    bundleID: bundleID,
                    appName: node.displayName,
                    udid: store.overview?.device.udid,
                    client: store.client,
                    size: 32
                )
                VStack(alignment: .leading, spacing: 2) {
                    Text(installed?.name ?? node.displayName)
                        .font(NestFont.captionMedium)
                        .foregroundStyle(NestColors.textPrimary)
                        .lineLimit(1)
                    HStack(spacing: 5) {
                        Text(installed?.category ?? (node.category ?? "系统内置"))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(NestColors.textSecondary)
                        if let v = installed?.version, !v.isEmpty {
                            Text("v\(v)")
                                .font(.system(size: 10).monospacedDigit())
                                .foregroundStyle(NestColors.textTertiary)
                        }
                    }
                }
                Spacer(minLength: 0)
            }

            if let app = installed, app.totalDiskBytes > 0 {
                let staticFrac = Double(app.staticDiskBytes) / Double(max(1, app.totalDiskBytes))
                let dynFrac = Double(app.dynamicDiskBytes) / Double(max(1, app.totalDiskBytes))
                NestInsetHairline()
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text("占用空间")
                            .font(.system(size: 10.5))
                            .foregroundStyle(NestColors.textTertiary)
                        Spacer()
                        Text(ByteFormat.gbString(app.totalDiskBytes))
                            .font(.system(size: 12, weight: .semibold).monospacedDigit())
                            .foregroundStyle(NestColors.textPrimary)
                    }
                    GeometryReader { geo in
                        let w = geo.size.width
                        HStack(spacing: 1.5) {
                            if app.staticDiskBytes > 0 {
                                Capsule().fill(NestColors.systemSlate.opacity(0.75))
                                    .frame(width: max(3, w * CGFloat(staticFrac)))
                            }
                            if app.dynamicDiskBytes > 0 {
                                Capsule().fill(NestColors.sand)
                                    .frame(width: max(3, w * CGFloat(dynFrac)))
                            }
                        }
                    }
                    .frame(height: 4)
                    .clipShape(Capsule())
                    Text("本体 \(ByteFormat.gbString(app.staticDiskBytes)) · 文稿 \(ByteFormat.gbString(app.dynamicDiskBytes))")
                        .font(.system(size: 10).monospacedDigit())
                        .foregroundStyle(NestColors.textTertiary)
                }
            } else {
                Text("iOS 系统内置应用 · 拖动可跨页移动或放入文件夹")
                    .font(.system(size: 10.5))
                    .foregroundStyle(NestColors.textTertiary)
            }

            NestInsetHairline()

            HStack {
                Button("新建文件夹") {
                    tooltipBundleID = nil
                    selectedBundleIDs = [bundleID]
                    newFolderNameInput = installed?.category ?? node.category ?? ""
                    showCreateFolderPopover = true
                }
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .medium))
                .underline()
                .foregroundStyle(NestColors.textSecondary)

                Spacer()

                if installed != nil {
                    Button("查看完整详情") {
                        tooltipBundleID = nil
                        onInspectInList?(bundleID)
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .medium))
                    .underline()
                    .foregroundStyle(NestColors.persimmon)
                }
            }
        }
        .padding(14)
        .frame(width: 236)
    }

    // MARK: - Helpers

    private func handleSelectApp(bundleID: String) {
        guard !bundleID.isEmpty else { return }
        if NSEvent.modifierFlags.contains(.command) {
            tooltipBundleID = nil
            if selectedBundleIDs.contains(bundleID) {
                selectedBundleIDs.remove(bundleID)
            } else {
                selectedBundleIDs.insert(bundleID)
            }
        } else {
            selectedBundleIDs.removeAll()
            tooltipBundleID = (tooltipBundleID == bundleID) ? nil : bundleID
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
        let totalApps = HomeScreenLayoutEditor.totalAppCount(in: layout) - layout.dock.count
        if isEditingOrPreviewing {
            return L("正在整理：\(layout.pages.count) 页 · \(totalApps) 个应用 · \(totalFolders) 个文件夹（直接拖动图标跨页或叠放建文件夹）", "Editing: \(layout.pages.count) pages · \(totalApps) apps · \(totalFolders) folders (drag icons across pages or stack to create folders)")
        }
        return L("真机当前主屏：\(layout.pages.count) 页 · \(totalApps) 个应用 · \(totalFolders) 个文件夹 · \(totalWidgets) 个小组件 · 拖动图标即开始整理", "Home Screen: \(layout.pages.count) pages · \(totalApps) apps · \(totalFolders) folders · \(totalWidgets) widgets · Drag any icon to organize")
    }
}
