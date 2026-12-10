import DesignTokens
import DeviceModels
import SwiftUI

/// Cross-page floating "Nest Staging Tray" anchored quietly at the bottom-right corner.
/// Completely invisible when empty (zero visual clutter); unifies Apps + Photos/Videos staged across all tabs.
public struct StagingTrayView: View {
    @Environment(\.colorScheme) private var scheme
    let store: NestCleanAppStore
    @State private var showSheet = false
    @State private var releaseMediaFromPhone = false
    @State private var showConfirmExecution = false

    public init(store: NestCleanAppStore) {
        self.store = store
    }

    public var body: some View {
        let count = store.totalStagedCount
        if count > 0 {
            Button {
                showSheet.toggle()
            } label: {
                HStack(spacing: 10) {
                    Circle()
                        .fill(NestColors.persimmon)
                        .frame(width: 7, height: 7)

                    Text("待整理 \(count) 项")
                        .font(NestFont.bodyMedium)
                        .foregroundStyle(NestColors.primaryActionLabel(for: scheme))

                    Text(ByteFormat.gbString(store.totalStagedBytes))
                        .font(NestFont.captionMedium)
                        .foregroundStyle(NestColors.primaryActionLabel(for: scheme).opacity(0.75))

                    Image(systemName: "chevron.up")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(NestColors.primaryActionLabel(for: scheme).opacity(0.7))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(NestColors.primaryActionFill(for: scheme), in: Capsule())
                .shadow(color: .black.opacity(scheme == .dark ? 0.45 : 0.18), radius: 16, y: 6)
            }
            .buttonStyle(.plain)
            .popover(isPresented: $showSheet, arrowEdge: .top) {
                trayPopoverContent
            }
        }
    }

    private var trayPopoverContent: some View {
        let stagedApps = store.stagedApps
        let stagedMedia = store.stagedMediaItems

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("整理托盘")
                        .font(NestFont.rowTitle)
                        .foregroundStyle(NestColors.textPrimary)
                    Text("共 \(store.totalStagedCount) 项 · 预计处理 \(ByteFormat.gbString(store.totalStagedBytes))")
                        .font(NestFont.caption)
                        .monospacedDigit()
                        .foregroundStyle(NestColors.textTertiary)
                }
                Spacer()
                Button("清空") {
                    store.clearStagingTray()
                    showSheet = false
                }
                .buttonStyle(.plain)
                .font(NestFont.caption)
                .foregroundStyle(NestColors.textTertiary)
            }

            NestHairlineDivider()

            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    if !stagedApps.isEmpty {
                        Text("应用（\(stagedApps.count)）")
                            .font(NestFont.captionMedium)
                            .foregroundStyle(NestColors.textTertiary)
                        ForEach(stagedApps) { app in
                            HStack(spacing: 10) {
                                DeviceAppIconView(
                                    bundleID: app.bundleID,
                                    appName: app.name,
                                    udid: store.overview?.device.udid,
                                    client: store.client,
                                    size: 22
                                )
                                Text(app.name)
                                    .font(NestFont.body)
                                    .foregroundStyle(NestColors.textPrimary)
                                    .lineLimit(1)
                                Spacer()
                                Text(ByteFormat.gbString(app.totalDiskBytes))
                                    .font(NestFont.captionMedium)
                                    .foregroundStyle(NestColors.textSecondary)
                                Button {
                                    store.toggleStagedApp(app.bundleID)
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 10))
                                        .foregroundStyle(NestColors.textTertiary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    if !stagedMedia.isEmpty {
                        Text("照片与视频（\(stagedMedia.count)）")
                            .font(NestFont.captionMedium)
                            .foregroundStyle(NestColors.textTertiary)
                            .padding(.top, stagedApps.isEmpty ? 0 : 6)
                        ForEach(stagedMedia.prefix(8)) { item in
                            HStack(spacing: 10) {
                                Image(systemName: item.kind == "video" ? "film" : "photo")
                                    .font(.system(size: 12))
                                    .foregroundStyle(NestColors.cobalt)
                                    .frame(width: 22)
                                Text(item.filename)
                                    .font(NestFont.body)
                                    .foregroundStyle(NestColors.textPrimary)
                                    .lineLimit(1)
                                Spacer()
                                Text(ByteFormat.gbString(item.byteSize))
                                    .font(NestFont.captionMedium)
                                    .foregroundStyle(NestColors.textSecondary)
                                Button {
                                    store.toggleStagedMedia(item.path)
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 10))
                                        .foregroundStyle(NestColors.textTertiary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        if stagedMedia.count > 8 {
                            Text("另有 \(stagedMedia.count - 8) 项媒体已加入托盘")
                                .font(NestFont.caption)
                                .foregroundStyle(NestColors.textTertiary)
                        }
                    }
                }
            }
            .frame(maxHeight: 240)

            NestHairlineDivider()

            if !stagedMedia.isEmpty {
                HStack(spacing: 8) {
                    Toggle(isOn: $releaseMediaFromPhone) {
                        Text("校验通过后同时安全释放手机原件")
                            .font(NestFont.caption)
                            .foregroundStyle(NestColors.textSecondary)
                    }
                    .toggleStyle(.checkbox)
                    Spacer()
                }
            }

            HStack {
                Text(stagedApps.isEmpty ? "照片先存至 Mac 并逐字节校验" : "含 \(stagedApps.count) 个应用将从手机卸载")
                    .font(NestFont.caption)
                    .foregroundStyle(stagedApps.isEmpty ? NestColors.textTertiary : NestColors.amber)
                Spacer()
                Button("立即整理") {
                    if !stagedApps.isEmpty || releaseMediaFromPhone {
                        showConfirmExecution = true
                    } else {
                        showSheet = false
                        Task { await store.executeStagingTray(releaseMediaFromPhone: false) }
                    }
                }
                .buttonStyle(NestPrimaryButtonStyle(compact: true))
            }
        }
        .padding(16)
        .frame(width: 356)
        .alert("确认执行所选整理操作？", isPresented: $showConfirmExecution) {
            Button("取消", role: .cancel) {}
            Button("确认执行", role: .destructive) {
                let release = releaseMediaFromPhone
                showSheet = false
                Task { await store.executeStagingTray(releaseMediaFromPhone: release) }
            }
        } message: {
            Text(confirmationSummary(appsCount: stagedApps.count, mediaCount: stagedMedia.count, releaseMedia: releaseMediaFromPhone))
        }
    }

    private func confirmationSummary(appsCount: Int, mediaCount: Int, releaseMedia: Bool) -> String {
        var parts: [String] = []
        if mediaCount > 0 {
            parts.append(releaseMedia
                         ? "无损归档 \(mediaCount) 项照片/视频并在 SHA-256 核对通过后从 iPhone 释放原件"
                         : "无损归档 \(mediaCount) 项照片/视频至 Mac（保留手机原件）")
        }
        if appsCount > 0 {
            parts.append("从 iPhone 卸载 \(appsCount) 个选中的应用（含文稿与数据）")
        }
        return parts.joined(separator: "；") + "。"
    }
}
