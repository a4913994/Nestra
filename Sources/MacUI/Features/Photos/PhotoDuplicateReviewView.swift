import DesignTokens
import DeviceModels
import SwiftUI

/// Native In-Window "智能去重" Surface inside the Photos workspace (replaces the old detached Darkroom modal).
/// Shares the exact same `store.stagedMediaPaths`, Bottom Floating Action Bar, and HD Lightbox as Timeline & Time Machine.
public struct PhotoDuplicateReviewView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var dupCatNS
    let store: NestCleanAppStore
    let onOpenLightbox: (String) -> Void

    private enum ReviewCategory: String, CaseIterable, Identifiable {
        case similar = "相似连拍"
        case clutter = "模糊与废片"
        var id: String { rawValue }
    }

    @State private var category: ReviewCategory = .similar

    public init(store: NestCleanAppStore, onOpenLightbox: @escaping (String) -> Void) {
        self.store = store
        self.onOpenLightbox = onOpenLightbox
    }

    private var groups: [SimilarityGroup] {
        store.scanSummary?.similarityGroups ?? []
    }

    private var clutterItems: [AnalyzedMediaItem] {
        guard let sum = store.scanSummary else { return [] }
        let blurry = sum.bucketItems[.blurryPhotos] ?? []
        let shots = sum.bucketItems[.oldScreenshots] ?? []
        let clutter = sum.bucketItems[.clutterPhotos] ?? []
        var seen = Set<String>()
        return (blurry + shots + clutter).filter { seen.insert($0.id).inserted }
    }

    private func remotePath(for item: AnalyzedMediaItem) -> String {
        store.remotePath(forLocalURL: item.asset.localURL) ?? item.asset.id
    }

    private func isFavorite(_ item: AnalyzedMediaItem) -> Bool {
        let rp = remotePath(for: item)
        guard let devItem = store.activeDeviceMediaItems.first(where: { $0.path == rp }) else { return false }
        return store.isFavoritePhoto(devItem)
    }

    public var body: some View {
        VStack(spacing: 0) {
            controlRibbon
            NestHairlineDivider()

            if store.isRunningDeviceVisionTriage && store.scanSummary == nil {
                scanningPlaceholder
            } else if store.scanSummary == nil {
                notScannedYetView
            } else if category == .similar {
                if groups.isEmpty {
                    cleanEmptyView(
                        title: "未发现相似连拍或重复照片",
                        subtitle: store.untriagedPhotoCount > 0
                            ? "可点击右上角「续扫剩余」继续检测尚未扫描的照片，或切换到「模糊与废片」查看。"
                            : "已对全部照片完成离线视觉比对，你的相机胶卷没有冗余连拍。"
                    )
                } else {
                    similarGroupsStream
                }
            } else {
                if clutterItems.isEmpty {
                    cleanEmptyView(
                        title: "未发现明显模糊照或冗余废片",
                        subtitle: "当前扫描的照片清晰度良好。"
                    )
                } else {
                    clutterGridStream
                }
            }
        }
        .onAppear {
            if store.scanSummary == nil && !store.isRunningDeviceVisionTriage && store.untriagedPhotoCount > 0 {
                Task { await store.runDevicePhotoVisionTriage(scanAllRemaining: true) }
            } else if store.scanSummary != nil && groups.isEmpty && !clutterItems.isEmpty {
                category = .clutter
            }
        }
        .onChange(of: store.scanSummary?.allItems.count ?? 0) { _, _ in
            if groups.isEmpty && !clutterItems.isEmpty {
                category = .clutter
            }
        }
        .onKeyPress(characters: CharacterSet(charactersIn: "aA")) { _ in
            autoSelectAllRecommended()
            return .handled
        }
    }

    // MARK: - Inline Control Ribbon

    private var controlRibbon: some View {
        HStack(spacing: 12) {
            HStack(spacing: 3) {
                ForEach(ReviewCategory.allCases) { cat in
                    let active = category == cat
                    let count = cat == .similar ? groups.count : clutterItems.count
                    Button {
                        withAnimation(reduceMotion ? nil : .spring(response: 0.26, dampingFraction: 0.84)) {
                            category = cat
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(cat.rawValue)
                                .font(active ? NestFont.captionMedium : NestFont.caption)
                            Text("\(count)")
                                .font(.system(size: 10.5).monospacedDigit())
                                .foregroundStyle(NestColors.textTertiary)
                        }
                        .foregroundStyle(active ? NestColors.textPrimary : NestColors.textSecondary)
                        .padding(.horizontal, 10)
                        .frame(height: NestControlHeight.sm)
                        .background {
                            if active {
                                Capsule(style: .continuous)
                                    .fill(NestColors.selectionFill(for: scheme))
                                    .matchedGeometryEffect(id: "dupCatThumb", in: dupCatNS)
                            }
                        }
                        .contentShape(Capsule(style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .animation(reduceMotion ? nil : .spring(response: 0.26, dampingFraction: 0.84), value: category)

            if store.isRunningDeviceVisionTriage {
                HStack(spacing: 7) {
                    ProgressView().controlSize(.mini)
                    if let prog = store.deviceVisionProgress {
                        Text("正在离线视觉比对 \(prog.done) / \(prog.total)…")
                            .font(NestFont.caption)
                            .monospacedDigit()
                            .foregroundStyle(NestColors.textSecondary)
                    }
                    Button("停止") {
                        store.cancelDevicePhotoVisionTriage()
                    }
                    .buttonStyle(.plain)
                    .font(NestFont.captionMedium)
                    .foregroundStyle(NestColors.persimmon)
                }
            } else if !store.triagedMediaPaths.isEmpty {
                let totalPhotos = max(store.triagedMediaPaths.count, store.activeDeviceMediaItems.filter { $0.kind == "photo" }.count)
                Text("已检 \(store.triagedMediaPaths.count) / \(totalPhotos) 张")
                    .font(NestFont.caption)
                    .monospacedDigit()
                    .foregroundStyle(NestColors.textTertiary)
            }

            Spacer()

            if category == .similar && !groups.isEmpty {
                Button("按建议全选淘汰项 (A)") {
                    autoSelectAllRecommended()
                }
                .buttonStyle(NestPrimaryButtonStyle(compact: true))
            } else if category == .clutter && !clutterItems.isEmpty {
                Button("全选当前废片") {
                    for item in clutterItems where !isFavorite(item) {
                        store.stagedMediaPaths.insert(remotePath(for: item))
                    }
                }
                .buttonStyle(NestPrimaryButtonStyle(compact: true))
            }

            if !store.isRunningDeviceVisionTriage {
                if store.untriagedPhotoCount > 0 {
                    Button("继续扫描下一批 (+\(min(160, store.untriagedPhotoCount)))") {
                        Task { await store.runDevicePhotoVisionTriage(batchSize: 160, scanAllRemaining: false) }
                    }
                    .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                } else {
                    Button("重新扫描") {
                        store.resetDevicePhotoVisionTriage()
                        Task { await store.runDevicePhotoVisionTriage(batchSize: 160, scanAllRemaining: false) }
                    }
                    .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                }
            }
        }
        .padding(.horizontal, 40)
        .padding(.vertical, 10)
    }

    // MARK: - Similar Burst Group Cards

    private var similarGroupsStream: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                ForEach(Array(groups.enumerated()), id: \.element.id) { gIdx, group in
                    let members = [group.recommendedKeep] + group.candidatesToDelete
                    let groupPaths = Set(members.map { remotePath(for: $0) })
                    let selectedCount = groupPaths.intersection(store.stagedMediaPaths).count

                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 10) {
                            Text("第 \(gIdx + 1) 组 · \(members.count) 张相似")
                                .font(NestFont.rowTitle)
                                .foregroundStyle(NestColors.textPrimary)
                            Text(group.evidence.first?.summary ?? "")
                                .font(NestFont.caption)
                                .foregroundStyle(NestColors.textTertiary)
                                .lineLimit(1)
                            Spacer()

                            if selectedCount > 0 {
                                Text("已勾 \(selectedCount) 张")
                                    .font(NestFont.captionMedium)
                                    .foregroundStyle(NestColors.persimmon)
                            }

                            Button("本组全留") {
                                store.stagedMediaPaths.subtract(groupPaths)
                            }
                            .buttonStyle(.plain)
                            .font(NestFont.caption)
                            .foregroundStyle(NestColors.textSecondary)

                            Button("仅留最佳") {
                                store.stagedMediaPaths.remove(remotePath(for: group.recommendedKeep))
                                for cand in group.candidatesToDelete where !isFavorite(cand) {
                                    store.stagedMediaPaths.insert(remotePath(for: cand))
                                }
                            }
                            .buttonStyle(.plain)
                            .font(NestFont.captionMedium)
                            .foregroundStyle(NestColors.persimmon)
                        }

                        LazyVGrid(
                            columns: [GridItem(.adaptive(minimum: 176, maximum: 224), spacing: 10)],
                            spacing: 10
                        ) {
                            ForEach(members) { item in
                                duplicateTile(
                                    item: item,
                                    isBest: item.id == group.recommendedKeep.id
                                )
                            }
                        }
                    }
                    .nestBentoTile(cornerRadius: 12, padding: 14)
                }
            }
            .padding(.horizontal, 40)
            .padding(.top, 14)
            .padding(.bottom, 88)
        }
    }

    // MARK: - Blurry / Clutter Grid

    private var clutterGridStream: some View {
        ScrollView {
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 176, maximum: 224), spacing: 10)],
                spacing: 12
            ) {
                ForEach(clutterItems) { item in
                    duplicateTile(item: item, isBest: false)
                }
            }
            .padding(.horizontal, 40)
            .padding(.top, 14)
            .padding(.bottom, 88)
        }
    }

    // MARK: - Native Comparison Tile (shares staging tray & Lightbox!)

    private func duplicateTile(item: AnalyzedMediaItem, isBest: Bool) -> some View {
        let rp = remotePath(for: item)
        let isSelected = store.stagedMediaPaths.contains(rp)
        let fav = isFavorite(item)

        return VStack(alignment: .leading, spacing: 5) {
            ZStack {
                Color.clear
                    .frame(height: 150)
                    .overlay {
                        AsyncThumbnailImage(url: item.asset.localURL, maxPixelSize: 560)
                    }
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(
                                isSelected ? NestColors.persimmon : (isBest ? NestColors.celadon.opacity(0.7) : NestColors.hairline(for: scheme)),
                                lineWidth: isSelected ? 2.2 : (isBest ? 1.4 : 0.6)
                            )
                    )

                VStack {
                    HStack {
                        if isBest {
                            Text("最佳保留")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2.5)
                                .background(NestColors.celadon.opacity(0.92), in: Capsule())
                        } else if fav {
                            Image(systemName: "heart.fill")
                                .font(.system(size: 10))
                                .foregroundStyle(.white)
                                .padding(5)
                                .background(Color.black.opacity(0.45), in: Circle())
                        }
                        Spacer()
                        NestCheckCircle(isSelected: isSelected)
                    }
                    .padding(7)
                    Spacer()
                }
            }
            .scaleEffect(isSelected ? 0.97 : 1.0)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: isSelected)
            .contentShape(Rectangle())
            .onTapGesture { store.toggleStagedMedia(rp) }
            .contextMenu {
                Button("灯箱查看高清原图") { onOpenLightbox(rp) }
                Divider()
                Button(isSelected ? "取消勾选" : "勾选待淘汰") { store.toggleStagedMedia(rp) }
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(isSelected ? "待淘汰" : (isBest ? "建议保留" : "保留"))
                        .font(NestFont.captionMedium)
                        .foregroundStyle(isSelected ? NestColors.persimmon : (isBest ? NestColors.celadon : NestColors.textSecondary))
                    Spacer()
                    Text(ByteFormat.gbString(item.asset.byteSize))
                        .font(NestFont.caption)
                        .monospacedDigit()
                        .foregroundStyle(NestColors.textTertiary)
                }

                // Visual sharpness / composite quality score bar so users immediately see WHY best shot won!
                let qualityPct = max(8, min(100, Int((item.qualityScore * 100.0).rounded())))
                HStack(spacing: 6) {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(NestColors.barTrack)
                            Capsule()
                                .fill(isBest ? NestColors.celadon : NestColors.systemSlate.opacity(0.65))
                                .frame(width: max(4, geo.size.width * CGFloat(qualityPct) / 100.0))
                        }
                    }
                    .frame(height: 3.5)
                    Text("画质 \(qualityPct)")
                        .font(.system(size: 9.5).monospacedDigit())
                        .foregroundStyle(NestColors.textTertiary)
                }
            }
        }
    }

    // MARK: - States & Actions

    private var scanningPlaceholder: some View {
        VStack(spacing: 12) {
            ProgressView().controlSize(.regular)
            if let prog = store.deviceVisionProgress {
                Text("正在离线预筛并分析本机照片（\(prog.done) / \(prog.total)）…")
                    .font(NestFont.rowTitle)
                    .monospacedDigit()
                    .foregroundStyle(NestColors.textPrimary)
                ProgressView(value: Double(prog.done), total: Double(max(1, prog.total)))
                    .tint(NestColors.persimmon)
                    .frame(width: 260)
            } else {
                Text("正在运行本地 Apple Silicon 视觉去重体检…")
                    .font(NestFont.rowTitle)
                    .foregroundStyle(NestColors.textPrimary)
            }
            Text("全程离线本机处理，检出相似连拍与模糊图后直接在此勾选，通过底部栏一步移入最近删除。")
                .font(NestFont.caption)
                .foregroundStyle(NestColors.textTertiary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var notScannedYetView: some View {
        VStack(spacing: 12) {
            Image(systemName: "sparkles.rectangle.stack")
                .font(.system(size: 32, weight: .ultraLight))
                .foregroundStyle(NestColors.textTertiary)
            Text("离线找出重复连拍与模糊废片")
                .font(NestFont.rowTitle)
                .foregroundStyle(NestColors.textPrimary)
            Button("开始全库智能去重") {
                Task { await store.runDevicePhotoVisionTriage(scanAllRemaining: true) }
            }
            .buttonStyle(NestPrimaryButtonStyle(compact: true))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func cleanEmptyView(title: String, subtitle: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: "checkmark.seal")
                .font(.system(size: 32, weight: .ultraLight))
                .foregroundStyle(NestColors.celadon)
            Text(title)
                .font(NestFont.rowTitle)
                .foregroundStyle(NestColors.textPrimary)
            Text(subtitle)
                .font(NestFont.caption)
                .foregroundStyle(NestColors.textTertiary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func autoSelectAllRecommended() {
        var added = 0
        var skippedFavs = 0
        for g in groups {
            store.stagedMediaPaths.remove(remotePath(for: g.recommendedKeep))
            for cand in g.candidatesToDelete {
                if isFavorite(cand) {
                    skippedFavs += 1
                    continue
                }
                if store.stagedMediaPaths.insert(remotePath(for: cand)).inserted {
                    added += 1
                }
            }
        }
        let favNote = skippedFavs > 0 ? "（已自动保护 \(skippedFavs) 张收藏照片）" : ""
        store.showToast(.info, "已按建议勾选全部次优照片（新增 \(added) 张）\(favNote)，可在底部栏一键处理")
    }
}
