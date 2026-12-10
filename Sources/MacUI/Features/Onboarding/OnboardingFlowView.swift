import DesignTokens
import DeviceModels
import SwiftUI

/// Stage 0 Connection Canvas featuring the frosted waiting iPhone silhouette (`LiveiPhoneDeviceView`)
/// for seamless visual continuity from waiting -> connected. Zero idle animations (0.0% CPU).
public struct OnboardingFlowView: View {
    let store: NestCleanAppStore

    public init(store: NestCleanAppStore) {
        self.store = store
    }

    public var body: some View {
        VStack(spacing: 0) {
            Spacer()

            HStack(alignment: .center, spacing: 48) {
                // Left connection guidance & CTA
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(handshakeHeadline)
                            .font(.system(size: 28, weight: .semibold))
                            .foregroundStyle(NestColors.textPrimary)
                        Text(handshakeGuidance)
                            .font(NestFont.body)
                            .foregroundStyle(NestColors.textSecondary)
                            .lineSpacing(4)
                            .frame(maxWidth: 380, alignment: .leading)
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        stepRow(index: 1, label: "通过 USB-C / Lightning 线连接 iPhone", done: step1Done)
                        stepRow(index: 2, label: "解锁手机屏幕", done: step2Done)
                        stepRow(index: 3, label: "在弹窗中轻点「信任此电脑」", done: step3Done)
                    }
                    .padding(.top, 4)

                    HStack(spacing: 12) {
                        Button("清理 Mac 本机") {
                            store.showStandaloneMacCleaner = true
                        }
                        .buttonStyle(NestHeroPillButtonStyle())

                        Button("进入体验模式") {
                            Task { await store.enterSandboxPreview() }
                        }
                        .buttonStyle(NestSubtleGlassButtonStyle())

                        Button("重新检测") {
                            Task { await store.evaluateConnectionState() }
                        }
                        .buttonStyle(NestSubtleGlassButtonStyle())
                    }
                    .padding(.top, 6)

                    if !store.rememberedDevices.isEmpty {
                        HStack(spacing: 8) {
                            Text("已记住")
                                .font(NestFont.caption)
                                .foregroundStyle(NestColors.textTertiary)
                            ForEach(store.rememberedDevices.prefix(2)) { dev in
                                Text("\(dev.name)（腾出 \(ByteFormat.gbString(dev.totalReclaimedBytes))）")
                                    .font(NestFont.captionMedium)
                                    .foregroundStyle(NestColors.textSecondary)
                            }
                        }
                    }
                }

                // Right waiting physical iPhone silhouette
                LiveiPhoneDeviceView(overview: nil, isWaitingMode: true)
            }
            .padding(.horizontal, 48)

            Spacer()

            VStack(spacing: 0) {
                NestHairlineDivider()
                HStack(spacing: 32) {
                    pledgeItem(symbol: "lock", text: "全程本机离线，原图不上传云端")
                    pledgeItem(symbol: "checkmark.shield", text: "先存到 Mac，核对完整后再删除")
                    pledgeItem(symbol: "arrow.uturn.backward", text: "删除移入 30 天「最近删除」")
                }
                .padding(.vertical, 15)
            }
            .padding(.horizontal, 40)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var step1Done: Bool {
        store.handshakePhase == .detectedLocked || store.handshakePhase == .detectedUntrusted || store.handshakePhase == .ready
    }

    private var step2Done: Bool {
        store.handshakePhase == .detectedUntrusted || store.handshakePhase == .ready
    }

    private var step3Done: Bool {
        store.handshakePhase == .ready
    }

    private func stepRow(index: Int, label: String, done: Bool) -> some View {
        HStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(done ? NestColors.forest : Color.white.opacity(0.10))
                    .frame(width: 20, height: 20)
                if done {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white)
                } else {
                    Text("\(index)")
                        .font(NestFont.captionMedium)
                        .foregroundStyle(NestColors.textSecondary)
                }
            }
            Text(label)
                .font(NestFont.body)
                .foregroundStyle(done ? NestColors.textPrimary : NestColors.textSecondary)
        }
    }

    private func pledgeItem(symbol: String, text: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 12))
                .foregroundStyle(NestColors.textTertiary)
            Text(text)
                .font(NestFont.caption)
                .foregroundStyle(NestColors.textTertiary)
        }
    }

    private var handshakeHeadline: String {
        switch store.handshakePhase {
        case .detectedLocked: return "请先解锁 iPhone"
        case .detectedUntrusted: return "请在手机上轻点「信任」"
        case .ready: return "已连接"
        default: return "连接 iPhone 开始清理"
        }
    }

    private var handshakeGuidance: String {
        switch store.handshakePhase {
        case .detectedLocked:
            return "已检测到设备，解锁屏幕后即可读取空间与照片信息。"
        case .detectedUntrusted:
            return "请在手机弹窗中选择「信任此电脑」并输入锁屏密码，识别后自动进入。"
        default:
            return "插上数据线即可自动识别你的 iPhone；手边没线也可以先进入体验模式预览。"
        }
    }
}
