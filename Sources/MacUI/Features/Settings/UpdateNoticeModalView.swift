import AppKit
import CloudClient
import DesignTokens
import SwiftUI

/// Strictly Liquid-Glass-Design-Spec 456pt Update & Release Notes Modal (`surfaces.md §2`, `components.md §2/§4`):
/// - `radius.2xl = 22pt` Floating Shell with static top radial glow + `0.75pt` top-lit rim stroke
/// - Top bar: Version Pill (`6×6` glowing dot + `v0.2.0 → vX.Y.Z`) + `28×28` circular glass close button
/// - Single-layer `14pt` `NestInsetCard` release notes with `0.5pt` hairlines — NEVER glass-on-glass
/// - Bottom full-width `44pt / radius.lg (14pt)` Primary Glass CTA
public struct UpdateNoticeModalView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let store: NestCleanAppStore
    let onClose: () -> Void

    @State private var isHovered = false

    public init(store: NestCleanAppStore, onClose: @escaping () -> Void) {
        self.store = store
        self.onClose = onClose
    }

    private var currentVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "0.2.0"
    }

    public var body: some View {
        let shellShape = RoundedRectangle(cornerRadius: NestGlassRadius.xxl, style: .continuous)
        let release = store.latestReleaseInfo
        let hasNewer = store.hasNewerVersionAvailable

        VStack(spacing: 0) {
            // Unified Top Bar
            HStack(spacing: 10) {
                HStack(spacing: 7) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(NestColors.persimmon)
                    Text("NestClean 更新")
                        .font(.system(size: 13.5, weight: .semibold))
                        .tracking(-0.2)
                        .foregroundStyle(NestColors.textPrimary)
                }

                Spacer()

                NestGlassGroup(spacing: 10) {
                    HStack(spacing: 10) {
                        HStack(spacing: 6) {
                            NestStatusGlowDot(hasNewer ? NestColors.cobalt : NestColors.celadon)
                            Text(hasNewer && release != nil
                                 ? "v\(currentVersion) → v\(release!.version)"
                                 : "v\(currentVersion) 最新")
                                .font(.system(size: 11, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(NestColors.textSecondary)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 10)
                        .frame(height: NestControlHeight.sm)
                        .nestLiquidGlassCapsule(darkOverlay: scheme == .dark)

                        Button(action: onClose) {
                            Image(systemName: "xmark")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(NestColors.textSecondary)
                                .frame(width: NestControlHeight.sm, height: NestControlHeight.sm)
                                .nestLiquidGlassCircle(darkOverlay: scheme == .dark, interactive: true)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 18)
            .padding(.bottom, 14)

            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(hasNewer ? "发现新版本 v\(release?.version ?? "")" : "当前已是最新版本")
                        .font(.system(size: 22, weight: .semibold))
                        .tracking(-0.3)
                        .foregroundStyle(NestColors.textPrimary)
                    if let pub = release?.publishedAt, !pub.isEmpty {
                        Text("发布日期：\(String(pub.prefix(10)))")
                            .font(NestFont.caption)
                            .monospacedDigit()
                            .foregroundStyle(NestColors.textTertiary)
                    }
                }

                NestInsetCard(padding: 16) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("版本说明")
                            .font(NestFont.captionMedium)
                            .foregroundStyle(NestColors.textTertiary)
                        NestInsetHairline()
                        Text(release?.notes ?? "当前运行的 NestClean v\(currentVersion) 已是最新构建版本。")
                            .font(.system(size: 12.5))
                            .foregroundStyle(NestColors.textSecondary)
                            .lineSpacing(4)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                if hasNewer, let urlStr = release?.downloadURL, let url = URL(string: urlStr) {
                    Button {
                        NSWorkspace.shared.open(url)
                        onClose()
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: "arrow.down.circle.fill").font(.system(size: 13))
                            Text("下载新版 DMG 安装包")
                                .font(.system(size: 14, weight: .semibold))
                        }
                        .foregroundStyle(scheme == .dark ? Color(red: 0.06, green: 0.06, blue: 0.06) : .white)
                        .frame(maxWidth: .infinity)
                        .frame(height: NestControlHeight.lg)
                        .nestLiquidGlassRoundedRect(
                            cornerRadius: NestGlassRadius.lg,
                            interactive: true,
                            tint: scheme == .dark ? Color.white.opacity(isHovered ? 0.98 : 0.92) : Color(white: 0.12).opacity(0.92)
                        )
                        .scaleEffect(!reduceMotion && isHovered ? 1.01 : 1.0)
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: isHovered)
                    }
                    .buttonStyle(.plain)
                    .onHover { isHovered = $0 }
                } else {
                    Button(action: onClose) {
                        Text("知道了")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(scheme == .dark ? Color(red: 0.06, green: 0.06, blue: 0.06) : .white)
                            .frame(maxWidth: .infinity)
                            .frame(height: NestControlHeight.lg)
                            .nestLiquidGlassRoundedRect(
                                cornerRadius: NestGlassRadius.lg,
                                interactive: true,
                                tint: scheme == .dark ? Color.white.opacity(0.92) : Color(white: 0.12).opacity(0.92)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 22)
        }
        .frame(width: 456)
        .background {
            ZStack {
                shellShape.fill(
                    reduceTransparency
                        ? (scheme == .dark ? Color(white: 0.10) : Color.white)
                        : (scheme == .dark
                            ? Color(red: 0.075, green: 0.080, blue: 0.095).opacity(0.92)
                            : Color(red: 0.975, green: 0.972, blue: 0.960).opacity(0.95))
                )
                if !reduceTransparency {
                    RadialGradient(
                        colors: [
                            (hasNewer ? NestColors.cobalt : NestColors.celadon).opacity(scheme == .dark ? 0.16 : 0.10),
                            .clear,
                        ],
                        center: .top,
                        startRadius: 10,
                        endRadius: 280
                    )
                    .clipShape(shellShape)
                    .allowsHitTesting(false)
                }
            }
        }
        .overlay(
            shellShape.strokeBorder(
                LinearGradient(
                    colors: scheme == .dark
                        ? [Color.white.opacity(0.24), Color.white.opacity(0.08), Color.white.opacity(0.04)]
                        : [Color.black.opacity(0.08), Color.black.opacity(0.10)],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                lineWidth: 0.75
            )
        )
        .shadow(color: .black.opacity(scheme == .dark ? 0.56 : 0.18), radius: 36, y: 16)
    }
}
