import AppKit
import DesignTokens
import DeviceModels
import NativeBridges
import SwiftUI

/// 100% Real, Closed-Loop Multi-Batch Pitch-Black `#000000` Photo Triage Darkroom:
/// - Dual view (`G`): Single-Group 2×2 Precision Zoom ↔ Multi-Group Batch Waterfall Overview
/// - Full Lightroom keyboard workflow (`1-4`, `←`/`→`/`J`/`L`, `Space`, `K`, `D`, `A`, `Tab`, `G`, `⌘Return`, `ESC`)
/// - Multi-batch continuation right inside the darkroom (`+ 续扫下一批` / `全库扫完`)
/// - Direct closed-loop execution: Archive + SHA-256 Verify + Real ImageCaptureCore Safe Delete + Instant State Pruning
public struct CinemaReviewOverlayView: View {
    let store: NestCleanAppStore
    let onClose: () -> Void

    private enum ReviewMode: String, CaseIterable, Identifiable {
        case similar = "相似连拍"
        case clutter = "模糊与截屏"
        var id: String { rawValue }
    }

    private enum LayoutMode: String {
        case singleGroup = "单组精修"
        case multiBatchOverview = "多组总览"
    }

    @FocusState private var isDarkroomFocused: Bool
    @State private var mode: ReviewMode = .similar
    @State private var layoutMode: LayoutMode = .singleGroup
    @State private var currentGroupIndex = 0
    /// Unified selection across ALL groups + clutter items (keyed by real iPhone remotePath).
    @State private var selectedRemotePaths: Set<String> = []
    @State private var showSummaryWall = false
    @State private var isExecutingClosure = false
    @State private var showShortcutLegend = true
    @State private var showConfirmDeleteAlert = false
    @State private var closureMessage: String?
    @State private var closureSucceededDeleteCount: Int?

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

    private var selectedTotalBytes: Int64 {
        guard let sum = store.scanSummary else { return 0 }
        var seen = Set<String>()
        var total: Int64 = 0
        for item in sum.allItems {
            let rp = remotePath(for: item)
            if selectedRemotePaths.contains(rp) && seen.insert(rp).inserted {
                total += item.asset.byteSize
            }
        }
        return total
    }

    private func remotePath(for item: AnalyzedMediaItem) -> String {
        store.remotePath(forLocalURL: item.asset.localURL) ?? item.asset.id
    }

    public var body: some View {
        VStack(spacing: 0) {
            topHeader

            darkroomPreflightBanner

            if let msg = closureMessage {
                closureResultBanner(msg)
            }

            if store.isRunningDeviceVisionTriage && store.scanSummary == nil {
                scanningStateView
            } else if store.scanSummary == nil {
                notScannedLauncherView
            } else if showSummaryWall {
                summaryConfirmationWall
            } else if mode == .similar {
                if groups.isEmpty {
                    emptyFindingsView(
                        title: "当前已检批次中暂无待处理的相似连拍",
                        subtitle: store.untriagedPhotoCount > 0
                            ? "已处理的照片已自动剔除。还可继续扫描剩余 \(store.untriagedPhotoCount) 张照片寻找更多重复连拍。"
                            : "已扫描并复核完全部照片，你的相机胶卷非常干净。"
                    )
                } else if layoutMode == .multiBatchOverview {
                    multiBatchOverviewStage
                } else {
                    similarGroupStage
                }
            } else {
                if clutterItems.isEmpty {
                    emptyFindingsView(
                        title: "当前已检批次中暂无待处理的模糊照或截屏",
                        subtitle: store.untriagedPhotoCount > 0
                            ? "可点击右上角「+ 续扫下一批」继续检测剩余 \(store.untriagedPhotoCount) 张照片。"
                            : "所有检测出的模糊照与截屏均已清理完毕。"
                    )
                } else {
                    clutterGridStage
                }
            }

            if showShortcutLegend && store.scanSummary != nil && !showSummaryWall {
                shortcutLegendFooter
            }
        }
        .background(Color.black.ignoresSafeArea())
        .focusable()
        .focused($isDarkroomFocused)
        .onAppear {
            isDarkroomFocused = true
            clampGroupIndex()
            if store.scanSummary == nil && !store.isRunningDeviceVisionTriage && store.untriagedPhotoCount > 0 {
                // Auto-start full-library triage immediately on entering Darkroom (zero extra click!)
                Task { await store.runDevicePhotoVisionTriage(scanAllRemaining: true) }
            }
            if selectedRemotePaths.isEmpty && !groups.isEmpty {
                preselectRecommendedForCurrentGroup()
            }
            if store.scanSummary != nil && groups.isEmpty && !clutterItems.isEmpty {
                mode = .clutter
            }
        }
        .onChange(of: groups.count) { _, _ in
            clampGroupIndex()
        }
        .onKeyPress(.escape) {
            if showSummaryWall {
                showSummaryWall = false
            } else {
                onClose()
            }
            return .handled
        }
        .onKeyPress(.leftArrow) {
            guard !showSummaryWall, mode == .similar, layoutMode == .singleGroup, !groups.isEmpty else { return .ignored }
            navigateGroup(delta: -1)
            return .handled
        }
        .onKeyPress(.rightArrow) {
            guard !showSummaryWall, mode == .similar, layoutMode == .singleGroup, !groups.isEmpty else { return .ignored }
            navigateGroup(delta: 1)
            return .handled
        }
        .onKeyPress(.tab) {
            guard !showSummaryWall, store.scanSummary != nil else { return .ignored }
            mode = (mode == .similar) ? .clutter : .similar
            return .handled
        }
        .onKeyPress(.space) {
            guard !showSummaryWall, mode == .similar, !groups.isEmpty else { return .ignored }
            if layoutMode == .singleGroup {
                if currentGroupIndex + 1 < groups.count {
                    currentGroupIndex += 1
                    ensureGroupHasInitialRecommendationIfUnvisited()
                } else {
                    showSummaryWall = true
                }
            } else {
                showSummaryWall = true
            }
            return .handled
        }
        .onKeyPress(.return) {
            guard store.scanSummary != nil, !selectedRemotePaths.isEmpty else { return .ignored }
            showSummaryWall = true
            return .handled
        }
        .onKeyPress(characters: CharacterSet(charactersIn: "1234")) { press in
            guard !showSummaryWall, mode == .similar, layoutMode == .singleGroup else { return .ignored }
            if let num = Int(press.characters), num >= 1 {
                let idx = num - 1
                let items = Array(currentGroupItems.prefix(4))
                if items.indices.contains(idx) {
                    toggleSelection(for: items[idx])
                    return .handled
                }
            }
            return .ignored
        }
        .onKeyPress(characters: CharacterSet(charactersIn: "jJlLkKdDaAgG")) { press in
            guard !showSummaryWall, store.scanSummary != nil else { return .ignored }
            switch press.characters.lowercased() {
            case "j":
                if mode == .similar && layoutMode == .singleGroup { navigateGroup(delta: -1) }
            case "l":
                if mode == .similar && layoutMode == .singleGroup { navigateGroup(delta: 1) }
            case "k":
                if mode == .similar && !groups.isEmpty {
                    keepAllInCurrentGroupAndAdvance()
                }
            case "d":
                if mode == .similar && !groups.isEmpty {
                    preselectRecommendedForCurrentGroup()
                }
            case "a":
                autoSelectAllRecommendedAcrossBatches()
            case "g":
                if mode == .similar {
                    layoutMode = (layoutMode == .singleGroup) ? .multiBatchOverview : .singleGroup
                }
            default:
                return .ignored
            }
            return .handled
        }
        .alert("确认归档核对并删除手机原件？", isPresented: $showConfirmDeleteAlert) {
            Button("取消", role: .cancel) {}
            Button("归档并删除 \(selectedRemotePaths.count) 张", role: .destructive) {
                executeDirectClosure(archiveFirst: true, releaseFromPhone: true)
            }
        } message: {
            Text("系统会先将这 \(selectedRemotePaths.count) 张原图无损归档至「\(store.archiveDirectory.lastPathComponent)」并逐文件校验字节大小与 SHA-256；校验全部通过后，再调用苹果系统相册接口安全删除手机原件，并即时从暗房移除已处理项。")
        }
    }

    // MARK: - Top Header Bar

    private var topHeader: some View {
        HStack(spacing: 12) {
            HStack(spacing: 9) {
                Text("暗房对比")
                    .font(NestFont.rowTitle)
                    .foregroundStyle(.white)
                let totalPhotos = store.deviceMediaIndex?.photoCount ?? 0
                if !store.triagedMediaPaths.isEmpty {
                    Text("已检 \(store.triagedMediaPaths.count) / \(max(totalPhotos, store.triagedMediaPaths.count))")
                        .font(NestFont.caption)
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.5))
                }
            }
            .padding(.leading, 68)

            if store.scanSummary != nil && !showSummaryWall {
                HStack(spacing: 3) {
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

                if mode == .similar && !groups.isEmpty {
                    Button {
                        layoutMode = (layoutMode == .singleGroup) ? .multiBatchOverview : .singleGroup
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: layoutMode == .singleGroup ? "square.grid.2x2" : "rectangle.split.2x2")
                                .font(.system(size: 10.5))
                            Text(layoutMode == .singleGroup ? "多组总览 (G)" : "单组精修 (G)")
                        }
                        .font(NestFont.caption)
                        .foregroundStyle(.white.opacity(0.85))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.white.opacity(0.11), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }

            Spacer()

            HStack(spacing: 8) {
                if store.isRunningDeviceVisionTriage {
                    Button {
                        store.cancelDevicePhotoVisionTriage()
                    } label: {
                        HStack(spacing: 5) {
                            ProgressView().controlSize(.mini).tint(.white)
                            if let p = store.deviceVisionProgress {
                                Text("续扫 \(p.done)/\(p.total) · 停")
                                    .monospacedDigit()
                            } else {
                                Text("扫描中…")
                            }
                        }
                        .font(NestFont.caption)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.white.opacity(0.14), in: Capsule())
                    }
                    .buttonStyle(.plain)
                } else if store.untriagedPhotoCount > 0 && store.scanSummary != nil {
                    Button("+ 续扫下一批") {
                        Task { await store.runDevicePhotoVisionTriage(batchSize: 80, scanAllRemaining: false) }
                    }
                    .buttonStyle(.plain)
                    .font(NestFont.captionMedium)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.white.opacity(0.14), in: Capsule())

                    Button("全库扫完 (\(store.untriagedPhotoCount))") {
                        Task { await store.runDevicePhotoVisionTriage(scanAllRemaining: true) }
                    }
                    .buttonStyle(.plain)
                    .font(NestFont.caption)
                    .foregroundStyle(.white.opacity(0.75))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(Color.white.opacity(0.08), in: Capsule())
                }

                if !selectedRemotePaths.isEmpty && !showSummaryWall {
                    Button("结算处理 (\(selectedRemotePaths.count))") {
                        showSummaryWall = true
                    }
                    .buttonStyle(.plain)
                    .font(NestFont.captionMedium)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5.5)
                    .background(NestColors.persimmon, in: Capsule())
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
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
    }

    @ViewBuilder
    private var darkroomPreflightBanner: some View {
        switch store.photoDeletionPreflight {
        case .iCloudNeedsSetup:
            HStack(spacing: 10) {
                Circle().fill(NestColors.amber).frame(width: 7, height: 7)
                Text("提前提示：此 iPhone 开启了「iCloud 照片」，苹果禁用 USB 直删。建议现在就选好删除通道，免得筛完删不掉：")
                    .font(NestFont.caption)
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(1)
                Spacer()
                Button("授权本机照片库（方案 1）") {
                    Task { await store.requestMacPhotoLibraryAccessForDeletion() }
                }
                .buttonStyle(.plain)
                .font(NestFont.captionMedium)
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 4.5)
                .background(NestColors.persimmon, in: Capsule())

                Button("手机快捷指令（方案 2）") {
                    store.showPhotoDeleteHandoffModal = true
                }
                .buttonStyle(.plain)
                .font(NestFont.caption)
                .foregroundStyle(.white.opacity(0.85))
                .padding(.horizontal, 10)
                .padding(.vertical, 4.5)
                .background(Color.white.opacity(0.14), in: Capsule())
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 8)
            .background(NestColors.amber.opacity(0.16))

        case .deviceLocked:
            HStack(spacing: 10) {
                Circle().fill(NestColors.amber).frame(width: 7, height: 7)
                Text("iPhone 处于锁屏状态，请解锁屏幕或授权本机照片库以启用自动删除闭环。")
                    .font(NestFont.caption)
                    .foregroundStyle(.white.opacity(0.88))
                Spacer()
                Button("重新检测") {
                    Task { await store.runPhotoDeletionPreflight() }
                }
                .buttonStyle(.plain)
                .font(NestFont.captionMedium)
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Color.white.opacity(0.16), in: Capsule())
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 8)
            .background(NestColors.amber.opacity(0.16))

        default:
            EmptyView()
        }
    }

    private func closureResultBanner(_ text: String) -> some View {
        let isWarn = (closureSucceededDeleteCount == 0)
        return HStack(spacing: 10) {
            Circle()
                .fill(isWarn ? NestColors.amber : NestColors.celadon)
                .frame(width: 7, height: 7)
            Text(text)
                .font(NestFont.captionMedium)
                .foregroundStyle(.white)
            Spacer()
            Button("打开归档目录") {
                NSWorkspace.shared.open(store.archiveDirectory)
            }
            .buttonStyle(.plain)
            .font(NestFont.captionMedium)
            .foregroundStyle(NestColors.persimmon)
            Button {
                closureMessage = nil
            } label: {
                Image(systemName: "xmark").font(.system(size: 10)).foregroundStyle(.white.opacity(0.6))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 9)
        .background((isWarn ? NestColors.amber : NestColors.celadon).opacity(0.18))
    }

    // MARK: - Launcher & Scanning States

    private var notScannedLauncherView: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "sparkles.rectangle.stack")
                .font(.system(size: 40, weight: .ultraLight))
                .foregroundStyle(.white.opacity(0.75))
            Text("暗房多批对比 · 找出真正可删的连拍与重复照")
                .font(NestFont.pageTitle)
                .foregroundStyle(.white)
            Text("先对手机全部 \(store.deviceMediaIndex?.photoCount ?? 0) 张照片按连拍时间差与同体积预筛，再离线跑视觉比对；支持连续续扫多批与全键盘极速筛选。")
                .font(NestFont.body)
                .foregroundStyle(.white.opacity(0.6))
                .multilineTextAlignment(.center)
                .frame(maxWidth: 480)
            HStack(spacing: 12) {
                Button("快速体检首批（80 张）") {
                    Task { await store.runDevicePhotoVisionTriage(batchSize: 80, scanAllRemaining: false) }
                }
                .buttonStyle(NestPrimaryButtonStyle())

                Button("一次性全库体检（\(store.untriagedPhotoCount) 张）") {
                    Task { await store.runDevicePhotoVisionTriage(scanAllRemaining: true) }
                }
                .buttonStyle(.plain)
                .font(NestFont.bodyMedium)
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
                .background(Color.white.opacity(0.14), in: Capsule())
            }
            .padding(.top, 6)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    private var scanningStateView: some View {
        VStack(spacing: 14) {
            Spacer()
            ProgressView().controlSize(.regular).tint(.white)
            if let prog = store.deviceVisionProgress {
                Text("正在预筛并分析本机真实照片（\(prog.done) / \(prog.total)）…")
                    .font(NestFont.rowTitle)
                    .monospacedDigit()
                    .foregroundStyle(.white)
                ProgressView(value: Double(prog.done), total: Double(max(1, prog.total)))
                    .tint(NestColors.persimmon)
                    .frame(width: 280)
            } else {
                Text("正在运行本地 Apple Silicon 视觉特征比对…")
                    .font(NestFont.rowTitle)
                    .foregroundStyle(.white)
            }
            Button("停止扫描") {
                store.cancelDevicePhotoVisionTriage()
            }
            .buttonStyle(.plain)
            .font(NestFont.caption)
            .foregroundStyle(.white.opacity(0.65))
            .padding(.top, 6)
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
                .foregroundStyle(.white.opacity(0.6))
                .multilineTextAlignment(.center)
                .frame(maxWidth: 460)
            HStack(spacing: 10) {
                if store.untriagedPhotoCount > 0 {
                    Button("续扫下一批（+80 张）") {
                        Task { await store.runDevicePhotoVisionTriage(batchSize: 80, scanAllRemaining: false) }
                    }
                    .buttonStyle(NestPrimaryButtonStyle(compact: true))
                }
                Button("返回相册", action: onClose)
                    .buttonStyle(.plain)
                    .font(NestFont.captionMedium)
                    .foregroundStyle(.white.opacity(0.8))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.14), in: Capsule())
            }
            .padding(.top, 4)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - View 1: Single-Group 2×2 Precision Zoom

    private var similarGroupStage: some View {
        let items = Array(currentGroupItems.prefix(4))
        let group = groups[currentGroupIndex]

        return VStack(spacing: 0) {
            HStack {
                Text("第 \(currentGroupIndex + 1) / \(groups.count) 组 · \(group.evidence.first?.summary ?? "相似连拍")")
                    .font(NestFont.caption)
                    .foregroundStyle(.white.opacity(0.65))
                Spacer()
                Button("全选所有组建议淘汰项 (A)") {
                    autoSelectAllRecommendedAcrossBatches()
                }
                .buttonStyle(.plain)
                .font(NestFont.captionMedium)
                .foregroundStyle(NestColors.persimmon)
            }
            .padding(.horizontal, 60)
            .padding(.bottom, 8)

            Spacer(minLength: 4)

            LazyVGrid(
                columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)],
                spacing: 14
            ) {
                ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                    let rp = remotePath(for: item)
                    let willDelete = selectedRemotePaths.contains(rp)
                    let isBest = item.id == group.recommendedKeep.id
                    comparisonTile(
                        shortcutDigit: idx + 1,
                        item: item,
                        isRecommendedKeep: isBest,
                        willDelete: willDelete,
                        tileHeight: 200
                    ) {
                        toggleSelection(for: item)
                    }
                }
            }
            .padding(.horizontal, 60)

            Spacer(minLength: 10)

            HStack(spacing: 12) {
                Button {
                    navigateGroup(delta: -1)
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(currentGroupIndex > 0 ? 0.9 : 0.3))
                        .frame(width: 28, height: 28)
                        .background(Color.white.opacity(0.1), in: Circle())
                }
                .buttonStyle(.plain)
                .disabled(currentGroupIndex == 0)

                ProgressView(value: Double(currentGroupIndex + 1), total: Double(max(1, groups.count)))
                    .tint(.white)
                    .frame(width: 140)

                Button {
                    navigateGroup(delta: 1)
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(currentGroupIndex + 1 < groups.count ? 0.9 : 0.3))
                        .frame(width: 28, height: 28)
                        .background(Color.white.opacity(0.1), in: Circle())
                }
                .buttonStyle(.plain)
                .disabled(currentGroupIndex + 1 >= groups.count)

                Text("已累计勾选 \(selectedRemotePaths.count) 张（\(ByteFormat.gbString(selectedTotalBytes))）")
                    .font(NestFont.caption)
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.6))

                Spacer()

                Button("本组全留 (K)") {
                    keepAllInCurrentGroupAndAdvance()
                }
                .buttonStyle(.plain)
                .font(NestFont.captionMedium)
                .foregroundStyle(.white.opacity(0.85))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Color.white.opacity(0.12), in: Capsule())

                Button(currentGroupIndex + 1 < groups.count ? "下一组 (Space)" : "进入确认结算 (Space)") {
                    if currentGroupIndex + 1 < groups.count {
                        currentGroupIndex += 1
                        ensureGroupHasInitialRecommendationIfUnvisited()
                    } else {
                        showSummaryWall = true
                    }
                }
                .buttonStyle(NestPrimaryButtonStyle(compact: true))
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 12)
        }
    }

    // MARK: - View 2: Multi-Group Batch Waterfall Overview (一次看清并处理全部多批!)

    private var multiBatchOverviewStage: some View {
        VStack(spacing: 0) {
            HStack {
                Text("共 \(groups.count) 组相似连拍 · 已累计勾选 \(selectedRemotePaths.count) 张（\(ByteFormat.gbString(selectedTotalBytes))）")
                    .font(NestFont.captionMedium)
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.75))
                Spacer()
                Button("清空全部勾选") {
                    selectedRemotePaths.removeAll()
                }
                .buttonStyle(.plain)
                .font(NestFont.caption)
                .foregroundStyle(.white.opacity(0.55))
                .padding(.trailing, 8)

                Button("全部按智能建议一键预选 (A)") {
                    autoSelectAllRecommendedAcrossBatches()
                }
                .buttonStyle(.plain)
                .font(NestFont.captionMedium)
                .foregroundStyle(NestColors.persimmon)
            }
            .padding(.horizontal, 36)
            .padding(.bottom, 10)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    ForEach(Array(groups.enumerated()), id: \.element.id) { gIdx, group in
                        let members = [group.recommendedKeep] + group.candidatesToDelete
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("第 \(gIdx + 1) 组 · \(members.count) 张")
                                    .font(NestFont.captionMedium)
                                    .foregroundStyle(.white)
                                Text(group.evidence.first?.summary ?? "")
                                    .font(NestFont.caption)
                                    .foregroundStyle(.white.opacity(0.45))
                                    .lineLimit(1)
                                Spacer()
                                Button("放大精修") {
                                    currentGroupIndex = gIdx
                                    layoutMode = .singleGroup
                                }
                                .buttonStyle(.plain)
                                .font(NestFont.caption)
                                .foregroundStyle(.white.opacity(0.65))
                            }

                            LazyVGrid(
                                columns: [GridItem(.adaptive(minimum: 165, maximum: 210), spacing: 10)],
                                spacing: 10
                            ) {
                                ForEach(members) { item in
                                    let rp = remotePath(for: item)
                                    let willDelete = selectedRemotePaths.contains(rp)
                                    comparisonTile(
                                        shortcutDigit: nil,
                                        item: item,
                                        isRecommendedKeep: item.id == group.recommendedKeep.id,
                                        willDelete: willDelete,
                                        tileHeight: 138
                                    ) {
                                        toggleSelection(for: item)
                                    }
                                }
                            }
                        }
                        .padding(14)
                        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                }
                .padding(.horizontal, 36)
                .padding(.bottom, 16)
            }
        }
    }

    // MARK: - Clutter (Blurry / Screenshots) Multi-Select Grid

    private var clutterGridStage: some View {
        VStack(spacing: 0) {
            HStack {
                Text("共检出 \(clutterItems.count) 张模糊照或旧截屏 · 已勾选 \(selectedRemotePaths.count) 张（\(ByteFormat.gbString(selectedTotalBytes))）")
                    .font(NestFont.captionMedium)
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.75))
                Spacer()
                Button("全选当前列表") {
                    for item in clutterItems {
                        selectedRemotePaths.insert(remotePath(for: item))
                    }
                }
                .buttonStyle(.plain)
                .font(NestFont.captionMedium)
                .foregroundStyle(NestColors.persimmon)
            }
            .padding(.horizontal, 40)
            .padding(.bottom, 10)

            ScrollView {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 175, maximum: 220), spacing: 12)],
                    spacing: 14
                ) {
                    ForEach(clutterItems) { item in
                        let rp = remotePath(for: item)
                        comparisonTile(
                            shortcutDigit: nil,
                            item: item,
                            isRecommendedKeep: false,
                            willDelete: selectedRemotePaths.contains(rp),
                            tileHeight: 155
                        ) {
                            toggleSelection(for: item)
                        }
                    }
                }
                .padding(.horizontal, 40)
                .padding(.bottom, 16)
            }
        }
    }

    // MARK: - Direct Closed-Loop Confirmation Wall

    private var summaryConfirmationWall: some View {
        VStack(spacing: 18) {
            Spacer()
            if isExecutingClosure {
                ProgressView().controlSize(.large).tint(.white)
                Text(store.transaction.statusLine.isEmpty ? "正在执行无损归档、SHA-256 核对与安全释放…" : store.transaction.statusLine)
                    .font(NestFont.rowTitle)
                    .foregroundStyle(.white)
                ProgressView(value: store.transaction.progress)
                    .tint(NestColors.persimmon)
                    .frame(width: 300)
            } else {
                Image(systemName: "checkmark.shield")
                    .font(.system(size: 38, weight: .light))
                    .foregroundStyle(NestColors.celadon)
                Text(selectedRemotePaths.isEmpty
                     ? "还没有勾选任何待淘汰照片"
                     : "已选定 \(selectedRemotePaths.count) 张照片（\(ByteFormat.gbString(selectedTotalBytes))）")
                    .font(NestFont.pageTitle)
                    .foregroundStyle(.white)
                Text(selectedRemotePaths.isEmpty
                     ? "可以返回继续浏览或按 A 键一键预选全部组的推荐淘汰项。"
                     : "选择「归档核对并删除手机原件」将直接完成全链路闭环：先无损归档至 Mac 并逐字节校验，校验通过后安全删除手机原件，并即时刷新暗房移除已处理项。")
                    .font(NestFont.body)
                    .foregroundStyle(.white.opacity(0.65))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 500)
            }
            Spacer()

            HStack(spacing: 10) {
                Button("返回继续筛选") {
                    showSummaryWall = false
                }
                .buttonStyle(.plain)
                .font(NestFont.caption)
                .foregroundStyle(.white.opacity(0.7))
                .disabled(isExecutingClosure)

                Spacer()

                if !selectedRemotePaths.isEmpty && !isExecutingClosure {
                    Button("仅归档备份") {
                        executeDirectClosure(archiveFirst: true, releaseFromPhone: false)
                    }
                    .buttonStyle(.plain)
                    .font(NestFont.captionMedium)
                    .foregroundStyle(.white.opacity(0.85))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Color.white.opacity(0.12), in: Capsule())

                    Button("先归档再删除") {
                        showConfirmDeleteAlert = true
                    }
                    .buttonStyle(.plain)
                    .font(NestFont.captionMedium)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 7)
                    .background(Color.white.opacity(0.18), in: Capsule())

                    Button("直接移入最近删除（不占 Mac 空间）") {
                        executeDirectClosure(archiveFirst: false, releaseFromPhone: true)
                    }
                    .buttonStyle(.plain)
                    .font(NestFont.captionMedium)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 15)
                    .padding(.vertical, 7.5)
                    .background(NestColors.persimmon, in: Capsule())
                }
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 22)
        }
    }

    // MARK: - Shortcut Legend Bar

    private var shortcutLegendFooter: some View {
        HStack(spacing: 16) {
            shortcutPill("1–4", "切换保留/淘汰")
            shortcutPill("← / →", "上/下一组")
            shortcutPill("Space", "下一组")
            shortcutPill("K", "本组全留")
            shortcutPill("A", "全批智能预选")
            shortcutPill("G", "单组/总览")
            shortcutPill("Tab", "连拍/模糊")
            shortcutPill("Return", "确认结算")
            shortcutPill("ESC", "退出")
            Spacer()
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 10)
        .background(Color.white.opacity(0.05))
    }

    private func shortcutPill(_ key: String, _ label: String) -> some View {
        HStack(spacing: 4) {
            Text(key)
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.9))
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(Color.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
            Text(label)
                .font(.system(size: 10.5))
                .foregroundStyle(.white.opacity(0.5))
        }
    }

    // MARK: - Tile & Actions

    private func comparisonTile(
        shortcutDigit: Int?,
        item: AnalyzedMediaItem,
        isRecommendedKeep: Bool,
        willDelete: Bool,
        tileHeight: CGFloat,
        onTap: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Color.clear
                .frame(height: tileHeight)
                .overlay {
                    AsyncThumbnailImage(url: item.asset.localURL, maxPixelSize: 800)
                }
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(willDelete ? NestColors.persimmon : Color.white.opacity(0.14), lineWidth: willDelete ? 2.2 : 0.8)
                )
                .overlay(alignment: .topLeading) {
                    if let digit = shortcutDigit {
                        Text("\(digit)")
                            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white)
                            .frame(width: 20, height: 20)
                            .background(Color.black.opacity(0.62), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                            .padding(8)
                    }
                }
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
                        .padding(8)
                }
                .contentShape(Rectangle())
                .onTapGesture(perform: onTap)

            HStack {
                Text(willDelete ? "待淘汰" : (isRecommendedKeep ? "推荐保留" : "保留"))
                    .font(NestFont.captionMedium)
                    .foregroundStyle(willDelete ? NestColors.persimmon : (isRecommendedKeep ? NestColors.celadon : .white))
                Spacer()
                Text("\(item.asset.filename) · \(ByteFormat.gbString(item.asset.byteSize))")
                    .font(.system(size: 10.5))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.48))
                    .lineLimit(1)
            }
        }
    }

    private func toggleSelection(for item: AnalyzedMediaItem) {
        let rp = remotePath(for: item)
        if selectedRemotePaths.contains(rp) {
            selectedRemotePaths.remove(rp)
        } else {
            selectedRemotePaths.insert(rp)
        }
    }

    private func clampGroupIndex() {
        if groups.isEmpty {
            currentGroupIndex = 0
        } else if currentGroupIndex >= groups.count {
            currentGroupIndex = max(0, groups.count - 1)
        }
    }

    private func navigateGroup(delta: Int) {
        let next = currentGroupIndex + delta
        guard groups.indices.contains(next) else { return }
        currentGroupIndex = next
        ensureGroupHasInitialRecommendationIfUnvisited()
    }

    private func preselectRecommendedForCurrentGroup() {
        guard groups.indices.contains(currentGroupIndex) else { return }
        let g = groups[currentGroupIndex]
        selectedRemotePaths.remove(remotePath(for: g.recommendedKeep))
        for cand in g.candidatesToDelete {
            selectedRemotePaths.insert(remotePath(for: cand))
        }
    }

    private func ensureGroupHasInitialRecommendationIfUnvisited() {
        guard groups.indices.contains(currentGroupIndex) else { return }
        let g = groups[currentGroupIndex]
        let anyAlreadyMarked = ([g.recommendedKeep] + g.candidatesToDelete).contains {
            selectedRemotePaths.contains(remotePath(for: $0))
        }
        if !anyAlreadyMarked {
            preselectRecommendedForCurrentGroup()
        }
    }

    private func keepAllInCurrentGroupAndAdvance() {
        guard groups.indices.contains(currentGroupIndex) else { return }
        let g = groups[currentGroupIndex]
        for m in [g.recommendedKeep] + g.candidatesToDelete {
            selectedRemotePaths.remove(remotePath(for: m))
        }
        if currentGroupIndex + 1 < groups.count {
            currentGroupIndex += 1
        } else {
            showSummaryWall = true
        }
    }

    private func autoSelectAllRecommendedAcrossBatches() {
        for g in groups {
            selectedRemotePaths.remove(remotePath(for: g.recommendedKeep))
            for cand in g.candidatesToDelete {
                selectedRemotePaths.insert(remotePath(for: cand))
            }
        }
        store.showToast(.info, "已一键按智能建议预选全部 \(groups.count) 组次优照片（共 \(selectedRemotePaths.count) 张）")
    }

    private func stageSelectedAndClose() {
        let count = selectedRemotePaths.count
        for rp in selectedRemotePaths {
            store.stagedMediaPaths.insert(rp)
        }
        if count > 0 {
            store.showToast(.success, "已将 \(count) 张照片（\(ByteFormat.gbString(selectedTotalBytes))）加入右下角整理托盘")
        }
        onClose()
    }

    private func executeDirectClosure(archiveFirst: Bool, releaseFromPhone: Bool) {
        let targets = Array(selectedRemotePaths)
        guard !targets.isEmpty, !isExecutingClosure else { return }
        isExecutingClosure = true
        closureMessage = nil
        closureSucceededDeleteCount = nil

        Task {
            let outcome: SafeCameraDeleteOutcome?
            if archiveFirst {
                outcome = await store.exportStagedMediaVerified(
                    remotePaths: targets,
                    releaseFromPhone: releaseFromPhone
                )
            } else {
                outcome = await store.deleteMediaDirectlyToRecentlyDeleted(remotePaths: targets)
            }
            isExecutingClosure = false
            selectedRemotePaths.subtract(targets)
            showSummaryWall = false
            clampGroupIndex()
            if !groups.isEmpty {
                ensureGroupHasInitialRecommendationIfUnvisited()
            }
            if let outcome {
                closureSucceededDeleteCount = outcome.deletedCount
                closureMessage = outcome.message
            } else {
                closureSucceededDeleteCount = targets.count
                closureMessage = "已无损归档并校验 \(targets.count) 张照片至 \(store.archiveDirectory.lastPathComponent)，暗房队列已即时更新。"
            }
        }
    }
}
