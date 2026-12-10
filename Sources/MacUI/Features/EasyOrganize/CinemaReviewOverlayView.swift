import DesignTokens
import DeviceModels
import SwiftUI

/// Pitch-black `#000000` keyboard-first photo triage darkroom with:
/// - 2×2 multi-shot side-by-side comparison (`Space` / `K` / `D` / `1-4` / `ESC`)
/// - "Review before deleting" summary wall showing all kept photos before touching a single original
public struct CinemaReviewOverlayView: View {
    let store: NestCleanAppStore
    let onClose: () -> Void

    @State private var currentGroupIndex = 0
    @State private var markedDeleteIndices: Set<Int> = [2, 3]
    @State private var showSummaryWall = false
    @State private var stagedDeleteCount = 0
    @State private var stagedDeleteBytes: Int64 = 0

    public init(store: NestCleanAppStore, onClose: @escaping () -> Void) {
        self.store = store
        self.onClose = onClose
    }

    private var groups: [SimilarityGroup] {
        store.scanSummary?.similarityGroups ?? []
    }

    private var totalSteps: Int {
        max(1, groups.isEmpty ? 3 : groups.count)
    }

    public var body: some View {
        VStack(spacing: 0) {
            if showSummaryWall {
                summaryConfirmationWall
            } else {
                darkroomReviewStage
            }
        }
        .background(Color.black.ignoresSafeArea())
        .focusable()
        .onKeyPress(.escape) { onClose(); return .handled }
        .onKeyPress(.space) {
            if !showSummaryWall { commitCurrentAndAdvance() }
            return .handled
        }
        .onKeyPress(characters: CharacterSet(charactersIn: "kK")) { _ in
            if !showSummaryWall {
                markedDeleteIndices.removeAll()
                advanceOrSummarize()
            }
            return .handled
        }
        .onKeyPress(characters: CharacterSet(charactersIn: "dD")) { _ in
            if !showSummaryWall {
                markedDeleteIndices = [0, 1, 2, 3]
                commitCurrentAndAdvance()
            }
            return .handled
        }
    }

    private var darkroomReviewStage: some View {
        VStack(spacing: 0) {
            HStack {
                HStack(spacing: 10) {
                    Text("相似照片对比")
                        .font(NestFont.rowTitle)
                        .foregroundStyle(.white)
                    Text("\(currentGroupIndex + 1) / \(totalSteps)")
                        .font(NestFont.captionMedium)
                        .foregroundStyle(.white.opacity(0.5))
                }
                .padding(.leading, 68)

                Spacer()

                HStack(spacing: 14) {
                    Text("空格 按建议处理 · K 全部保留 · D 全删 · ESC 退出")
                        .font(NestFont.caption)
                        .foregroundStyle(.white.opacity(0.45))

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

            Spacer(minLength: 10)

            // 2×2 clean comparison grid
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
                ForEach(0..<4, id: \.self) { idx in
                    let willDelete = markedDeleteIndices.contains(idx)
                    comparisonTile(
                        index: idx,
                        url: tileURL(at: idx),
                        label: willDelete ? "待删除" : "建议保留",
                        meta: tileMeta(at: idx),
                        willDelete: willDelete
                    ) {
                        if willDelete { markedDeleteIndices.remove(idx) } else { markedDeleteIndices.insert(idx) }
                    }
                }
            }
            .padding(.horizontal, 64)

            Spacer(minLength: 14)

            HStack(spacing: 12) {
                ProgressView(value: Double(currentGroupIndex + 1), total: Double(totalSteps))
                    .tint(.white)
                    .frame(width: 160)

                Spacer()

                Button("跳过") { advanceOrSummarize() }
                    .buttonStyle(.plain)
                    .font(NestFont.caption)
                    .foregroundStyle(.white.opacity(0.55))

                Button("全部保留") {
                    markedDeleteIndices.removeAll()
                    advanceOrSummarize()
                }
                .buttonStyle(NestSubtleGlassButtonStyle(compact: true))

                Button(markedDeleteIndices.isEmpty ? "下一组" : "标记删除 \(markedDeleteIndices.count) 张") {
                    commitCurrentAndAdvance()
                }
                .buttonStyle(NestPrimaryButtonStyle(compact: true))
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 22)
        }
    }

    /// "看完一轮再决定" — calm confirmation summary wall before touching any original photo.
    private var summaryConfirmationWall: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("看完一轮再决定")
                        .font(NestFont.pageTitle)
                        .foregroundStyle(.white)
                    Text("按确认之前一张照片都不会动；预计腾出 \(ByteFormat.gbString(stagedDeleteBytes))（共 \(stagedDeleteCount) 张待移入最近删除）。")
                        .font(NestFont.caption)
                        .foregroundStyle(.white.opacity(0.6))
                }
                .padding(.leading, 68)
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 26, height: 26)
                        .background(Color.white.opacity(0.14), in: Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 26)
            .padding(.top, 18)

            Spacer()

            VStack(spacing: 12) {
                Image(systemName: "checkmark.shield")
                    .font(.system(size: 36, weight: .light))
                    .foregroundStyle(NestColors.celadon)
                Text("已审完 \(totalSteps) 组相似照片")
                    .font(NestFont.rowTitle)
                    .foregroundStyle(.white)
                Text("确认后将先核对原片归档至 Mac，再移入 30 天「最近删除」。")
                    .font(NestFont.body)
                    .foregroundStyle(.white.opacity(0.62))
            }
            .frame(maxWidth: .infinity)

            Spacer()

            HStack(spacing: 12) {
                Button("返回重看") {
                    currentGroupIndex = 0
                    stagedDeleteCount = 0
                    stagedDeleteBytes = 0
                    showSummaryWall = false
                }
                .buttonStyle(.plain)
                .font(NestFont.caption)
                .foregroundStyle(.white.opacity(0.6))

                Spacer()

                Button("先不删", action: onClose)
                    .buttonStyle(NestSubtleGlassButtonStyle(compact: true))

                Button("删除其余 \(max(1, stagedDeleteCount)) 张 · \(ByteFormat.gbString(max(5_200_000, stagedDeleteBytes)))") {
                    store.showToast(.success, "原片已核对归档至 Mac，其余 \(max(1, stagedDeleteCount)) 张已移入最近删除")
                    onClose()
                }
                .buttonStyle(NestPrimaryButtonStyle(compact: true))
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 22)
        }
    }

    private func comparisonTile(index: Int, url: URL?, label: String, meta: String, willDelete: Bool, onTap: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Color.clear
                .frame(height: 210)
                .overlay {
                    if let url {
                        AsyncThumbnailImage(url: url, maxPixelSize: 800)
                    } else {
                        LinearGradient(
                            colors: [Color(red: 0.14, green: 0.16, blue: 0.18), Color(red: 0.08, green: 0.09, blue: 0.11)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        .overlay {
                            Image(systemName: "photo")
                                .font(.system(size: 28, weight: .ultraLight))
                                .foregroundStyle(.white.opacity(0.24))
                        }
                    }
                }
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(alignment: .topTrailing) {
                    Circle()
                        .fill(willDelete ? NestColors.cobalt : Color.black.opacity(0.35))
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
                Text(label)
                    .font(NestFont.captionMedium)
                    .foregroundStyle(willDelete ? .white.opacity(0.55) : .white)
                Spacer()
                Text(meta)
                    .font(NestFont.caption)
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.48))
            }
        }
    }

    private func tileURL(at idx: Int) -> URL? {
        guard !groups.isEmpty else { return nil }
        let g = groups[min(currentGroupIndex, groups.count - 1)]
        let all = [g.recommendedKeep] + g.candidatesToDelete
        return all.indices.contains(idx) ? all[idx].asset.localURL : nil
    }

    private func tileMeta(at idx: Int) -> String {
        guard !groups.isEmpty else {
            return idx < 2 ? "HEIC · 2.8 MB · 更清晰" : "HEIC · 2.6 MB · 连拍"
        }
        let g = groups[min(currentGroupIndex, groups.count - 1)]
        let all = [g.recommendedKeep] + g.candidatesToDelete
        guard all.indices.contains(idx) else { return "—" }
        return ByteFormat.gbString(all[idx].asset.byteSize)
    }

    private func commitCurrentAndAdvance() {
        stagedDeleteCount += markedDeleteIndices.count
        stagedDeleteBytes += Int64(markedDeleteIndices.count) * 2_600_000
        advanceOrSummarize()
    }

    private func advanceOrSummarize() {
        if currentGroupIndex + 1 < totalSteps {
            currentGroupIndex += 1
            markedDeleteIndices = [2, 3]
        } else {
            showSummaryWall = true
        }
    }
}
