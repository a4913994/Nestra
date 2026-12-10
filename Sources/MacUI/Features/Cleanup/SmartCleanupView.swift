import AppKit
import DesignTokens
import DeviceModels
import SwiftUI

/// Dedicated, ultra-calm Cleanup workspace organized into clear action groups:
/// - "搬到 Mac" (Large videos & camera roll exported & SHA-256 verified before freeing phone space)
/// - "应用空间" (Heavy apps with real PNG icons -> drill directly into Apps for batch uninstall)
/// - Bottom quiet settlement bar with Porcelain Ivory primary CTA
public struct SmartCleanupView: View {
    @Environment(\.colorScheme) private var scheme
    let store: NestCleanAppStore
    @State private var selectedIDs: Set<String> = []
    @State private var hoveredID: String?

    public init(store: NestCleanAppStore) {
        self.store = store
    }

    private struct CleanupRowModel: Identifiable {
        let id: String
        let group: String
        let title: String
        let subtitle: String
        let byteSize: Int64
        let iconBundleID: String?
        let fallbackSymbol: String
        let actionOnlyLabel: String?
        let drillRoute: AppRoute
    }

    private var rows: [CleanupRowModel] {
        var list: [CleanupRowModel] = []
        let sortedApps = store.apps.sorted { $0.totalDiskBytes > $1.totalDiskBytes }
        let heavyApps = sortedApps.filter { $0.totalDiskBytes >= 1_000_000_000 }
        let heavyBytes = heavyApps.reduce(Int64(0)) { $0 + $1.totalDiskBytes }

        // Group 1: 可直接清理 / 应用空间
        if let firstHeavy = heavyApps.first ?? sortedApps.first {
            let names = (heavyApps.isEmpty ? Array(sortedApps.prefix(2)) : Array(heavyApps.prefix(2))).map(\.name).joined(separator: "、")
            let count = heavyApps.isEmpty ? sortedApps.count : heavyApps.count
            list.append(CleanupRowModel(
                id: "heavy_apps",
                group: "应用与数据",
                title: "大体积应用",
                subtitle: "\(names) 等 \(count) 个应用 · 查看详情并选择卸载",
                byteSize: heavyBytes > 0 ? heavyBytes : sortedApps.reduce(0) { $0 + $1.totalDiskBytes },
                iconBundleID: firstHeavy.bundleID,
                fallbackSymbol: "square.stack.3d.up",
                actionOnlyLabel: "管理",
                drillRoute: .apps(.large)
            ))
        }

        // Group 2: 搬到 Mac (原片导出核对后释放)
        if let idx = store.deviceMediaIndex {
            if idx.largeVideoCount > 0 {
                list.append(CleanupRowModel(
                    id: "large_videos",
                    group: "搬到 Mac",
                    title: "大视频",
                    subtitle: "\(idx.largeVideoCount) 段超过 100 MB 的视频 · 先存到 Mac 再删",
                    byteSize: idx.largeVideoBytes,
                    iconBundleID: nil,
                    fallbackSymbol: "film",
                    actionOnlyLabel: nil,
                    drillRoute: .photos(.largeVideos)
                ))
            }
            if idx.videoCount > 0 {
                list.append(CleanupRowModel(
                    id: "all_videos",
                    group: "搬到 Mac",
                    title: "全部视频",
                    subtitle: "\(idx.videoCount) 段本机视频 · 按年/月核对归档至 Mac",
                    byteSize: idx.videoBytes,
                    iconBundleID: nil,
                    fallbackSymbol: "video",
                    actionOnlyLabel: nil,
                    drillRoute: .photos(.videosOnly)
                ))
            }
            list.append(CleanupRowModel(
                id: "camera_roll",
                group: "搬到 Mac",
                title: "本机相机胶卷照片",
                subtitle: "\(idx.photoCount) 张照片 · 原片保存至 \(store.archiveDirectory.lastPathComponent)",
                byteSize: idx.photoBytes,
                iconBundleID: nil,
                fallbackSymbol: "photo.on.rectangle",
                actionOnlyLabel: nil,
                drillRoute: .photos(.photosOnly)
            ))
        }

        // Group 3: 整理
        list.append(CleanupRowModel(
            id: "similar_review",
            group: "整理",
            title: "相似照片对比筛选",
            subtitle: "全黑暗房并排对比连拍，按空格快速决定留哪张",
            byteSize: 0,
            iconBundleID: nil,
            fallbackSymbol: "square.on.square",
            actionOnlyLabel: "打开",
            drillRoute: .photos(.all)
        ))
        return list
    }

    private var selectedTotalBytes: Int64 {
        rows.filter { selectedIDs.contains($0.id) }.reduce(0) { $0 + $1.byteSize }
    }

    public var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text("清理")
                    .font(NestFont.pageTitle)
                    .foregroundStyle(NestColors.textPrimary)
                if let ov = store.overview {
                    Text("当前可用 \(ByteFormat.gbString(ov.storage.availableBytes))，勾选要搬到 Mac 的项目，右下角实时计算可腾出空间。")
                        .font(NestFont.caption)
                        .foregroundStyle(NestColors.textTertiary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 40)
            .padding(.top, 20)
            .padding(.bottom, 16)

            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    ForEach(groupedSections, id: \.title) { section in
                        VStack(alignment: .leading, spacing: 0) {
                            Text(section.title)
                                .font(NestFont.captionMedium)
                                .foregroundStyle(NestColors.textTertiary)
                                .padding(.bottom, 8)

                            NestHairlineDivider()

                            ForEach(section.items) { row in
                                cleanupRow(row)
                                NestHairlineDivider()
                            }
                        }
                    }
                }
                .padding(.horizontal, 40)
                .padding(.bottom, 24)
            }

            NestHairlineDivider()

            // Quiet bottom settlement bar
            HStack(spacing: 14) {
                Text("已选 \(selectedIDs.count) 项")
                    .font(NestFont.captionMedium)
                    .foregroundStyle(NestColors.textSecondary)

                Button("全不选") {
                    selectedIDs.removeAll()
                }
                .buttonStyle(.plain)
                .font(NestFont.caption)
                .foregroundStyle(NestColors.textTertiary)

                Button("推荐") {
                    selectedIDs = Set(rows.filter { $0.actionOnlyLabel == nil && $0.byteSize > 0 }.map(\.id))
                }
                .buttonStyle(.plain)
                .font(NestFont.captionMedium)
                .foregroundStyle(NestColors.celadon)

                Spacer()

                Button(selectedTotalBytes > 0 ? "搬到 Mac · \(ByteFormat.gbString(selectedTotalBytes))" : "选择上方项目") {
                    executeSelectedCleanup()
                }
                .buttonStyle(NestPrimaryButtonStyle())
                .disabled(selectedTotalBytes == 0)
            }
            .padding(.horizontal, 40)
            .padding(.vertical, 14)
        }
    }

    private var groupedSections: [(title: String, items: [CleanupRowModel])] {
        var order: [String] = []
        var dict: [String: [CleanupRowModel]] = [:]
        for r in rows {
            if dict[r.group] == nil { order.append(r.group) }
            dict[r.group, default: []].append(r)
        }
        return order.map { ($0, dict[$0] ?? []) }
    }

    private func cleanupRow(_ row: CleanupRowModel) -> some View {
        let isSelected = selectedIDs.contains(row.id)
        let isHovered = hoveredID == row.id

        return HStack(spacing: 14) {
            if let bid = row.iconBundleID {
                DeviceAppIconView(
                    bundleID: bid,
                    appName: row.title,
                    udid: store.overview?.device.udid,
                    client: store.client,
                    size: 32
                )
            } else {
                RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                    .fill(NestColors.elevatedSurface(for: scheme))
                    .frame(width: 32, height: 32)
                    .overlay(
                        Image(systemName: row.fallbackSymbol)
                            .font(.system(size: 14))
                            .foregroundStyle(NestColors.textSecondary)
                    )
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(row.title)
                        .font(NestFont.rowTitle)
                        .foregroundStyle(NestColors.textPrimary)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(NestColors.textTertiary)
                }
                Text(row.subtitle)
                    .font(NestFont.caption)
                    .foregroundStyle(NestColors.textTertiary)
                    .lineLimit(1)
            }

            Spacer()

            if row.byteSize > 0 {
                Text(ByteFormat.gbString(row.byteSize))
                    .font(NestFont.rowMetric)
                    .foregroundStyle(NestColors.textSecondary)
                    .padding(.trailing, 8)
            }

            if let label = row.actionOnlyLabel {
                Button(label) {
                    if row.id == "similar_review" {
                        store.showCinemaReview = true
                    } else {
                        store.router.navigate(to: row.drillRoute)
                    }
                }
                .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
            } else {
                Button {
                    if isSelected { selectedIDs.remove(row.id) } else { selectedIDs.insert(row.id) }
                } label: {
                    NestCheckCircle(isSelected: isSelected)
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 58)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isHovered ? NestColors.hoverFill(for: scheme) : Color.clear)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            if row.id == "similar_review" {
                store.showCinemaReview = true
            } else if row.actionOnlyLabel != nil {
                store.router.navigate(to: row.drillRoute)
            } else {
                if isSelected { selectedIDs.remove(row.id) } else { selectedIDs.insert(row.id) }
            }
        }
        .onHover { h in hoveredID = h ? row.id : (hoveredID == row.id ? nil : hoveredID) }
    }

    private func executeSelectedCleanup() {
        guard let idx = store.deviceMediaIndex else {
            store.startRescueTransaction()
            return
        }
        var paths: [String] = []
        if selectedIDs.contains("large_videos") {
            paths.append(contentsOf: idx.items.filter(\.isLargeVideo).map(\.path))
        }
        if selectedIDs.contains("all_videos") {
            paths.append(contentsOf: idx.items.filter { $0.kind == "video" }.map(\.path))
        }
        if selectedIDs.contains("camera_roll") {
            paths.append(contentsOf: idx.items.filter { $0.kind == "photo" }.prefix(50).map(\.path))
        }
        let unique = Array(Set(paths))
        if !unique.isEmpty {
            Task { await store.exportSelectedDeviceMedia(remotePaths: unique) }
        } else {
            store.startRescueTransaction()
        }
    }
}
