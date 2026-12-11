import DesignTokens
import DeviceModels
import SwiftUI

/// Dedicated "时光机 (Time Machine)" Storytelling View inside the Photos workspace:
/// - "那年今日 / 记忆精选" Editorial Hero Triptych
/// - Year-in-Review Collage Wall (click to jump into that year's timeline, or 1-click archive whole year!)
/// - Monthly Photo & Space Activity Heatmap (Warm Titanium → Signal Persimmon intensity cells)
public struct PhotoTimeMachineView: View {
    @Environment(\.colorScheme) private var scheme
    let store: NestCleanAppStore
    let items: [DeviceMediaItem]
    let onJumpToYearMonth: (String) -> Void
    let onOpenLightbox: (DeviceMediaItem) -> Void

    public init(
        store: NestCleanAppStore,
        items: [DeviceMediaItem],
        onJumpToYearMonth: @escaping (String) -> Void,
        onOpenLightbox: @escaping (DeviceMediaItem) -> Void
    ) {
        self.store = store
        self.items = items
        self.onJumpToYearMonth = onJumpToYearMonth
        self.onOpenLightbox = onOpenLightbox
    }

    private struct YearBucket: Identifiable {
        let year: String
        let items: [DeviceMediaItem]
        let photoCount: Int
        let videoCount: Int
        let totalBytes: Int64
        var id: String { year }
    }

    private struct MonthHeatCell: Identifiable {
        let yearMonth: String // "2026-10"
        let displayLabel: String // "26年10月"
        let count: Int
        let totalBytes: Int64
        var id: String { yearMonth }
    }

    private var yearBuckets: [YearBucket] {
        let grouped = Dictionary(grouping: items) { item -> String in
            let ym = store.effectiveYearMonth(for: item)
            let prefix = String(ym.prefix(4))
            return prefix.count == 4 ? prefix : "未知"
        }
        return grouped.map { year, list in
            YearBucket(
                year: year,
                items: list,
                photoCount: list.filter { $0.kind == "photo" }.count,
                videoCount: list.filter { $0.kind == "video" }.count,
                totalBytes: list.reduce(0) { $0 + $1.byteSize }
            )
        }.sorted { $0.year > $1.year }
    }

    private var monthHeatCells: [MonthHeatCell] {
        let grouped = Dictionary(grouping: items) { store.effectiveYearMonth(for: $0) }
        return grouped.compactMap { ym, list -> MonthHeatCell? in
            guard ym.count == 7 else { return nil }
            let yr = String(ym.prefix(4).suffix(2))
            let mo = Int(ym.suffix(2)) ?? 1
            return MonthHeatCell(
                yearMonth: ym,
                displayLabel: "\(yr)年\(mo)月",
                count: list.count,
                totalBytes: list.reduce(0) { $0 + $1.byteSize }
            )
        }.sorted { $0.yearMonth > $1.yearMonth }
    }

    /// Finds "On This Day / This Week" in previous years using real PhotoKit EXIF dates, or falls back to high-res highlights.
    private var memoryHighlights: (title: String, subtitle: String, items: [DeviceMediaItem]) {
        let cal = Calendar.current
        let now = Date()
        let curYear = cal.component(.year, from: now)
        let curMonth = cal.component(.month, from: now)
        let curDay = cal.component(.day, from: now)

        let pastSameWeek = items.filter { item in
            guard let d = store.effectiveCaptureDate(for: item) else { return false }
            let y = cal.component(.year, from: d)
            let m = cal.component(.month, from: d)
            let day = cal.component(.day, from: d)
            return y < curYear && m == curMonth && abs(day - curDay) <= 7
        }
        if !pastSameWeek.isEmpty {
            return (
                "那年今日 · \(curMonth) 月记忆",
                "找到 \(pastSameWeek.count) 项往年此时拍摄的照片与视频，双击可进入高清灯箱重温。",
                Array(pastSameWeek.prefix(5))
            )
        }

        // Otherwise surface high-resolution / largest recent moments cleanly.
        let gems = items.filter { $0.kind == "photo" && $0.byteSize >= 1_500_000 }.prefix(5)
        let finalGems = gems.isEmpty ? Array(items.prefix(5)) : Array(gems)
        return (
            "高画质原片精选",
            "按原片画质与体积精选的高清瞬间 · 点击直接进入灯箱查看 EXIF 相机参数。",
            finalGems
        )
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                // 1. Editorial Memory Hero Triptych
                memoryHeroSection

                // 2. Media Composition Ribbon + Top 8 Space Hogs (hidden when library has < 8 items to avoid triple duplication!)
                if items.count >= 8 {
                    mediaCompositionAndTopHeavySection
                }

                // 3. Monthly Shooting & Storage Heatmap
                if monthHeatCells.count > 1 {
                    activityHeatmapSection
                }

                // 4. Year-in-Review Collage Cards
                if items.count >= 8 && !yearBuckets.isEmpty {
                    yearReviewSection
                }
            }
            .padding(.horizontal, 40)
            .padding(.top, 20)
            .padding(.bottom, 88)
        }
    }

    // MARK: - 1. Hero Memory Strip

    private var memoryHeroSection: some View {
        let mem = memoryHighlights
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(mem.title)
                        .font(NestFont.pageTitle)
                        .foregroundStyle(NestColors.textPrimary)
                    Text(mem.subtitle)
                        .font(NestFont.caption)
                        .foregroundStyle(NestColors.textTertiary)
                }
                Spacer()
            }

            if !mem.items.isEmpty {
                HStack(spacing: 10) {
                    ForEach(Array(mem.items.enumerated()), id: \.element.id) { idx, item in
                        ZStack(alignment: .bottomLeading) {
                            DeviceMediaThumbnailView(
                                item: item,
                                udid: store.overview?.device.udid,
                                photoKitLocalID: store.photoKitLocalIdentifier(for: item),
                                knownDuration: store.knownVideoDuration(for: item),
                                client: store.client,
                                height: 210
                            )
                            .frame(maxWidth: .infinity)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(NestColors.hairline(for: scheme), lineWidth: 0.6)
                            )

                            LinearGradient(
                                colors: [.clear, .black.opacity(0.58)],
                                startPoint: .center,
                                endPoint: .bottom
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                            VStack(alignment: .leading, spacing: 2) {
                                Text(store.effectiveYearMonth(for: item))
                                    .font(NestFont.captionMedium)
                                    .monospacedDigit()
                                    .foregroundStyle(.white)
                                Text(ByteFormat.gbString(item.byteSize))
                                    .font(.system(size: 10.5).monospacedDigit())
                                    .foregroundStyle(.white.opacity(0.75))
                            }
                            .padding(11)
                        }
                        .frame(maxWidth: idx == 0 ? .infinity : nil)
                        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .onTapGesture { onOpenLightbox(item) }
                    }
                }
            }
        }
    }

    // MARK: - 1B. Media Composition Ribbon & Top 10 Heaviest Space Hogs

    private var mediaCompositionAndTopHeavySection: some View {
        let totalBytes = max(Int64(1), items.reduce(0) { $0 + $1.byteSize })
        let videoBytes = items.filter { $0.kind == "video" }.reduce(Int64(0)) { $0 + $1.byteSize }
        let shotBytes = items.filter { store.isTrueScreenshot($0) }.reduce(Int64(0)) { $0 + $1.byteSize }
        let photoBytes = max(0, totalBytes - videoBytes - shotBytes)
        let topHeavy = Array(items.sorted { $0.byteSize > $1.byteSize }.prefix(8))

        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("相册空间构成")
                        .font(NestFont.rowTitle)
                        .foregroundStyle(NestColors.textPrimary)
                    Spacer()
                    Text("照片 \(ByteFormat.gbString(photoBytes)) · 视频 \(ByteFormat.gbString(videoBytes)) · 截屏 \(ByteFormat.gbString(shotBytes))")
                        .font(NestFont.caption)
                        .monospacedDigit()
                        .foregroundStyle(NestColors.textTertiary)
                }
                GeometryReader { geo in
                    let w = geo.size.width
                    HStack(spacing: 2) {
                        if photoBytes > 0 {
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(NestColors.cobalt)
                                .frame(width: max(4, w * CGFloat(Double(photoBytes) / Double(totalBytes))))
                        }
                        if videoBytes > 0 {
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(NestColors.persimmon)
                                .frame(width: max(4, w * CGFloat(Double(videoBytes) / Double(totalBytes))))
                        }
                        if shotBytes > 0 {
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(NestColors.sand)
                                .frame(width: max(4, w * CGFloat(Double(shotBytes) / Double(totalBytes))))
                        }
                    }
                }
                .frame(height: 7)
                .clipShape(Capsule())
            }

            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    Text("最占空间 Top \(topHeavy.count) 原片与视频")
                        .font(NestFont.rowTitle)
                        .foregroundStyle(NestColors.textPrimary)
                    Spacer()
                    Button("一键勾选这 \(topHeavy.count) 项") {
                        for it in topHeavy { store.stagedMediaPaths.insert(it.path) }
                    }
                    .buttonStyle(.plain)
                    .font(NestFont.captionMedium)
                    .foregroundStyle(NestColors.persimmon)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(topHeavy) { item in
                            let isSelected = store.stagedMediaPaths.contains(item.path)
                            VStack(alignment: .leading, spacing: 5) {
                                ZStack(alignment: .topTrailing) {
                                    DeviceMediaThumbnailView(
                                        item: item,
                                        udid: store.overview?.device.udid,
                                        photoKitLocalID: store.photoKitLocalIdentifier(for: item),
                                        knownDuration: store.knownVideoDuration(for: item),
                                        client: store.client,
                                        height: 98
                                    )
                                    .frame(width: 146, height: 98)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .strokeBorder(isSelected ? NestColors.persimmon : NestColors.hairline(for: scheme), lineWidth: isSelected ? 2 : 0.6)
                                    )
                                    NestCheckCircle(isSelected: isSelected)
                                        .scaleEffect(0.88)
                                        .padding(6)
                                }
                                HStack {
                                    Text(item.filename)
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(NestColors.textSecondary)
                                        .lineLimit(1)
                                    Spacer()
                                    Text(ByteFormat.gbString(item.byteSize))
                                        .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                                        .foregroundStyle(NestColors.persimmon)
                                }
                                .frame(width: 146)
                            }
                            .contentShape(Rectangle())
                            .onTapGesture(count: 2) { onOpenLightbox(item) }
                            .onTapGesture(count: 1) { store.toggleStagedMedia(item.path) }
                        }
                    }
                }
            }
        }
        .nestBentoTile(cornerRadius: 12, padding: 14)
    }

    // MARK: - 2. Photo & Storage Monthly Activity Heatmap

    private var activityHeatmapSection: some View {
        let cells = Array(monthHeatCells.prefix(18))
        let maxBytes = Double(max(1, cells.map(\.totalBytes).max() ?? 1))

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("月度拍摄与空间热力图")
                        .font(NestFont.rowTitle)
                        .foregroundStyle(NestColors.textPrimary)
                    Text("色块越深表示当月占用空间越大，点击任意月份直接跳转至时间轴对应位置。")
                        .font(NestFont.caption)
                        .foregroundStyle(NestColors.textTertiary)
                }
                Spacer()
            }

            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 118, maximum: 156), spacing: 8)],
                spacing: 8
            ) {
                ForEach(cells) { cell in
                    let intensity = max(0.12, min(1.0, Double(cell.totalBytes) / maxBytes))
                    Button {
                        onJumpToYearMonth(cell.yearMonth)
                    } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text(cell.displayLabel)
                                    .font(NestFont.captionMedium)
                                    .monospacedDigit()
                                    .foregroundStyle(intensity > 0.55 ? .white : NestColors.textPrimary)
                                Spacer()
                                Text("\(cell.count) 项")
                                    .font(.system(size: 10).monospacedDigit())
                                    .foregroundStyle(intensity > 0.55 ? .white.opacity(0.85) : NestColors.textTertiary)
                            }
                            Text(ByteFormat.gbString(cell.totalBytes))
                                .font(NestFont.rowMetric)
                                .foregroundStyle(intensity > 0.55 ? .white : NestColors.textSecondary)
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 9)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(NestColors.persimmon.opacity(0.08 + intensity * 0.78))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(NestColors.hairline(for: scheme), lineWidth: 0.5)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - 3. Year-in-Review Collage Wall

    private var yearReviewSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("年度记忆胶卷")
                .font(NestFont.rowTitle)
                .foregroundStyle(NestColors.textPrimary)

            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 290, maximum: 380), spacing: 14)],
                spacing: 14
            ) {
                ForEach(yearBuckets) { bucket in
                    let covers = Array(bucket.items.prefix(3))
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 4) {
                            ForEach(covers) { item in
                                DeviceMediaThumbnailView(
                                    item: item,
                                    udid: store.overview?.device.udid,
                                    photoKitLocalID: store.photoKitLocalIdentifier(for: item),
                                    knownDuration: store.knownVideoDuration(for: item),
                                    client: store.client,
                                    height: 112
                                )
                                .frame(maxWidth: .infinity)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                        }

                        HStack(alignment: .center) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(bucket.year) 年")
                                    .font(NestFont.pageTitle.monospacedDigit())
                                    .foregroundStyle(NestColors.textPrimary)
                                Text("\(bucket.photoCount) 照片 · \(bucket.videoCount) 视频 · \(ByteFormat.gbString(bucket.totalBytes))")
                                    .font(NestFont.caption)
                                    .monospacedDigit()
                                    .foregroundStyle(NestColors.textTertiary)
                            }
                            Spacer()

                            Button("查看时间轴") {
                                if let first = bucket.items.first {
                                    onJumpToYearMonth(store.effectiveYearMonth(for: first))
                                }
                            }
                            .buttonStyle(NestSubtleGlassButtonStyle(compact: true))

                            Button("归档整年") {
                                for it in bucket.items {
                                    store.stagedMediaPaths.insert(it.path)
                                }
                                store.showToast(.success, "已将 \(bucket.year) 年全部 \(bucket.items.count) 项加入右下角整理托盘")
                            }
                            .buttonStyle(NestPrimaryButtonStyle(compact: true))
                        }
                    }
                    .nestBentoTile(cornerRadius: 14, padding: 14)
                }
            }
        }
    }
}
