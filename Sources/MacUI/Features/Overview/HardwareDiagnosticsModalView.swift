import AppKit
import DesignTokens
import DeviceModels
import SwiftUI

/// Precision 2-column medical-grade Hardware Diagnostics modal sheet (real lockdownd + IOPMPowerSource telemetry).
public struct HardwareDiagnosticsModalView: View {
    @Environment(\.colorScheme) private var scheme
    let store: NestCleanAppStore
    let onClose: () -> Void

    public init(store: NestCleanAppStore, onClose: @escaping () -> Void) {
        self.store = store
        self.onClose = onClose
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("硬件检测")
                        .font(NestFont.pageTitle)
                        .foregroundStyle(NestColors.textPrimary)
                    if let ov = store.overview {
                        Text("\(ov.device.modelName) · iOS \(ov.device.productVersion) (\(ov.device.buildVersion))")
                            .font(NestFont.caption)
                            .foregroundStyle(NestColors.textTertiary)
                    }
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
            .padding(.top, 22)
            .padding(.bottom, 16)

            NestHairlineDivider()

            if let ov = store.overview {
                // Left Column: Device Storage & Core Battery Summary
                HStack(alignment: .top, spacing: 36) {
                    VStack(alignment: .leading, spacing: 20) {
                        sectionBlock("设备与接口") {
                            specRow("机型型号", "\(ov.device.modelName) (\(ov.device.productType))")
                            if let hw = ov.device.hardwareModel, !hw.isEmpty {
                                specRow("硬件代号", hw)
                            }
                            if let sn = ov.device.serialNumber, !sn.isEmpty {
                                specRow("序列号", sn, mono: true)
                            }
                            specRow("系统版本", "iOS \(ov.device.productVersion) (\(ov.device.buildVersion))")
                            specRow("配对状态", ov.device.paired ? "已信任此电脑" : "未信任", tint: ov.device.paired ? NestColors.celadon : NestColors.amber)
                            if let cable = store.usbCable {
                                specRow("当前传输速率", cable.speedLabel)
                            }
                            let usbCap = (ov.device.supportsUSB3 ?? false) ? "USB 3 (最高 10 Gb/s)" : "USB 2.0 (硬件上限 480 Mb/s)"
                            specRow("机身接口上限", usbCap)
                        }

                        sectionBlock("存储与媒体") {
                            specRow("总容量", ByteFormat.gbString(ov.storage.totalBytes))
                            specRow("已用空间", ByteFormat.gbString(ov.storage.usedBytes))
                            specRow("可用空间", ByteFormat.gbString(ov.storage.availableBytes), tint: NestColors.celadon)
                            specRow("已安装应用", "\(store.apps.count) 个（\(ByteFormat.gbString(store.apps.reduce(0) { $0 + $1.totalDiskBytes }))）")
                            if let idx = store.deviceMediaIndex {
                                specRow("本机相机胶卷", "\(idx.photoCount) 照片 · \(idx.videoCount) 视频")
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    // Right Column: Quick Battery Snapshot + Local Connection Service
                    VStack(alignment: .leading, spacing: 20) {
                        sectionBlock("电池速览") {
                            specRow("当前电量", "\(ov.battery.levelPercent)%", tint: NestColors.celadon)
                            if let health = ov.battery.healthPercent {
                                specRow("最大容量", "\(health)%", tint: health >= 80 ? NestColors.celadon : NestColors.amber)
                            }
                            if let cycles = ov.battery.cycleCount {
                                specRow("循环次数", "\(cycles) 次")
                            }
                            if let nominal = ov.battery.nominalCapacityMah, let design = ov.battery.designCapacityMah {
                                specRow("实际 / 设计容量", "\(nominal) / \(design) mAh")
                            }
                            Button("打开电池深度档案（功率 · 温度 · 生涯记录）›") {
                                onClose()
                                store.showBatteryHealthModal = true
                            }
                            .buttonStyle(.plain)
                            .font(NestFont.captionMedium)
                            .foregroundStyle(NestColors.persimmon)
                            .padding(.top, 2)
                        }

                        sectionBlock("连接与诊断") {
                            if let ping = store.daemonPing {
                                specRow("本地连接服务", "v\(ping.version) · PID \(ping.pid)")
                            }
                            specRow("读取来源", "本机 USB 直连只读检测")
                            if !(ov.device.supportsUSB3 ?? false) {
                                Text("提示：\(ov.device.modelName) 机身接口硬件上限为 480 Mb/s，更换 USB 3 线缆不会提升传输速度。")
                                    .font(NestFont.caption)
                                    .foregroundStyle(NestColors.textTertiary)
                                    .lineSpacing(3)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .padding(.top, 4)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 26)
                .padding(.vertical, 20)
            }

            NestHairlineDivider()

            HStack {
                Text("所有硬件参数均在本机离线读取，不上传云端。")
                    .font(NestFont.caption)
                    .foregroundStyle(NestColors.textTertiary)
                Spacer()
                Button("拷贝文本") {
                    copyReportToPasteboard()
                }
                .buttonStyle(NestSubtleGlassButtonStyle(compact: true))

                Button("完成", action: onClose)
                    .buttonStyle(NestPrimaryButtonStyle(compact: true))
            }
            .padding(.horizontal, 26)
            .padding(.vertical, 14)
        }
        .frame(width: 680)
        .nestFloatingGlass(cornerRadius: 16)
    }

    private func sectionBlock<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(title)
                .font(NestFont.captionMedium)
                .foregroundStyle(NestColors.textTertiary)
            content()
        }
    }

    private func specRow(_ label: String, _ value: String, tint: Color? = nil, mono: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label)
                .font(NestFont.body)
                .foregroundStyle(NestColors.textSecondary)
            Spacer(minLength: 12)
            Text(value)
                .font(mono ? NestFont.mono : NestFont.bodyMedium.monospacedDigit())
                .foregroundStyle(tint ?? NestColors.textPrimary)
                .lineLimit(1)
        }
    }

    private func copyReportToPasteboard() {
        guard let ov = store.overview else { return }
        var lines: [String] = [
            "NestClean 硬件检测报告",
            "设备：\(ov.device.name)（\(ov.device.modelName) / \(ov.device.productType)）",
            "系统：iOS \(ov.device.productVersion) (\(ov.device.buildVersion))",
            "存储：可用 \(ByteFormat.gbString(ov.storage.availableBytes)) / 总容量 \(ByteFormat.gbString(ov.storage.totalBytes))",
            "电池：电量 \(ov.battery.levelPercent)%"
        ]
        if let h = ov.battery.healthPercent { lines.append("最大容量：\(h)%") }
        if let c = ov.battery.cycleCount { lines.append("循环次数：\(c) 次") }
        if let d = ov.battery.designCapacityMah, let n = ov.battery.nominalCapacityMah {
            lines.append("电池容量：\(n) / \(d) mAh")
        }
        if let cable = store.usbCable { lines.append("当前速率：\(cable.speedLabel)") }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(lines.joined(separator: "\n"), forType: .string)
        store.showToast(.success, "硬件检测报告已拷贝到剪贴板")
    }
}
