import AppKit
import DesignTokens
import NativeBridges
import SwiftUI

/// Interactive, Selectable Scheme 1 vs Scheme 2 iCloud Photo Deletion Channel Modal:
/// - Both cards are genuinely clickable radio options saved in UserDefaults (`store.preferredDeleteChannel`)
/// - Properly handles `.denied` TCC state by opening macOS System Settings -> Privacy & Security -> Photos
/// - Never pops up repeatedly once configured!
public struct PhotoDeleteHandoffModalView: View {
    @Environment(\.colorScheme) private var scheme
    let store: NestCleanAppStore
    let onClose: () -> Void

    @State private var authState: MacPhotoAuthState = MacPhotoLibraryBridge.authorizationState()

    public init(store: NestCleanAppStore, onClose: @escaping () -> Void) {
        self.store = store
        self.onClose = onClose
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("选择照片删除通道")
                        .font(NestFont.pageTitle)
                        .foregroundStyle(NestColors.textPrimary)
                    Text("点击下方任一卡片即可切换默认删除方案（已自动记住你的选择，后续不会反复弹窗）。")
                        .font(NestFont.caption)
                        .foregroundStyle(NestColors.textTertiary)
                }
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(NestColors.textSecondary)
                        .frame(width: 26, height: 26)
                        .background(NestColors.elevatedSurface(for: scheme), in: Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 26)
            .padding(.top, 20)
            .padding(.bottom, 14)

            NestHairlineDivider()

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    scheme1Card
                    scheme2Card
                }
                .padding(.horizontal, 26)
                .padding(.vertical, 18)
            }

            NestHairlineDivider()

            HStack {
                Text(store.preferredDeleteChannel == .macPhotoKit
                     ? "当前默认：方案 1 · 本机「照片」图库自动同步删"
                     : "当前默认：方案 2 · 手机快捷指令剪贴板接力")
                    .font(NestFont.captionMedium)
                    .foregroundStyle(NestColors.textSecondary)
                Spacer()
                Button("完成", action: onClose)
                    .buttonStyle(NestPrimaryButtonStyle(compact: true))
            }
            .padding(.horizontal, 26)
            .padding(.vertical, 14)
        }
        .frame(width: 680, height: 560)
        .nestFloatingGlass(cornerRadius: 16)
        .onAppear {
            authState = MacPhotoLibraryBridge.authorizationState()
        }
    }

    // MARK: - Selectable Scheme 1 Card

    private var scheme1Card: some View {
        let isSelected = store.preferredDeleteChannel == .macPhotoKit
        let isAuthorized = authState == .authorized || authState == .limited

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                radioIndicator(selected: isSelected)
                Text("方案 1 · 本机「照片」图库自动同步删除（推荐）")
                    .font(NestFont.rowTitle)
                    .foregroundStyle(NestColors.textPrimary)
                Spacer()
                if isAuthorized {
                    Text("已授权就绪")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(NestColors.celadon)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2.5)
                        .background(NestColors.celadon.opacity(0.15), in: Capsule())
                } else if authState == .denied {
                    Text("系统设置中未允许")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(NestColors.amber)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2.5)
                        .background(NestColors.amber.opacity(0.15), in: Capsule())
                }
            }

            Text("授权访问本机「照片」后，NestClean 会自动匹配并移入苹果官方 30 天「最近删除」，几秒后 iPhone 通过 iCloud 自动同步删除（同时解锁真实多年拍摄时间轴与收藏筛选）。")
                .font(NestFont.caption)
                .foregroundStyle(NestColors.textSecondary)
                .lineSpacing(3)

            HStack(spacing: 10) {
                if isAuthorized {
                    Button(isSelected ? "已选为默认方案" : "选用方案 1") {
                        store.preferredDeleteChannel = .macPhotoKit
                        store.showToast(.success, "已切换为方案 1：本机「照片」图库自动同步删除")
                    }
                    .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                    .disabled(isSelected)
                } else if authState == .denied {
                    Button("打开系统设置开启「照片」权限") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Photos") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .buttonStyle(NestPrimaryButtonStyle(compact: true))

                    Button("我已开启，重新检测") {
                        authState = MacPhotoLibraryBridge.authorizationState()
                        Task { await store.runPhotoDeletionPreflight() }
                    }
                    .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                } else {
                    Button("立即授权并启用方案 1") {
                        store.preferredDeleteChannel = .macPhotoKit
                        Task {
                            await store.requestMacPhotoLibraryAccessForDeletion()
                            authState = MacPhotoLibraryBridge.authorizationState()
                            if authState == .authorized || authState == .limited {
                                onClose()
                            }
                        }
                    }
                    .buttonStyle(NestPrimaryButtonStyle(compact: true))
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(isSelected ? NestColors.selectionFill(for: scheme) : NestColors.bentoTileFill(for: scheme))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(isSelected ? NestColors.persimmon : NestColors.hairline(for: scheme), lineWidth: isSelected ? 1.6 : 0.75)
        )
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onTapGesture {
            store.preferredDeleteChannel = .macPhotoKit
        }
    }

    // MARK: - Selectable Scheme 2 Card

    private var scheme2Card: some View {
        let isSelected = store.preferredDeleteChannel == .iosShortcuts

        return VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 10) {
                radioIndicator(selected: isSelected)
                Text("方案 2 · iPhone 快捷指令 / 伴侣清单接力（无需开 Mac iCloud 照片）")
                    .font(NestFont.rowTitle)
                    .foregroundStyle(NestColors.textPrimary)
                Spacer()
                if let batch = store.lastCompanionDeleteBatch {
                    Text("最近清单 \(batch.filenames.count) 张")
                        .font(NestFont.captionMedium)
                        .foregroundStyle(NestColors.persimmon)
                }
            }

            Text("点「移入最近删除」时自动把文件名列表复制到通用剪贴板，手机轻点一次自定义「快捷指令」即可整批移入 30 天「最近删除」（后续静默复制不再反复弹窗）。")
                .font(NestFont.caption)
                .foregroundStyle(NestColors.textSecondary)
                .lineSpacing(3)

            HStack(spacing: 8) {
                Button(isSelected ? "已选为默认方案" : "选用方案 2") {
                    store.preferredDeleteChannel = .iosShortcuts
                    store.showToast(.success, "已切换为方案 2：删除时自动复制待删清单到通用剪贴板")
                }
                .buttonStyle(isSelected ? NestSubtleGlassButtonStyle(compact: true) : NestSubtleGlassButtonStyle(compact: true))
                .disabled(isSelected)

                if let batch = store.lastCompanionDeleteBatch {
                    Button("复制最近清单 (\(batch.filenames.count))") {
                        CompanionDeleteHandoff.copyFilenamesToUniversalClipboard(batch.filenames)
                        store.showToast(.success, "已复制 \(batch.filenames.count) 个文件名到通用剪贴板")
                    }
                    .buttonStyle(NestSubtleGlassButtonStyle(compact: true))

                    Button("AirDrop 到 iPhone") {
                        if !CompanionDeleteHandoff.sendViaAirDrop(batch.textListURL) {
                            NSWorkspace.shared.activateFileViewerSelecting([batch.textListURL])
                        }
                    }
                    .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                }
            }

            NestHairlineDivider()

            VStack(alignment: .leading, spacing: 5) {
                Text("iPhone「快捷指令」一次性配置步骤（4 步，配完永久 1 秒复用）")
                    .font(NestFont.captionMedium)
                    .foregroundStyle(NestColors.textPrimary)
                Text("""
                1. 在 iPhone 打开「快捷指令」App，点 + 新建并命名「NestClean 清理」；
                2. 添加「获取剪贴板」→ 添加「拆分文本」（按每一行）；
                3. 添加「重复每一项」，循环内添加「查找照片」（条件：名称 是 重复项目）；
                4. 循环末尾添加「删除照片」保存即可。
                """)
                .font(NestFont.caption)
                .foregroundStyle(NestColors.textSecondary)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(isSelected ? NestColors.selectionFill(for: scheme) : NestColors.bentoTileFill(for: scheme))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(isSelected ? NestColors.persimmon : NestColors.hairline(for: scheme), lineWidth: isSelected ? 1.6 : 0.75)
        )
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onTapGesture {
            store.preferredDeleteChannel = .iosShortcuts
        }
    }

    private func radioIndicator(selected: Bool) -> some View {
        ZStack {
            Circle()
                .strokeBorder(selected ? NestColors.persimmon : NestColors.textTertiary.opacity(0.5), lineWidth: 1.5)
                .frame(width: 17, height: 17)
            if selected {
                Circle()
                    .fill(NestColors.persimmon)
                    .frame(width: 9, height: 9)
            }
        }
    }
}
