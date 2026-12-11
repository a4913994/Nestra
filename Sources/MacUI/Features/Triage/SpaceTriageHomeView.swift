import AppKit
import DesignTokens
import DeviceModels
import SwiftUI

/// Next-Generation "Space" Stage — Rich, Full, Zero Empty Black Boxes:
/// 1. Editorial 44pt available-space header + full-width 4-segment Stacked Storage Ribbon
///    (clicking "系统与缓存" opens a dedicated, honest System & Cache Popover — NEVER Hardware Diagnostics!)
/// 2. Rich 2×3 Heavy Apps Showcase Grid (38pt real HD PNG icons + binary/data micro-bars + live streaming hydration)
///    bidirectionally linked with the 20-icon living iPhone on the right
/// 3. Direct Real iPhone Camera Roll Filmstrip (6 crisp real /DCIM thumbnails right on the landing stage)
/// 4. Frameless 3-column precision telemetry strip at bottom
public struct SpaceTriageHomeView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let store: NestraAppStore
    let onSwitchTab: (WorkspaceTab) -> Void

    @State private var highlightedBundleID: String?
    @State private var showCablePopover = false
    @State private var showSystemCachePopover = false
    @State private var showTrendPopover = false

    public init(store: NestraAppStore, onSwitchTab: @escaping (WorkspaceTab) -> Void) {
        self.store = store
        self.onSwitchTab = onSwitchTab
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let pending = store.pendingResumeTasks.first {
                    inlineNoticeStrip(
                        tone: NestColors.amber,
                        text: "上次归档未完成（剩余 \(pending.remainingItems) / \(pending.totalItems) 项）",
                        actionLabel: "继续",
                        onAction: {
                            Task {
                                await store.clearResumeTask(pending.id)
                                store.startRescueTransaction()
                            }
                        },
                        secondaryLabel: "忽略",
                        onSecondary: { Task { await store.clearResumeTask(pending.id) } }
                    )
                }

                if let ov = store.overview {
                    editorialHeaderAndRibbon(ov)

                    HStack(alignment: .top, spacing: 28) {
                        // Left: Rich Actionable Stage (2×3 Heavy Apps + 6-Photo Real DCIM Filmstrip)
                        VStack(alignment: .leading, spacing: 18) {
                            heavyAppsShowcaseSection(ov)
                            cameraRollFilmstripSection(ov)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        // Right: 1:1 Real Multi-Page Living Physical iPhone Mirror!
                        LiveiPhoneDeviceView(
                            overview: ov,
                            topApps: store.apps.sorted { $0.totalDiskBytes > $1.totalDiskBytes },
                            homeScreenLayout: store.homeScreenLayout,
                            client: store.client,
                            isWaitingMode: false,
                            highlightedBundleID: highlightedBundleID,
                            stagedBundleIDs: store.stagedBundleIDs,
                            wallpaperImage: store.homeScreenWallpaperImage,
                            wallpaperIsLight: store.wallpaperIsLight,
                            onHoverApp: { app in
                                highlightedBundleID = app?.bundleID
                            },
                            onTapApp: { app in
                                store.toggleStagedApp(app.bundleID)
                            },
                            onTapBattery: {
                                store.showBatteryHealthModal = true
                            },
                            onTapOpenHomeScreenStudio: {
                                store.router.navigate(to: .homeScreen)
                            }
                        )
                    }

                    NestHairlineDivider()
                    bottomTelemetryStrip(ov)
                }
            }
            .padding(.horizontal, 40)
            .padding(.top, 14)
            .padding(.bottom, 22)
        }
    }

    // MARK: - 1. Editorial Header + Full-Width Interactive Storage Ribbon

    private func editorialHeaderAndRibbon(_ ov: DeviceOverview) -> some View {
        let total = max(1.0, Double(ov.storage.totalBytes))
        let usedPct = Int((Double(ov.storage.usedBytes) / total * 100.0).rounded())
        let measuredApps = store.apps.reduce(Int64(0)) { $0 + $1.totalDiskBytes }
        let appsBytes = measuredApps > 0 ? measuredApps : ov.storage.appsBytes
        let photosBytes = (store.deviceMediaIndex?.totalBytes ?? 0) > 0 ? (store.deviceMediaIndex?.totalBytes ?? 0) : ov.storage.photosBytes
        let systemOtherBytes = max(0, ov.storage.usedBytes - appsBytes - photosBytes)
        let usbShort = store.usbCable?.speedLabel.components(separatedBy: " ").prefix(2).joined(separator: " ") ?? "USB 2.0"

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .bottom, spacing: 16) {
                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    Text(ByteFormat.gbString(ov.storage.availableBytes))
                        .font(.system(size: 42, weight: .light).monospacedDigit())
                        .tracking(-1.0)
                        .foregroundStyle(NestColors.textPrimary)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("可用空间 · \(ov.device.modelName) 已用 \(usedPct)%", "Available · \(ov.device.modelName) \(usedPct)% Used"))
                            .font(NestFont.bodyMedium)
                            .monospacedDigit()
                            .foregroundStyle(NestColors.textSecondary)
                        Text(L("已用 \(ByteFormat.gbString(ov.storage.usedBytes)) / \(ByteFormat.gbString(ov.storage.totalBytes)) · 点击下方应用或右侧手机图标直接加入整理托盘", "\(ByteFormat.gbString(ov.storage.usedBytes)) of \(ByteFormat.gbString(ov.storage.totalBytes)) used · Click any app or iPhone icon to stage"))
                            .font(NestFont.caption)
                            .monospacedDigit()
                            .foregroundStyle(NestColors.textTertiary)
                    }
                }

                Spacer()

                HStack(spacing: 8) {
                    if let hist = store.historySummary, !hist.snapshots.isEmpty {
                        Button {
                            showTrendPopover.toggle()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "chart.line.uptrend.xyaxis")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(NestColors.celadon)
                                Text(L("空间趋势", "Trend"))
                            }
                        }
                        .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                        .popover(isPresented: $showTrendPopover, arrowEdge: .bottom) {
                            StorageTrendPopoverView(history: hist, totalBytes: ov.storage.totalBytes)
                        }
                    }

                    Button {
                        showCablePopover.toggle()
                    } label: {
                        HStack(spacing: 4) {
                            Text("iOS \(ov.device.productVersion) · \(usbShort)")
                            Image(systemName: "chevron.right").font(.system(size: 9.5, weight: .semibold))
                        }
                    }
                    .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                    .popover(isPresented: $showCablePopover, arrowEdge: .bottom) {
                        usbCapabilityPopover(ov)
                    }

                    Button(L("双端清理", "Cleaner")) {
                        store.router.navigate(to: .cleanup)
                    }
                    .buttonStyle(NestSubtleGlassButtonStyle(compact: true))

                    Button(L("硬件检测", "Inspect")) {
                        store.showHardwareReport = true
                    }
                    .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                }
            }

            // Sleek full-width 9pt Stacked Storage Ribbon (keeps System & Cache tidy instead of eating 50% of the screen!)
            VStack(alignment: .leading, spacing: 7) {
                GeometryReader { geo in
                    let w = geo.size.width
                    ZStack(alignment: .leading) {
                        Capsule().fill(NestColors.barTrack)
                        HStack(spacing: 2) {
                            if appsBytes > 0 {
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .fill(NestColors.sand)
                                    .frame(width: max(6, w * CGFloat(Double(appsBytes) / total)))
                                    .contentShape(Rectangle())
                                    .onTapGesture { store.router.navigate(to: .apps(.all)) }
                            }
                            if photosBytes > 0 {
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .fill(NestColors.cobalt)
                                    .frame(width: max(5, w * CGFloat(Double(photosBytes) / total)))
                                    .contentShape(Rectangle())
                                    .onTapGesture { store.router.navigate(to: .photos(.all)) }
                            }
                            if systemOtherBytes > 0 {
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .fill(NestColors.systemSlate.opacity(0.65))
                                    .frame(width: max(6, w * CGFloat(Double(systemOtherBytes) / total)))
                                    .contentShape(Rectangle())
                                    .onTapGesture { showSystemCachePopover = true }
                            }
                        }
                    }
                }
                .frame(height: 9)
                .clipShape(Capsule())

                HStack(spacing: 18) {
                    if appsBytes > 0 {
                        Button { store.router.navigate(to: .apps(.all)) } label: {
                            legendDot(NestColors.sand, L("应用 \(ByteFormat.gbString(appsBytes))", "Apps \(ByteFormat.gbString(appsBytes))"))
                        }
                        .buttonStyle(.plain)
                    }

                    if photosBytes > 0 {
                        Button { store.router.navigate(to: .photos(.all)) } label: {
                            legendDot(NestColors.cobalt, L("照片与视频 \(ByteFormat.gbString(photosBytes))", "Photos & Videos \(ByteFormat.gbString(photosBytes))"))
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        showSystemCachePopover.toggle()
                    } label: {
                        HStack(spacing: 4) {
                            legendDot(NestColors.systemSlate.opacity(0.85), L("系统与缓存 \(ByteFormat.gbString(systemOtherBytes))", "System & Cache \(ByteFormat.gbString(systemOtherBytes))"))
                            Image(systemName: "questionmark.circle")
                                .font(.system(size: 10.5))
                                .foregroundStyle(NestColors.textTertiary)
                        }
                    }
                    .buttonStyle(.plain)
                    .popover(isPresented: $showSystemCachePopover, arrowEdge: .bottom) {
                        systemCacheInfoPopover(ov: ov, systemOtherBytes: systemOtherBytes)
                    }

                    legendDot(NestColors.celadon, L("可用 \(ByteFormat.gbString(ov.storage.availableBytes))", "Available \(ByteFormat.gbString(ov.storage.availableBytes))"))
                    Spacer()
                }
            }
        }
    }

    // MARK: - 2. Rich 2×3 Heavy Apps Showcase Grid (Streaming Hydration, Zero Empty Boxes!)

    private func heavyAppsShowcaseSection(_ ov: DeviceOverview) -> some View {
        let sorted = store.apps.sorted { $0.totalDiskBytes > $1.totalDiskBytes }
        let top6 = Array(sorted.prefix(6))
        let tailCount = max(0, sorted.count - top6.count)
        let tailBytes = sorted.dropFirst(6).reduce(Int64(0)) { $0 + $1.totalDiskBytes }
        let maxTopBytes = Double(max(1, top6.first?.totalDiskBytes ?? 1))

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Text(L("空间占用大户", "Largest Apps"))
                    .font(NestFont.rowTitle)
                    .foregroundStyle(NestColors.textPrimary)

                if store.appsScanFraction != nil {
                    HStack(spacing: 6) {
                        NestStreamingWaveIndicator()
                        Text(L("同步体积中", "Syncing sizes"))
                            .font(NestFont.caption)
                            .foregroundStyle(NestColors.textTertiary)
                    }
                    .transition(.opacity)
                } else if store.appsSyncJustFinished {
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(NestColors.celadon)
                        Text(L("已核对", "Synced"))
                            .font(NestFont.caption)
                            .foregroundStyle(NestColors.celadon)
                    }
                    .transition(.opacity)
                }

                Spacer()

                Button {
                    store.router.navigate(to: .apps(.all))
                } label: {
                    HStack(spacing: 3) {
                        Text(tailCount > 0 && tailBytes > 0
                             ? L("其余 \(tailCount) 个（\(ByteFormat.gbString(tailBytes))）", "\(tailCount) more (\(ByteFormat.gbString(tailBytes)))")
                             : L("全部 \(store.apps.count) 个应用", "All \(store.apps.count) Apps"))
                        Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold))
                    }
                    .font(NestFont.captionMedium)
                    .foregroundStyle(NestColors.textSecondary)
                }
                .buttonStyle(.plain)
            }

                .animation(reduceMotion ? nil : .easeOut(duration: 0.22), value: store.appsScanFraction != nil || store.appsSyncJustFinished)

                if let frac = store.appsScanFraction {
                    NestLiquidProgressHairline(progress: frac, isCompleting: false)
                        .clipShape(Capsule())
                        .transition(.opacity)
                } else if store.appsSyncJustFinished {
                    NestLiquidProgressHairline(progress: 1.0, isCompleting: true)
                        .clipShape(Capsule())
                        .transition(.opacity)
                }

            if top6.isEmpty {
                HStack(spacing: 10) {
                    ProgressView().controlSize(.small)
                    Text("正在读取已安装应用列表…")
                        .font(NestFont.body)
                        .foregroundStyle(NestColors.textSecondary)
                }
                .frame(maxWidth: .infinity, minHeight: 160)
                .nestBentoTile()
            } else {
                LazyVGrid(
                    columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)],
                    spacing: 10
                ) {
                    ForEach(top6) { app in
                        heavyAppCard(app: app, udid: ov.device.udid, maxBytes: maxTopBytes)
                    }
                }
            }
        }
    }

    private func heavyAppCard(app: InstalledApp, udid: String, maxBytes: Double) -> some View {
        let isHovered = highlightedBundleID == app.bundleID
        let isStaged = store.stagedBundleIDs.contains(app.bundleID)
        let staticFrac = CGFloat(Double(app.staticDiskBytes) / maxBytes)
        let dynamicFrac = CGFloat(Double(app.dynamicDiskBytes) / maxBytes)

        return HStack(spacing: 12) {
            DeviceAppIconView(
                bundleID: app.bundleID,
                appName: app.name,
                udid: udid,
                client: store.client,
                size: 38
            )

            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(app.name)
                        .font(NestFont.rowTitle)
                        .foregroundStyle(NestColors.textPrimary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text(app.totalDiskBytes > 0 ? ByteFormat.gbString(app.totalDiskBytes) : "统计中")
                        .font(NestFont.rowMetric)
                        .foregroundStyle(app.totalDiskBytes > 0 ? NestColors.textPrimary : NestColors.textTertiary)
                }

                // Crisp inline dual-segment binary vs documents micro-bar
                GeometryReader { geo in
                    let w = geo.size.width
                    ZStack(alignment: .leading) {
                        Capsule().fill(NestColors.barTrack)
                        if app.totalDiskBytes > 0 {
                            HStack(spacing: 1.5) {
                                if app.staticDiskBytes > 0 {
                                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                                        .fill(NestColors.systemSlate.opacity(0.7))
                                        .frame(width: max(3, w * staticFrac))
                                }
                                if app.dynamicDiskBytes > 0 {
                                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                                        .fill(NestColors.sand)
                                        .frame(width: max(3, w * dynamicFrac))
                                }
                            }
                        }
                    }
                }
                .frame(height: 4)

                HStack {
                    if app.totalDiskBytes > 0 {
                        Text(L("本体 \(ByteFormat.gbString(app.staticDiskBytes)) · 文稿 \(ByteFormat.gbString(app.dynamicDiskBytes))", "App \(ByteFormat.gbString(app.staticDiskBytes)) · Data \(ByteFormat.gbString(app.dynamicDiskBytes))"))
                            .font(NestFont.caption)
                            .monospacedDigit()
                            .foregroundStyle(NestColors.textTertiary)
                            .lineLimit(1)
                    } else {
                        Text("v\(app.version)")
                            .font(NestFont.caption)
                            .foregroundStyle(NestColors.textTertiary)
                    }
                    Spacer()
                    if isStaged {
                        Circle().fill(NestColors.persimmon).frame(width: 6.5, height: 6.5)
                    }
                }
            }
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 11)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(
                    isHovered || isStaged
                        ? NestColors.selectionFill(for: scheme)
                        : NestColors.bentoTileFill(for: scheme)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(
                    isStaged
                        ? NestColors.persimmon
                        : (isHovered ? NestColors.persimmon.opacity(0.55) : NestColors.hairline(for: scheme)),
                    lineWidth: isStaged ? 1.4 : 0.75
                )
        )
        .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        .onTapGesture {
            store.toggleStagedApp(app.bundleID)
        }
        .onHover { h in
            highlightedBundleID = h ? app.bundleID : (highlightedBundleID == app.bundleID ? nil : highlightedBundleID)
        }
    }

    // MARK: - 3. Real iPhone Camera Roll Live Filmstrip (6 Real Thumbnails Right on Landing Stage!)

    private func cameraRollFilmstripSection(_ ov: DeviceOverview) -> some View {
        let activeItems = store.activeDeviceMediaItems
        let previewItems = Array(activeItems.prefix(6))
        let photoCount = activeItems.filter { $0.kind == "photo" }.count
        let videoCount = activeItems.filter { $0.kind == "video" }.count
        let totalBytes = activeItems.reduce(Int64(0)) { $0 + $1.byteSize }

        return VStack(alignment: .leading, spacing: 9) {
            HStack {
                HStack(spacing: 8) {
                    Text(L("相机胶卷", "Camera Roll"))
                        .font(NestFont.rowTitle)
                        .foregroundStyle(NestColors.textPrimary)
                    if store.deviceMediaIndex != nil {
                        Text(L("\(photoCount) 张照片 · \(videoCount) 段视频 · \(ByteFormat.gbString(totalBytes))", "\(photoCount) photos · \(videoCount) videos · \(ByteFormat.gbString(totalBytes))"))
                            .font(NestFont.caption)
                            .monospacedDigit()
                            .foregroundStyle(NestColors.textTertiary)
                    }
                }
                Spacer()
                Button(L("智能去重", "Smart Dedupe")) {
                    store.router.navigate(to: .photos(.duplicates))
                }
                .buttonStyle(.plain)
                .font(NestFont.captionMedium)
                .foregroundStyle(NestColors.textSecondary)
                .padding(.trailing, 8)

                Button {
                    store.router.navigate(to: .photos(.all))
                } label: {
                    HStack(spacing: 3) {
                        Text(L("全部照片", "All Photos"))
                        Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold))
                    }
                    .font(NestFont.captionMedium)
                    .foregroundStyle(NestColors.persimmon)
                }
                .buttonStyle(.plain)
            }

            if store.isSandboxPreview || ov.device.isDemo || ProcessInfo.processInfo.environment["NESTRA_PRIVACY_MASK"] == "1" {
                // Curated abstract sample filmstrip for Experience Mode (zero personal photos ever exposed)
                HStack(spacing: 8) {
                    demoScenicFilmstripCard(title: "Kyoto Dawn", badge: "RAW · 14.2 MB", colors: [Color(red: 0.90, green: 0.62, blue: 0.48), Color(red: 0.45, green: 0.56, blue: 0.72)], symbol: "sun.horizon.fill")
                    demoScenicFilmstripCard(title: "Coastal Fog", badge: "HEIC · 4.8 MB", colors: [Color(red: 0.34, green: 0.56, blue: 0.58), Color(red: 0.16, green: 0.28, blue: 0.36)], symbol: "water.waves")
                    demoScenicFilmstripCard(title: "Alpine Ridge", badge: "4K · 0:42", colors: [Color(red: 0.28, green: 0.36, blue: 0.54), Color(red: 0.62, green: 0.68, blue: 0.78)], symbol: "mountain.2.fill")
                    demoScenicFilmstripCard(title: "Warm Dune", badge: "Live · 6.1 MB", colors: [Color(red: 0.84, green: 0.68, blue: 0.46), Color(red: 0.56, green: 0.38, blue: 0.28)], symbol: "sparkles")
                }
            } else if previewItems.isEmpty {
                HStack {
                    Text(store.isIndexingDeviceMedia ? "正在读取 iPhone 相机胶卷…" : "暂无本机存储照片")
                        .font(NestFont.caption)
                        .foregroundStyle(NestColors.textTertiary)
                    Spacer()
                }
                .frame(height: 82)
                .nestBentoTile(cornerRadius: 10, padding: 12)
            } else {
                HStack(spacing: 8) {
                    ForEach(previewItems) { item in
                        let isStaged = store.stagedMediaPaths.contains(item.path)
                        ZStack(alignment: .topTrailing) {
                            DeviceMediaThumbnailView(
                                item: item,
                                udid: ov.device.udid,
                                client: store.client,
                                height: 82
                            )
                            .frame(maxWidth: .infinity)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(
                                        isStaged ? NestColors.persimmon : NestColors.hairline(for: scheme),
                                        lineWidth: isStaged ? 1.8 : 0.6
                                    )
                            )

                            if isStaged {
                                Circle()
                                    .fill(NestColors.persimmon)
                                    .frame(width: 8, height: 8)
                                    .padding(6)
                            }
                        }
                        .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .onTapGesture {
                            store.toggleStagedMedia(item.path)
                        }
                    }
                }
            }
        }
    }

    // MARK: - 4. Bottom Frameless 3-Column Precision Telemetry Strip

    private func bottomTelemetryStrip(_ ov: DeviceOverview) -> some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(L("电池与健康", "Battery & Health"))
                        .font(NestFont.caption)
                        .foregroundStyle(NestColors.textTertiary)
                    Spacer()
                    Button(L("电池档案 ›", "Archive ›")) { store.showBatteryHealthModal = true }
                        .buttonStyle(.plain)
                        .font(NestFont.captionMedium)
                        .foregroundStyle(NestColors.persimmon)
                }
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(ov.battery.levelPercent)%")
                        .font(NestFont.pageTitle.monospacedDigit())
                        .foregroundStyle(NestColors.textPrimary)
                    if let health = ov.battery.healthPercent {
                        Text(L("最大容量 \(health)% · \(ov.battery.cycleCount ?? 0) 次循环", "Health \(health)% · \(ov.battery.cycleCount ?? 0) cycles"))
                            .font(NestFont.caption)
                            .monospacedDigit()
                            .foregroundStyle(NestColors.textSecondary)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.trailing, 24)

            NestHairlineDivider(vertical: true).frame(height: 48)

            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(L("本机加密备份", "Local Encrypted Backup"))
                        .font(NestFont.caption)
                        .foregroundStyle(NestColors.textTertiary)
                    Spacer()
                    Button(L("管理 ›", "Manage ›")) { store.router.navigate(to: .vault) }
                        .buttonStyle(.plain)
                        .font(NestFont.captionMedium)
                        .foregroundStyle(NestColors.textSecondary)
                }
                HStack(spacing: 10) {
                    Text(store.backups.first.map { L("上次 \(String($0.createdAt.prefix(10)))", "Last \(String($0.createdAt.prefix(10)))") } ?? L("尚未创建备份", "No backup yet"))
                        .font(NestFont.rowTitle)
                        .monospacedDigit()
                        .foregroundStyle(NestColors.textPrimary)
                    Spacer()
                    Button(L("开始备份", "Back Up")) { Task { await store.runIncrementalBackup() } }
                        .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24)

            NestHairlineDivider(vertical: true).frame(height: 48)

            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(L("插线自动归档照片", "Auto-Archive on Plug-In"))
                        .font(NestFont.caption)
                        .foregroundStyle(NestColors.textTertiary)
                    Spacer()
                    NestMinimalSwitch(isOn: Binding(
                        get: { store.autoArchiveOnPlugIn },
                        set: { store.autoArchiveOnPlugIn = $0 }
                    ))
                }
                HStack(spacing: 6) {
                    Text(L("归档至 \(store.archiveDirectory.lastPathComponent)", "Folder: \(store.archiveDirectory.lastPathComponent)"))
                        .font(NestFont.body)
                        .foregroundStyle(NestColors.textSecondary)
                        .lineLimit(1)
                    Button(L("更改", "Change")) { pickArchiveDirectory() }
                        .buttonStyle(.plain)
                        .font(NestFont.captionMedium)
                        .foregroundStyle(NestColors.persimmon)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 24)
        }
    }

    // MARK: - Dedicated System & Cache Popover (Replaces Accidental Hardware Diagnostics Jump!)

    private func systemCacheInfoPopover(ov: DeviceOverview, systemOtherBytes: Int64) -> some View {
        let sysPartition = ov.storage.systemBytes
        let cacheAndOther = max(0, systemOtherBytes - sysPartition)

        return VStack(alignment: .leading, spacing: 11) {
            Text("系统与缓存构成")
                .font(NestFont.rowTitle)
                .foregroundStyle(NestColors.textPrimary)

            VStack(spacing: 7) {
                HStack {
                    Text("iOS 系统分区").font(NestFont.caption).foregroundStyle(NestColors.textSecondary)
                    Spacer()
                    Text(ByteFormat.gbString(sysPartition)).font(NestFont.captionMedium)
                }
                HStack {
                    Text("系统数据与共享缓存").font(NestFont.caption).foregroundStyle(NestColors.textSecondary)
                    Spacer()
                    Text(ByteFormat.gbString(cacheAndOther)).font(NestFont.captionMedium)
                }
            }

            NestHairlineDivider()

            VStack(alignment: .leading, spacing: 5) {
                Text("如何安全缩减系统缓存")
                    .font(NestFont.captionMedium)
                    .foregroundStyle(NestColors.textPrimary)
                Text("1. 重启 iPhone 可让系统自动清理部分临时日志与更新残留；\n2. 在手机「设置 → Safari」清除历史记录与网站数据；\n3. 系统分区受苹果沙盒保护，第三方工具无法直接删除。")
                    .font(NestFont.caption)
                    .foregroundStyle(NestColors.textSecondary)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(width: 300)
    }

    private func usbCapabilityPopover(_ ov: DeviceOverview) -> some View {
        let supportsUSB3 = ov.device.supportsUSB3 ?? false
        return VStack(alignment: .leading, spacing: 10) {
            Text("数据线与接口")
                .font(NestFont.rowTitle)
                .foregroundStyle(NestColors.textPrimary)
            Text(
                supportsUSB3
                    ? "这台 \(ov.device.modelName) 支持 USB 3（最高 10 Gb/s），换用 USB 3 数据线可大幅提速大视频导出。"
                    : "这台 \(ov.device.modelName) 机身接口最快 480 Mb/s（USB 2.0），换 USB 3 线不会更快。"
            )
            .font(NestFont.caption)
            .foregroundStyle(NestColors.textSecondary)
            .lineSpacing(3)
            .fixedSize(horizontal: false, vertical: true)

            NestHairlineDivider()

            HStack {
                Text("当前协商速率").font(NestFont.caption).foregroundStyle(NestColors.textTertiary)
                Spacer()
                Text(store.usbCable?.speedLabel ?? "480 Mb/s").font(NestFont.captionMedium)
            }
            HStack {
                Text("机身接口上限").font(NestFont.caption).foregroundStyle(NestColors.textTertiary)
                Spacer()
                Text(supportsUSB3 ? "10 Gb/s" : "480 Mb/s").font(NestFont.captionMedium)
            }
        }
        .padding(16)
        .frame(width: 276)
    }

    private func legendDot(_ color: Color, _ label: String) -> some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(label)
                .font(NestFont.caption)
                .monospacedDigit()
                .foregroundStyle(NestColors.textSecondary)
        }
    }

    private func inlineNoticeStrip(
        tone: Color,
        text: String,
        actionLabel: String,
        onAction: @escaping () -> Void,
        secondaryLabel: String?,
        onSecondary: (() -> Void)?
    ) -> some View {
        HStack(spacing: 10) {
            Circle().fill(tone).frame(width: 6, height: 6)
            Text(text).font(NestFont.captionMedium).foregroundStyle(NestColors.textPrimary)
            Spacer()
            if let sec = secondaryLabel, let onSec = onSecondary {
                Button(sec, action: onSec).buttonStyle(.plain).font(NestFont.caption).foregroundStyle(NestColors.textSecondary)
            }
            Button(actionLabel, action: onAction).buttonStyle(NestSubtleGlassButtonStyle(compact: true))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(tone.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func demoScenicFilmstripCard(title: String, badge: String, colors: [Color], symbol: String) -> some View {
        ZStack(alignment: .bottomLeading) {
            LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
            Image(systemName: symbol)
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(.white.opacity(0.28))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                .padding(8)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
                Text(badge)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.82))
            }
            .padding(8)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 82)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(NestColors.hairline(for: scheme), lineWidth: 0.6)
        )
    }

    private func pickArchiveDirectory() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "选择归档目录"
        if panel.runModal() == .OK, let url = panel.url {
            store.archiveDirectory = url
            store.showToast(.success, "原图归档位置已设为 \(url.lastPathComponent)")
        }
    }
}

/// Isolated interactive Storage & Battery Trend Popover (hovering bars ONLY redraws this tiny popover, zero parent churn!).
private struct StorageTrendPopoverView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let history: DeviceHistorySummary
    let totalBytes: Int64

    @State private var hoveredIndex: Int?

    private var recent: [DeviceHealthSnapshot] {
        Array(history.snapshots.suffix(12))
    }

    private var activeIndex: Int {
        if let h = hoveredIndex, recent.indices.contains(h) { return h }
        return max(0, recent.count - 1)
    }

    var body: some View {
        let activeSnap = recent.indices.contains(activeIndex) ? recent[activeIndex] : nil
        let prevSnap = activeIndex > 0 && recent.indices.contains(activeIndex - 1) ? recent[activeIndex - 1] : nil
        let maxAvail = max(1, recent.map(\.availableBytes).max() ?? 1)
        let minAvail = recent.map(\.availableBytes).min() ?? 0
        let span = max(1, maxAvail - minAvail)

        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("空间与清理趋势")
                    .font(NestFont.rowTitle)
                    .foregroundStyle(NestColors.textPrimary)
                Spacer()
                Text("共 \(history.snapshots.count) 次实测")
                    .font(NestFont.caption)
                    .monospacedDigit()
                    .foregroundStyle(NestColors.textTertiary)
            }

            if let snap = activeSnap {
                let effectiveTotal = max(totalBytes, snap.usedBytes + snap.availableBytes)
                let usedPct = effectiveTotal > 0 ? Int((Double(snap.usedBytes) / Double(effectiveTotal) * 100.0).rounded()) : 0
                let deltaBytes: Int64? = prevSnap.map { snap.availableBytes - $0.availableBytes }

                NestInsetCard(padding: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .firstTextBaseline) {
                            Text("可用 \(ByteFormat.gbString(snap.availableBytes))")
                                .font(.system(size: 16, weight: .semibold).monospacedDigit())
                                .contentTransition(.numericText())
                                .foregroundStyle(NestColors.textPrimary)
                            if let delta = deltaBytes, abs(delta) >= 5_000_000 {
                                let positive = delta > 0
                                Text("\(positive ? "+" : "-")\(ByteFormat.gbString(abs(delta)))")
                                    .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                                    .foregroundStyle(positive ? NestColors.celadon : NestColors.amber)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 1.5)
                                    .background((positive ? NestColors.celadon : NestColors.amber).opacity(0.14), in: Capsule())
                            }
                            Spacer()
                            Text(shortTimestamp(snap.timestamp))
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(NestColors.textTertiary)
                        }

                        HStack(spacing: 10) {
                            Text("已用 \(ByteFormat.gbString(snap.usedBytes)) (\(usedPct)%)")
                                .font(.system(size: 10.5).monospacedDigit())
                                .foregroundStyle(NestColors.textSecondary)
                            if snap.batteryHealthPct > 0 {
                                Text("· 电池 \(snap.batteryHealthPct)% · \(snap.batteryCycleCount) 次")
                                    .font(.system(size: 10.5).monospacedDigit())
                                    .foregroundStyle(NestColors.textTertiary)
                            }
                        }
                    }
                }
            }

            if !recent.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("移至柱条查看每次实测详情")
                            .font(.system(size: 10.5))
                            .foregroundStyle(NestColors.textTertiary)
                        Spacer()
                        Text("最高 \(ByteFormat.gbString(maxAvail))")
                            .font(.system(size: 10).monospacedDigit())
                            .foregroundStyle(NestColors.textTertiary)
                    }

                    HStack(alignment: .bottom, spacing: 5) {
                        ForEach(Array(recent.enumerated()), id: \.offset) { idx, snap in
                            let isSelected = idx == activeIndex
                            let normalized = span > 10_000_000
                                ? 0.25 + 0.75 * (Double(snap.availableBytes - minAvail) / Double(span))
                                : Double(snap.availableBytes) / Double(maxAvail)
                            let barH = max(12, CGFloat(normalized) * 62)

                            VStack(spacing: 3) {
                                Text(isSelected ? ByteFormat.gbString(snap.availableBytes) : "")
                                    .font(.system(size: 8.5, weight: .semibold).monospacedDigit())
                                    .foregroundStyle(NestColors.persimmon)
                                    .lineLimit(1)
                                    .fixedSize()
                                    .frame(height: 11)

                                Capsule(style: .continuous)
                                    .fill(
                                        isSelected
                                            ? NestColors.persimmon
                                            : (idx == recent.count - 1 ? NestColors.celadon : NestColors.celadon.opacity(hoveredIndex == nil ? 0.62 : 0.34))
                                    )
                                    .frame(height: barH)
                                    .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: isSelected)
                            }
                            .frame(maxWidth: .infinity, minHeight: 78, alignment: .bottom)
                            .contentShape(Rectangle())
                            .onHover { hovering in
                                if hovering {
                                    hoveredIndex = idx
                                } else if hoveredIndex == idx {
                                    hoveredIndex = nil
                                }
                            }
                        }
                    }
                    .frame(height: 78, alignment: .bottom)
                }
            }

            NestInsetHairline()

            HStack {
                Text("累计清理释放")
                    .font(NestFont.caption)
                    .foregroundStyle(NestColors.textTertiary)
                Spacer()
                Text(ByteFormat.gbString(history.totalReclaimedBytes))
                    .font(NestFont.captionMedium)
                    .monospacedDigit()
                    .foregroundStyle(NestColors.celadon)
            }
        }
        .padding(16)
        .frame(width: 320)
    }

    private func shortTimestamp(_ iso: String) -> String {
        let clean = iso.replacingOccurrences(of: "T", with: " ")
        if clean.count >= 16 {
            let start = clean.index(clean.startIndex, offsetBy: 5)
            let end = clean.index(clean.startIndex, offsetBy: 16)
            return String(clean[start..<end])
        }
        return clean
    }
}
