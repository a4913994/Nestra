import AppKit
import DesignTokens
import DeviceModels
import SwiftUI
import UniformTypeIdentifiers

/// Frameless Backup & Device Files Workspace — zero nested cards, plain Chinese copy.
public struct VaultWorkspaceView: View {
    @Environment(\.colorScheme) private var scheme
    let store: NestCleanAppStore
    @State private var isDropTargeted = false
    @State private var hoveredFileID: String?
    @State private var pendingDeleteBackup: BackupRecord?

    public init(store: NestCleanAppStore) {
        self.store = store
    }

    public var body: some View {
        HStack(alignment: .top, spacing: 0) {
            // Left: Encrypted Backup Column
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("加密备份")
                            .font(NestFont.pageTitle)
                            .foregroundStyle(NestColors.textPrimary)
                        Text("整机增量备份至本机或外接硬盘，备份密码存于 macOS 钥匙串。")
                            .font(NestFont.caption)
                            .foregroundStyle(NestColors.textTertiary)
                    }

                    if let missingVol = store.unmountedBackupVolumeName {
                        HStack(spacing: 8) {
                            Circle().fill(NestColors.coral).frame(width: 6, height: 6)
                            Text("外接盘「\(missingVol)」未连接，请接入后重试。")
                                .font(NestFont.captionMedium)
                                .foregroundStyle(NestColors.coral)
                        }
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("保存位置")
                                .font(NestFont.caption)
                                .foregroundStyle(NestColors.textTertiary)
                            Spacer()
                            Button("更改位置…") { pickBackupDestination() }
                                .buttonStyle(.plain)
                                .font(NestFont.captionMedium)
                                .foregroundStyle(NestColors.accent)
                        }

                        Text(store.backupConfig.destinationPath.isEmpty ? "默认本机备份目录（支持拖入外接盘文件夹）" : store.backupConfig.destinationPath)
                            .font(NestFont.mono)
                            .foregroundStyle(NestColors.textSecondary)
                            .lineLimit(2)
                            .truncationMode(.middle)

                        HStack(spacing: 10) {
                            Button("立即备份") {
                                Task { await store.runIncrementalBackup() }
                            }
                            .buttonStyle(NestPrimaryButtonStyle())

                            if !store.backupConfig.destinationPath.isEmpty {
                                Button("在访达中打开") {
                                    NSWorkspace.shared.open(URL(fileURLWithPath: store.backupConfig.destinationPath))
                                }
                                .buttonStyle(NestSubtleGlassButtonStyle())
                            }
                        }
                        .padding(.top, 4)
                    }

                    NestHairlineDivider()

                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("备份记录")
                                .font(NestFont.rowTitle)
                                .foregroundStyle(NestColors.textPrimary)
                            Spacer()
                            Text("\(store.backups.count) 份")
                                .font(NestFont.captionMedium)
                                .foregroundStyle(NestColors.textTertiary)
                        }

                        if store.backups.isEmpty {
                            Text("尚未创建备份。")
                                .font(NestFont.caption)
                                .foregroundStyle(NestColors.textTertiary)
                                .padding(.vertical, 8)
                        } else {
                            ForEach(store.backups) { rec in
                                VStack(spacing: 0) {
                                    HStack(spacing: 10) {
                                        VStack(alignment: .leading, spacing: 2) {
                                            HStack(spacing: 6) {
                                                Text("\(rec.deviceName) · \(rec.incremental ? "增量备份" : "全量备份")")
                                                    .font(NestFont.bodyMedium)
                                                    .foregroundStyle(NestColors.textPrimary)
                                                if rec.encrypted {
                                                    Text("已加密")
                                                        .font(.system(size: 10, weight: .medium))
                                                        .foregroundStyle(NestColors.celadon)
                                                        .padding(.horizontal, 6)
                                                        .padding(.vertical, 1.5)
                                                        .background(NestColors.celadon.opacity(0.14), in: Capsule())
                                                }
                                            }
                                            Text("\(String(rec.createdAt.prefix(19)).replacingOccurrences(of: "T", with: " ")) · \(rec.destinationPath)")
                                                .font(NestFont.caption)
                                                .monospacedDigit()
                                                .foregroundStyle(NestColors.textTertiary)
                                                .lineLimit(1)
                                                .truncationMode(.middle)
                                        }
                                        Spacer()
                                        Text(ByteFormat.gbString(rec.totalBytes))
                                            .font(NestFont.rowMetric)
                                            .foregroundStyle(NestColors.textSecondary)
                                        Button("访达") {
                                            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: rec.destinationPath)])
                                        }
                                        .buttonStyle(.plain)
                                        .font(NestFont.caption)
                                        .foregroundStyle(NestColors.textSecondary)
                                        Button("移至废纸篓") {
                                            pendingDeleteBackup = rec
                                        }
                                        .buttonStyle(.plain)
                                        .font(NestFont.caption)
                                        .foregroundStyle(NestColors.coral)
                                    }
                                    .padding(.vertical, 10)
                                    NestHairlineDivider()
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 22)
            }
            .frame(maxWidth: .infinity)

            NestHairlineDivider(vertical: true)

            // Right: Device Files Browser Column
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("设备文件")
                            .font(NestFont.rowTitle)
                            .foregroundStyle(NestColors.textPrimary)
                        Text(store.currentFilePath)
                            .font(NestFont.mono)
                            .foregroundStyle(NestColors.textTertiary)
                            .lineLimit(1)
                    }
                    Spacer()
                    if store.currentFilePath != "/" {
                        Button("返回上级") {
                            let parent = (store.currentFilePath as NSString).deletingLastPathComponent
                            Task { await store.loadFiles(path: parent.isEmpty ? "/" : parent) }
                        }
                        .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 18)

                NestHairlineDivider()

                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(store.fileEntries, id: \.path) { entry in
                            let isSelected = store.selectedFileEntryID == entry.path
                            let isHovered = hoveredFileID == entry.path
                            HStack(spacing: 10) {
                                Image(systemName: entry.isDirectory ? "folder" : "doc")
                                    .font(.system(size: 14))
                                    .foregroundStyle(NestColors.textTertiary)
                                    .frame(width: 18)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(entry.name)
                                        .font(NestFont.bodyMedium)
                                        .foregroundStyle(NestColors.textPrimary)
                                    Text(entry.domain == "afc" ? "媒体目录" : "App 文稿")
                                        .font(NestFont.caption)
                                        .foregroundStyle(NestColors.textTertiary)
                                }
                                Spacer()
                                if !entry.isDirectory {
                                    Text(ByteFormat.gbString(entry.byteSize))
                                        .font(NestFont.captionMedium)
                                        .foregroundStyle(NestColors.textSecondary)
                                } else {
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 11))
                                        .foregroundStyle(NestColors.textTertiary)
                                }
                            }
                            .padding(.horizontal, 24)
                            .frame(height: 48)
                            .background(
                                isSelected
                                    ? NestColors.selectionFill(for: scheme)
                                    : (isHovered ? NestColors.hoverFill(for: scheme) : Color.clear)
                            )
                            .contentShape(Rectangle())
                            .onTapGesture {
                                store.selectedFileEntryID = entry.path
                                if entry.isDirectory {
                                    Task { await store.loadFiles(path: entry.path) }
                                }
                            }
                            .onHover { hovering in
                                hoveredFileID = hovering ? entry.path : (hoveredFileID == entry.path ? nil : hoveredFileID)
                            }
                            NestHairlineDivider()
                                .padding(.horizontal, 24)
                        }
                    }
                }
            }
            .frame(width: 360)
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
                Text("将把「\(target.deviceName)」的备份（\(ByteFormat.gbString(target.totalBytes))）安全移入 Mac 废纸篓，可在清空废纸篓前随时还原。")
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            handleDroppedBackupFolder(providers)
        }
        .overlay {
            if isDropTargeted {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(NestColors.accent, style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                    .padding(12)
                    .allowsHitTesting(false)
            }
        }
    }

    private func pickBackupDestination() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "设为备份位置"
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
