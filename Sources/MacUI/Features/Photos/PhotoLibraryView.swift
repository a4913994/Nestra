import AppKit
import DesignTokens
import DeviceModels
import IPCClient
import SwiftUI

/// Direct-from-iPhone Camera Roll & Large Videos workspace (powered by AFC /DCIM).
/// Zero confusing "Scan local folder" chrome — plugged-in iPhone photos and large videos appear directly.
public struct PhotoLibraryView: View {
    @Environment(\.colorScheme) private var scheme
    let store: NestCleanAppStore
    let initialFilter: PhotoRouteFilter

    @State private var filter: PhotoRouteFilter
    @State private var hoveredPath: String?
    @State private var isExporting = false

    public init(store: NestCleanAppStore, initialFilter: PhotoRouteFilter = .all) {
        self.store = store
        self.initialFilter = initialFilter
        self._filter = State(initialValue: initialFilter)
    }

    private var mediaItems: [DeviceMediaItem] {
        guard let index = store.deviceMediaIndex else { return [] }
        switch filter {
        case .all:
            return index.items
        case .largeVideos:
            return index.items.filter(\.isLargeVideo).sorted { $0.byteSize > $1.byteSize }
        case .videosOnly:
            return index.items.filter { $0.kind == "video" }.sorted { $0.byteSize > $1.byteSize }
        case .photosOnly:
            return index.items.filter { $0.kind == "photo" }
        }
    }

    private var selectedPaths: Set<String> { store.stagedMediaPaths }

    private var selectedTotalBytes: Int64 {
        mediaItems.filter { store.stagedMediaPaths.contains($0.path) }.reduce(0) { $0 + $1.byteSize }
    }

    public var body: some View {
        VStack(spacing: 0) {
            // 1. Minimal frameless header
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text("照片与视频")
                                .font(NestFont.pageTitle)
                                .foregroundStyle(NestColors.textPrimary)
                            if let idx = store.deviceMediaIndex {
                                Text("\(idx.photoCount) 张照片 · \(idx.videoCount) 段视频 · 共 \(ByteFormat.gbString(idx.totalBytes))")
                                    .font(NestFont.body)
                                    .monospacedDigit()
                                    .foregroundStyle(NestColors.textSecondary)
                            }
                        }
                        Text("直接读取 iPhone 本机已存储的相机胶卷原片；开启 iCloud 优化存储的云端占位项不会重复拉取。")
                            .font(NestFont.caption)
                            .foregroundStyle(NestColors.textTertiary)
                    }

                    Spacer()

                    if !selectedPaths.isEmpty {
                        Button(isExporting ? "归档核对中…" : "无损归档（\(ByteFormat.gbString(selectedTotalBytes))）") {
                            let paths = Array(selectedPaths)
                            isExporting = true
                            Task {
                                await store.exportStagedMediaVerified(remotePaths: paths, releaseFromPhone: false)
                                isExporting = false
                                store.stagedMediaPaths.removeAll()
                            }
                        }
                        .buttonStyle(NestPrimaryButtonStyle(compact: true))
                        .disabled(isExporting)
                    }

                    if store.isRunningDeviceVisionTriage {
                        Button {
                            store.cancelDevicePhotoVisionTriage()
                        } label: {
                            HStack(spacing: 5) {
                                ProgressView().controlSize(.mini)
                                if let prog = store.deviceVisionProgress {
                                    Text("体检 \(prog.done)/\(prog.total) · 停止")
                                        .monospacedDigit()
                                } else {
                                    Text("体检中 · 停止")
                                }
                            }
                        }
                        .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                    } else {
                        Menu {
                            Button("体检下一批（+80 张，剩余 \(store.untriagedPhotoCount) 张）") {
                                Task { await store.runDevicePhotoVisionTriage(batchSize: 80, scanAllRemaining: false) }
                            }
                            .disabled(store.untriagedPhotoCount == 0)

                            Button("扫描全部剩余照片（\(store.untriagedPhotoCount) 张）") {
                                Task { await store.runDevicePhotoVisionTriage(scanAllRemaining: true) }
                            }
                            .disabled(store.untriagedPhotoCount == 0)

                            if !store.triagedMediaPaths.isEmpty {
                                Divider()
                                Button("重置体检进度（重新全库扫描）") {
                                    store.resetDevicePhotoVisionTriage()
                                }
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "sparkles").font(.system(size: 11))
                                Text(store.triagedMediaPaths.isEmpty ? "智能体检" : "继续体检（已检 \(store.triagedMediaPaths.count)）")
                                    .monospacedDigit()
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
                    }

                    Button("暗房对比") {
                        store.showCinemaReview = true
                    }
                    .buttonStyle(NestSubtleGlassButtonStyle(compact: true))

                    Button("刷新") {
                        Task { await store.refreshDeviceMediaIndex(forceRefresh: true) }
                    }
                    .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                }

                // Proactive Photo Deletion Channel Preflight Banner (shows BEFORE user spends time curating!)
                photoDeletionPreflightStrip

                if let summary = store.scanSummary, !summary.allItems.isEmpty {
                    HStack(spacing: 12) {
                        Circle().fill(NestColors.persimmon).frame(width: 6.5, height: 6.5)
                        let blurryCount = summary.bucketItems[.blurryPhotos]?.count ?? 0
                        let shotCount = summary.bucketItems[.oldScreenshots]?.count ?? 0
                        Text("本机智能体检结果：相似连拍 \(summary.similarityGroups.count) 组 · 模糊 \(blurryCount) 张 · 截屏 \(shotCount) 张（可回收约 \(ByteFormat.gbString(summary.totalReclaimableBytes))）")
                            .font(NestFont.caption)
                            .monospacedDigit()
                            .foregroundStyle(NestColors.textSecondary)
                        Spacer()
                        Button("进入暗房筛选 ›") {
                            store.showCinemaReview = true
                        }
                        .buttonStyle(.plain)
                        .font(NestFont.captionMedium)
                        .foregroundStyle(NestColors.persimmon)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(NestColors.bentoTileFill(for: scheme), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }

                // Filter tabs
                HStack(spacing: 6) {
                    ForEach(PhotoRouteFilter.allCases, id: \.self) { f in
                        let count = countForFilter(f)
                        Button {
                            filter = f
                        } label: {
                            HStack(spacing: 5) {
                                Text(f.rawValue)
                                    .font(NestFont.captionMedium)
                                if count > 0 {
                                    Text("\(count)")
                                        .font(NestFont.caption)
                                        .monospacedDigit()
                                        .foregroundStyle(NestColors.textTertiary)
                                }
                            }
                            .foregroundStyle(filter == f ? NestColors.textPrimary : NestColors.textTertiary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4.5)
                            .background(
                                filter == f ? NestColors.selectionFill(for: scheme) : Color.clear,
                                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    Spacer()

                    if !mediaItems.isEmpty {
                        Button(selectedPaths.count == mediaItems.count ? "取消全选" : "全选当前") {
                            if selectedPaths.count == mediaItems.count {
                                store.stagedMediaPaths.removeAll()
                            } else {
                                store.stagedMediaPaths = Set(mediaItems.prefix(200).map(\.path))
                            }
                        }
                        .buttonStyle(.plain)
                        .font(NestFont.captionMedium)
                        .foregroundStyle(NestColors.accent)
                    }
                }
            }
            .padding(.horizontal, 28)
            .padding(.top, 20)
            .padding(.bottom, 12)

            NestHairlineDivider()

            // 2. Content area
            if store.isIndexingDeviceMedia && store.deviceMediaIndex == nil {
                VStack(spacing: 10) {
                    ProgressView()
                    Text("正在读取 iPhone 相机胶卷…")
                        .font(NestFont.body)
                        .foregroundStyle(NestColors.textSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if mediaItems.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: filter == .largeVideos ? "film" : "photo.on.rectangle")
                        .font(.system(size: 28, weight: .light))
                        .foregroundStyle(NestColors.textTertiary)
                    Text(filter == .largeVideos ? "没有超过 100 MB 的大视频" : "当前筛选下暂无媒体文件")
                        .font(NestFont.rowTitle)
                        .foregroundStyle(NestColors.textPrimary)
                    Text("若手机开启了「优化 iPhone 储存空间」，部分历史原片仅保存在 iCloud 云端。")
                        .font(NestFont.caption)
                        .foregroundStyle(NestColors.textTertiary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if filter == .largeVideos || filter == .videosOnly {
                videoListView
            } else {
                mediaGridView
            }
        }
        .onChange(of: initialFilter) { _, newVal in
            filter = newVal
        }
        .task {
            if store.deviceMediaIndex == nil && store.overview != nil {
                await store.refreshDeviceMediaIndex()
            }
        }
    }

    // MARK: - Large Videos / Videos Clean Hairline Table

    private var videoListView: some View {
        let maxBytes = Double(max(1, mediaItems.map(\.byteSize).max() ?? 1))
        return ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(mediaItems) { item in
                    let isSelected = selectedPaths.contains(item.path)
                    let isHovered = hoveredPath == item.path
                    HStack(spacing: 14) {
                        Button {
                            toggleSelection(item.path)
                        } label: {
                            NestCheckCircle(isSelected: isSelected)
                                .frame(width: 24, height: 24)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(NestColors.elevatedSurface(for: scheme))
                            .frame(width: 44, height: 32)
                            .overlay(
                                Image(systemName: "film")
                                    .font(.system(size: 13))
                                    .foregroundStyle(NestColors.textTertiary)
                            )

                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.filename)
                                .font(NestFont.rowTitle)
                                .foregroundStyle(NestColors.textPrimary)
                            Text("\(item.folder) · \(String(item.modifiedAt.prefix(10)))")
                                .font(NestFont.caption)
                                .monospacedDigit()
                                .foregroundStyle(NestColors.textTertiary)
                        }

                        Spacer()

                        // Proportional size bar
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(NestColors.barTrack.opacity(0.6))
                                .frame(width: 120, height: 5)
                            RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                                .fill(NestColors.accent)
                                .frame(width: max(4, 120 * CGFloat(Double(item.byteSize) / maxBytes)), height: 5)
                        }

                        Text(ByteFormat.gbString(item.byteSize))
                            .font(NestFont.rowMetric)
                            .foregroundStyle(NestColors.textPrimary)
                            .frame(width: 82, alignment: .trailing)
                    }
                    .padding(.horizontal, 28)
                    .frame(height: 54)
                    .background(
                        isSelected
                            ? NestColors.selectionFill(for: scheme)
                            : (isHovered ? NestColors.hoverFill(for: scheme) : Color.clear)
                    )
                    .contentShape(Rectangle())
                    .onTapGesture { toggleSelection(item.path) }
                    .onHover { h in hoveredPath = h ? item.path : (hoveredPath == item.path ? nil : hoveredPath) }

                    NestHairlineDivider()
                        .padding(.horizontal, 28)
                }
            }
            .padding(.bottom, 24)
        }
    }

    // MARK: - Direct-from-iPhone Photo & Video Grid (On-Demand Cached Thumbnails)

    private var mediaGridView: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 156, maximum: 196), spacing: 10)], spacing: 10) {
                ForEach(mediaItems.prefix(240)) { item in
                    let isSelected = selectedPaths.contains(item.path)
                    VStack(alignment: .leading, spacing: 6) {
                        ZStack(alignment: .topTrailing) {
                            DeviceMediaThumbnailView(
                                item: item,
                                udid: store.overview?.device.udid,
                                client: store.client
                            )
                            .frame(height: 136)
                            .frame(maxWidth: .infinity)
                            .clipped()
                            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .strokeBorder(isSelected ? NestColors.accent : NestColors.hairline(for: scheme), lineWidth: isSelected ? 2 : 0.5)
                            )

                            if isSelected {
                                NestCheckCircle(isSelected: true)
                                    .padding(7)
                            }
                        }

                        HStack {
                            Text(item.filename)
                                .font(NestFont.caption)
                                .foregroundStyle(NestColors.textSecondary)
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            Text(ByteFormat.gbString(item.byteSize))
                                .font(NestFont.captionMedium)
                                .foregroundStyle(NestColors.textTertiary)
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { toggleSelection(item.path) }
                }
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 16)
        }
    }

    @ViewBuilder
    private var photoDeletionPreflightStrip: some View {
        switch store.photoDeletionPreflight {
        case .usbDirectReady:
            HStack(spacing: 8) {
                Circle().fill(NestColors.celadon).frame(width: 6.5, height: 6.5)
                Text("删除通道已就绪：支持归档核对后通过 USB 直接安全释放手机原件。")
                    .font(NestFont.caption)
                    .foregroundStyle(NestColors.textSecondary)
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(NestColors.bentoTileFill(for: scheme), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

        case .iCloudMacPhotoKitReady:
            HStack(spacing: 8) {
                Circle().fill(NestColors.celadon).frame(width: 6.5, height: 6.5)
                Text("iCloud 同步删已就绪（方案 1）：归档校验通过后将自动通过本机照片库移入 30 天「最近删除」，手机同步清理。")
                    .font(NestFont.caption)
                    .foregroundStyle(NestColors.textSecondary)
                Spacer()
                Button("手机快捷指令 ›") { store.showPhotoDeleteHandoffModal = true }
                    .buttonStyle(.plain)
                    .font(NestFont.captionMedium)
                    .foregroundStyle(NestColors.textTertiary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(NestColors.bentoTileFill(for: scheme), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

        case .iCloudNeedsSetup:
            HStack(spacing: 10) {
                Circle().fill(NestColors.amber).frame(width: 7, height: 7)
                Text("提前提示：检测到手机开启了「iCloud 照片」，苹果禁用 USB 直删。开始整理前建议先开启同步删除通道：")
                    .font(NestFont.captionMedium)
                    .foregroundStyle(NestColors.textPrimary)
                    .lineLimit(1)
                Spacer()
                Button("授权本机照片库（推荐）") {
                    Task { await store.requestMacPhotoLibraryAccessForDeletion() }
                }
                .buttonStyle(NestPrimaryButtonStyle(compact: true))

                Button("手机快捷指令（方案 2）") {
                    store.showPhotoDeleteHandoffModal = true
                }
                .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(NestColors.amber.opacity(0.11), in: RoundedRectangle(cornerRadius: 9, style: .continuous))

        case .deviceLocked:
            HStack(spacing: 10) {
                Circle().fill(NestColors.amber).frame(width: 7, height: 7)
                Text("提前提示：iPhone 当前处于锁屏状态，请解锁屏幕以检测 USB/iCloud 删除通道，或先授权本机照片库。")
                    .font(NestFont.caption)
                    .foregroundStyle(NestColors.textPrimary)
                Spacer()
                Button("重新检测") {
                    Task { await store.runPhotoDeletionPreflight() }
                }
                .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                Button("授权本机照片库") {
                    Task { await store.requestMacPhotoLibraryAccessForDeletion() }
                }
                .buttonStyle(NestPrimaryButtonStyle(compact: true))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(NestColors.amber.opacity(0.11), in: RoundedRectangle(cornerRadius: 9, style: .continuous))

        case .checking:
            HStack(spacing: 8) {
                ProgressView().controlSize(.mini)
                Text("正在提前检测手机照片删除通道（USB 直删 / iCloud 照片库）…")
                    .font(NestFont.caption)
                    .foregroundStyle(NestColors.textTertiary)
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)

        case .unavailable:
            if store.overview?.device.isDemo == false {
                HStack(spacing: 10) {
                    Circle().fill(NestColors.amber).frame(width: 7, height: 7)
                    Text("提前提示：未获取到 USB 相册直删权限（手机可能处于锁屏或已开启 iCloud 照片），可先选定同步删除通道：")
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
            }
        }
    }

    private func countForFilter(_ f: PhotoRouteFilter) -> Int {
        guard let idx = store.deviceMediaIndex else { return 0 }
        switch f {
        case .all: return idx.items.count
        case .largeVideos: return idx.largeVideoCount
        case .videosOnly: return idx.videoCount
        case .photosOnly: return idx.photoCount
        }
    }

    private func toggleSelection(_ path: String) {
        store.toggleStagedMedia(path)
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
        cache.countLimit = 300
        durationCache.countLimit = 300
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
            maxPixelSize: 360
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
                                    .font(.system(size: 19, weight: .light))
                                    .foregroundStyle(NestColors.textTertiary)
                                if item.kind == "video" && item.byteSize > 80_000_000 {
                                    Text("超大视频")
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
