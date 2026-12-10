import DesignTokens
import DeviceModels
import SwiftUI

/// Native in-window Home Screen organizer view (pushed inside the Apps workspace via NavigationRouter).
/// Replaces the previous Web-style slide-over drawer.
public struct HomeScreenWorkspaceView: View {
    @Environment(\.colorScheme) private var scheme
    let store: NestCleanAppStore

    public init(store: NestCleanAppStore) {
        self.store = store
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack(alignment: .center, spacing: 14) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("主屏幕整理")
                            .font(NestFont.pageTitle)
                            .foregroundStyle(NestColors.textPrimary)
                        Text("按类别自动收纳桌面图标，底部 Dock 与小组件保持不动，整理前自动保存还原点。")
                            .font(NestFont.caption)
                            .foregroundStyle(NestColors.textTertiary)
                    }

                    Spacer()

                    Button("按分类整理") {
                        Task { await store.organizeHomeScreenByCategory() }
                    }
                    .buttonStyle(NestPrimaryButtonStyle())
                }

                NestHairlineDivider()

                if let layout = store.homeScreenLayout {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("底部 Dock（\(layout.dock.count)）")
                            .font(NestFont.captionMedium)
                            .foregroundStyle(NestColors.textTertiary)

                        HStack(spacing: 10) {
                            ForEach(Array(layout.dock.enumerated()), id: \.offset) { _, app in
                                HStack(spacing: 8) {
                                    if let bid = app.bundleID {
                                        DeviceAppIconView(
                                            bundleID: bid,
                                            appName: app.displayName,
                                            udid: store.overview?.device.udid,
                                            client: store.client,
                                            size: 22
                                        )
                                    }
                                    Text(app.displayName)
                                        .font(NestFont.body)
                                        .foregroundStyle(NestColors.textPrimary)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(NestColors.elevatedSurface(for: scheme), in: RoundedRectangle(cornerRadius: NestRadius.control, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: NestRadius.control, style: .continuous)
                                        .strokeBorder(NestColors.hairline(for: scheme), lineWidth: 0.75)
                                )
                            }
                        }
                    }

                    NestHairlineDivider()

                    HStack(alignment: .top, spacing: 28) {
                        ForEach(Array(layout.pages.enumerated()), id: \.offset) { pageIdx, nodes in
                            VStack(alignment: .leading, spacing: 0) {
                                Text("第 \(pageIdx + 1) 页")
                                    .font(NestFont.captionMedium)
                                    .foregroundStyle(NestColors.textTertiary)
                                    .padding(.bottom, 10)

                                NestHairlineDivider()

                                ForEach(Array(nodes.enumerated()), id: \.offset) { _, item in
                                    HStack(spacing: 10) {
                                        if let bid = item.bundleID, item.type != "folder" {
                                            DeviceAppIconView(
                                                bundleID: bid,
                                                appName: item.displayName,
                                                udid: store.overview?.device.udid,
                                                client: store.client,
                                                size: 22
                                            )
                                        } else {
                                            Image(systemName: item.type == "folder" ? "folder" : "square.dashed")
                                                .font(.system(size: 13))
                                                .foregroundStyle(NestColors.textTertiary)
                                                .frame(width: 22)
                                        }
                                        Text(item.displayName)
                                            .font(NestFont.body)
                                            .foregroundStyle(NestColors.textPrimary)
                                        Spacer()
                                        if let children = item.children, !children.isEmpty {
                                            Text("\(children.count) 个应用")
                                                .font(NestFont.caption)
                                                .foregroundStyle(NestColors.textTertiary)
                                        }
                                    }
                                    .frame(height: 40)
                                    NestHairlineDivider()
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }

                if !store.homeScreenSnapshots.isEmpty {
                    NestHairlineDivider()
                    VStack(alignment: .leading, spacing: 0) {
                        Text("历史还原点")
                            .font(NestFont.rowTitle)
                            .foregroundStyle(NestColors.textPrimary)
                            .padding(.bottom, 10)
                        NestHairlineDivider()
                        ForEach(store.homeScreenSnapshots) { snap in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(snap.label)
                                        .font(NestFont.bodyMedium)
                                        .foregroundStyle(NestColors.textPrimary)
                                    Text(String(snap.createdAt.prefix(19)).replacingOccurrences(of: "T", with: " "))
                                        .font(NestFont.caption)
                                        .monospacedDigit()
                                        .foregroundStyle(NestColors.textTertiary)
                                }
                                Spacer()
                                Button("还原") {
                                    Task { await store.rollbackHomeScreen(snapshotID: snap.id) }
                                }
                                .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                            }
                            .frame(height: 50)
                            NestHairlineDivider()
                        }
                    }
                }
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 24)
        }
    }
}
