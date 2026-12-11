import AppKit
import DesignTokens
import DeviceModels
import SwiftUI

/// Native Liquid-Glass-Design-Spec macOS MenuBarExtra live control hub (100% real telemetry, zero fake buttons!).
public struct MenuBarPopoverView: View {
    @Environment(\.colorScheme) private var scheme
    let store: NestCleanAppStore
    let onOpenMainWindow: () -> Void

    public init(store: NestCleanAppStore, onOpenMainWindow: @escaping () -> Void) {
        self.store = store
        self.onOpenMainWindow = onOpenMainWindow
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header: Connected iPhone identity + live status glow dot
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: NestGlassRadius.sm, style: .continuous)
                        .fill(NestColors.persimmon.opacity(0.14))
                        .frame(width: 34, height: 34)
                    Image(systemName: "iphone.gen3")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(NestColors.persimmon)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(store.overview?.device.name ?? "NestClean")
                        .font(NestFont.rowTitle)
                        .foregroundStyle(NestColors.textPrimary)
                        .lineLimit(1)
                    if let ov = store.overview {
                        Text("\(ov.device.modelName) · iOS \(ov.device.productVersion)")
                            .font(.system(size: 10.5))
                            .foregroundStyle(NestColors.textTertiary)
                    } else {
                        Text("等待 iPhone 接入…")
                            .font(.system(size: 10.5))
                            .foregroundStyle(NestColors.textTertiary)
                    }
                }
                Spacer()
                NestStatusGlowDot(store.overview != nil ? NestColors.celadon : NestColors.amber)
            }

            // Live Storage + Battery Single-Layer Inset Card (`14pt`)
            if let ov = store.overview {
                let total = max(1.0, Double(ov.storage.totalBytes))
                let usedFrac = min(1.0, Double(ov.storage.usedBytes) / total)

                NestInsetCard(padding: 12) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .firstTextBaseline) {
                            Text("剩余 \(ByteFormat.gbString(ov.storage.availableBytes))")
                                .font(.system(size: 14, weight: .semibold).monospacedDigit())
                                .foregroundStyle(NestColors.textPrimary)
                            Spacer()
                            Text("共 \(ByteFormat.gbString(ov.storage.totalBytes))")
                                .font(.system(size: 10.5).monospacedDigit())
                                .foregroundStyle(NestColors.textTertiary)
                        }

                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(NestColors.barTrack.opacity(0.5))
                                Capsule()
                                    .fill(usedFrac > 0.85 ? NestColors.persimmon : NestColors.celadon)
                                    .frame(width: max(6, geo.size.width * CGFloat(usedFrac)))
                            }
                        }
                        .frame(height: 5)
                        .clipShape(Capsule())

                        NestInsetHairline()

                        HStack(spacing: 8) {
                            Image(systemName: ov.battery.isCharging ? "battery.100.bolt" : "battery.100")
                                .font(.system(size: 11))
                                .foregroundStyle(NestColors.celadon)
                            Text("\(ov.battery.levelPercent)%")
                                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                                .foregroundStyle(NestColors.textPrimary)
                            if let health = ov.battery.healthPercent {
                                Text("· 健康 \(health)%")
                                    .font(.system(size: 10.5).monospacedDigit())
                                    .foregroundStyle(NestColors.textSecondary)
                            }
                            if let cycles = ov.battery.cycleCount {
                                Text("· \(cycles) 次")
                                    .font(.system(size: 10.5).monospacedDigit())
                                    .foregroundStyle(NestColors.textTertiary)
                            }
                            Spacer()
                        }
                    }
                }
            }

            // Real 1-Click Actions
            VStack(spacing: 7) {
                Button {
                    onOpenMainWindow()
                } label: {
                    HStack {
                        Image(systemName: "macwindow").font(.system(size: 11))
                        Text("打开 NestClean 主窗口")
                        Spacer()
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(NestPrimaryButtonStyle(compact: false))

                HStack(spacing: 8) {
                    Button {
                        store.router.navigate(to: .cleanup)
                        onOpenMainWindow()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "sparkles").font(.system(size: 10.5))
                            Text("双端清理")
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(NestSubtleGlassButtonStyle(compact: true))

                    Button {
                        store.showHardwareReport = true
                        onOpenMainWindow()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "checkmark.shield").font(.system(size: 10.5))
                            Text("硬件验机")
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                }
            }

            NestInsetHairline()

            HStack {
                SettingsLink {
                    Text("设置…")
                        .font(NestFont.caption)
                        .foregroundStyle(NestColors.textSecondary)
                }
                .buttonStyle(.plain)

                Spacer()

                Button {
                    Task { await store.evaluateConnectionState() }
                } label: {
                    Text("刷新")
                        .font(NestFont.caption)
                        .foregroundStyle(NestColors.textSecondary)
                }
                .buttonStyle(.plain)

                Text("·").foregroundStyle(NestColors.textTertiary)

                Button("退出") {
                    NSApp.terminate(nil)
                }
                .buttonStyle(.plain)
                .font(NestFont.caption)
                .foregroundStyle(NestColors.textTertiary)
            }
        }
        .padding(14)
        .frame(width: 292)
    }
}
