import AppKit
import DesignTokens
import DeviceModels
import SwiftUI
import UniformTypeIdentifiers

/// Flagship Liquid-Glass-Design-Spec Backup, Archive & Device Files Studio (`备份` ⌘4):
/// - Unified 40pt horizontal rhythm & spring-gliding top mode switcher (`备份与归档 | 设备文件`) matching Photos & Apps
/// - Mode 1 (`备份与归档`): 100% full-width calm studio with 2 balanced `14pt` `NestInsetCard`s (Storage Guard + Action Deck),
///   integrated Photo Archive Vault summary, and unified single-layer list of real Apple Full Backups + NestClean Archive Snapshots
/// - Mode 2 (`设备文件`): 100% full-width functional AFC File Browser with clickable breadcrumbs, live search,
///   per-file Export to Mac & bottom `44pt` Liquid Glass Batch Export floating bar (`separatesTint`)
public struct VaultWorkspaceView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var vaultModeNS
    let store: NestCleanAppStore

    private enum VaultSurfaceMode: String, CaseIterable, Identifiable {
        case backups = "备份与归档"
        case files = "设备文件"
        var id: String { rawValue }

        @MainActor
        var localizedLabel: String {
            switch self {
            case .backups: return L("备份与归档", "Backups & Archive")
            case .files: return L("设备文件", "Device Files")
            }
        }
    }

    @State private var surfaceMode: VaultSurfaceMode = .backups
    @State private var isDropTargeted = false
    @State private var fileQuery = ""
    @State private var selectedFilePaths: Set<String> = []
    @State private var pendingDeleteBackup: BackupRecord?
    @State private var isRefreshing = false

    public init(store: NestCleanAppStore) {
        self.store = store
    }

    private var filteredFiles: [DeviceFileEntry] {
        let q = fileQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return store.fileEntries }
        return store.fileEntries.filter { $0.name.lowercased().contains(q) }
    }

    private var pathBreadcrumbs: [(name: String, path: String)] {
        var crumbs: [(String, String)] = [("根目录", "/")]
        let trimmed = store.currentFilePath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if !trimmed.isEmpty {
            var acc = ""
            for part in trimmed.split(separator: "/") {
                acc += "/\(part)"
                crumbs.append((String(part), acc))
            }
        }
        return crumbs
    }

    private var selectedExportableFiles: [DeviceFileEntry] {
        store.fileEntries.filter { !$0.isDirectory && selectedFilePaths.contains($0.path) }
    }

    public var body: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                unifiedTopBar
                NestHairlineDivider()

                if surfaceMode == .backups {
                    backupsAndArchiveCanvas
                        .transition(.opacity)
                } else {
                    deviceFilesBrowserCanvas
                        .transition(.opacity)
                }
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: surfaceMode)

            // Unified Bottom 44pt Liquid Glass Batch Export Bar (in Device Files mode)
            if surfaceMode == .files && !selectedExportableFiles.isEmpty {
                bottomBatchExportBar
                    .padding(.bottom, 20)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: selectedExportableFiles.isEmpty)
        .task {
            await store.refreshBackupStorageStats()
            if store.fileEntries.isEmpty {
                await store.loadFiles(path: store.currentFilePath)
            }
        }
        .alert("将旧备份移入废纸篓？", isPresented: Binding(
            get: { pendingDeleteBackup != nil },
            set: { if !$0 { pendingDeleteBackup = nil } }
        )) {
            Button("取消", role: .cancel) { pendingDeleteBackup = nil }
            Button("移入废纸篓", role: .destructive) {
                if let target = pendingDeleteBackup {
                    pendingDeleteBackup = nil
                    Task { await store.deleteBackup(target) }
                }
            }
        } message: {
            if let target = pendingDeleteBackup {
                Text("将把「\(target.deviceName)」的记录（\(ByteFormat.gbString(target.totalBytes))）安全移入 Mac 废纸篓，可在清空废纸篓前随时还原。")
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            handleDroppedBackupFolder(providers)
        }
        .overlay {
            if isDropTargeted {
                RoundedRectangle(cornerRadius: NestGlassRadius.lg, style: .continuous)
                    .strokeBorder(NestColors.persimmon, style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                    .padding(16)
                    .allowsHitTesting(false)
            }
        }
    }

    // MARK: - Unified 40pt Liquid Glass Top Bar

    private var unifiedTopBar: some View {
        HStack(spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(L("备份", "Backup"))
                    .font(NestFont.pageTitle)
                    .foregroundStyle(NestColors.textPrimary)
                Text(L("\(store.backups.count) 份记录", "\(store.backups.count) records"))
                    .font(NestFont.caption)
                    .monospacedDigit()
                    .foregroundStyle(NestColors.textTertiary)
            }

            // Spring-gliding surface mode switcher mirroring Photos & Apps
            HStack(spacing: 2) {
                ForEach(VaultSurfaceMode.allCases) { mode in
                    let active = surfaceMode == mode
                    Button {
                        withAnimation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.82)) {
                            surfaceMode = mode
                        }
                    } label: {
                        Text(mode.localizedLabel)
                            .font(active ? NestFont.captionMedium : NestFont.caption)
                            .lineLimit(1)
                            .fixedSize()
                            .foregroundStyle(active ? NestColors.textPrimary : NestColors.textSecondary)
                            .padding(.horizontal, 11)
                            .frame(height: NestControlHeight.sm - 4)
                            .background {
                                if active {
                                    Capsule(style: .continuous)
                                        .fill(NestColors.selectionFill(for: scheme))
                                        .matchedGeometryEffect(id: "vaultModeThumb", in: vaultModeNS)
                                }
                            }
                            .contentShape(Capsule(style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(2)
            .frame(height: NestControlHeight.sm)
            .nestLiquidGlassCapsule()

            Spacer()

            NestGlassGroup(spacing: 10) {
                HStack(spacing: 8) {
                    if surfaceMode == .backups {
                        Button(L("更改位置…", "Change Folder…")) { pickBackupDestination() }
                            .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                            .fixedSize()

                        if !store.backupConfig.destinationPath.isEmpty {
                            Button(L("访达打开", "Finder")) {
                                let url = URL(fileURLWithPath: store.backupConfig.destinationPath)
                                try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
                                NSWorkspace.shared.open(url)
                            }
                            .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                            .fixedSize()
                        }
                    }

                    if surfaceMode == .files {
                        Button {
                            pickFilesToUploadToCurrentDir()
                        } label: {
                            HStack(spacing: 5) {
                                if store.isUploadingFiles {
                                    ProgressView().controlSize(.mini)
                                } else {
                                    Image(systemName: "arrow.up.circle").font(.system(size: 10.5))
                                }
                                Text(store.isUploadingFiles ? "传入中…" : "传入文件…")
                                    .lineLimit(1)
                                    .fixedSize()
                            }
                        }
                        .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                        .fixedSize()
                        .disabled(store.isUploadingFiles)
                        .help("从 Mac 传入文件到 iPhone 当前目录（根目录默认传入 /Downloads）")
                    }

                    Button {
                        isRefreshing = true
                        Task {
                            if surfaceMode == .backups {
                                await store.refreshBackupsList()
                            } else {
                                await store.loadFiles(path: store.currentFilePath)
                            }
                            isRefreshing = false
                        }
                    } label: {
                        Group {
                            if isRefreshing {
                                ProgressView().controlSize(.mini)
                            } else {
                                Image(systemName: "arrow.clockwise")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(NestColors.textSecondary)
                            }
                        }
                        .frame(width: NestControlHeight.sm, height: NestControlHeight.sm)
                        .nestLiquidGlassCircle(interactive: !isRefreshing)
                    }
                    .buttonStyle(.plain)
                    .disabled(isRefreshing)
                    .help(surfaceMode == .backups ? "刷新备份记录与磁盘容量" : "刷新当前设备目录")
                }
            }
        }
        .padding(.horizontal, 40)
        .padding(.vertical, 14)
    }

    // MARK: - Mode 1: Full-Width Backups & Archive Canvas (14pt `NestInsetCard`, Zero Glass-on-Glass)

    private var backupsAndArchiveCanvas: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // Top 2 Balanced Single-Layer Inset Cards
                HStack(alignment: .top, spacing: 16) {
                    storageDestinationCard
                        .frame(maxWidth: .infinity)
                    backupActionDeckCard
                        .frame(maxWidth: .infinity)
                }

                // Unified Backups & Archive Snapshots List Card
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("本机与外接盘备份记录")
                            .font(NestFont.rowTitle)
                            .foregroundStyle(NestColors.textPrimary)
                        Spacer()
                        Text("自动发现访达 MobileSync 整机备份与 NestClean 资料快照")
                            .font(NestFont.caption)
                            .foregroundStyle(NestColors.textTertiary)
                    }

                    NestInsetCard(padding: 0) {
                        if store.backups.isEmpty {
                            VStack(spacing: 8) {
                                Image(systemName: "externaldrive.badge.timemachine")
                                    .font(.system(size: 24, weight: .light))
                                    .foregroundStyle(NestColors.textTertiary)
                                Text("尚未发现 iPhone 备份或归档快照")
                                    .font(NestFont.bodyMedium)
                                    .foregroundStyle(NestColors.textSecondary)
                                Text("可点击上方「归档设备资料快照」，或在访达中创建 Apple 原生整机加密备份。")
                                    .font(NestFont.caption)
                                    .foregroundStyle(NestColors.textTertiary)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 36)
                        } else {
                            VStack(spacing: 0) {
                                ForEach(Array(store.backups.enumerated()), id: \.element.id) { idx, rec in
                                    backupRecordRow(rec)
                                    if idx < store.backups.count - 1 {
                                        NestInsetHairline()
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 40)
            .padding(.top, 18)
            .padding(.bottom, 32)
        }
        .nestScrollEdgeFade(top: 8, bottom: 14)
    }

    private var storageDestinationCard: some View {
        let freeBytes = store.backupDestinationFreeBytes ?? 0
        let phoneUsedBytes = store.overview?.storage.usedBytes ?? 0
        let isLowSpace = freeBytes > 0 && phoneUsedBytes > 0 && freeBytes < phoneUsedBytes
        let destPath = store.backupConfig.destinationPath.isEmpty
            ? "默认本机归档目录（可直接拖入外接硬盘文件夹）"
            : store.backupConfig.destinationPath

        return NestInsetCard(padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    HStack(spacing: 7) {
                        NestStatusGlowDot(
                            store.unmountedBackupVolumeName != nil
                                ? NestColors.coral
                                : (isLowSpace ? NestColors.amber : NestColors.celadon)
                        )
                        Text("目标存储盘与空间守卫")
                            .font(NestFont.captionMedium)
                            .foregroundStyle(NestColors.textPrimary)
                    }
                    Spacer()
                    if let free = store.backupDestinationFreeBytes {
                        Text("可用 \(ByteFormat.gbString(free))")
                            .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                            .foregroundStyle(isLowSpace ? NestColors.amber : NestColors.celadon)
                    }
                }

                if let missingVol = store.unmountedBackupVolumeName {
                    HStack(spacing: 7) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(NestColors.coral)
                        Text("外接硬盘「\(missingVol)」尚未挂载，接入后即可归档。")
                            .font(NestFont.caption)
                            .foregroundStyle(NestColors.coral)
                    }
                    .padding(9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(NestColors.coral.opacity(0.11), in: RoundedRectangle(cornerRadius: NestGlassRadius.sm, style: .continuous))
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(destPath)
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(NestColors.textSecondary)
                        .lineLimit(2)
                        .truncationMode(.middle)
                    Text("提示：直接把外接 SSD 的文件夹拖进此窗口即可一键切换目标盘。")
                        .font(.system(size: 10.5))
                        .foregroundStyle(NestColors.textTertiary)
                }

                NestInsetHairline()

                HStack {
                    Text("备份加密标记（密码存钥匙串）")
                        .font(NestFont.caption)
                        .foregroundStyle(NestColors.textSecondary)
                    Spacer()
                    NestMinimalSwitch(isOn: Binding(
                        get: { store.backupConfig.encrypted },
                        set: { next in
                            let cfg = BackupConfig(
                                destinationPath: store.backupConfig.destinationPath,
                                encrypted: next,
                                autoOnPlugIn: store.backupConfig.autoOnPlugIn
                            )
                            Task { await store.updateBackupConfig(cfg) }
                        }
                    ))
                }

                HStack {
                    Text("插线连接时提醒归档")
                        .font(NestFont.caption)
                        .foregroundStyle(NestColors.textSecondary)
                    Spacer()
                    NestMinimalSwitch(isOn: Binding(
                        get: { store.backupConfig.autoOnPlugIn },
                        set: { next in
                            let cfg = BackupConfig(
                                destinationPath: store.backupConfig.destinationPath,
                                encrypted: store.backupConfig.encrypted,
                                autoOnPlugIn: next
                            )
                            Task { await store.updateBackupConfig(cfg) }
                        }
                    ))
                }
            }
        }
    }

    private var backupActionDeckCard: some View {
        NestInsetCard(padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                Text("快速归档与整机备份")
                    .font(NestFont.captionMedium)
                    .foregroundStyle(NestColors.textPrimary)

                Text("「资料快照」会将已安装应用清单、主屏原始 Plist、电池诊断档案与下载文件真实导出至目标盘；完整 iOS 整机恢复备份推荐使用 Apple 原生访达引擎。")
                    .font(NestFont.caption)
                    .foregroundStyle(NestColors.textTertiary)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)

                NestGlassGroup(spacing: 10) {
                    HStack(spacing: 10) {
                        Button {
                            Task { await store.runIncrementalBackup() }
                        } label: {
                            HStack(spacing: 6) {
                                if store.isRunningBackup {
                                    ProgressView().controlSize(.mini)
                                } else {
                                    Image(systemName: "archivebox.fill").font(.system(size: 11))
                                }
                                Text(store.isRunningBackup ? "正在归档资料…" : "归档设备资料快照")
                            }
                        }
                        .buttonStyle(NestPrimaryButtonStyle(compact: false))
                        .disabled(store.isRunningBackup || store.unmountedBackupVolumeName != nil)

                        Button {
                            store.openFinderForFullDeviceBackup()
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "macwindow").font(.system(size: 11))
                                Text("在访达做整机备份")
                            }
                        }
                        .buttonStyle(NestSubtleGlassButtonStyle(compact: false))
                    }
                }

                NestInsetHairline()

                // Integrated Photo Archive Vault Summary (`~/Downloads/NestClean-Archive`)
                HStack(spacing: 10) {
                    Image(systemName: "photo.stack")
                        .font(.system(size: 13))
                        .foregroundStyle(NestColors.cobalt)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("照片无损归档库（\(store.archiveDirectory.lastPathComponent)）")
                            .font(NestFont.captionMedium)
                            .foregroundStyle(NestColors.textPrimary)
                        Text(store.archiveVaultFileCount > 0
                             ? "已归档 \(store.archiveVaultFileCount) 个文件 · 共 \(ByteFormat.gbString(store.archiveVaultBytes))"
                             : "尚无已归档照片，可在「照片」页勾选后归档备份")
                            .font(.system(size: 10.5))
                            .monospacedDigit()
                            .foregroundStyle(NestColors.textTertiary)
                    }
                    Spacer()
                    Button("打开目录") {
                        try? FileManager.default.createDirectory(at: store.archiveDirectory, withIntermediateDirectories: true)
                        NSWorkspace.shared.open(store.archiveDirectory)
                    }
                    .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                }
            }
        }
    }

    private func backupRecordRow(_ rec: BackupRecord) -> some View {
        let isAppleFull = rec.id.hasPrefix("real:") || rec.evidence.contains(where: { $0.source == "mobilesync.plist" })
        return HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: NestGlassRadius.sm, style: .continuous)
                    .fill((isAppleFull ? NestColors.cobalt : NestColors.persimmon).opacity(0.14))
                    .frame(width: 34, height: 34)
                Image(systemName: isAppleFull ? "iphone.gen3" : "archivebox")
                    .font(.system(size: 14))
                    .foregroundStyle(isAppleFull ? NestColors.cobalt : NestColors.persimmon)
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(rec.deviceName)
                        .font(NestFont.bodyMedium)
                        .foregroundStyle(NestColors.textPrimary)
                    NestGlassMicroBadge(isAppleFull ? "整机备份" : "资料归档", tint: isAppleFull ? NestColors.cobalt : NestColors.persimmon)
                    if rec.encrypted {
                        NestGlassMicroBadge("已加密", tint: NestColors.celadon)
                    }
                }
                Text("\(String(rec.createdAt.prefix(19)).replacingOccurrences(of: "T", with: " ")) · \(rec.destinationPath)")
                    .font(NestFont.caption)
                    .monospacedDigit()
                    .foregroundStyle(NestColors.textTertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer(minLength: 10)

            Text(rec.totalBytes > 0 ? ByteFormat.gbString(rec.totalBytes) : "清单")
                .font(NestFont.rowMetric)
                .foregroundStyle(NestColors.textPrimary)

            NestGlassGroup(spacing: 8) {
                HStack(spacing: 6) {
                    Button("访达") {
                        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: rec.destinationPath)])
                    }
                    .buttonStyle(NestSubtleGlassButtonStyle(compact: true))

                    Button {
                        pendingDeleteBackup = rec
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 11))
                            .foregroundStyle(NestColors.coral)
                            .frame(width: NestControlHeight.sm, height: NestControlHeight.sm)
                            .nestLiquidGlassCircle(interactive: true)
                    }
                    .buttonStyle(.plain)
                    .help("安全移入 Mac 废纸篓")
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    // MARK: - Mode 2: Full-Width Functional Device Files Browser (AFC Breadcrumbs + Search + Export to Mac!)

    private var deviceFilesBrowserCanvas: some View {
        VStack(spacing: 0) {
            // Breadcrumb & Search Sub-bar
            HStack(spacing: 10) {
                HStack(spacing: 4) {
                    ForEach(Array(pathBreadcrumbs.enumerated()), id: \.element.path) { idx, crumb in
                        if idx > 0 {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(NestColors.textTertiary)
                        }
                        Button(crumb.name) {
                            selectedFilePaths.removeAll()
                            Task { await store.loadFiles(path: crumb.path) }
                        }
                        .buttonStyle(.plain)
                        .font(idx == pathBreadcrumbs.count - 1 ? NestFont.captionMedium : NestFont.caption)
                        .foregroundStyle(idx == pathBreadcrumbs.count - 1 ? NestColors.textPrimary : NestColors.textSecondary)
                    }
                }

                Spacer()

                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 10.5))
                        .foregroundStyle(NestColors.textTertiary)
                    TextField("筛选当前目录…", text: $fileQuery)
                        .textFieldStyle(.plain)
                        .font(NestFont.caption)
                        .frame(width: 140)
                    if !fileQuery.isEmpty {
                        Button { fileQuery = "" } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 10.5))
                                .foregroundStyle(NestColors.textTertiary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .frame(height: NestControlHeight.sm)
                .nestLiquidGlassCapsule(darkOverlay: scheme == .dark)

                if store.currentFilePath != "/" {
                    Button("返回上级") {
                        selectedFilePaths.removeAll()
                        let parent = (store.currentFilePath as NSString).deletingLastPathComponent
                        Task { await store.loadFiles(path: parent.isEmpty ? "/" : parent) }
                    }
                    .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                }
            }
            .padding(.horizontal, 40)
            .padding(.vertical, 10)

            NestHairlineDivider()

            ScrollView {
                if filteredFiles.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "folder")
                            .font(.system(size: 26, weight: .light))
                            .foregroundStyle(NestColors.textTertiary)
                        Text("当前目录为空或无匹配文件")
                            .font(NestFont.bodyMedium)
                            .foregroundStyle(NestColors.textSecondary)
                        Text("如需管理第三方 App 共享文档，可前往「应用 → 可管文档」。")
                            .font(NestFont.caption)
                            .foregroundStyle(NestColors.textTertiary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 64)
                } else {
                    LazyVStack(spacing: 2) {
                        ForEach(filteredFiles, id: \.path) { entry in
                            deviceFileRow(entry)
                        }
                    }
                    .padding(.horizontal, 32)
                    .padding(.top, 10)
                    .padding(.bottom, 96)
                }
            }
            .nestScrollEdgeFade(top: 6, bottom: 14)
        }
    }

    private func deviceFileRow(_ entry: DeviceFileEntry) -> some View {
        let isChecked = selectedFilePaths.contains(entry.path)
        return DeviceFileRowView(
            entry: entry,
            isChecked: isChecked,
            hasAnySelected: !selectedFilePaths.isEmpty,
            onToggleCheck: {
                if isChecked { selectedFilePaths.remove(entry.path) } else { selectedFilePaths.insert(entry.path) }
            },
            onOpenDirectory: {
                selectedFilePaths.removeAll()
                fileQuery = ""
                Task { await store.loadFiles(path: entry.path) }
            },
            onExportFile: {
                Task { await store.exportDeviceFilesToMac([entry.path]) }
            },
            onCopyPath: {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(entry.path, forType: .string)
                store.showToast(.info, "已拷贝 \(entry.path)")
            }
        )
    }

    private var bottomBatchExportBar: some View {
        let totalBytes = selectedExportableFiles.reduce(Int64(0)) { $0 + $1.byteSize }
        return NestGlassGroup(spacing: 10) {
            HStack(spacing: 14) {
                HStack(spacing: 8) {
                    Text("已勾选 \(selectedExportableFiles.count) 个文件")
                        .font(NestFont.bodyMedium)
                        .monospacedDigit()
                        .foregroundStyle(NestColors.textPrimary)
                    Text(ByteFormat.gbString(totalBytes))
                        .font(NestFont.caption)
                        .monospacedDigit()
                        .foregroundStyle(NestColors.textTertiary)
                    Button("取消") {
                        selectedFilePaths.removeAll()
                    }
                    .buttonStyle(.plain)
                    .font(NestFont.caption)
                    .foregroundStyle(NestColors.textTertiary)
                }

                Rectangle()
                    .fill(NestColors.hairline(for: scheme))
                    .frame(width: 0.5, height: 18)

                Button {
                    let paths = selectedExportableFiles.map(\.path)
                    Task {
                        await store.exportDeviceFilesToMac(paths)
                        selectedFilePaths.removeAll()
                    }
                } label: {
                    HStack(spacing: 5) {
                        if store.isExportingDeviceFiles {
                            ProgressView().controlSize(.mini)
                        } else {
                            Image(systemName: "arrow.down.circle").font(.system(size: 11))
                        }
                        Text(store.isExportingDeviceFiles ? "正在导出…" : "导出到 Mac")
                    }
                }
                .buttonStyle(NestPrimaryButtonStyle(compact: true))
                .disabled(store.isExportingDeviceFiles)
            }
            .padding(.horizontal, 18)
            .frame(height: NestControlHeight.lg)
            .nestLiquidGlassCapsule(darkOverlay: scheme == .dark)
            .shadow(color: .black.opacity(scheme == .dark ? 0.44 : 0.14), radius: 22, y: 10)
        }
    }

    // MARK: - Helpers

    private func pickFilesToUploadToCurrentDir() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.prompt = "传入 iPhone"
        if panel.runModal() == .OK, !panel.urls.isEmpty {
            let urls = panel.urls
            let targetDir = store.currentFilePath == "/" ? "/Downloads" : store.currentFilePath
            Task { await store.uploadFilesToDevice(urls: urls, remoteDir: targetDir) }
        }
    }

    private func pickBackupDestination() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "设为目标保存位置"
        if panel.runModal() == .OK, let url = panel.url {
            let cfg = BackupConfig(
                destinationPath: url.path,
                encrypted: store.backupConfig.encrypted,
                autoOnPlugIn: store.backupConfig.autoOnPlugIn
            )
            Task { await store.updateBackupConfig(cfg) }
        }
    }

    private func handleDroppedBackupFolder(_ providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }) else {
            return false
        }
        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
            let url: URL? = {
                if let data = item as? Data { return URL(dataRepresentation: data, relativeTo: nil) }
                return item as? URL
            }()
            guard let folderURL = url else { return }
            var isDir: ObjCBool = false
            let target = FileManager.default.fileExists(atPath: folderURL.path, isDirectory: &isDir) && isDir.boolValue
                ? folderURL
                : folderURL.deletingLastPathComponent()
            Task { @MainActor in
                let cfg = BackupConfig(
                    destinationPath: target.path,
                    encrypted: store.backupConfig.encrypted,
                    autoOnPlugIn: store.backupConfig.autoOnPlugIn
                )
                await store.updateBackupConfig(cfg)
            }
        }
        return true
    }
}

/// Isolated per-row view for AFC Device Files so mouse hover NEVER redraws the whole directory list!
private struct DeviceFileRowView: View {
    @Environment(\.colorScheme) private var scheme
    let entry: DeviceFileEntry
    let isChecked: Bool
    let hasAnySelected: Bool
    let onToggleCheck: () -> Void
    let onOpenDirectory: () -> Void
    let onExportFile: () -> Void
    let onCopyPath: () -> Void

    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 12) {
            if !entry.isDirectory {
                Button(action: onToggleCheck) {
                    NestCheckCircle(isSelected: isChecked)
                        .frame(width: 22, height: 22)
                        .opacity(isChecked || isHovered || hasAnySelected ? 1.0 : 0.35)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                Spacer().frame(width: 22)
            }

            Image(systemName: entry.isDirectory ? "folder.fill" : "doc.fill")
                .font(.system(size: 15))
                .foregroundStyle(entry.isDirectory ? NestColors.cobalt : NestColors.textTertiary)
                .frame(width: 20)

            VStack(alignment: .leading, spacing: 2) {
                Text(entry.name)
                    .font(NestFont.bodyMedium)
                    .foregroundStyle(NestColors.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(entry.domain == "afc" ? "iPhone 公共媒体目录 (AFC)" : "App 共享文稿")
                    .font(.system(size: 10.5))
                    .foregroundStyle(NestColors.textTertiary)
            }

            Spacer()

            if !entry.isDirectory {
                Text(ByteFormat.gbString(entry.byteSize))
                    .font(NestFont.captionMedium)
                    .monospacedDigit()
                    .foregroundStyle(NestColors.textSecondary)

                if isHovered {
                    Button("导出到 Mac", action: onExportFile)
                        .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                }
            } else {
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(NestColors.textTertiary)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 50)
        .background(
            RoundedRectangle(cornerRadius: NestGlassRadius.sm, style: .continuous)
                .fill(isChecked ? NestColors.selectionFill(for: scheme) : (isHovered ? NestColors.hoverFill(for: scheme) : Color.clear))
        )
        .contentShape(RoundedRectangle(cornerRadius: NestGlassRadius.sm, style: .continuous))
        .onTapGesture {
            if entry.isDirectory { onOpenDirectory() } else { onToggleCheck() }
        }
        .onHover { isHovered = $0 }
        .contextMenu {
            if !entry.isDirectory {
                Button("无损导出到 Mac", action: onExportFile)
            } else {
                Button("打开目录", action: onOpenDirectory)
            }
            Divider()
            Button("拷贝设备路径", action: onCopyPath)
        }
    }
}
