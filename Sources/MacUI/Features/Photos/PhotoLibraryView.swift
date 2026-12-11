import AppKit
import DesignTokens
import DeviceModels
import IPCClient
import NativeBridges
import SwiftUI

/// Buttery-Smooth 120fps Gallery-Grade Photos Workspace:
/// - True single-grid virtualization (NO LazyVGrid nested inside LazyVStack!)
/// - Cached filtered items & month sections (ZERO O(N log N) sort or grouping on hover/scroll!)
/// - Isolated per-cell hover state (`GalleryPhotoCellView`) so hovering while scrolling NEVER invalidates parent body!
/// - Solid opaque section headers (eliminating expensive live `.ultraThinMaterial` blur passes during scroll)
/// - Unified 3-mode segmented switch (`时间轴 · 时光机 · 智能去重`) + Unified Bottom Floating Action Bar
public struct PhotoLibraryView: View {
    @Environment(\.colorScheme) private var scheme
    let store: NestCleanAppStore
    let initialFilter: PhotoRouteFilter

    private enum GallerySurfaceMode: String, CaseIterable, Identifiable {
        case timeline = "时间轴"
        case timeMachine = "时光机"
        case duplicates = "智能去重"
        var id: String { rawValue }
    }

    private enum SmartSubFilter: String, CaseIterable, Identifiable {
        case all = "全部"
        case photos = "照片"
        case videos = "视频"
        case screenshots = "截屏"
        case favorites = "收藏"
        case heavyOriginals = "大原图"
        var id: String { rawValue }
    }

    private struct TimelineMonthSection: Identifiable {
        let yearMonth: String
        let displayTitle: String
        let shortLabel: String
        let items: [DeviceMediaItem]
        let totalBytes: Int64
        var id: String { yearMonth }
    }

    private struct CachedGalleryModel {
        var filteredItems: [DeviceMediaItem] = []
        var orderedPaths: [String] = []
        var sections: [TimelineMonthSection] = []
        var maxVideoBytes: Double = 1
        var counts: [SmartSubFilter: Int] = [:]
        var activePhotoCount: Int = 0
        var activeVideoCount: Int = 0
        var activeTotalBytes: Int64 = 0
    }

    @State private var surfaceMode: GallerySurfaceMode = .timeline
    @State private var subFilter: SmartSubFilter = .all
    @State private var tileSizeLevel: Double = 150
    @State private var lastAnchorPath: String?
    @State private var isExecutingAction = false
    @State private var showConfirmDirectDelete = false
    @State private var showConfirmArchiveDelete = false
    @State private var pendingScrollTargetMonth: String?
    @State private var gallery = CachedGalleryModel()

    public init(store: NestCleanAppStore, initialFilter: PhotoRouteFilter = .all) {
        self.store = store
        self.initialFilter = initialFilter
        switch initialFilter {
        case .all: _subFilter = State(initialValue: .all)
        case .photosOnly: _subFilter = State(initialValue: .photos)
        case .videosOnly, .largeVideos: _subFilter = State(initialValue: .videos)
        case .duplicates:
            _subFilter = State(initialValue: .all)
            _surfaceMode = State(initialValue: .duplicates)
        }
    }

    private var selectedPaths: Set<String> { store.stagedMediaPaths }

    /// Stable lightweight fingerprint so we rebuild `gallery` ONLY when underlying data or filter genuinely changes (NEVER on hover or scroll!).
    private var dataRebuildKey: String {
        let idxKey = store.deviceMediaIndex?.indexedAt ?? "nil"
        let itemCount = store.deviceMediaIndex?.items.count ?? 0
        let trashedCount = store.trashedMediaPaths.count
        let pkCount = store.photoKitMetadataByFilename.count
        return "\(idxKey):\(itemCount):\(trashedCount):\(pkCount):\(subFilter.rawValue)"
    }

    private func rebuildGalleryCache() {
        let active = store.activeDeviceMediaItems

        var photoCount = 0
        var videoCount = 0
        var shotCount = 0
        var favCount = 0
        var heavyCount = 0
        var totalB: Int64 = 0

        for it in active {
            totalB += it.byteSize
            if it.kind == "video" {
                videoCount += 1
            } else {
                photoCount += 1
                if it.byteSize >= 4_000_000 { heavyCount += 1 }
            }
            if store.isTrueScreenshot(it) { shotCount += 1 }
            if store.isFavoritePhoto(it) { favCount += 1 }
        }

        let filtered: [DeviceMediaItem]
        switch subFilter {
        case .all:
            filtered = active.sorted { a, b in
                let ka = store.effectiveSortTimestamp(for: a)
                let kb = store.effectiveSortTimestamp(for: b)
                return ka != kb ? ka > kb : a.filename > b.filename
            }
        case .photos:
            filtered = active.filter { $0.kind == "photo" }.sorted { a, b in
                let ka = store.effectiveSortTimestamp(for: a)
                let kb = store.effectiveSortTimestamp(for: b)
                return ka != kb ? ka > kb : a.filename > b.filename
            }
        case .videos:
            filtered = active.filter { $0.kind == "video" }.sorted { $0.byteSize > $1.byteSize }
        case .screenshots:
            filtered = active.filter { store.isTrueScreenshot($0) }.sorted { a, b in
                let ka = store.effectiveSortTimestamp(for: a)
                let kb = store.effectiveSortTimestamp(for: b)
                return ka != kb ? ka > kb : a.filename > b.filename
            }
        case .favorites:
            filtered = active.filter { store.isFavoritePhoto($0) }.sorted { a, b in
                let ka = store.effectiveSortTimestamp(for: a)
                let kb = store.effectiveSortTimestamp(for: b)
                return ka != kb ? ka > kb : a.filename > b.filename
            }
        case .heavyOriginals:
            filtered = active.filter { $0.kind == "photo" && $0.byteSize >= 4_000_000 }.sorted { $0.byteSize > $1.byteSize }
        }

        let grouped = Dictionary(grouping: filtered) { store.effectiveYearMonth(for: $0) }
        let sections = grouped.map { ym, list in
            let title: String
            let short: String
            if ym.count == 7 {
                let y = String(ym.prefix(4))
                let m = Int(ym.suffix(2)) ?? 1
                title = "\(y) 年 \(m) 月"
                short = "\(String(y.suffix(2)))/\(m)月"
            } else {
                title = "更早记录"
                short = "更早"
            }
            return TimelineMonthSection(
                yearMonth: ym,
                displayTitle: title,
                shortLabel: short,
                items: list,
                totalBytes: list.reduce(0) { $0 + $1.byteSize }
            )
        }.sorted { $0.yearMonth > $1.yearMonth }

        self.gallery = CachedGalleryModel(
            filteredItems: filtered,
            orderedPaths: filtered.map(\.path),
            sections: sections,
            maxVideoBytes: Double(max(1, filtered.map(\.byteSize).max() ?? 1)),
            counts: [
                .all: active.count,
                .photos: photoCount,
                .videos: videoCount,
                .screenshots: shotCount,
                .favorites: favCount,
                .heavyOriginals: heavyCount,
            ],
            activePhotoCount: photoCount,
            activeVideoCount: videoCount,
            activeTotalBytes: totalB
        )
    }

    private var selectedItemsInView: [DeviceMediaItem] {
        store.activeDeviceMediaItems.filter { selectedPaths.contains($0.path) }
    }

    private var selectedTotalBytes: Int64 {
        selectedItemsInView.reduce(0) { $0 + $1.byteSize }
    }

    private var selectedFavoriteCount: Int {
        selectedItemsInView.filter { store.isFavoritePhoto($0) }.count
    }

    public var body: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                cleanTwoRowTopBar

                if needsExpandedPreflightBanner {
                    expandedPreflightBanner
                        .padding(.horizontal, 28)
                        .padding(.bottom, 10)
                }

                NestHairlineDivider()

                if store.isIndexingDeviceMedia && store.deviceMediaIndex == nil {
                    VStack(spacing: 10) {
                        ProgressView()
                        Text("正在读取 iPhone 相机胶卷…")
                            .font(NestFont.body)
                            .foregroundStyle(NestColors.textSecondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if surfaceMode == .timeMachine {
                    PhotoTimeMachineView(
                        store: store,
                        items: store.activeDeviceMediaItems,
                        onJumpToYearMonth: { ym in
                            subFilter = .all
                            surfaceMode = .timeline
                            pendingScrollTargetMonth = ym
                        },
                        onOpenLightbox: { item in
                            store.lightboxMediaPath = item.path
                        }
                    )
                } else if surfaceMode == .duplicates {
                    PhotoDuplicateReviewView(store: store) { remotePath in
                        store.lightboxMediaPath = remotePath
                    }
                } else if gallery.filteredItems.isEmpty {
                    emptyFilterState
                } else if subFilter == .videos {
                    cinemaVideoGalleryView
                } else {
                    editorialTimelineGallery
                }
            }

            if !selectedPaths.isEmpty {
                bottomSelectionActionBar
                    .padding(.bottom, 20)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.16), value: selectedPaths.isEmpty)
        .onAppear {
            rebuildGalleryCache()
        }
        .onChange(of: dataRebuildKey) { _, _ in
            rebuildGalleryCache()
        }
        .onChange(of: initialFilter) { _, newVal in
            switch newVal {
            case .all:
                surfaceMode = .timeline
                subFilter = .all
            case .photosOnly:
                surfaceMode = .timeline
                subFilter = .photos
            case .videosOnly, .largeVideos:
                surfaceMode = .timeline
                subFilter = .videos
            case .duplicates:
                surfaceMode = .duplicates
            }
        }
        .onKeyPress(.space) {
            if let path = lastAnchorPath ?? selectedPaths.first ?? gallery.filteredItems.first?.path {
                store.lightboxMediaPath = path
                return .handled
            }
            return .ignored
        }
        .onKeyPress(.delete) {
            guard !selectedPaths.isEmpty, !isExecutingAction else { return .ignored }
            showConfirmDirectDelete = true
            return .handled
        }
        .onKeyPress(.escape) {
            if !selectedPaths.isEmpty {
                store.stagedMediaPaths.removeAll()
                return .handled
            }
            return .ignored
        }
        .task {
            if store.deviceMediaIndex == nil && store.overview != nil {
                await store.refreshDeviceMediaIndex()
            }
        }
        .alert("将所选 \(selectedPaths.count) 项直接移入「最近删除」？", isPresented: $showConfirmDirectDelete) {
            Button("取消", role: .cancel) {}
            Button("移入 30 天「最近删除」", role: .destructive) {
                runDirectDeleteSelected()
            }
        } message: {
            Text(directDeleteAlertMessage)
        }
        .alert("先归档至 Mac 再移入「最近删除」？", isPresented: $showConfirmArchiveDelete) {
            Button("取消", role: .cancel) {}
            Button("归档核对并删除 \(selectedPaths.count) 项", role: .destructive) {
                runArchiveAndDeleteSelected()
            }
        } message: {
            Text("会先将这 \(selectedPaths.count) 项（\(ByteFormat.gbString(selectedTotalBytes))）无损备份至「\(store.archiveDirectory.lastPathComponent)」并逐字节校验，校验全部通过后再移入 30 天「最近删除」。")
        }
    }

    private var directDeleteAlertMessage: String {
        let favWarning = selectedFavoriteCount > 0
            ? "⚠️ 其中包含 \(selectedFavoriteCount) 张你「收藏 ♥」的照片，请确认是否一并删除。\n"
            : ""
        return "\(favWarning)共 \(selectedPaths.count) 项（\(ByteFormat.gbString(selectedTotalBytes))）将直接移入苹果官方 30 天「最近删除」（不在 Mac 额外留存副本，30 天内随时可恢复）。"
    }

    // MARK: - 1. Clean 2-Row Top Bar

    private var cleanTwoRowTopBar: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                HStack(spacing: 12) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("照片")
                            .font(NestFont.pageTitle)
                            .foregroundStyle(NestColors.textPrimary)
                        if store.deviceMediaIndex != nil {
                            Text("\(gallery.activePhotoCount) 照 · \(gallery.activeVideoCount) 视频 · \(ByteFormat.gbString(gallery.activeTotalBytes))")
                                .font(NestFont.caption)
                                .monospacedDigit()
                                .foregroundStyle(NestColors.textTertiary)
                        }
                    }

                    HStack(spacing: 2) {
                        ForEach(GallerySurfaceMode.allCases) { m in
                            let active = surfaceMode == m
                            let dupCount = store.scanSummary?.similarityGroups.count ?? 0
                            Button {
                                surfaceMode = m
                            } label: {
                                HStack(spacing: 4) {
                                    Text(m.rawValue)
                                        .font(active ? NestFont.captionMedium : NestFont.caption)
                                    if m == .duplicates && dupCount > 0 {
                                        Text("\(dupCount)")
                                            .font(.system(size: 10, weight: .semibold).monospacedDigit())
                                            .foregroundStyle(NestColors.persimmon)
                                    }
                                }
                                .foregroundStyle(active ? NestColors.textPrimary : NestColors.textSecondary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4.5)
                                .background(active ? NestColors.elevatedSurface(for: scheme) : .clear, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(2.5)
                    .background(NestColors.bentoTileFill(for: scheme), in: Capsule())
                }

                Spacer()

                if store.recentlyDeletedPendingEmptyCount > 0 {
                    Button {
                        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Photos.app"))
                    } label: {
                        HStack(spacing: 5) {
                            Circle().fill(NestColors.cobalt).frame(width: 6, height: 6)
                            Text("最近删除 \(store.recentlyDeletedPendingEmptyCount)")
                                .font(NestFont.caption)
                                .monospacedDigit()
                                .foregroundStyle(NestColors.textSecondary)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4.5)
                        .background(NestColors.bentoTileFill(for: scheme), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .help("点击打开 Mac「照片」彻底清空 30 天最近删除以立即释放空间")
                }

                if !needsExpandedPreflightBanner, let pillText = compactReadyChannelLabel {
                    Button {
                        store.showPhotoDeleteHandoffModal = true
                    } label: {
                        HStack(spacing: 5) {
                            Circle().fill(NestColors.celadon).frame(width: 6, height: 6)
                            Text(pillText)
                                .font(NestFont.caption)
                                .foregroundStyle(NestColors.textSecondary)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4.5)
                        .background(NestColors.bentoTileFill(for: scheme), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .help("管理 iCloud 同步删除 / 手机快捷指令通道")
                }

                Button {
                    Task {
                        await store.refreshDeviceMediaIndex(forceRefresh: true)
                        await store.refreshPhotoKitMetadataIndex()
                    }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11.5))
                }
                .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                .help("刷新照片与拍摄日期")
            }

            if surfaceMode == .timeline {
                HStack(spacing: 6) {
                    ForEach(SmartSubFilter.allCases) { f in
                        let cnt = gallery.counts[f] ?? 0
                        let active = subFilter == f
                        Button {
                            subFilter = f
                        } label: {
                            HStack(spacing: 4) {
                                if f == .favorites {
                                    Image(systemName: "heart.fill")
                                        .font(.system(size: 9))
                                        .foregroundStyle(active ? NestColors.persimmon : NestColors.textTertiary)
                                }
                                Text(f.rawValue)
                                    .font(active ? NestFont.captionMedium : NestFont.caption)
                                if cnt > 0 {
                                    Text("\(cnt)")
                                        .font(.system(size: 10.5).monospacedDigit())
                                        .foregroundStyle(NestColors.textTertiary)
                                }
                            }
                            .foregroundStyle(active ? NestColors.textPrimary : NestColors.textTertiary)
                            .padding(.horizontal, 9.5)
                            .padding(.vertical, 4)
                            .background(
                                active ? NestColors.selectionFill(for: scheme) : Color.clear,
                                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    Spacer()

                    if subFilter != .videos {
                        HStack(spacing: 6) {
                            Image(systemName: "square.grid.3x3")
                                .font(.system(size: 10))
                                .foregroundStyle(NestColors.textTertiary)
                            Slider(value: $tileSizeLevel, in: 100...232, step: 12)
                                .controlSize(.mini)
                                .frame(width: 82)
                            Image(systemName: "square.grid.2x2")
                                .font(.system(size: 10.5))
                                .foregroundStyle(NestColors.textTertiary)
                        }
                        .padding(.trailing, 8)
                    }

                    if !gallery.filteredItems.isEmpty {
                        let allFilteredPaths = Set(gallery.orderedPaths)
                        let isAllSelected = !allFilteredPaths.isEmpty && allFilteredPaths.isSubset(of: selectedPaths)
                        Button(isAllSelected ? "取消全选" : "全选 (\(gallery.filteredItems.count))") {
                            if isAllSelected {
                                store.stagedMediaPaths.subtract(allFilteredPaths)
                            } else {
                                store.stagedMediaPaths.formUnion(allFilteredPaths)
                            }
                        }
                        .buttonStyle(.plain)
                        .font(NestFont.captionMedium)
                        .foregroundStyle(NestColors.persimmon)
                        .keyboardShortcut("a", modifiers: .command)
                    }
                }
            }
        }
        .padding(.horizontal, 28)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    // MARK: - 2. Unified Bottom Floating Action Bar

    private var bottomSelectionActionBar: some View {
        HStack(spacing: 14) {
            HStack(spacing: 8) {
                Text("已选 \(selectedPaths.count) 项")
                    .font(NestFont.bodyMedium)
                    .monospacedDigit()
                    .foregroundStyle(NestColors.textPrimary)
                Text(ByteFormat.gbString(selectedTotalBytes))
                    .font(NestFont.caption)
                    .monospacedDigit()
                    .foregroundStyle(NestColors.textTertiary)
                Button("取消") {
                    store.stagedMediaPaths.removeAll()
                }
                .buttonStyle(.plain)
                .font(NestFont.caption)
                .foregroundStyle(NestColors.textTertiary)
            }

            NestHairlineDivider(vertical: true).frame(height: 18)

            if isExecutingAction {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.mini)
                    Text(store.transaction.statusLine.isEmpty ? "正在处理所选项目…" : store.transaction.statusLine)
                        .font(NestFont.captionMedium)
                        .foregroundStyle(NestColors.textSecondary)
                        .lineLimit(1)
                }
            } else {
                Button("仅导出备份") {
                    runExportOnlySelected()
                }
                .buttonStyle(NestSubtleGlassButtonStyle(compact: true))

                Button("归档并删除") {
                    showConfirmArchiveDelete = true
                }
                .buttonStyle(NestSubtleGlassButtonStyle(compact: true))

                Button {
                    showConfirmDirectDelete = true
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "trash").font(.system(size: 11))
                        Text("移入最近删除")
                    }
                    .font(NestFont.captionMedium)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 6.5)
                    .background(NestColors.persimmon, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .nestFloatingGlass(cornerRadius: 999)
        .shadow(color: .black.opacity(scheme == .dark ? 0.45 : 0.16), radius: 18, y: 8)
    }

    // MARK: - 3. Single-Grid 120fps True-Virtualized Timeline Gallery (NO nested LazyVStack+LazyVGrid!)

    private var editorialTimelineGallery: some View {
        let sections = gallery.sections
        let orderedPaths = gallery.orderedPaths
        let minCol = CGFloat(tileSizeLevel)
        let rowHeight = CGFloat(tileSizeLevel * 0.88)
        let udid = store.overview?.device.udid

        return ScrollViewReader { proxy in
            ZStack(alignment: .trailing) {
                ScrollView {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: minCol, maximum: minCol + 42), spacing: 3)],
                        spacing: 3,
                        pinnedViews: [.sectionHeaders]
                    ) {
                        ForEach(sections) { sec in
                            Section {
                                ForEach(sec.items) { item in
                                    GalleryPhotoCellView(
                                        item: item,
                                        udid: udid,
                                        client: store.client,
                                        height: rowHeight,
                                        isSelected: selectedPaths.contains(item.path),
                                        isFavorite: store.isFavoritePhoto(item),
                                        onSelectTap: {
                                            handleTileSelectionTap(path: item.path, orderedPaths: orderedPaths)
                                        },
                                        onOpenLightbox: {
                                            store.lightboxMediaPath = item.path
                                        }
                                    )
                                }
                            } header: {
                                timelineSectionHeader(sec)
                            }
                            .id(sec.yearMonth)
                        }
                    }
                    .padding(.horizontal, 28)
                    .padding(.top, 6)
                    .padding(.bottom, 86)
                    .padding(.trailing, sections.count > 1 ? 44 : 0)
                }

                if sections.count > 1 {
                    VStack(spacing: 3) {
                        ForEach(sections.prefix(18)) { sec in
                            Button {
                                withAnimation(.easeInOut(duration: 0.22)) {
                                    proxy.scrollTo(sec.yearMonth, anchor: .top)
                                }
                            } label: {
                                Text(sec.shortLabel)
                                    .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                                    .foregroundStyle(NestColors.textSecondary)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 3)
                                    .background(NestColors.elevatedSurface(for: scheme), in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.trailing, 8)
                }
            }
            .onAppear {
                if let target = pendingScrollTargetMonth {
                    pendingScrollTargetMonth = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                        withAnimation(.easeInOut(duration: 0.22)) {
                            proxy.scrollTo(target, anchor: .top)
                        }
                    }
                }
            }
        }
    }

    private func timelineSectionHeader(_ sec: TimelineMonthSection) -> some View {
        let secPaths = Set(sec.items.map(\.path))
        let allSelected = !secPaths.isEmpty && secPaths.isSubset(of: selectedPaths)
        let headerBg: Color = scheme == .dark
            ? Color(red: 0.08, green: 0.085, blue: 0.095).opacity(0.96)
            : Color(red: 0.965, green: 0.96, blue: 0.945).opacity(0.96)

        return HStack(spacing: 10) {
            Text(sec.displayTitle)
                .font(NestFont.rowTitle)
                .monospacedDigit()
                .foregroundStyle(NestColors.textPrimary)
            Text("\(sec.items.count) 项 · \(ByteFormat.gbString(sec.totalBytes))")
                .font(NestFont.caption)
                .monospacedDigit()
                .foregroundStyle(NestColors.textTertiary)
            Spacer()
            Button(allSelected ? "取消本月" : "勾选本月") {
                if allSelected {
                    store.stagedMediaPaths.subtract(secPaths)
                } else {
                    store.stagedMediaPaths.formUnion(secPaths)
                }
            }
            .buttonStyle(.plain)
            .font(NestFont.captionMedium)
            .foregroundStyle(allSelected ? NestColors.persimmon : NestColors.textSecondary)
        }
        .padding(.vertical, 9)
        .padding(.top, 6)
        .background(headerBg)
    }

    private func handleTileSelectionTap(path: String, orderedPaths: [String]) {
        let isShiftDown = NSEvent.modifierFlags.contains(.shift)
        if isShiftDown, let anchor = lastAnchorPath {
            let range = PhotoSelectionHelper.rangeSelection(
                orderedPaths: orderedPaths,
                anchor: anchor,
                target: path
            )
            store.stagedMediaPaths.formUnion(range)
        } else {
            store.toggleStagedMedia(path)
            lastAnchorPath = path
        }
    }

    // MARK: - 4. Cinema 16:9 Real-Frame Video Gallery

    private var cinemaVideoGalleryView: some View {
        let maxBytes = gallery.maxVideoBytes
        let orderedPaths = gallery.orderedPaths
        let udid = store.overview?.device.udid

        return ScrollView {
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 240, maximum: 300), spacing: 14)],
                spacing: 16
            ) {
                ForEach(gallery.filteredItems) { item in
                    let isSelected = selectedPaths.contains(item.path)
                    VStack(alignment: .leading, spacing: 8) {
                        ZStack(alignment: .topTrailing) {
                            DeviceMediaThumbnailView(
                                item: item,
                                udid: udid,
                                client: store.client,
                                height: 148
                            )
                            .frame(maxWidth: .infinity)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(isSelected ? NestColors.persimmon : NestColors.hairline(for: scheme), lineWidth: isSelected ? 2.2 : 0.6)
                            )

                            HStack {
                                Button {
                                    store.lightboxMediaPath = item.path
                                } label: {
                                    Image(systemName: "play.circle.fill")
                                        .font(.system(size: 16))
                                        .foregroundStyle(.white.opacity(0.9))
                                        .shadow(color: .black.opacity(0.5), radius: 3)
                                }
                                .buttonStyle(.plain)
                                Spacer()
                                NestCheckCircle(isSelected: isSelected)
                            }
                            .padding(8)
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(item.filename)
                                    .font(NestFont.bodyMedium)
                                    .foregroundStyle(NestColors.textPrimary)
                                    .lineLimit(1)
                                Spacer()
                                Text(ByteFormat.gbString(item.byteSize))
                                    .font(NestFont.rowMetric)
                                    .foregroundStyle(item.isLargeVideo ? NestColors.persimmon : NestColors.textPrimary)
                            }
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(NestColors.barTrack.opacity(0.6))
                                    Capsule()
                                        .fill(item.isLargeVideo ? NestColors.persimmon : NestColors.cobalt)
                                        .frame(width: max(4, geo.size.width * CGFloat(Double(item.byteSize) / maxBytes)))
                                }
                            }
                            .frame(height: 3)
                            Text(store.effectiveYearMonth(for: item))
                                .font(NestFont.caption)
                                .monospacedDigit()
                                .foregroundStyle(NestColors.textTertiary)
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { handleTileSelectionTap(path: item.path, orderedPaths: orderedPaths) }
                }
            }
            .padding(.horizontal, 28)
            .padding(.top, 16)
            .padding(.bottom, 86)
        }
    }

    // MARK: - Actions

    private func runExportOnlySelected() {
        let paths = Array(selectedPaths)
        guard !paths.isEmpty, !isExecutingAction else { return }
        isExecutingAction = true
        Task {
            await store.exportStagedMediaVerified(remotePaths: paths, releaseFromPhone: false)
            isExecutingAction = false
        }
    }

    private func runArchiveAndDeleteSelected() {
        let paths = Array(selectedPaths)
        guard !paths.isEmpty, !isExecutingAction else { return }
        isExecutingAction = true
        Task {
            await store.exportStagedMediaVerified(remotePaths: paths, releaseFromPhone: true)
            isExecutingAction = false
        }
    }

    private func runDirectDeleteSelected() {
        let paths = Array(selectedPaths)
        guard !paths.isEmpty, !isExecutingAction else { return }
        isExecutingAction = true
        Task {
            await store.deleteMediaDirectlyToRecentlyDeleted(remotePaths: paths)
            isExecutingAction = false
        }
    }

    // MARK: - Compact Preflight & Helpers

    private var needsExpandedPreflightBanner: Bool {
        switch store.photoDeletionPreflight {
        case .iCloudNeedsSetup, .deviceLocked: return true
        case .unavailable: return store.overview?.device.isDemo == false
        default: return false
        }
    }

    private var compactReadyChannelLabel: String? {
        switch store.photoDeletionPreflight {
        case .usbDirectReady: return "USB 直删就绪"
        case .iCloudMacPhotoKitReady: return "iCloud 同步删就绪"
        case .checking: return "检测通道…"
        default: return nil
        }
    }

    @ViewBuilder
    private var expandedPreflightBanner: some View {
        switch store.photoDeletionPreflight {
        case .iCloudNeedsSetup, .deviceLocked, .unavailable:
            HStack(spacing: 10) {
                Circle().fill(NestColors.amber).frame(width: 7, height: 7)
                Text(store.photoDeletionPreflight == .deviceLocked
                     ? "提前提示：iPhone 处于锁屏状态，请解锁或授权本机照片库以启用同步删除与真实拍摄时间轴："
                     : "提前提示：手机开启了「iCloud 照片」，建议先授权本机照片库（同步真实多年时间轴 + 直接删入最近删除）：")
                    .font(NestFont.caption)
                    .foregroundStyle(NestColors.textPrimary)
                    .lineLimit(1)
                Spacer()
                Button("授权本机照片库（推荐）") {
                    Task { await store.requestMacPhotoLibraryAccessForDeletion() }
                }
                .buttonStyle(NestPrimaryButtonStyle(compact: true))
                Button("手机快捷指令") {
                    store.showPhotoDeleteHandoffModal = true
                }
                .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(NestColors.amber.opacity(0.11), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        default:
            EmptyView()
        }
    }

    private var emptyFilterState: some View {
        VStack(spacing: 10) {
            Image(systemName: subFilter == .favorites ? "heart" : "photo.on.rectangle")
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(NestColors.textTertiary)
            Text(subFilter == .favorites ? "暂无已识别的收藏照片" : "当前筛选下暂无媒体文件")
                .font(NestFont.rowTitle)
                .foregroundStyle(NestColors.textPrimary)
            Text(subFilter == .favorites
                 ? "授权本机照片库后会自动同步你在 iPhone 上点过 ❤️ 的收藏照片。"
                 : "可切换其他筛选胶囊，或点「时光机」回顾年度记忆。")
                .font(NestFont.caption)
                .foregroundStyle(NestColors.textTertiary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Isolated Per-Cell View: keeps `@State isHovered` 100% local to THIS cell so moving the cursor while scrolling
/// NEVER triggers parent `PhotoLibraryView` recomputation, sorting, or grid diffing!
private struct GalleryPhotoCellView: View {
    let item: DeviceMediaItem
    let udid: String?
    let client: NestCleanClient
    let height: CGFloat
    let isSelected: Bool
    let isFavorite: Bool
    let onSelectTap: () -> Void
    let onOpenLightbox: () -> Void

    @State private var isHovered = false

    var body: some View {
        let ext = (item.filename as NSString).pathExtension.uppercased()

        ZStack {
            DeviceMediaThumbnailView(
                item: item,
                udid: udid,
                client: client,
                height: height
            )
            .frame(maxWidth: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .strokeBorder(isSelected ? NestColors.persimmon : .clear, lineWidth: 2.2)
            )

            if isSelected || isHovered || isFavorite {
                VStack {
                    HStack {
                        if isHovered {
                            Button(action: onOpenLightbox) {
                                Image(systemName: "arrow.up.left.and.arrow.down.right")
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .frame(width: 22, height: 22)
                                    .background(Color.black.opacity(0.58), in: Circle())
                            }
                            .buttonStyle(.plain)
                            .help("灯箱查看高清大图与 EXIF（空格）")
                        } else if isFavorite {
                            Image(systemName: "heart.fill")
                                .font(.system(size: 10))
                                .foregroundStyle(.white)
                                .shadow(color: .black.opacity(0.6), radius: 2)
                        }
                        Spacer()
                        if isSelected || isHovered {
                            NestCheckCircle(isSelected: isSelected)
                                .scaleEffect(0.92)
                        }
                    }
                    .padding(6)

                    Spacer()

                    if isHovered && item.kind != "video" {
                        HStack {
                            Text(ext.isEmpty ? "PHOTO" : ext)
                                .font(.system(size: 9.5, weight: .semibold))
                            Spacer()
                            Text(ByteFormat.gbString(item.byteSize))
                                .font(.system(size: 10, weight: .medium).monospacedDigit())
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3.5)
                        .background(Color.black.opacity(0.55))
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            }
        }
        .scaleEffect(isSelected ? 0.965 : 1.0)
        .contentShape(Rectangle())
        .onHover { h in
            if isHovered != h {
                isHovered = h
            }
        }
        .onTapGesture(perform: onSelectTap)
    }
}

/// On-demand USB AFC photo + video thumbnail loader (throttled to <= 2 concurrent pulls to keep USB 2.0 smooth).
private actor DeviceMediaThumbnailLoader {
    static let shared = DeviceMediaThumbnailLoader()
    private let cache = NSCache<NSString, NSImage>()
    private let durationCache = NSCache<NSString, NSNumber>()
    private var active = 0
    private let maxConcurrent = 2
    private var waiters: [CheckedContinuation<Void, Never>] = []

    init() {
        cache.countLimit = 400
        durationCache.countLimit = 400
    }

    func cachedImmediate(item: DeviceMediaItem, udid: String?) -> MediaPreviewResult? {
        let key = "\(udid ?? "demo")::\(item.path)" as NSString
        guard let hit = cache.object(forKey: key) else { return nil }
        let dur = durationCache.object(forKey: key)?.doubleValue
        return MediaPreviewResult(image: hit, durationSeconds: dur)
    }

    func preview(item: DeviceMediaItem, udid: String?, client: NestCleanClient) async -> MediaPreviewResult? {
        let maxFetchBytes: Int64 = item.kind == "video" ? 80_000_000 : 25_000_000
        guard item.byteSize > 0, item.byteSize <= maxFetchBytes else { return nil }
        let key = "\(udid ?? "demo")::\(item.path)" as NSString
        if let hit = cache.object(forKey: key) {
            let dur = durationCache.object(forKey: key)?.doubleValue
            return MediaPreviewResult(image: hit, durationSeconds: dur)
        }

        await acquire()
        defer { release() }

        if let hit = cache.object(forKey: key) {
            let dur = durationCache.object(forKey: key)?.doubleValue
            return MediaPreviewResult(image: hit, durationSeconds: dur)
        }

        guard let res = try? await client.fetchMediaThumbnail(remotePath: item.path, udid: udid),
              !res.localPath.isEmpty else {
            return nil
        }
        guard let decoded = await ThumbnailCache.shared.preview(
            for: URL(fileURLWithPath: res.localPath),
            maxPixelSize: 380
        ) else {
            return nil
        }
        cache.setObject(decoded.image, forKey: key)
        if let dur = decoded.durationSeconds {
            durationCache.setObject(NSNumber(value: dur), forKey: key)
        }
        return decoded
    }

    private func acquire() async {
        if active < maxConcurrent { active += 1; return }
        await withCheckedContinuation { waiters.append($0) }
    }

    private func release() {
        if let next = waiters.first {
            waiters.removeFirst()
            next.resume()
        } else {
            active = max(0, active - 1)
        }
    }
}

public struct DeviceMediaThumbnailView: View {
    @Environment(\.colorScheme) private var scheme
    let item: DeviceMediaItem
    let udid: String?
    let client: NestCleanClient
    let height: CGFloat
    @State private var image: NSImage?
    @State private var durationSeconds: Double?

    public init(item: DeviceMediaItem, udid: String?, client: NestCleanClient, height: CGFloat = 136) {
        self.item = item
        self.udid = udid
        self.client = client
        self.height = height
    }

    public var body: some View {
        Color.clear
            .frame(height: height)
            .overlay {
                if let image {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    Rectangle()
                        .fill(NestColors.elevatedSurface(for: scheme))
                        .overlay {
                            VStack(spacing: 4) {
                                Image(systemName: item.kind == "video" ? "play.rectangle" : "photo")
                                    .font(.system(size: 18, weight: .light))
                                    .foregroundStyle(NestColors.textTertiary)
                                if item.kind == "video" && item.byteSize > 80_000_000 {
                                    Text("4K 超大视频")
                                        .font(.system(size: 10))
                                        .foregroundStyle(NestColors.textTertiary)
                                }
                            }
                        }
                }
            }
            .clipped()
            .overlay(alignment: .bottomLeading) {
                if item.kind == "video" {
                    HStack(spacing: 4) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 8.5))
                        if let dur = durationSeconds {
                            Text(ThumbnailCache.formatDuration(dur))
                                .font(NestFont.captionMedium)
                                .monospacedDigit()
                        } else {
                            Text(ByteFormat.gbString(item.byteSize))
                                .font(NestFont.captionMedium)
                                .monospacedDigit()
                        }
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6.5)
                    .padding(.vertical, 2.5)
                    .background(Color.black.opacity(0.68), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .padding(6)
                }
            }
            .task(id: "\(udid ?? "")::\(item.path)") {
                if let res = await DeviceMediaThumbnailLoader.shared.preview(item: item, udid: udid, client: client) {
                    image = res.image
                    durationSeconds = res.durationSeconds
                }
            }
    }
}
