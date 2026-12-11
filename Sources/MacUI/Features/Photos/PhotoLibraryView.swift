import AppKit
import DesignTokens
import DeviceModels
import IPCClient
import NativeBridges
import SwiftUI

/// Human-First Gallery-Grade Photos Workspace:
/// - Clean 2-row top bar (ZERO multi-banner stacking; 85%+ screen space for photos!)
/// - Unified "暗房去重" entry (merges Vision Triage + Darkroom — never guess which button to click first)
/// - Real PhotoKit EXIF capture dates, true Apple `photoScreenshot` & `isFavorite` filters when authorized
/// - Native macOS interactions: `Shift+Click` range select, `⌫` delete to 30-day Recently Deleted, `Space` Lightbox, `ESC` clear, `⌘A` select all
/// - Unified Bottom Floating Action Bar with 3 unmistakable human verbs:
///   「仅导出备份」 · 「归档并删除」 · 「移入最近删除 (⌫)」(zero Mac SSD junk copies!)
public struct PhotoLibraryView: View {
    @Environment(\.colorScheme) private var scheme
    let store: NestCleanAppStore
    let initialFilter: PhotoRouteFilter

    private enum GallerySurfaceMode: String, CaseIterable, Identifiable {
        case timeline = "时间轴"
        case timeMachine = "时光机"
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
        let yearMonth: String      // "2026-12"
        let displayTitle: String   // "2026 年 12 月"
        let shortLabel: String     // "26/12月"
        let items: [DeviceMediaItem]
        let totalBytes: Int64
        var id: String { yearMonth }
    }

    @State private var surfaceMode: GallerySurfaceMode = .timeline
    @State private var subFilter: SmartSubFilter = .all
    @State private var tileSizeLevel: Double = 150
    @State private var hoveredPath: String?
    @State private var lastAnchorPath: String?
    @State private var isExecutingAction = false
    @State private var showConfirmDirectDelete = false
    @State private var showConfirmArchiveDelete = false
    @State private var pendingScrollTargetMonth: String?

    public init(store: NestCleanAppStore, initialFilter: PhotoRouteFilter = .all) {
        self.store = store
        self.initialFilter = initialFilter
        switch initialFilter {
        case .all: _subFilter = State(initialValue: .all)
        case .photosOnly: _subFilter = State(initialValue: .photos)
        case .videosOnly, .largeVideos: _subFilter = State(initialValue: .videos)
        }
    }

    private var activeAllItems: [DeviceMediaItem] {
        store.activeDeviceMediaItems
    }

    private var selectedPaths: Set<String> { store.stagedMediaPaths }

    private var filteredItems: [DeviceMediaItem] {
        let all = activeAllItems
        let base: [DeviceMediaItem]
        switch subFilter {
        case .all:
            base = all
        case .photos:
            base = all.filter { $0.kind == "photo" }
        case .videos:
            return all.filter { $0.kind == "video" }.sorted { $0.byteSize > $1.byteSize }
        case .screenshots:
            base = all.filter { store.isTrueScreenshot($0) }
        case .favorites:
            base = all.filter { store.isFavoritePhoto($0) }
        case .heavyOriginals:
            return all.filter { $0.kind == "photo" && $0.byteSize >= 4_000_000 }.sorted { $0.byteSize > $1.byteSize }
        }
        // Zero-allocation O(1) newest-first sort using real PhotoKit EXIF dates when available!
        return base.sorted { a, b in
            let ka = store.effectiveSortTimestamp(for: a)
            let kb = store.effectiveSortTimestamp(for: b)
            if ka != kb { return ka > kb }
            return a.filename > b.filename
        }
    }

    private var timelineSections: [TimelineMonthSection] {
        let grouped = Dictionary(grouping: filteredItems) { store.effectiveYearMonth(for: $0) }
        return grouped.map { ym, list in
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
    }

    private var selectedItemsInView: [DeviceMediaItem] {
        activeAllItems.filter { selectedPaths.contains($0.path) }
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

                // Strict single-banner rule: at most ONE amber banner ONLY when setup/unlock is needed!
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
                        items: activeAllItems,
                        onJumpToYearMonth: { ym in
                            subFilter = .all
                            surfaceMode = .timeline
                            pendingScrollTargetMonth = ym
                        },
                        onOpenLightbox: { item in
                            store.lightboxMediaPath = item.path
                        }
                    )
                } else if filteredItems.isEmpty {
                    emptyFilterState
                } else if subFilter == .videos {
                    cinemaVideoGalleryView
                } else {
                    editorialTimelineGallery
                }
            }

            // Unified Bottom Floating Selection Action Bar (Apple Photos style — zero ambiguity!)
            if !selectedPaths.isEmpty {
                bottomSelectionActionBar
                    .padding(.bottom, 20)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.18), value: selectedPaths.isEmpty)
        .onChange(of: initialFilter) { _, newVal in
            switch newVal {
            case .all: subFilter = .all
            case .photosOnly: subFilter = .photos
            case .videosOnly, .largeVideos: subFilter = .videos
            }
        }
        .onKeyPress(.space) {
            if let path = hoveredPath ?? lastAnchorPath ?? selectedPaths.first ?? filteredItems.first?.path {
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
        return "\(favWarning)共 \(selectedPaths.count) 项（\(ByteFormat.gbString(selectedTotalBytes))）将直接移入苹果官方 30 天「最近删除」（不在 Mac 额外留存废片副本，30 天内随时可恢复）。"
    }

    // MARK: - 1. Clean 2-Row Top Bar (85%+ Screen Returned to Photos!)

    private var cleanTwoRowTopBar: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                // Title + Count + Surface Switch (时间轴 | 时光机)
                HStack(spacing: 12) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("照片")
                            .font(NestFont.pageTitle)
                            .foregroundStyle(NestColors.textPrimary)
                        if !activeAllItems.isEmpty || store.deviceMediaIndex != nil {
                            let pCount = activeAllItems.filter { $0.kind == "photo" }.count
                            let vCount = activeAllItems.filter { $0.kind == "video" }.count
                            let totalB = activeAllItems.reduce(Int64(0)) { $0 + $1.byteSize }
                            Text("\(pCount) 照 · \(vCount) 视频 · \(ByteFormat.gbString(totalB))")
                                .font(NestFont.caption)
                                .monospacedDigit()
                                .foregroundStyle(NestColors.textTertiary)
                        }
                    }

                    HStack(spacing: 2) {
                        ForEach(GallerySurfaceMode.allCases) { m in
                            let active = surfaceMode == m
                            Button {
                                surfaceMode = m
                            } label: {
                                Text(m.rawValue)
                                    .font(active ? NestFont.captionMedium : NestFont.caption)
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

                // Compact Recently Deleted pill (replaces bulky blue banner!)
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

                // Compact Ready-Channel Pill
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

                // Unified "暗房去重" CTA (merges Vision Triage + Darkroom into ONE unmistakable entry!)
                unifiedDarkroomButton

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

            // Row 2: Smart Filters + Density Zoom Slider + Select All
            if surfaceMode == .timeline {
                HStack(spacing: 6) {
                    ForEach(SmartSubFilter.allCases) { f in
                        let cnt = countForSubFilter(f)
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
                            Slider(value: $tileSizeLevel, in: 98...236)
                                .controlSize(.mini)
                                .frame(width: 82)
                            Image(systemName: "square.grid.2x2")
                                .font(.system(size: 10.5))
                                .foregroundStyle(NestColors.textTertiary)
                        }
                        .padding(.trailing, 8)
                    }

                    if !filteredItems.isEmpty {
                        let allFilteredPaths = Set(filteredItems.map(\.path))
                        let isAllSelected = !allFilteredPaths.isEmpty && allFilteredPaths.isSubset(of: selectedPaths)
                        Button(isAllSelected ? "取消全选" : "全选 (\(filteredItems.count))") {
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

    @ViewBuilder
    private var unifiedDarkroomButton: some View {
        let groupCount = store.scanSummary?.similarityGroups.count ?? 0
        let clutterCount = (store.scanSummary?.bucketItems[.blurryPhotos]?.count ?? 0)
            + (store.scanSummary?.bucketItems[.oldScreenshots]?.count ?? 0)
        let totalFindings = groupCount + clutterCount

        if store.isRunningDeviceVisionTriage {
            Button {
                store.showCinemaReview = true
            } label: {
                HStack(spacing: 5) {
                    ProgressView().controlSize(.mini)
                    if let prog = store.deviceVisionProgress {
                        Text("去重体检 \(prog.done)/\(prog.total)…").monospacedDigit()
                    } else {
                        Text("去重体检中…")
                    }
                }
            }
            .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
        } else {
            Button {
                store.showCinemaReview = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "sparkles").font(.system(size: 11))
                    if totalFindings > 0 {
                        Text("暗房待审 · \(groupCount > 0 ? "\(groupCount) 组相似" : "\(clutterCount) 张废片")")
                            .monospacedDigit()
                    } else {
                        Text("暗房去重筛选")
                    }
                }
            }
            .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
        }
    }

    // MARK: - 2. Unified Bottom Floating Action Bar (Clear, Unmistakable Human Verbs!)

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
                    Text(store.transaction.statusLine.isEmpty ? "正在处理所选照片…" : store.transaction.statusLine)
                        .font(NestFont.captionMedium)
                        .foregroundStyle(NestColors.textSecondary)
                        .lineLimit(1)
                }
            } else {
                // Action 1: Export Backup ONLY (never deletes from phone!)
                Button("仅导出备份") {
                    runExportOnlySelected()
                }
                .buttonStyle(NestSubtleGlassButtonStyle(compact: true))

                // Action 2: Archive to Mac + Verify + Move to Recently Deleted (for precious photos/videos!)
                Button("归档并删除") {
                    showConfirmArchiveDelete = true
                }
                .buttonStyle(NestSubtleGlassButtonStyle(compact: true))

                // Action 3: Move Directly to 30-day Recently Deleted (for junk/screenshots — zero Mac SSD waste!)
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

    // MARK: - 3. Edge-to-Edge Editorial Timeline Gallery + Right Scrubber

    private var editorialTimelineGallery: some View {
        let sections = timelineSections
        let orderedAllPaths = filteredItems.map(\.path)
        let minCol = CGFloat(tileSizeLevel)
        let rowHeight = CGFloat(tileSizeLevel * 0.88)

        return ScrollViewReader { proxy in
            ZStack(alignment: .trailing) {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 18, pinnedViews: [.sectionHeaders]) {
                        ForEach(sections) { sec in
                            Section {
                                LazyVGrid(
                                    columns: [GridItem(.adaptive(minimum: minCol, maximum: minCol + 42), spacing: 3)],
                                    spacing: 3
                                ) {
                                    ForEach(sec.items) { item in
                                        galleryTile(item: item, height: rowHeight, orderedPaths: orderedAllPaths)
                                    }
                                }
                                .padding(.horizontal, 28)
                            } header: {
                                timelineSectionHeader(sec)
                            }
                            .id(sec.yearMonth)
                        }
                    }
                    .padding(.top, 8)
                    .padding(.bottom, 86)
                    .padding(.trailing, sections.count > 1 ? 48 : 0)
                }

                if sections.count > 1 {
                    VStack(spacing: 3) {
                        ForEach(sections.prefix(18)) { sec in
                            Button {
                                withAnimation(.easeInOut(duration: 0.25)) {
                                    proxy.scrollTo(sec.yearMonth, anchor: .top)
                                }
                            } label: {
                                Text(sec.shortLabel)
                                    .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                                    .foregroundStyle(NestColors.textSecondary)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 3)
                                    .background(NestColors.elevatedSurface(for: scheme).opacity(0.86), in: Capsule())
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
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                        withAnimation(.easeInOut(duration: 0.25)) {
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
        .padding(.horizontal, 28)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial)
    }

    private func galleryTile(item: DeviceMediaItem, height: CGFloat, orderedPaths: [String]) -> some View {
        let isSelected = selectedPaths.contains(item.path)
        let isHovered = hoveredPath == item.path
        let isFav = store.isFavoritePhoto(item)
        let ext = (item.filename as NSString).pathExtension.uppercased()

        return ZStack {
            DeviceMediaThumbnailView(
                item: item,
                udid: store.overview?.device.udid,
                client: store.client,
                height: height
            )
            .frame(maxWidth: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .strokeBorder(isSelected ? NestColors.persimmon : .clear, lineWidth: 2.2)
            )

            if isSelected || isHovered || isFav {
                VStack {
                    HStack {
                        if isHovered {
                            Button {
                                store.lightboxMediaPath = item.path
                            } label: {
                                Image(systemName: "arrow.up.left.and.arrow.down.right")
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .frame(width: 22, height: 22)
                                    .background(Color.black.opacity(0.55), in: Circle())
                            }
                            .buttonStyle(.plain)
                            .help("灯箱查看高清大图与 EXIF（空格）")
                        } else if isFav {
                            Image(systemName: "heart.fill")
                                .font(.system(size: 10))
                                .foregroundStyle(.white)
                                .shadow(color: .black.opacity(0.6), radius: 3)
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
                        .background(
                            LinearGradient(colors: [.clear, .black.opacity(0.68)], startPoint: .top, endPoint: .bottom)
                        )
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            }
        }
        .scaleEffect(isSelected ? 0.965 : 1.0)
        .animation(.easeOut(duration: 0.14), value: isSelected)
        .contentShape(Rectangle())
        .onHover { h in
            hoveredPath = h ? item.path : (hoveredPath == item.path ? nil : hoveredPath)
        }
        .onTapGesture(count: 2) {
            store.lightboxMediaPath = item.path
        }
        .onTapGesture(count: 1) {
            handleTileSelectionTap(path: item.path, orderedPaths: orderedPaths)
        }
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
        let maxBytes = Double(max(1, filteredItems.map(\.byteSize).max() ?? 1))
        let orderedPaths = filteredItems.map(\.path)
        return ScrollView {
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 240, maximum: 300), spacing: 14)],
                spacing: 16
            ) {
                ForEach(filteredItems) { item in
                    let isSelected = selectedPaths.contains(item.path)
                    VStack(alignment: .leading, spacing: 8) {
                        ZStack(alignment: .topTrailing) {
                            DeviceMediaThumbnailView(
                                item: item,
                                udid: store.overview?.device.udid,
                                client: store.client,
                                height: 148
                            )
                            .frame(maxWidth: .infinity)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(isSelected ? NestColors.persimmon : NestColors.hairline(for: scheme), lineWidth: isSelected ? 2.2 : 0.6)
                            )

                            NestCheckCircle(isSelected: isSelected)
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
                    .onTapGesture(count: 2) { store.lightboxMediaPath = item.path }
                    .onTapGesture(count: 1) { handleTileSelectionTap(path: item.path, orderedPaths: orderedPaths) }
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

    private func countForSubFilter(_ f: SmartSubFilter) -> Int {
        let items = activeAllItems
        switch f {
        case .all: return items.count
        case .photos: return items.filter { $0.kind == "photo" }.count
        case .videos: return items.filter { $0.kind == "video" }.count
        case .screenshots: return items.filter { store.isTrueScreenshot($0) }.count
        case .favorites: return items.filter { store.isFavoritePhoto($0) }.count
        case .heavyOriginals: return items.filter { $0.kind == "photo" && $0.byteSize >= 4_000_000 }.count
        }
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
        cache.countLimit = 320
        durationCache.countLimit = 320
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
            maxPixelSize: 420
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
