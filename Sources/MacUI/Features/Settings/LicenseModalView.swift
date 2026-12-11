import CloudClient
import DesignTokens
import SwiftUI

/// Strictly Liquid-Glass-Design-Spec 432pt Cloud Server & Pro License Activation Modal (components.md §4/§5/§6).
public struct LicenseModalView: View {
    @Environment(\.colorScheme) private var scheme
    let store: NestCleanAppStore
    let onClose: () -> Void

    @State private var serverURLInput: String
    @State private var licenseKeyInput = ""
    @State private var statusMessage: String?
    @State private var statusIsError = false
    @State private var isBusy = false

    public init(store: NestCleanAppStore, onClose: @escaping () -> Void) {
        self.store = store
        self.onClose = onClose
        self._serverURLInput = State(initialValue: store.cloudServerURL)
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack {
                HStack(spacing: 6) {
                    Circle()
                        .fill(store.isProLicenseActive ? NestColors.celadon : NestColors.amber)
                        .frame(width: 6, height: 6)
                    Text(store.isProLicenseActive ? "NestClean Pro 已激活" : "云端服务与 Pro 授权")
                        .font(NestFont.captionMedium)
                        .foregroundStyle(NestColors.textSecondary)
                }
                .padding(.horizontal, 10)
                .frame(height: NestControlHeight.sm)
                .nestLiquidGlassCapsule()

                Spacer()

                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(NestColors.textSecondary)
                        .frame(width: NestControlHeight.sm, height: NestControlHeight.sm)
                        .nestLiquidGlassCircle(interactive: true)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 22)
            .padding(.top, 18)
            .padding(.bottom, 12)

            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("远程服务端与授权管理")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(NestColors.textPrimary)
                    Text("连接你部署的 nestclean-server 获取 App Store 下架预警、热更新清理攻略与离线 Ed25519 Pro 授权（绝不上传照片或设备隐私）。")
                        .font(NestFont.caption)
                        .foregroundStyle(NestColors.textSecondary)
                        .lineSpacing(3)
                }

                // Remote Server Endpoint Config
                VStack(alignment: .leading, spacing: 6) {
                    Text("远程服务端地址（URL）")
                        .font(NestFont.captionMedium)
                        .foregroundStyle(NestColors.textTertiary)
                    HStack(spacing: 8) {
                        TextField("例如 https://api.yourdomain.com 或 http://127.0.0.1:8787", text: $serverURLInput)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12.5, design: .monospaced))
                            .padding(.horizontal, 12)
                            .frame(height: NestControlHeight.md)
                            .background(NestColors.bentoTileFill(for: scheme), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(NestColors.hairline(for: scheme), lineWidth: 0.75))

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
                        .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                        .disabled(isBusy || serverURLInput.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }

                // Pro License Activation / Active Receipt Card
                if let receipt = store.licenseReceipt {
                    VStack(spacing: 0) {
                        receiptRow("授权码", receipt.payload.licenseKey, mono: true)
                        insetDivider
                        receiptRow("方案档位", receipt.payload.plan == "pro_lifetime" ? "Pro 永久买断" : receipt.payload.plan)
                        insetDivider
                        receiptRow("绑定设备", "\(receipt.payload.activeCount) / \(receipt.payload.maxDevices) 台 Mac")
                        insetDivider
                        receiptRow("离线验签", "Ed25519 公钥校验通过")
                    }
                    .background(NestColors.bentoTileFill(for: scheme), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(NestColors.hairline(for: scheme), lineWidth: 0.5))

                    HStack {
                        Button("解绑此设备") {
                            Task {
                                await store.deactivateProLicense()
                                statusMessage = "已解绑当前设备"
                                statusIsError = false
                            }
                        }
                        .buttonStyle(.plain)
                        .font(NestFont.caption)
                        .underline()
                        .foregroundStyle(NestColors.coral)
                        Spacer()
                        Button("完成", action: onClose)
                            .buttonStyle(NestPrimaryButtonStyle(compact: true))
                    }
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Pro 激活码（NC-XXXX-XXXX-XXXX-XXXX）")
                            .font(NestFont.captionMedium)
                            .foregroundStyle(NestColors.textTertiary)

                        TextField("NC-XXXX-XXXX-XXXX-XXXX", text: $licenseKeyInput)
                            .textFieldStyle(.plain)
                            .font(.system(size: 14.5, weight: .medium, design: .monospaced))
                            .padding(.horizontal, 14)
                            .frame(height: NestControlHeight.lg)
                            .background(NestColors.bentoTileFill(for: scheme), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(NestColors.hairline(for: scheme), lineWidth: 0.75))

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
                                    .font(.system(size: 13.5, weight: .semibold))
                            }
                            .foregroundStyle(NestColors.primaryActionLabel(for: scheme))
                            .frame(maxWidth: .infinity)
                            .frame(height: NestControlHeight.lg)
                            .background(NestColors.primaryActionFill(for: scheme), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .disabled(isBusy || licenseKeyInput.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }

                if let msg = statusMessage {
                    Text(msg)
                        .font(NestFont.caption)
                        .foregroundStyle(statusIsError ? NestColors.coral : NestColors.celadon)
                        .lineLimit(2)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 22)
        }
        .frame(width: 444)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(NestColors.cardFill(for: scheme)))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(NestColors.rimStroke(for: scheme), lineWidth: 0.75))
        .shadow(color: .black.opacity(scheme == .dark ? 0.56 : 0.18), radius: 36, y: 16)
    }

    private var insetDivider: some View {
        Rectangle().fill(NestColors.hairline(for: scheme)).frame(height: 0.5).padding(.horizontal, 12)
    }

    private func receiptRow(_ label: String, _ value: String, mono: Bool = false) -> some View {
        HStack {
            Text(label).font(NestFont.caption).foregroundStyle(NestColors.textTertiary)
            Spacer()
            Text(value)
                .font(mono ? .system(size: 11.5, design: .monospaced) : NestFont.captionMedium)
                .foregroundStyle(NestColors.textPrimary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
    }
}
