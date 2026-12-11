import AppKit
import AVKit
import DesignTokens
import DeviceModels
import NativeBridges
import SwiftUI

/// Immersive Pitch-Black High-Resolution Lightbox + Native AVPlayer Video Playback + `I` Key EXIF Camera Inspector.
/// Keyboard: `←` / `→` navigate · `Space` / `ESC` close · `I` toggle EXIF inspector · `S` toggle staging tray.
public struct PhotoLightboxOverlayView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let store: NestraAppStore
    let items: [DeviceMediaItem]
    let initialPath: String
    let onClose: () -> Void

    @FocusState private var isFocused: Bool
    @State private var currentIndex: Int = 0
    @State private var showEXIFInspector = true
    @State private var localURL: URL?
    @State private var fullImage: NSImage?
    @State private var player: AVPlayer?
    @State private var exif: LocalMediaEXIFMetadata?
    @State private var resolvedDisplayName: String?
    @State private var resolvedByteSize: Int64?
    @State private var isLoadingMedia = false
    @State private var isDeletingCurrent = false
    @State private var loadError: String?
    @State private var zoomScale: CGFloat = 1.0
    @State private var panOffset: CGSize = .zero
    @State private var dragStartOffset: CGSize = .zero
    @State private var isVideoPlaying = true

    public init(
        store: NestraAppStore,
        items: [DeviceMediaItem],
        initialPath: String,
        onClose: @escaping () -> Void
    ) {
        self.store = store
        self.items = items
        self.initialPath = initialPath
        self.onClose = onClose
    }

    private var currentItem: DeviceMediaItem? {
        guard items.indices.contains(currentIndex) else { return nil }
        return items[currentIndex]
    }

    public var body: some View {
        VStack(spacing: 0) {
            topToolbar

            HStack(spacing: 0) {
                // Main media canvas
                ZStack {
                    Color.black
                    if let item = currentItem {
                        mainMediaStage(item)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(alignment: .leading) {
                    if currentIndex > 0 {
                        navArrowButton(systemName: "chevron.left") { step(-1) }
                            .padding(.leading, 18)
                    }
                }
                .overlay(alignment: .trailing) {
                    if currentIndex + 1 < items.count {
                        navArrowButton(systemName: "chevron.right") { step(1) }
                            .padding(.trailing, 18)
                    }
                }

                // Collapsible Right EXIF Camera Inspector (`I` key)
                if showEXIFInspector, let item = currentItem {
                    exifInspectorSidebar(item)
                        .frame(width: 286)
                        .background(Color(white: 0.08))
                        .overlay(alignment: .leading) {
                            Rectangle().fill(Color.white.opacity(0.08)).frame(width: 1)
                        }
                }
            }

            bottomFilmstrip
        }
        .background(Color.black.ignoresSafeArea())
        .focusable()
        .focused($isFocused)
        .onAppear {
            if let idx = items.firstIndex(where: { $0.path == initialPath }) {
                currentIndex = idx
            }
            isFocused = true
        }
        .task(id: currentItem?.path ?? "") {
            await loadCurrentMedia()
        }
        .onDisappear {
            player?.pause()
            player = nil
        }
        .onKeyPress(.escape) { onClose(); return .handled }
        .onKeyPress(.space) {
            if let player, currentItem?.kind == "video" {
                if isVideoPlaying {
                    player.pause()
                    isVideoPlaying = false
                } else {
                    player.play()
                    isVideoPlaying = true
                }
                return .handled
            }
            onClose()
            return .handled
        }
        .onKeyPress(characters: CharacterSet(charactersIn: "+=")) { _ in
            guard currentItem?.kind != "video" else { return .ignored }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.16)) { zoomScale = min(4.0, zoomScale + 0.5) }
            return .handled
        }
        .onKeyPress(characters: CharacterSet(charactersIn: "-_")) { _ in
            guard currentItem?.kind != "video" else { return .ignored }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.16)) {
                zoomScale = max(1.0, zoomScale - 0.5)
                if zoomScale <= 1.01 { panOffset = .zero; dragStartOffset = .zero }
            }
            return .handled
        }
        .onKeyPress(characters: CharacterSet(charactersIn: "0")) { _ in
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.16)) {
                zoomScale = 1.0
                panOffset = .zero
                dragStartOffset = .zero
            }
            return .handled
        }
        .onKeyPress(.leftArrow) { step(-1); return .handled }
        .onKeyPress(.rightArrow) { step(1); return .handled }
        .onKeyPress(characters: CharacterSet(charactersIn: "iI")) { _ in
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.16)) { showEXIFInspector.toggle() }
            return .handled
        }
        .onKeyPress(characters: CharacterSet(charactersIn: "sS")) { _ in
            if let item = currentItem {
                store.toggleStagedMedia(item.path)
            }
            return .handled
        }
        .onKeyPress(.delete) {
            guard !isDeletingCurrent, let item = currentItem else { return .ignored }
            deleteCurrentPhotoAndAdvance(item)
            return .handled
        }
    }

    private func deleteCurrentPhotoAndAdvance(_ item: DeviceMediaItem) {
        isDeletingCurrent = true
        let deletedPath = item.path
        let prevCount = items.count
        Task {
            let outcome = await store.deleteMediaDirectlyToRecentlyDeleted(remotePaths: [deletedPath])
            isDeletingCurrent = false
            if (outcome?.deletedCount ?? 0) > 0 {
                // Parent `items` array removes the deleted element in-place, so staying at `currentIndex`
                // naturally lands on the very next photo without skipping one!
                let remaining = max(0, prevCount - 1)
                if remaining == 0 {
                    onClose()
                } else {
                    currentIndex = min(currentIndex, remaining - 1)
                    await loadCurrentMedia()
                }
            }
        }
    }

    // MARK: - Top Toolbar

    private var topToolbar: some View {
        HStack(spacing: 12) {
            if let item = currentItem {
                HStack(spacing: 10) {
                    Text(resolvedDisplayName ?? item.filename)
                        .font(NestFont.rowTitle)
                        .foregroundStyle(.white)
                    Text("\(currentIndex + 1) / \(items.count)")
                        .font(NestFont.caption)
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.45))
                }
                .padding(.leading, 68)
            }

            Spacer()

            NestGlassGroup(spacing: 8) {
                HStack(spacing: 8) {
                    if let item = currentItem, item.kind != "video" {
                        Button {
                            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) {
                                if zoomScale > 1.05 {
                                    zoomScale = 1.0
                                    panOffset = .zero
                                    dragStartOffset = .zero
                                } else {
                                    zoomScale = 2.2
                                }
                            }
                        } label: {
                            Text(zoomScale > 1.05 ? "\(Int(zoomScale * 100))% · 复位" : "1:1 放大查对焦")
                                .font(NestFont.captionMedium)
                                .monospacedDigit()
                                .foregroundStyle(zoomScale > 1.05 ? NestColors.persimmon : .white.opacity(0.9))
                                .padding(.horizontal, 11)
                                .frame(height: NestControlHeight.sm)
                                .nestLiquidGlassCapsule(darkOverlay: true, interactive: true)
                        }
                        .buttonStyle(.plain)
                        .help("双击照片或按 + / - / 0 缩放检查对焦清晰度")
                    }

                    if let item = currentItem {
                        let staged = store.stagedMediaPaths.contains(item.path)
                        Button {
                            store.toggleStagedMedia(item.path)
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: staged ? "checkmark.circle.fill" : "plus.circle")
                                    .font(.system(size: 11.5))
                                Text(staged ? "已勾选 (S)" : "勾选 (S)")
                            }
                            .font(NestFont.captionMedium)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 11)
                            .frame(height: NestControlHeight.sm)
                            .nestLiquidGlassCapsule(darkOverlay: true, interactive: true, tint: staged ? NestColors.persimmon.opacity(0.65) : nil)
                        }
                        .buttonStyle(.plain)

                        Button {
                            deleteCurrentPhotoAndAdvance(item)
                        } label: {
                            HStack(spacing: 5) {
                                if isDeletingCurrent {
                                    ProgressView().controlSize(.mini).tint(.white)
                                } else {
                                    Image(systemName: "trash").font(.system(size: 11))
                                }
                                Text("移入最近删除 (⌫)")
                            }
                            .font(NestFont.captionMedium)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .frame(height: NestControlHeight.sm)
                            .background(NestColors.persimmon, in: Capsule(style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .disabled(isDeletingCurrent)

                        Button {
                            Task {
                                await store.exportStagedMediaVerified(remotePaths: [item.path], releaseFromPhone: false)
                            }
                        } label: {
                            Text("无损归档")
                                .font(NestFont.captionMedium)
                                .foregroundStyle(.white.opacity(0.9))
                                .padding(.horizontal, 11)
                                .frame(height: NestControlHeight.sm)
                                .nestLiquidGlassCapsule(darkOverlay: true, interactive: true)
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.16)) { showEXIFInspector.toggle() }
                    } label: {
                        Image(systemName: "info.circle")
                            .font(.system(size: 12.5))
                            .foregroundStyle(showEXIFInspector ? NestColors.persimmon : .white.opacity(0.85))
                            .frame(width: NestControlHeight.sm, height: NestControlHeight.sm)
                            .nestLiquidGlassCircle(darkOverlay: true, interactive: true)
                    }
                    .buttonStyle(.plain)
                    .help("EXIF 摄影参数（I）")

                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: NestControlHeight.sm, height: NestControlHeight.sm)
                            .nestLiquidGlassCircle(darkOverlay: true, interactive: true)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
        .background(Color.black.opacity(0.85))
    }

    // MARK: - Main Canvas (HD Photo or Native AVPlayer Video)

    @ViewBuilder
    private func mainMediaStage(_ item: DeviceMediaItem) -> some View {
        if isLoadingMedia {
            VStack(spacing: 10) {
                ProgressView().controlSize(.regular).tint(.white)
                Text("正在从 iPhone 加载高清原片…")
                    .font(NestFont.caption)
                    .foregroundStyle(.white.opacity(0.6))
            }
        } else if let player, item.kind == "video" {
            VideoPlayer(player: player)
                .padding(24)
        } else if let fullImage {
            Image(nsImage: fullImage)
                .resizable()
                .scaledToFit()
                .scaleEffect(zoomScale)
                .offset(panOffset)
                .padding(24)
                .gesture(
                    DragGesture()
                        .onChanged { val in
                            guard zoomScale > 1.05 else { return }
                            panOffset = CGSize(
                                width: dragStartOffset.width + val.translation.width,
                                height: dragStartOffset.height + val.translation.height
                            )
                        }
                        .onEnded { _ in
                            dragStartOffset = panOffset
                        }
                )
                .onTapGesture(count: 2) {
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) {
                        if zoomScale > 1.05 {
                            zoomScale = 1.0
                            panOffset = .zero
                            dragStartOffset = .zero
                        } else {
                            zoomScale = 2.2
                        }
                    }
                }
        } else {
            VStack(spacing: 12) {
                Image(systemName: item.kind == "video" ? "play.rectangle" : "photo")
                    .font(.system(size: 42, weight: .ultraLight))
                    .foregroundStyle(.white.opacity(0.45))
                Text(loadError ?? (item.byteSize > 80_000_000 ? "该 4K 视频体积超过 80 MB（\(ByteFormat.gbString(item.byteSize))），建议先无损导出至 Mac 本地流畅播放。" : "暂时无法解码此预览"))
                    .font(NestFont.body)
                    .foregroundStyle(.white.opacity(0.7))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 380)
                Button("立即无损导出至 Mac") {
                    Task {
                        await store.exportStagedMediaVerified(remotePaths: [item.path], releaseFromPhone: false)
                    }
                }
                .buttonStyle(NestPrimaryButtonStyle(compact: true))
            }
        }
    }

    // MARK: - Right EXIF Camera Inspector (`I` Key) — Spec-Aligned Inset Cards + 2×2 Hardware Badges

    private func exifInspectorSidebar(_ item: DeviceMediaItem) -> some View {
        let ext = (item.filename as NSString).pathExtension.uppercased()
        let mpText: String = {
            if let w = exif?.pixelWidth, let h = exif?.pixelHeight, w > 0, h > 0 {
                return String(format: "%.1f MP", Double(w * h) / 1_000_000.0)
            }
            return item.kind == "video" ? "VIDEO" : "—"
        }()
        let colorText = exif?.colorProfile ?? "sRGB"

        return VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("摄影参数档案")
                            .font(NestFont.rowTitle)
                            .foregroundStyle(.white)
                        Text(item.path)
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.42))
                            .lineLimit(2)
                    }

                    // 2×2 Compact Hardware Spec Badges (single-layer dark inset cards, 0.5pt hairline!)
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                        exifBadgeTile("格式", ext.isEmpty ? "MEDIA" : ext)
                        exifBadgeTile("文件体积", ByteFormat.gbString(resolvedByteSize ?? item.byteSize))
                        exifBadgeTile("像素密度", mpText)
                        exifBadgeTile("色域", colorText)
                    }

                    // Single-layer dark inset card with 0.5pt hairline dividers
                    VStack(alignment: .leading, spacing: 0) {
                        if let w = exif?.pixelWidth, let h = exif?.pixelHeight, w > 0, h > 0 {
                            exifInsetRow("精确分辨率", "\(w) × \(h)")
                            darkHairline
                        }
                        let dateStr = exif?.captureDate.map(formatDate) ?? String(item.modifiedAt.prefix(19)).replacingOccurrences(of: "T", with: " ")
                        exifInsetRow("拍摄 / 修改时间", dateStr)
                        if let model = exif?.cameraModel, !model.isEmpty {
                            darkHairline
                            exifInsetRow("拍摄机型", model)
                        }
                        if let lens = exif?.lensModel, !lens.isEmpty {
                            darkHairline
                            exifInsetRow("镜头", lens)
                        }
                        if let focal = exif?.focalLengthMM {
                            darkHairline
                            exifInsetRow("焦距", String(format: "%.1f mm", focal))
                        }
                        if let f = exif?.fNumber {
                            darkHairline
                            exifInsetRow("光圈", String(format: "f/%.1f", f))
                        }
                        if let exp = exif?.exposureTimeSeconds, exp > 0 {
                            darkHairline
                            let expStr = exp < 1.0 ? "1/\(Int((1.0 / exp).rounded())) s" : String(format: "%.2f s", exp)
                            exifInsetRow("快门速度", expStr)
                        }
                        if let iso = exif?.isoSpeed {
                            darkHairline
                            exifInsetRow("ISO", "\(iso)")
                        }
                        if let lat = exif?.latitude, let lon = exif?.longitude {
                            darkHairline
                            exifInsetRow("GPS 坐标", String(format: "%.4f, %.4f", lat, lon), mono: true)
                        }
                    }
                    .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.5)
                    )
                }
                .padding(18)
            }

            // Anchored Underlined Footer Strip (Liquid-Glass-Design-Spec Section 5!)
            Rectangle().fill(Color.white.opacity(0.08)).frame(height: 0.5)
            HStack {
                if let localURL {
                    Button("访达显示缓存") {
                        NSWorkspace.shared.activateFileViewerSelecting([localURL])
                    }
                    .buttonStyle(.plain)
                    .font(NestFont.captionMedium)
                    .underline()
                    .foregroundStyle(.white.opacity(0.82))
                }
                Spacer()
                Button("拷贝参数") {
                    let summary = "\(item.filename) · \(ext) · \(ByteFormat.gbString(item.byteSize)) · \(mpText) · \(colorText)"
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(summary, forType: .string)
                    store.showToast(.info, "已拷贝摄影参数摘要")
                }
                .buttonStyle(.plain)
                .font(NestFont.captionMedium)
                .underline()
                .foregroundStyle(.white.opacity(0.82))
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
        }
    }

    private var darkHairline: some View {
        Rectangle()
            .fill(Color.white.opacity(0.07))
            .frame(height: 0.5)
            .padding(.horizontal, 12)
    }

    private func exifBadgeTile(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.45))
            Text(value)
                .font(NestFont.captionMedium)
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.95))
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.white.opacity(0.07), lineWidth: 0.5)
        )
    }

    private func exifInsetRow(_ label: String, _ value: String, mono: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label)
                .font(NestFont.caption)
                .foregroundStyle(.white.opacity(0.55))
            Spacer(minLength: 8)
            Text(value)
                .font(mono ? .system(size: 11, design: .monospaced) : NestFont.captionMedium)
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.92))
                .multilineTextAlignment(.trailing)
                .lineLimit(2)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
    }

    // MARK: - Bottom Filmstrip

    private var bottomFilmstrip: some View {
        let start = max(0, currentIndex - 6)
        let end = min(items.count, currentIndex + 7)
        let slice = Array(items[start..<end])

        return HStack(spacing: 6) {
            Spacer(minLength: 0)
            ForEach(Array(slice.enumerated()), id: \.element.id) { offset, item in
                let realIdx = start + offset
                let active = realIdx == currentIndex
                DeviceMediaThumbnailView(
                    item: item,
                    udid: store.overview?.device.udid,
                    client: store.client,
                    height: 44
                )
                .frame(width: 58, height: 44)
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .strokeBorder(active ? NestColors.persimmon : Color.white.opacity(0.14), lineWidth: active ? 2 : 0.6)
                )
                .opacity(active ? 1.0 : 0.55)
                .onTapGesture { currentIndex = realIdx }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 10)
        .background(Color.black.opacity(0.9))
    }

    private func navArrowButton(systemName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 38, height: 38)
                .nestLiquidGlassCircle(darkOverlay: true, interactive: true)
        }
        .buttonStyle(.plain)
    }

    private func step(_ delta: Int) {
        let next = currentIndex + delta
        guard items.indices.contains(next) else { return }
        currentIndex = next
    }

    private func loadCurrentMedia() async {
        player?.pause()
        player = nil
        fullImage = nil
        exif = nil
        resolvedDisplayName = nil
        resolvedByteSize = nil
        localURL = nil
        loadError = nil
        zoomScale = 1.0
        panOffset = .zero
        dragStartOffset = .zero
        isVideoPlaying = true

        guard let item = currentItem else { return }

        // Direct native PhotoKit path (supports ALL iCloud photos & videos seamlessly!)
        if let pkID = MacPhotoLibraryBridge.localIdentifier(fromPath: item.path) {
            isLoadingMedia = true
            defer { isLoadingMedia = false }

            async let exifTask = MacPhotoLibraryBridge.fetchDetailedEXIF(localIdentifier: pkID)
            if item.kind == "video" {
                if let pItem = await MacPhotoLibraryBridge.requestLightboxPlayerItem(localIdentifier: pkID) {
                    let avPlayer = AVPlayer(playerItem: pItem)
                    self.player = avPlayer
                    avPlayer.play()
                } else {
                    loadError = "正在从 iCloud 加载视频，请稍后重试"
                }
            } else {
                if let img = await MacPhotoLibraryBridge.requestLightboxImage(localIdentifier: pkID) {
                    self.fullImage = img
                } else {
                    loadError = "正在从 iCloud 加载高清原图，请稍后重试"
                }
            }
            let detail = await exifTask
            self.resolvedDisplayName = detail.filename
            self.resolvedByteSize = detail.byteSize
            self.exif = detail.meta
            return
        }

        guard let udid = store.overview?.device.udid else { return }
        let limit: Int64 = item.kind == "video" ? 80_000_000 : 25_000_000
        guard item.byteSize <= limit else { return }

        isLoadingMedia = true
        defer { isLoadingMedia = false }

        guard let res = try? await store.client.fetchMediaThumbnail(remotePath: item.path, udid: udid),
              !res.localPath.isEmpty else {
            loadError = "拉取预览原片失败"
            return
        }
        let url = URL(fileURLWithPath: res.localPath)
        self.localURL = url

        if item.kind == "video" {
            let avPlayer = AVPlayer(url: url)
            self.player = avPlayer
            avPlayer.play()
        } else {
            let loadedImage = await Task.detached(priority: .userInitiated) { () -> (SendableImageBox, LocalMediaEXIFMetadata) in
                let meta = MacPhotoLibraryBridge.extractEXIFMetadata(from: url)
                let img = NSImage(contentsOf: url)
                return (SendableImageBox(img), meta)
            }.value
            self.fullImage = loadedImage.0.image
            self.exif = loadedImage.1
        }
    }

    private func formatDate(_ d: Date) -> String {
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return df.string(from: d)
    }
}
