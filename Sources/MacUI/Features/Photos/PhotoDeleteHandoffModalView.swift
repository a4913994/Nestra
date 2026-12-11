import AppKit
import DesignTokens
import NativeBridges
import SwiftUI

/// Scheme 1 + Scheme 2 iCloud Photo Deletion Bridge Modal:
/// - Explains proactively WHY iCloud Photos disables USB PTP deletion
/// - Scheme 1: 1-click macOS PhotoKit authorization (auto-deletes into iCloud 30-day "Recently Deleted")
/// - Scheme 2: Zero-install iOS Shortcuts handoff (Universal Clipboard + AirDrop .txt + 4-step setup guide + CompanionIOS SHA-256 batch JSON)
public struct PhotoDeleteHandoffModalView: View {
    @Environment(\.colorScheme) private var scheme
    let store: NestCleanAppStore
    let onClose: () -> Void

    public init(store: NestCleanAppStore, onClose: @escaping () -> Void) {
        self.store = store
        self.onClose = onClose
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("iCloud 照片安全删除通道")
                        .font(NestFont.pageTitle)
                        .foregroundStyle(NestColors.textPrimary)
                    Text("检测到手机开启了 iCloud 照片，苹果系统禁用电脑 USB 直删；任选以下任一官方安全通道即可闭环。")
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
                VStack(alignment: .leading, spacing: 16) {
                    // Scheme 1 Card: Mac PhotoKit Auto-Sync Delete
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("方案 1 · 本机「照片」图库自动同步删除（推荐）")
                                .font(NestFont.rowTitle)
                                .foregroundStyle(NestColors.textPrimary)
                            Spacer()
                            if store.photoDeletionPreflight == .iCloudMacPhotoKitReady {
                                Text("已就绪")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(NestColors.celadon)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 2.5)
                                    .background(NestColors.celadon.opacity(0.15), in: Capsule())
                            }
                        }

                        Text("如果你的 Mac 也登录了同一个 Apple ID 并开启了 iCloud 照片，授权后 NestClean 会在无损归档校验完毕后，精确匹配原文件名与字节大小，调用苹果官方接口将对应照片安全移入 30 天「最近删除」，几秒后 iPhone 自动同步清理。")
                            .font(NestFont.caption)
                            .foregroundStyle(NestColors.textSecondary)
                            .lineSpacing(3)

                        HStack(spacing: 10) {
                            if store.photoDeletionPreflight == .iCloudMacPhotoKitReady {
                                Button("重新检测通道状态") {
                                    Task { await store.runPhotoDeletionPreflight() }
                                }
                                .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                            } else {
                                Button("授权本机照片库（一键开启方案 1）") {
                                    Task { await store.requestMacPhotoLibraryAccessForDeletion() }
                                }
                                .buttonStyle(NestPrimaryButtonStyle(compact: true))
                            }
                        }
                    }
                    .nestBentoTile(cornerRadius: 12, padding: 16)

                    // Scheme 2 Card: iPhone Shortcuts / CompanionIOS Handoff
                    VStack(alignment: .leading, spacing: 11) {
                        HStack {
                            Text("方案 2 · iPhone 快捷指令 / 伴侣清单接力（Mac 没开 iCloud 照片适用）")
                                .font(NestFont.rowTitle)
                                .foregroundStyle(NestColors.textPrimary)
                            Spacer()
                            if let batch = store.lastCompanionDeleteBatch {
                                Text("当前清单 \(batch.filenames.count) 张")
                                    .font(NestFont.captionMedium)
                                    .foregroundStyle(NestColors.persimmon)
                            }
                        }

                        if let batch = store.lastCompanionDeleteBatch {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("本次已校验归档的 \(batch.filenames.count) 个文件名已复制到苹果通用剪贴板，并在归档目录生成了 `.txt` 快捷指令清单与带 SHA-256 凭证的伴侣 `.json` 批次。")
                                    .font(NestFont.caption)
                                    .foregroundStyle(NestColors.textSecondary)
                                    .lineSpacing(3)

                                HStack(spacing: 8) {
                                    Button("重新复制文件名清单") {
                                        CompanionDeleteHandoff.copyFilenamesToUniversalClipboard(batch.filenames)
                                        store.showToast(.success, "已复制 \(batch.filenames.count) 个文件名到通用剪贴板")
                                    }
                                    .buttonStyle(NestPrimaryButtonStyle(compact: true))

                                    Button("隔空投送 AirDrop 到 iPhone") {
                                        if !CompanionDeleteHandoff.sendViaAirDrop(batch.textListURL) {
                                            NSWorkspace.shared.activateFileViewerSelecting([batch.textListURL])
                                        }
                                    }
                                    .buttonStyle(NestSubtleGlassButtonStyle(compact: true))

                                    Button("访达显示清单") {
                                        NSWorkspace.shared.activateFileViewerSelecting([batch.textListURL])
                                    }
                                    .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                                }
                            }
                        }

                        NestHairlineDivider()

                        VStack(alignment: .leading, spacing: 6) {
                            Text("iPhone「快捷指令」一次性配置步骤（4 步，配完永久 1 秒复用）")
                                .font(NestFont.captionMedium)
                                .foregroundStyle(NestColors.textPrimary)
                            Text("""
                            1. 在 iPhone 打开苹果自带「快捷指令」App，点右上角 + 新建并命名「NestClean 清理」；
                            2. 添加动作「获取剪贴板」→ 添加「拆分文本」（按每一行拆分）；
                            3. 添加「重复每一项」，在循环里添加「查找照片」，过滤条件设为「名称 是 重复项目」；
                            4. 在循环末尾添加「删除照片」保存即可。以后在 Mac 点归档生成清单，手机点一下该快捷指令确认一次，整批安全移入 30 天「最近删除」！
                            """)
                            .font(NestFont.caption)
                            .foregroundStyle(NestColors.textSecondary)
                            .lineSpacing(3.5)
                            .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .nestBentoTile(cornerRadius: 12, padding: 16)
                }
                .padding(.horizontal, 26)
                .padding(.vertical, 18)
            }

            NestHairlineDivider()

            HStack {
                Text("无论哪种方案，原图都会先 100% 归档至 Mac 并完成 SHA-256 核对，手机删除均进 30 天「最近删除」。")
                    .font(NestFont.caption)
                    .foregroundStyle(NestColors.textTertiary)
                Spacer()
                Button("完成", action: onClose)
                    .buttonStyle(NestPrimaryButtonStyle(compact: true))
            }
            .padding(.horizontal, 26)
            .padding(.vertical, 14)
        }
        .frame(width: 680, height: 550)
        .nestFloatingGlass(cornerRadius: 16)
    }
}
