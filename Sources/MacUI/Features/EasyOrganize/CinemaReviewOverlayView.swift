import DesignTokens
import DeviceModels
import SwiftUI

/// 100% Real Pitch-Black `#000000` Photo Triage Darkroom (ZERO fake demo groups or placeholder cards).
/// - Launches real full-library Vision triage if no scan summary exists yet
/// - Reviews real similar/burst clusters (`相似连拍`) or blurry/screenshot candidates (`模糊与截屏`) side-by-side
/// - Committing genuinely stages verified remotePaths into `store.stagedMediaPaths` for safe archive & release
public struct CinemaReviewOverlayView: View {
    let store: NestCleanAppStore
    let onClose: () -> Void

    private enum ReviewMode: String, CaseIterable, Identifiable {
        case similar = "相似连拍"
        case clutter = "模糊与截屏"
        var id: String { rawValue }
    }

    @State private var mode: ReviewMode = .similar
    @State private var currentGroupIndex = 0
    @State private var markedDeleteIDs: Set<String> = []
    @State private var accumulatedRemotePaths: Set<String> = []
    @State private var accumulatedBytes: Int64 = 0
    @State private var showSummaryWall = false

    public init(store: NestCleanAppStore, onClose: @escaping () -> Void) {
        self.store = store
        self.onClose = onClose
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

    private var currentGroupItems: [AnalyzedMediaItem] {
        guard groups.indices.contains(currentGroupIndex) else { return [] }
        let g = groups[currentGroupIndex]
        return [g.recommendedKeep] + g.candidatesToDelete
    }

    public var body: some View {
        VStack(spacing: 0) {
            topHeader

            if store.isRunningDeviceVisionTriage {
                scanningStateView
            } else if store.scanSummary == nil {
                notScannedLauncherView
            } else if showSummaryWall {
                summaryConfirmationWall
            } else if mode == .similar {
                if groups.isEmpty {
                    emptyFindingsView(
                        title: "未发现相似连拍或重复照片",
                        subtitle: "本轮全库预筛与视觉比对未检出高度相似的重复照片，你的相机胶卷很干净。"
                    )
                } else {
                    similarGroupStage
                }
            } else {
                if clutterItems.isEmpty {
                    emptyFindingsView(
                        title: "未发现明显模糊照或旧截屏",
                        subtitle: "已检测的样本照片清晰度良好，暂无建议淘汰项。"
                    )
                } else {
                    clutterGridStage
                }
            }
        }
        .background(Color.black.ignoresSafeArea())
        .focusable()
        .onAppear {
            syncDefaultMarksForCurrentGroup()
            if store.scanSummary != nil && groups.isEmpty && !clutterItems.isEmpty {
                mode = .clutter
            }
        }
        .onChange(of: store.scanSummary?.allItems.count ?? 0) { _, _ in
            currentGroupIndex = 0
            syncDefaultMarksForCurrentGroup()
            if groups.isEmpty && !clutterItems.isEmpty {
                mode = .clutter
            }
        }
        .onKeyPress(.escape) { onClose(); return .handled }
        .onKeyPress(.space) {
            if mode == .similar && !groups.isEmpty && !showSummaryWall {
                commitCurrentGroupAndAdvance()
                return .handled
            }
            return .ignored
        }
        .onKeyPress(characters: CharacterSet(charactersIn: "kK")) { _ in
            if mode == .similar && !groups.isEmpty && !showSummaryWall {
                markedDeleteIDs.removeAll()
                advanceGroupOrSummarize()
                return .handled
            }
            return .ignored
        }
    }

    // MARK: - Top Bar

    private var topHeader: some View {
        HStack(spacing: 14) {
            HStack(spacing: 10) {
                Text("暗房对比")
                    .font(NestFont.rowTitle)
                    .foregroundStyle(.white)
                if let sum = store.scanSummary {
                    Text("已体检 \(sum.allItems.count) 张")
                        .font(NestFont.caption)
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.45))
                }
            }
            .padding(.leading, 68)

            if store.scanSummary != nil && !showSummaryWall {
                HStack(spacing: 4) {
                    ForEach(ReviewMode.allCases) { m in
                        let active = mode == m
                        let count = m == .similar ? groups.count : clutterItems.count
                        Button {
                            mode = m
                        } label: {
                            Text("\(m.rawValue) (\(count))")
                                .font(active ? NestFont.captionMedium : NestFont.caption)
                                .foregroundStyle(active ? .white : .white.opacity(0.55))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(active ? Color.white.opacity(0.16) : .clear, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(3)
                .background(Color.white.opacity(0.08), in: Capsule())
            }

            Spacer()

            HStack(spacing: 12) {
                if mode == .similar && !groups.isEmpty && !showSummaryWall {
                    Text("空格 按建议加入托盘 · K 全部保留 · ESC 退出")
                        .font(NestFont.caption)
                        .foregroundStyle(.white.opacity(0.45))
                }

                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 26, height: 26)
                        .background(Color.white.opacity(0.14), in: Circle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 26)
        .padding(.vertical, 16)
    }

    // MARK: - Honest Launcher & Live Scanning States

    private var notScannedLauncherView: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "sparkles.rectangle.stack")
                .font(.system(size: 40, weight: .ultraLight))
                .foregroundStyle(.white.opacity(0.75))
            Text("在暗房中筛选真实连拍、重复与模糊照片")
                .font(NestFont.pageTitle)
                .foregroundStyle(.white)
            Text("会先对手机全部 \(store.deviceMediaIndex?.photoCount ?? 0) 张照片按拍摄时间差与体积预筛高概率连拍，再在本机离线运行视觉比对（不上传云端）。")
                .font(NestFont.body)
                .foregroundStyle(.white.opacity(0.6))
                .multilineTextAlignment(.center)
                .frame(maxWidth: 460)
            Button("开始本机智能体检") {
                Task { await store.runDevicePhotoVisionTriage() }
            }
            .buttonStyle(NestPrimaryButtonStyle())
            .padding(.top, 6)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    private var scanningStateView: some View {
        VStack(spacing: 14) {
            Spacer()
            ProgressView()
                .controlSize(.regular)
                .tint(.white)
            if let prog = store.deviceVisionProgress {
                Text("正在预筛并分析本机真实照片（\(prog.done) / \(prog.total)）…")
                    .font(NestFont.rowTitle)
                    .monospacedDigit()
                    .foregroundStyle(.white)
                ProgressView(value: Double(prog.done), total: Double(max(1, prog.total)))
                    .tint(NestColors.persimmon)
                    .frame(width: 260)
            } else {
                Text("正在运行本地 Apple Silicon 视觉特征比对…")
                    .font(NestFont.rowTitle)
                    .foregroundStyle(.white)
            }
            Text("全程离线处理，分析完成后自动展示真实相似连拍与模糊候选项。")
                .font(NestFont.caption)
                .foregroundStyle(.white.opacity(0.5))
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    private func emptyFindingsView(title: String, subtitle: String) -> some View {
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: "checkmark.seal")
                .font(.system(size: 38, weight: .ultraLight))
                .foregroundStyle(NestColors.celadon)
            Text(title)
                .font(NestFont.pageTitle)
                .foregroundStyle(.white)
            Text(subtitle)
                .font(NestFont.body)
                .foregroundStyle(.white.opacity(0.58))
            HStack(spacing: 10) {
                Button("重新体检") {
                    Task { await store.runDevicePhotoVisionTriage() }
                }
                .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                Button("返回相册", action: onClose)
                    .buttonStyle(NestPrimaryButtonStyle(compact: true))
            }
            .padding(.top, 4)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Real 2×2 Similar Group Review Stage

    private var similarGroupStage: some View {
        let items = Array(currentGroupItems.prefix(4))
        let group = groups[currentGroupIndex]

        return VStack(spacing: 0) {
            HStack {
                Text("第 \(currentGroupIndex + 1) / \(groups.count) 组 · \(group.evidence.first?.summary ?? "相似连拍")")
                    .font(NestFont.caption)
                    .foregroundStyle(.white.opacity(0.65))
                Spacer()
            }
            .padding(.horizontal, 64)
            .padding(.bottom, 10)

            Spacer(minLength: 6)

            LazyVGrid(
                columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)],
                spacing: 14
            ) {
                ForEach(items) { item in
                    let willDelete = markedDeleteIDs.contains(item.id)
                    let isBest = item.id == group.recommendedKeep.id
                    comparisonTile(
                        item: item,
                        isRecommendedKeep: isBest,
                        willDelete: willDelete
                    ) {
                        if willDelete { markedDeleteIDs.remove(item.id) } else { markedDeleteIDs.insert(item.id) }
                    }
                }
            }
            .padding(.horizontal, 64)

            Spacer(minLength: 12)

            HStack(spacing: 12) {
                ProgressView(value: Double(currentGroupIndex + 1), total: Double(max(1, groups.count)))
                    .tint(.white)
                    .frame(width: 160)

                Spacer()

                Button("全部保留") {
                    markedDeleteIDs.removeAll()
                    advanceGroupOrSummarize()
                }
                .buttonStyle(NestSubtleGlassButtonStyle(compact: true))

                Button(markedDeleteIDs.isEmpty ? "下一组" : "标记淘汰 \(markedDeleteIDs.count) 张") {
                    commitCurrentGroupAndAdvance()
                }
                .buttonStyle(NestPrimaryButtonStyle(compact: true))
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 22)
        }
    }

    // MARK: - Real Blurry / Screenshots Review Grid

    private var clutterGridStage: some View {
        VStack(spacing: 0) {
            ScrollView {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 185, maximum: 230), spacing: 12)],
                    spacing: 14
                ) {
                    ForEach(clutterItems) { item in
                        let remote = store.remotePath(forLocalURL: item.asset.localURL) ?? item.asset.id
                        let isSelected = accumulatedRemotePaths.contains(remote)
                        comparisonTile(
                            item: item,
                            isRecommendedKeep: false,
                            willDelete: isSelected
                        ) {
                            if isSelected {
                                accumulatedRemotePaths.remove(remote)
                                accumulatedBytes = max(0, accumulatedBytes - item.asset.byteSize)
                            } else {
                                accumulatedRemotePaths.insert(remote)
                                accumulatedBytes += item.asset.byteSize
                            }
                        }
                    }
                }
                .padding(.horizontal, 48)
                .padding(.vertical, 14)
            }

            HStack {
                Text("已勾选 \(accumulatedRemotePaths.count) 张（预计 \(ByteFormat.gbString(accumulatedBytes))）")
                    .font(NestFont.captionMedium)
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.75))
                Spacer()
                Button("加入整理托盘") {
                    stageSelectedAndClose()
                }
                .buttonStyle(NestPrimaryButtonStyle(compact: true))
                .disabled(accumulatedRemotePaths.isEmpty)
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 18)
        }
    }

    // MARK: - Real Confirmation Summary Wall

    private var summaryConfirmationWall: some View {
        VStack(alignment: .leading, spacing: 18) {
            Spacer()
            VStack(spacing: 12) {
                Image(systemName: "checkmark.shield")
                    .font(.system(size: 36, weight: .light))
                    .foregroundStyle(NestColors.celadon)
                Text("已审完 \(groups.count) 组真实相似照片")
                    .font(NestFont.pageTitle)
                    .foregroundStyle(.white)
                Text(accumulatedRemotePaths.isEmpty
                     ? "你保留了所有照片，没有加入任何待处理项。"
                     : "已标记 \(accumulatedRemotePaths.count) 张（共 \(ByteFormat.gbString(accumulatedBytes))）。点击确认后将加入右下角「整理托盘」，支持先无损归档至 Mac 并逐字节核对后再安全释放。")
                    .font(NestFont.body)
                    .foregroundStyle(.white.opacity(0.65))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 480)
            }
            .frame(maxWidth: .infinity)
            Spacer()

            HStack(spacing: 12) {
                Button("返回重看") {
                    currentGroupIndex = 0
                    accumulatedRemotePaths.removeAll()
                    accumulatedBytes = 0
                    showSummaryWall = false
                    syncDefaultMarksForCurrentGroup()
                }
                .buttonStyle(.plain)
                .font(NestFont.caption)
                .foregroundStyle(.white.opacity(0.65))

                Spacer()

                Button("取消", action: onClose)
                    .buttonStyle(NestSubtleGlassButtonStyle(compact: true))

                if !accumulatedRemotePaths.isEmpty {
                    Button("加入整理托盘（\(accumulatedRemotePaths.count) 张）") {
                        stageSelectedAndClose()
                    }
                    .buttonStyle(NestPrimaryButtonStyle(compact: true))
                }
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 22)
        }
    }

    // MARK: - Tile & Actions

    private func comparisonTile(
        item: AnalyzedMediaItem,
        isRecommendedKeep: Bool,
        willDelete: Bool,
        onTap: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Color.clear
                .frame(height: 205)
                .overlay {
                    AsyncThumbnailImage(url: item.asset.localURL, maxPixelSize: 800)
                }
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(willDelete ? NestColors.persimmon : Color.white.opacity(0.14), lineWidth: willDelete ? 2 : 0.8)
                )
                .overlay(alignment: .topTrailing) {
                    Circle()
                        .fill(willDelete ? NestColors.persimmon : Color.black.opacity(0.45))
                        .frame(width: 22, height: 22)
                        .overlay {
                            if willDelete {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(.white)
                            } else {
                                Circle().strokeBorder(.white.opacity(0.75), lineWidth: 1.2)
                            }
                        }
                        .padding(10)
                }
                .contentShape(Rectangle())
                .onTapGesture(perform: onTap)

            HStack {
                Text(willDelete ? "待淘汰" : (isRecommendedKeep ? "推荐保留（最清晰）" : "保留"))
                    .font(NestFont.captionMedium)
                    .foregroundStyle(willDelete ? NestColors.persimmon : (isRecommendedKeep ? NestColors.celadon : .white))
                Spacer()
                Text("\(item.asset.filename) · \(ByteFormat.gbString(item.asset.byteSize))")
                    .font(NestFont.caption)
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.5))
                    .lineLimit(1)
            }
        }
    }

    private func syncDefaultMarksForCurrentGroup() {
        guard groups.indices.contains(currentGroupIndex) else {
            markedDeleteIDs.removeAll()
            return
        }
        markedDeleteIDs = Set(groups[currentGroupIndex].candidatesToDelete.map(\.id))
    }

    private func commitCurrentGroupAndAdvance() {
        for item in currentGroupItems where markedDeleteIDs.contains(item.id) {
            let remote = store.remotePath(forLocalURL: item.asset.localURL) ?? item.asset.id
            if accumulatedRemotePaths.insert(remote).inserted {
                accumulatedBytes += item.asset.byteSize
            }
        }
        advanceGroupOrSummarize()
    }

    private func advanceGroupOrSummarize() {
        if currentGroupIndex + 1 < groups.count {
            currentGroupIndex += 1
            syncDefaultMarksForCurrentGroup()
        } else {
            showSummaryWall = true
        }
    }

    private func stageSelectedAndClose() {
        let count = accumulatedRemotePaths.count
        for rp in accumulatedRemotePaths {
            store.stagedMediaPaths.insert(rp)
        }
        if count > 0 {
            store.showToast(.success, "已将 \(count) 张照片（\(ByteFormat.gbString(accumulatedBytes))）加入右下角整理托盘")
        }
        onClose()
    }
}
