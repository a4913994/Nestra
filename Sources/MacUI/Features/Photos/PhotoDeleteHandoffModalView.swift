import AppKit
import DesignTokens
import NativeBridges
import SwiftUI

/// Strictly Spec-Compliant 432pt Floating Modal (Liquid-Glass-Design-Spec + Apple Design + Emil Design Eng):
/// - Single-layer inset card with 0.5pt hairline dividers (zero nested borders, zero wall-of-text clutter)
/// - Two clean stages: Primary "连接本机照片库" stage ↔ Secondary "手机快捷指令接力" substage
/// - Underlined footer strip (Section 5 of components.md) for secondary actions
/// - 0ms tactile press feedback (`scale(0.97)`), critically damped spring (`dampingFraction: 1.0`), `reduceMotion`-safe
public struct PhotoDeleteHandoffModalView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let store: NestCleanAppStore
    let onClose: () -> Void

    private enum ModalStage {
        case photoLibraryConnect
        case shortcutsSubstage
    }

    @State private var stage: ModalStage = .photoLibraryConnect
    @State private var authState: MacPhotoAuthState = MacPhotoLibraryBridge.authorizationState()
    @State private var isConnecting = false

    public init(store: NestCleanAppStore, onClose: @escaping () -> Void) {
        self.store = store
        self.onClose = onClose
    }

    private var isAuthorized: Bool {
        authState == .authorized || authState == .limited
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Top bar: 28×28 circular Liquid Glass close / back controls (components.md §1)
            HStack {
                if stage == .shortcutsSubstage {
                    Button {
                        withAnimation(reduceMotion ? nil : .spring(response: 0.30, dampingFraction: 1.0)) {
                            stage = .photoLibraryConnect
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "chevron.left").font(.system(size: 10.5, weight: .semibold))
                            Text("返回")
                        }
                        .font(NestFont.captionMedium)
                        .foregroundStyle(NestColors.textSecondary)
                        .padding(.horizontal, 10)
                        .frame(height: NestControlHeight.sm)
                        .nestLiquidGlassCapsule(interactive: true)
                    }
                    .buttonStyle(NestTactilePressStyle())
                } else if isAuthorized {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(NestColors.celadon)
                            .frame(width: 6, height: 6)
                        Text("已连接本机照片库")
                            .font(NestFont.captionMedium)
                            .foregroundStyle(NestColors.textSecondary)
                    }
                    .padding(.horizontal, 10)
                    .frame(height: NestControlHeight.sm)
                    .nestLiquidGlassCapsule()
                }

                Spacer()

                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(NestColors.textSecondary)
                        .frame(width: NestControlHeight.sm, height: NestControlHeight.sm)
                        .nestLiquidGlassCircle(interactive: true)
                }
                .buttonStyle(NestTactilePressStyle())
            }
            .padding(.horizontal, 22)
            .padding(.top, 18)
            .padding(.bottom, 10)

            ZStack {
                if stage == .photoLibraryConnect {
                    primaryPhotoLibraryStage
                        .transition(.opacity.combined(with: .scale(scale: 0.98)))
                } else {
                    shortcutsSubstageView
                        .transition(.opacity.combined(with: .scale(scale: 0.98)))
                }
            }
            .animation(reduceMotion ? nil : .spring(response: 0.30, dampingFraction: 1.0), value: stage)
        }
        .frame(width: 432)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(NestColors.cardFill(for: scheme))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(NestColors.rimStroke(for: scheme), lineWidth: 0.75)
        )
        .shadow(color: .black.opacity(scheme == .dark ? 0.56 : 0.18), radius: 36, y: 16)
        .onAppear {
            authState = MacPhotoLibraryBridge.authorizationState()
            if store.preferredDeleteChannel == .iosShortcuts && store.lastCompanionDeleteBatch != nil && !isAuthorized {
                stage = .shortcutsSubstage
            }
        }
    }

    // MARK: - Stage 1: Clean 432pt Apple-Native Photo Library Connection Card

    private var primaryPhotoLibraryStage: some View {
        VStack(spacing: 18) {
            // Subtle luminous hero emblem (concentric 14pt continuous radius)
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: isAuthorized
                                ? [NestColors.celadon.opacity(0.22), NestColors.cobalt.opacity(0.14)]
                                : [NestColors.cobalt.opacity(0.20), NestColors.persimmon.opacity(0.14)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 58, height: 58)
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(NestColors.hairline(for: scheme), lineWidth: 0.5)
                    )
                Image(systemName: isAuthorized ? "photo.badge.checkmark" : "photo.on.rectangle.angled")
                    .font(.system(size: 24, weight: .regular))
                    .foregroundStyle(isAuthorized ? NestColors.celadon : NestColors.textPrimary)
            }
            .padding(.top, 4)

            VStack(spacing: 6) {
                Text(isAuthorized ? "本机照片库已就绪" : "连接本机「照片」图库")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(NestColors.textPrimary)
                Text(isAuthorized
                     ? "已接入完整 iCloud 照片库，支持极速缩略图、真实多年时间轴与安全移入「最近删除」。"
                     : "加载你 iPhone 全部历史照片与云端优化原片，并在核对后同步移入「最近删除」。")
                    .font(NestFont.caption)
                    .foregroundStyle(NestColors.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
                    .padding(.horizontal, 12)
            }

            // Single-layer inset benefits card with 0.5pt hairline dividers (components.md §4)
            VStack(spacing: 0) {
                benefitRow(
                    symbol: "icloud",
                    tint: NestColors.cobalt,
                    title: "完整图库与真实时间轴",
                    detail: "同步读取手机与 iCloud 中的全部历史照片与 4K 视频"
                )
                insetHairline
                benefitRow(
                    symbol: "trash.slash",
                    tint: NestColors.celadon,
                    title: "安全移入 30 天「最近删除」",
                    detail: "遵循苹果官方接口，30 天内随时可恢复、不破坏相册库"
                )
                insetHairline
                benefitRow(
                    symbol: "lock.shield",
                    tint: NestColors.persimmon,
                    title: "100% 本机离线处理",
                    detail: "仅在你的 Mac 本地读取与校验，绝不上传任何照片"
                )
            }
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(NestColors.bentoTileFill(for: scheme))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(NestColors.hairline(for: scheme), lineWidth: 0.5)
            )

            // Primary 44pt Action CTA (components.md §1) + 0ms tactile press feedback
            VStack(spacing: 12) {
                if isAuthorized {
                    Button {
                        store.preferredDeleteChannel = .macPhotoKit
                        store.photoLibrarySource = .fullICloudLibrary
                        isConnecting = true
                        Task {
                            await store.refreshPhotoKitMetadataIndex()
                            isConnecting = false
                            onClose()
                        }
                    } label: {
                        HStack(spacing: 8) {
                            if isConnecting {
                                ProgressView().controlSize(.small)
                            }
                            Text(isConnecting ? "正在同步图库…" : "使用本机照片库（\(store.fullPhotoLibraryItems.count) 项）")
                                .font(.system(size: 13.5, weight: .semibold))
                                .monospacedDigit()
                        }
                        .foregroundStyle(NestColors.primaryActionLabel(for: scheme))
                        .frame(maxWidth: .infinity)
                        .frame(height: NestControlHeight.lg)
                        .background(NestColors.primaryActionFill(for: scheme), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(NestTactilePressStyle())
                    .disabled(isConnecting)
                } else if authState == .denied {
                    VStack(spacing: 8) {
                        Button {
                            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Photos") {
                                NSWorkspace.shared.open(url)
                            }
                        } label: {
                            Text("打开系统设置开启「照片」权限")
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(NestColors.primaryActionLabel(for: scheme))
                                .frame(maxWidth: .infinity)
                                .frame(height: NestControlHeight.lg)
                                .background(NestColors.primaryActionFill(for: scheme), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(NestTactilePressStyle())

                        Button("我已开启，重新检测") {
                            authState = MacPhotoLibraryBridge.authorizationState()
                            Task {
                                await store.runPhotoDeletionPreflight()
                                authState = MacPhotoLibraryBridge.authorizationState()
                                if isAuthorized {
                                    await store.refreshPhotoKitMetadataIndex()
                                    onClose()
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .font(NestFont.captionMedium)
                        .foregroundStyle(NestColors.textSecondary)
                        .padding(.top, 2)
                    }
                } else {
                    Button {
                        store.preferredDeleteChannel = .macPhotoKit
                        isConnecting = true
                        Task {
                            await store.requestMacPhotoLibraryAccessForDeletion()
                            authState = MacPhotoLibraryBridge.authorizationState()
                            isConnecting = false
                            if isAuthorized {
                                onClose()
                            }
                        }
                    } label: {
                        HStack(spacing: 8) {
                            if isConnecting {
                                ProgressView().controlSize(.small)
                            }
                            Text(isConnecting ? "正在连接并加载照片库…" : "连接本机照片库")
                                .font(.system(size: 13.5, weight: .semibold))
                        }
                        .foregroundStyle(NestColors.primaryActionLabel(for: scheme))
                        .frame(maxWidth: .infinity)
                        .frame(height: NestControlHeight.lg)
                        .background(NestColors.primaryActionFill(for: scheme), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(NestTactilePressStyle())
                    .disabled(isConnecting)
                }

                // Underlined secondary footer strip (components.md §5 — zero competing pill buttons!)
                HStack {
                    Button("Mac 未开 iCloud？用手机快捷指令") {
                        withAnimation(reduceMotion ? nil : .spring(response: 0.30, dampingFraction: 1.0)) {
                            stage = .shortcutsSubstage
                        }
                    }
                    .buttonStyle(.plain)
                    .font(NestFont.caption)
                    .underline()
                    .foregroundStyle(NestColors.textSecondary)

                    Spacer()

                    Button("稍后再说", action: onClose)
                        .buttonStyle(.plain)
                        .font(NestFont.caption)
                        .underline()
                        .foregroundStyle(NestColors.textTertiary)
                }
                .padding(.horizontal, 4)
            }
        }
        .padding(.horizontal, 26)
        .padding(.bottom, 22)
    }

    // MARK: - Stage 2: Clean Secondary Substage for iPhone Shortcuts (Scheme 2)

    private var shortcutsSubstageView: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("手机快捷指令接力")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(NestColors.textPrimary)
                Text("适合未在 Mac 开启 iCloud 照片的场景：删除时自动复制待删文件名到通用剪贴板，在 iPhone 上点一下即可整批移入「最近删除」。")
                    .font(NestFont.caption)
                    .foregroundStyle(NestColors.textSecondary)
                    .lineSpacing(3)
            }

            // Single-layer inset steps card with 0.5pt dividers
            VStack(alignment: .leading, spacing: 0) {
                stepRow("1", "在 iPhone「快捷指令」新建「NestClean 清理」")
                insetHairline
                stepRow("2", "添加「获取剪贴板」→「拆分文本（按每一行）」")
                insetHairline
                stepRow("3", "添加「重复每一项」→「查找照片（名称匹配）」")
                insetHairline
                stepRow("4", "在循环末尾添加「删除照片」保存即可永久复用")
            }
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(NestColors.bentoTileFill(for: scheme))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(NestColors.hairline(for: scheme), lineWidth: 0.5)
            )

            if let batch = store.lastCompanionDeleteBatch {
                HStack(spacing: 8) {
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
                    Spacer()
                }
            }

            Button {
                store.preferredDeleteChannel = .iosShortcuts
                store.showToast(.success, "已设为默认：删除时自动复制清单到通用剪贴板")
                onClose()
            } label: {
                Text(store.preferredDeleteChannel == .iosShortcuts ? "当前已选用快捷指令方案" : "设为默认删除方式")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(NestColors.primaryActionLabel(for: scheme))
                    .frame(maxWidth: .infinity)
                    .frame(height: NestControlHeight.lg)
                    .background(NestColors.primaryActionFill(for: scheme), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(NestTactilePressStyle())
        }
        .padding(.horizontal, 26)
        .padding(.bottom, 22)
    }

    // MARK: - Helpers

    private var insetHairline: some View {
        Rectangle()
            .fill(NestColors.hairline(for: scheme))
            .frame(height: 0.5)
            .padding(.horizontal, 14)
    }

    private func benefitRow(symbol: String, tint: Color, title: String, detail: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: 28, height: 28)
                .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(NestFont.bodyMedium)
                    .foregroundStyle(NestColors.textPrimary)
                Text(detail)
                    .font(NestFont.caption)
                    .foregroundStyle(NestColors.textTertiary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }

    private func stepRow(_ num: String, _ text: String) -> some View {
        HStack(spacing: 10) {
            Text(num)
                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                .foregroundStyle(NestColors.persimmon)
                .frame(width: 20, height: 20)
                .background(NestColors.persimmon.opacity(0.14), in: Circle())
            Text(text)
                .font(NestFont.caption)
                .foregroundStyle(NestColors.textPrimary)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}

/// Instant 0ms tactile press scale (Apple Design §1 + Emil Design Eng: scale(0.97) on press, reduceMotion-safe).
private struct NestTactilePressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1.0)
            .opacity(configuration.isPressed ? 0.90 : 1.0)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.10), value: configuration.isPressed)
    }
}
