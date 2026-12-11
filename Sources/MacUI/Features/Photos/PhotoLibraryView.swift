import DesignTokens
import DeviceModels
import IPCClient
import NativeBridges
import SwiftUI

/// Flagship Gallery-Grade Photos Workspace:
/// - Edge-to-Edge Editorial Timeline Gallery (zero mechanical filename clutter below tiles, 3pt tight gallery rhythm)
/// - Sticky Year-Month Timeline headers with 1-click "选中本月" + Floating Right-Edge Timeline Scrubber
/// - Smooth Density Zoom Slider (⌘- / ⌘+): 8-col dense overview ↔ 5-col gallery ↔ 3-col curation
/// - Dedicated "时光机 (Time Machine)" view (On This Day + Year-in-Review + Monthly Activity & Space Heatmap)
/// - Spacebar / Double-Click Instant Lightbox + Native AVPlayer Video + `I` Key EXIF Inspector
/// - Compact Ready-State Deletion Channel Pill (returns 90% of screen height to photos!)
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
        case largeVideos = "大视频"
        case screenshots = "截屏"
        case heavyOriginals = "大原图 (>4MB)"
        var id: String { rawValue }
    }

    private struct TimelineMonthSection: Identifiable {
        let yearMonth: String      // "2026-12"
        let displayTitle: String   // "2026 年 12 月"
        let shortLabel: String     // "26/12"
        let items: [DeviceMediaItem]
        let totalBytes: Int64
        var id: String { yearMonth }
    }

    @State private var surfaceMode: GallerySurfaceMode = .timeline
    @State private var subFilter: SmartSubFilter = .all
    @State private var tileSizeLevel: Double = 152 // 96 (dense) .. 230 (large)
    @State private var hoveredPath: String?
    @State private var isExporting = false
    @State private var pendingScrollTargetMonth: String?

    public init(store: NestCleanAppStore, initialFilter: PhotoRouteFilter = .all) {
        self.store = store
        self.initialFilter = initialFilter
        switch initialFilter {
        case .all: _subFilter = State(initialValue: .all)
        case .photosOnly: _subFilter = State(initialValue: .photos)
        case .videosOnly: _subFilter = State(initialValue: .videos)
        case .largeVideos: _subFilter = State(initialValue: .largeVideos)
        }
    }

    private var selectedPaths: Set<String> { store.stagedMediaPaths }

    private var activeAllItems: [DeviceMediaItem] {
        store.activeDeviceMediaItems
    }

    private var filteredItems: [DeviceMediaItem] {
        let all = activeAllItems
        switch subFilter {
        case .all:
            return all
        case .photos:
            return all.filter { $0.kind == "photo" }
        case .videos:
            return all.filter { $0.kind == "video" }.sorted { $0.byteSize > $1.byteSize }
        case .largeVideos:
            return all.filter { $0.isLargeVideo }.sorted { $0.byteSize > $1.byteSize }
        case .screenshots:
            return all.filter { $0.kind == "photo" && $0.filename.uppercased().hasSuffix(".PNG") }
        case .heavyOriginals:
            return all.filter { $0.kind == "photo" && $0.byteSize >= 4_000_000 }.sorted { $0.byteSize > $1.byteSize }
        }
    }

    private var timelineSections: [TimelineMonthSection] {
        let grouped = Dictionary(grouping: filteredItems) { item -> String in
            let ym = String(item.modifiedAt.prefix(7))
            return ym.count == 7 ? ym : "更早"
        }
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

    private var selectedTotalBytes: Int64 {
        filteredItems.filter { selectedPaths.contains($0.path) }.reduce(0) { $0 + $1.byteSize }
    }

    public var body: some View {
        VStack(spacing: 0) {
            editorialTopBar

            // Only show full amber banner when setup/unlock is needed; ready states sit quietly inside top bar!
            if needsExpandedPreflightBanner {
                expandedPreflightBanner
                    .padding(.horizontal, 28)
                    .padding(.bottom, 10)
            }

            if let summary = store.scanSummary, !summary.allItems.isEmpty {
                visionTriageBanner(summary)
                    .padding(.horizontal, 28)
                    .padding(.bottom, 10)
            }

            if store.recentlyDeletedPendingEmptyCount > 0 {
                recentlyDeletedReminderStrip
                    .padding(.horizontal, 28)
                    .padding(.bottom, 10)
            }

            NestHairlineDivider()

            // Main Gallery / Time Machine / Video Canvas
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
            } else if subFilter == .videos || subFilter == .largeVideos {
                cinemaVideoGalleryView
            } else {
                editorialTimelineGallery
            }
        }
        .onChange(of: initialFilter) { _, newVal in
            switch newVal {
            case .all: subFilter = .all
            case .photosOnly: subFilter = .photos
            case .videosOnly: subFilter = .videos
            case .largeVideos: subFilter = .largeVideos
            }
        }
        .onKeyPress(.space) {
            if let path = hoveredPath ?? selectedPaths.first ?? filteredItems.first?.path {
                store.lightboxMediaPath = path
                return .handled
            }
            return .ignored
        }
        .task {
            if store.deviceMediaIndex == nil && store.overview != nil {
                await store.refreshDeviceMediaIndex()
            }
        }
    }

    // MARK: - 1. Compact Editorial Top Bar (Max Screen Real Estate for Photos!)

    private var editorialTopBar: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                // Title + Surface Mode Pill (时间轴 / 时光机)
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 1.5) {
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

                // Compact green status pill when deletion channel is ALREADY ready (zero vertical height wasted!)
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
                    .help("点击管理 iCloud 同步删除 / 手机快捷指令通道")
                }

                if !selectedPaths.isEmpty {
                    Button(isExporting ? "归档核对中…" : "归档已选（\(selectedPaths.count)）") {
                        let paths = Array(selectedPaths)
                        isExporting = true
                        Task {
                            await store.exportStagedMediaVerified(remotePaths: paths, releaseFromPhone: false)
                            isExporting = false
                        }
                    }
                    .buttonStyle(NestPrimaryButtonStyle(compact: true))
                    .disabled(isExporting)
                }

                visionTriageMenuButton

                Button("暗房对比") {
                    store.showCinemaReview = true
                }
                .buttonStyle(NestSubtleGlassButtonStyle(compact: true))

                Button {
                    Task { await store.refreshDeviceMediaIndex(forceRefresh: true) }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11.5))
                }
                .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                .help("强制刷新 iPhone 相机胶卷")
            }

            // Secondary row: Smart Filter Capsules + Smooth Density Zoom Slider
            if surfaceMode == .timeline {
                HStack(spacing: 6) {
                    ForEach(SmartSubFilter.allCases) { f in
                        let cnt = countForSubFilter(f)
                        let active = subFilter == f
                        Button {
                            subFilter = f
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

                    if subFilter != .videos && subFilter != .largeVideos {
                        // Smooth Apple Photos-style Density Zoom Slider
                        HStack(spacing: 6) {
                            Image(systemName: "square.grid.3x3")
                                .font(.system(size: 10))
                                .foregroundStyle(NestColors.textTertiary)
                            Slider(value: $tileSizeLevel, in: 98...236)
                                .controlSize(.mini)
                                .frame(width: 86)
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
                    }
                }
            }
        }
        .padding(.horizontal, 28)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    @ViewBuilder
    private var visionTriageMenuButton: some View {
        if store.isRunningDeviceVisionTriage {
            Button {
                store.cancelDevicePhotoVisionTriage()
            } label: {
                HStack(spacing: 5) {
                    ProgressView().controlSize(.mini)
                    if let prog = store.deviceVisionProgress {
                        Text("体检 \(prog.done)/\(prog.total) · 停").monospacedDigit()
                    } else {
                        Text("体检中 · 停")
                    }
                }
            }
            .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
        } else {
            HStack(spacing: 4) {
                // Direct 1-click "全部体检" button — ZERO dropdown required!
                Button {
                    Task { await store.runDevicePhotoVisionTriage(scanAllRemaining: true) }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "sparkles").font(.system(size: 11))
                        Text(store.untriagedPhotoCount == 0
                             ? "已全部体检"
                             : (store.triagedMediaPaths.isEmpty ? "一键全部体检" : "续扫剩余 (\(store.untriagedPhotoCount))"))
                            .monospacedDigit()
                    }
                }
                .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                .disabled(store.untriagedPhotoCount == 0)

                // Compact overflow menu only for secondary options (batch 80 / reset)
                Menu {
                    Button("仅体检下一批（+80 张）") {
                        Task { await store.runDevicePhotoVisionTriage(batchSize: 80, scanAllRemaining: false) }
                    }
                    .disabled(store.untriagedPhotoCount == 0)

                    if !store.triagedMediaPaths.isEmpty {
                        Divider()
                        Button("重置体检进度（重新全库扫描）") {
                            store.resetDevicePhotoVisionTriage()
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(NestColors.textSecondary)
                        .frame(width: 24, height: 24)
                        .background(NestColors.elevatedSurface(for: scheme), in: Circle())
                        .overlay(Circle().strokeBorder(NestColors.hairline(for: scheme), lineWidth: 0.75))
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("更多体检选项")
            }
        }
    }

    // MARK: - 2. Edge-to-Edge Editorial Timeline Gallery + Right Floating Scrubber

    private var editorialTimelineGallery: some View {
        let sections = timelineSections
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
                                        galleryTile(item: item, height: rowHeight)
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
                    .padding(.bottom, 64)
                    .padding(.trailing, sections.count > 1 ? 46 : 0)
                }

                // Floating Right-Edge Timeline Scrubber (like Apple Photos / Immich!)
                if sections.count > 1 {
                    VStack(spacing: 3) {
                        ForEach(sections.prefix(16)) { sec in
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

    /// Pure borderless gallery tile — zero filename clutter below, hover reveals delicate glass metadata & quick-zoom!
    private func galleryTile(item: DeviceMediaItem, height: CGFloat) -> some View {
        let isSelected = selectedPaths.contains(item.path)
        let isHovered = hoveredPath == item.path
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

            // Top-right selection circle (always visible when selected, subtle on hover)
            if isSelected || isHovered {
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
                        }
                        Spacer()
                        NestCheckCircle(isSelected: isSelected)
                            .scaleEffect(0.92)
                    }
                    .padding(6)

                    Spacer()

                    // Hover-only delicate bottom glass metadata strip (replaces permanent ugly filename row!)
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
            store.toggleStagedMedia(item.path)
        }
    }

    // MARK: - 3. Cinema 16:9 Real-Frame Video Gallery

    private var cinemaVideoGalleryView: some View {
        let maxBytes = Double(max(1, filteredItems.map(\.byteSize).max() ?? 1))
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
                            Text(String(item.modifiedAt.prefix(10)))
                                .font(NestFont.caption)
                                .monospacedDigit()
                                .foregroundStyle(NestColors.textTertiary)
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) { store.lightboxMediaPath = item.path }
                    .onTapGesture(count: 1) { store.toggleStagedMedia(item.path) }
                }
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 16)
        }
    }

    // MARK: - Compact Preflight & Status Helpers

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
                     ? "提前提示：iPhone 处于锁屏状态，请解锁或先授权本机照片库以启用自动同步删除："
                     : "提前提示：检测到手机开启了「iCloud 照片」（苹果禁用 USB 直删），开始整理前建议选好删除通道：")
                    .font(NestFont.caption)
                    .foregroundStyle(NestColors.textPrimary)
                    .lineLimit(1)
                Spacer()
                Button("重新检测") {
                    Task { await store.runPhotoDeletionPreflight() }
                }
                .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                Button("授权本机照片库（方案 1）") {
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

    private func visionTriageBanner(_ summary: MediaScanSummary) -> some View {
        let blurryCount = summary.bucketItems[.blurryPhotos]?.count ?? 0
        let shotCount = summary.bucketItems[.oldScreenshots]?.count ?? 0
        return HStack(spacing: 10) {
            Circle().fill(NestColors.persimmon).frame(width: 6.5, height: 6.5)
            Text("智能体检结果：相似连拍 \(summary.similarityGroups.count) 组 · 模糊 \(blurryCount) 张 · 截屏 \(shotCount) 张（可回收约 \(ByteFormat.gbString(summary.totalReclaimableBytes))）")
                .font(NestFont.caption)
                .monospacedDigit()
                .foregroundStyle(NestColors.textSecondary)
            Spacer()
            Button("进入暗房批量处理 ›") {
                store.showCinemaReview = true
            }
            .buttonStyle(.plain)
            .font(NestFont.captionMedium)
            .foregroundStyle(NestColors.persimmon)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7.5)
        .background(NestColors.bentoTileFill(for: scheme), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var emptyFilterState: some View {
        VStack(spacing: 10) {
            Image(systemName: subFilter == .largeVideos ? "film" : "photo.on.rectangle")
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(NestColors.textTertiary)
            Text("当前筛选下暂无媒体文件")
                .font(NestFont.rowTitle)
                .foregroundStyle(NestColors.textPrimary)
            Text("可切换其他智能筛选胶囊，或点「时光机」回顾年度记忆。")
                .font(NestFont.caption)
                .foregroundStyle(NestColors.textTertiary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var recentlyDeletedReminderStrip: some View {
        HStack(spacing: 10) {
            Circle().fill(NestColors.cobalt).frame(width: 6.5, height: 6.5)
            Text("已有 \(store.recentlyDeletedPendingEmptyCount) 项（\(ByteFormat.gbString(store.recentlyDeletedPendingEmptyBytes))）移入 30 天「最近删除」并已从图库隐藏；苹果会在 30 天内保留手机文件，清空「照片 → 最近删除」后物理空间立即释放。")
                .font(NestFont.caption)
                .foregroundStyle(NestColors.textSecondary)
                .lineLimit(1)
            Spacer()
            Button("打开 Mac「照片」清空 ›") {
                NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Photos.app"))
            }
            .buttonStyle(.plain)
            .font(NestFont.captionMedium)
            .foregroundStyle(NestColors.cobalt)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7.5)
        .background(NestColors.cobalt.opacity(0.09), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func countForSubFilter(_ f: SmartSubFilter) -> Int {
        let items = activeAllItems
        switch f {
        case .all: return items.count
        case .photos: return items.filter { $0.kind == "photo" }.count
        case .videos: return items.filter { $0.kind == "video" }.count
        case .largeVideos: return items.filter(\.isLargeVideo).count
        case .screenshots: return items.filter { $0.kind == "photo" && $0.filename.uppercased().hasSuffix(".PNG") }.count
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
