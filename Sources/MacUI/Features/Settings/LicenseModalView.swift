import CloudClient
import DesignTokens
import SwiftUI

/// Strictly Liquid-Glass-Design-Spec 432pt Cloud Server & Pro License Floating Modal:
/// - `radius.2xl = 22pt` Floating Shell with subtle top radial luminance glow + `0.75pt` top-lit rim stroke (`components.md §8`)
/// - Top bar: Status Pill (`6×6` glowing dot + `28pt`) + `28×28` circular glass close button grouped in `NestGlassGroup(spacing: 10)` (`components.md §2`)
/// - Single-layer `NestInsetCard` (`radius.lg = 14pt`, `0.5pt` hairlines inset `10pt`) — NEVER glass-on-glass (`components.md §4`)
/// - `44pt / radius.md (12pt)` monospaced Code Input Field with `1pt white 0.38` focus ring (`components.md §6`)
/// - `44pt / radius.lg (14pt)` Primary Glass CTA with soft glow + `GlassEffectContainer(spacing: 10)` (`components.md §1`)
public struct LicenseModalView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let store: NestCleanAppStore
    let onClose: () -> Void

    private enum FocusField { case serverURL, licenseKey }
    @FocusState private var focusedField: FocusField?

    @State private var serverURLInput: String
    @State private var licenseKeyInput = ""
    @State private var statusMessage: String?
    @State private var statusIsError = false
    @State private var isBusy = false
    @State private var isPrimaryHovered = false

    public init(store: NestCleanAppStore, onClose: @escaping () -> Void) {
        self.store = store
        self.onClose = onClose
        self._serverURLInput = State(initialValue: store.cloudServerURL)
    }

    public var body: some View {
        let shellShape = RoundedRectangle(cornerRadius: NestGlassRadius.xxl, style: .continuous)

        VStack(spacing: 0) {
            // Top bar: Brand + Grouped Status Pill & Circular Glass Close (`components.md §2 / §8`)
            HStack(spacing: 10) {
                HStack(spacing: 7) {
                    Image(systemName: "cloud")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(NestColors.cobalt)
                    Text("NestClean Cloud")
                        .font(.system(size: 13.5, weight: .semibold))
                        .tracking(-0.2)
                        .foregroundStyle(NestColors.textPrimary)
                }

                Spacer()

                NestGlassGroup(spacing: 10) {
                    HStack(spacing: 10) {
                        HStack(spacing: 6) {
                            NestStatusGlowDot(store.isProLicenseActive ? NestColors.celadon : NestColors.amber)
                            Text(store.isProLicenseActive ? "Pro 已激活" : "未激活")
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
                    Text("远程服务端与授权管理")
                        .font(.system(size: 20, weight: .semibold))
                        .tracking(-0.25)
                        .foregroundStyle(NestColors.textPrimary)
                    Text("连接你部署的 nestclean-server 获取 App Store 下架预警、热更新清理攻略与离线 Ed25519 Pro 授权（绝不上传照片或设备隐私）。")
                        .font(.system(size: 12))
                        .foregroundStyle(NestColors.textSecondary)
                        .lineSpacing(2.5)
                        .fixedSize(horizontal: false, vertical: true)
                }

                // Single-layer Inset Card for Remote Server URL (`components.md §4`)
                NestInsetCard(padding: 14) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("远程服务端地址（URL）")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(NestColors.textTertiary)
                        HStack(spacing: 8) {
                            TextField("例如 https://api.yourdomain.com", text: $serverURLInput)
                                .textFieldStyle(.plain)
                                .focused($focusedField, equals: .serverURL)
                                .font(.system(size: 12.5, design: .monospaced))
                                .foregroundStyle(NestColors.textPrimary)
                                .padding(.horizontal, 12)
                                .frame(height: NestControlHeight.md)
                                .background(
                                    RoundedRectangle(cornerRadius: NestGlassRadius.sm, style: .continuous)
                                        .fill(scheme == .dark ? Color.black.opacity(0.36) : Color.black.opacity(0.04))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: NestGlassRadius.sm, style: .continuous)
                                        .strokeBorder(
                                            focusedField == .serverURL
                                                ? (scheme == .dark ? Color.white.opacity(0.38) : NestColors.persimmon.opacity(0.65))
                                                : NestColors.hairline(for: scheme),
                                            lineWidth: focusedField == .serverURL ? 1.0 : 0.5
                                        )
                                )

                            Button("连通测试") {
                                store.cloudServerURL = serverURLInput.trimmingCharacters(in: .whitespacesAndNewlines)
                                isBusy = true
                                statusMessage = nil
                                Task {
                                    let res = await store.testCloudServerConnection()
                                    isBusy = false
                                    switch res {
                                    case .success(let h):
                                        statusIsError = false
                                        statusMessage = "连接成功（\(h.service)），正在拉取云端攻略…"
                                        await store.enrichAppsFromCloudServer(force: true)
                                    case .failure(let err):
                                        statusIsError = true
                                        statusMessage = err.localizedDescription
                                    }
                                }
                            }
                            .buttonStyle(NestSubtleGlassButtonStyle(compact: false))
                            .disabled(isBusy || serverURLInput.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                    }
                }

                // Active Receipt OR Code Activation Input (`components.md §4 / §6 / §1`)
                if let receipt = store.licenseReceipt {
                    NestInsetCard(padding: 0) {
                        VStack(spacing: 0) {
                            receiptRow("授权码", receipt.payload.licenseKey, mono: true)
                            NestInsetHairline()
                            receiptRow("方案档位", receipt.payload.plan == "pro_lifetime" ? "Pro 永久买断" : receipt.payload.plan)
                            NestInsetHairline()
                            receiptRow("绑定设备", "\(receipt.payload.activeCount) / \(receipt.payload.maxDevices) 台 Mac")
                            NestInsetHairline()
                            receiptRow("离线验签", "Ed25519 公钥校验通过")
                            NestInsetHairline()
                            // Underlined Footer Strip (`components.md §5`)
                            HStack {
                                Button("解绑此设备") {
                                    Task {
                                        await store.deactivateProLicense()
                                        statusMessage = "已解绑当前设备"
                                        statusIsError = false
                                    }
                                }
                                .buttonStyle(.plain)
                                .font(.system(size: 11.5, weight: .medium))
                                .underline()
                                .foregroundStyle(NestColors.coral)
                                Spacer()
                                Text("断网亦可离线验证")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(NestColors.celadon)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                        }
                    }

                    Button(action: onClose) {
                        Text("完成")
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
                } else {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Pro 激活码（NC-XXXX-XXXX-XXXX-XXXX）")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(NestColors.textTertiary)

                        TextField("NC-XXXX-XXXX-XXXX-XXXX", text: $licenseKeyInput)
                            .textFieldStyle(.plain)
                            .focused($focusedField, equals: .licenseKey)
                            .font(.system(size: 14.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(NestColors.textPrimary)
                            .padding(.horizontal, 14)
                            .frame(height: NestControlHeight.lg)
                            .background(
                                RoundedRectangle(cornerRadius: NestGlassRadius.md, style: .continuous)
                                    .fill(scheme == .dark ? Color.black.opacity(0.36) : Color.black.opacity(0.04))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: NestGlassRadius.md, style: .continuous)
                                    .strokeBorder(
                                        focusedField == .licenseKey
                                            ? (scheme == .dark ? Color.white.opacity(0.38) : NestColors.persimmon.opacity(0.65))
                                            : NestColors.hairline(for: scheme),
                                        lineWidth: focusedField == .licenseKey ? 1.0 : 0.5
                                    )
                            )

                        let canActivate = !isBusy && !licenseKeyInput.trimmingCharacters(in: .whitespaces).isEmpty
                        Button {
                            store.cloudServerURL = serverURLInput.trimmingCharacters(in: .whitespacesAndNewlines)
                            isBusy = true
                            statusMessage = nil
                            Task {
                                do {
                                    _ = try await store.activateProLicense(key: licenseKeyInput)
                                    statusIsError = false
                                    statusMessage = "激活成功，凭证已落盘支持离线验证"
                                } catch {
                                    statusIsError = true
                                    statusMessage = error.localizedDescription
                                }
                                isBusy = false
                            }
                        } label: {
                            HStack(spacing: 8) {
                                if isBusy { ProgressView().controlSize(.small) }
                                Text(isBusy ? "正在激活验证…" : "激活 NestClean Pro")
                                    .font(.system(size: 14, weight: .semibold))
                            }
                            .foregroundStyle(
                                canActivate
                                    ? (scheme == .dark ? Color(red: 0.06, green: 0.06, blue: 0.06) : Color.white)
                                    : NestColors.textTertiary
                            )
                            .frame(maxWidth: .infinity)
                            .frame(height: NestControlHeight.lg)
                            .nestLiquidGlassRoundedRect(
                                cornerRadius: NestGlassRadius.lg,
                                interactive: canActivate,
                                tint: canActivate
                                    ? (scheme == .dark ? Color.white.opacity(isPrimaryHovered ? 0.98 : 0.92) : Color(white: 0.12).opacity(0.92))
                                    : (scheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.08))
                            )
                            .shadow(
                                color: (scheme == .dark && canActivate) ? Color.white.opacity(isPrimaryHovered ? 0.24 : 0.14) : .clear,
                                radius: 16,
                                y: 4
                            )
                            .scaleEffect(!reduceMotion && isPrimaryHovered && canActivate ? 1.01 : 1.0)
                            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: isPrimaryHovered)
                        }
                        .buttonStyle(.plain)
                        .disabled(!canActivate)
                        .onHover { isPrimaryHovered = $0 }
                    }
                }

                if let msg = statusMessage {
                    Text(msg)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(statusIsError ? NestColors.coral : NestColors.celadon)
                        .lineLimit(2)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 22)
        }
        .frame(width: 432)
        .background {
            ZStack {
                shellShape.fill(
                    reduceTransparency
                        ? (scheme == .dark ? Color(white: 0.10) : Color.white)
                        : (scheme == .dark
                            ? Color(red: 0.075, green: 0.080, blue: 0.095).opacity(0.90)
                            : Color(red: 0.975, green: 0.972, blue: 0.960).opacity(0.94))
                )
                if !reduceTransparency {
                    // Subtle static top-center radial aurora luminance (`components.md §8`: 0.0% idle CPU!)
                    RadialGradient(
                        colors: [
                            (store.isProLicenseActive ? NestColors.celadon : NestColors.cobalt).opacity(scheme == .dark ? 0.16 : 0.10),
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

    private func receiptRow(_ label: String, _ value: String, mono: Bool = false) -> some View {
        HStack {
            Text(label).font(.system(size: 11.5)).foregroundStyle(NestColors.textTertiary)
            Spacer()
            Text(value)
                .font(mono ? .system(size: 11.5, design: .monospaced) : .system(size: 12, weight: .medium))
                .foregroundStyle(NestColors.textPrimary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9.5)
    }
}
