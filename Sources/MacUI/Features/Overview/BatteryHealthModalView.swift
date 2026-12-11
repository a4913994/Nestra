import AppKit
import DesignTokens
import DeviceModels
import SwiftUI

/// Dedicated Deep Battery & Power Telemetry Modal (completely distinct from HardwareDiagnosticsModalView).
/// Surfaces real hidden IOPMPowerSource / BatteryData / LifetimeData metrics invisible in iOS Settings:
/// - Rated cycle life progress (e.g. 982 / 1000 for iPhone 15+) & lost mAh breakdown
/// - Real-time electrical meter (net watts V×I, voltage, instant amperage, PD adapter handshake, ETA to full)
/// - Cell thermal safety bar (10°C – 45°C) + Lifetime extreme temperatures & operating hours
/// - Automatic long-term battery health history chart
public struct BatteryHealthModalView: View {
    @Environment(\.colorScheme) private var scheme
    let store: NestCleanAppStore
    let onOpenHardware: () -> Void
    let onClose: () -> Void

    public init(store: NestCleanAppStore, onOpenHardware: @escaping () -> Void, onClose: @escaping () -> Void) {
        self.store = store
        self.onOpenHardware = onOpenHardware
        self.onClose = onClose
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("电池与电芯档案")
                        .font(NestFont.pageTitle)
                        .foregroundStyle(NestColors.textPrimary)
                    if let ov = store.overview {
                        Text("\(ov.device.modelName) · 实时电学参数与电芯生涯记录")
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
            .padding(.top, 20)
            .padding(.bottom, 14)

            NestHairlineDivider()

            if let ov = store.overview {
                let bat = ov.battery
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        // 1. Hero 3-metric band: Live Charge · Real Capacity · Cycle Milestone
                        heroCapacityBand(bat, modelName: ov.device.modelName)

                        // 2. Two-column deep cards: Live Electrical Meter + Cell Lifetime Archive
                        HStack(alignment: .top, spacing: 24) {
                            liveElectricalSection(bat)
                                .frame(maxWidth: .infinity, alignment: .leading)

                            NestHairlineDivider(vertical: true)

                            lifetimeArchiveSection(bat)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        NestHairlineDivider()

                        // 3. Long-Term Battery Health History Chart
                        batteryHistorySection(bat)
                    }
                    .padding(.horizontal, 26)
                    .padding(.vertical, 18)
                }
            }

            NestHairlineDivider()

            HStack {
                Button("查看整机硬件报告 ›") {
                    onClose()
                    onOpenHardware()
                }
                .buttonStyle(.plain)
                .font(NestFont.captionMedium)
                .foregroundStyle(NestColors.textSecondary)

                Spacer()

                Button("完成", action: onClose)
                    .buttonStyle(NestPrimaryButtonStyle(compact: true))
            }
            .padding(.horizontal, 26)
            .padding(.vertical, 14)
        }
        .frame(width: 720, height: 590)
        .nestFloatingGlass(cornerRadius: 16)
    }

    // MARK: - 1. Hero Capacity & Rated Cycle Life Band

    private func heroCapacityBand(_ bat: BatteryInfo, modelName: String) -> some View {
        let rated = bat.ratedCycleCount ?? 500
        let cycles = bat.cycleCount ?? 0
        let cycleProgress = min(1.0, Double(cycles) / Double(max(1, rated)))
        let design = bat.designCapacityMah ?? 0
        let nominal = bat.nominalCapacityMah ?? 0
        let lostMah = max(0, design - nominal)
        let health = bat.healthPercent ?? (design > 0 ? Int(Double(nominal) / Double(design) * 100.0) : 0)

        return HStack(spacing: 14) {
            // Live Charge Card
            VStack(alignment: .leading, spacing: 6) {
                Text("当前实时电量")
                    .font(NestFont.caption)
                    .foregroundStyle(NestColors.textTertiary)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(bat.levelPercent)%")
                        .font(.system(size: 30, weight: .light).monospacedDigit())
                        .foregroundStyle(NestColors.celadon)
                    if let cur = bat.rawCurrentCapacityMah {
                        Text("\(cur) mAh")
                            .font(NestFont.caption)
                            .monospacedDigit()
                            .foregroundStyle(NestColors.textTertiary)
                    }
                }
                Text(chargeStatusLine(bat))
                    .font(NestFont.caption)
                    .foregroundStyle(NestColors.textSecondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .nestBentoTile(cornerRadius: 12, padding: 14)

            // Real Capacity Degradation Card
            VStack(alignment: .leading, spacing: 6) {
                Text("真实最大容量")
                    .font(NestFont.caption)
                    .foregroundStyle(NestColors.textTertiary)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(health > 0 ? "\(health)%" : "—")
                        .font(.system(size: 30, weight: .light).monospacedDigit())
                        .foregroundStyle(health >= 80 ? NestColors.textPrimary : NestColors.amber)
                    if lostMah > 0 {
                        Text("衰减 -\(lostMah) mAh")
                            .font(NestFont.caption)
                            .monospacedDigit()
                            .foregroundStyle(NestColors.textTertiary)
                    }
                }
                Text(design > 0 && nominal > 0 ? "实测 \(nominal) / 出厂 \(design) mAh" : "等待读取电芯容量")
                    .font(NestFont.caption)
                    .monospacedDigit()
                    .foregroundStyle(NestColors.textSecondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .nestBentoTile(cornerRadius: 12, padding: 14)

            // Apple Official Cycle Life Milestone Card
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("设计寿命进度")
                        .font(NestFont.caption)
                        .foregroundStyle(NestColors.textTertiary)
                    Spacer()
                    Text("官标 \(rated) 次")
                        .font(.system(size: 10.5).monospacedDigit())
                        .foregroundStyle(NestColors.textTertiary)
                }
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(cycles)")
                        .font(.system(size: 30, weight: .light).monospacedDigit())
                        .foregroundStyle(cycles >= rated ? NestColors.amber : NestColors.textPrimary)
                    Text("次循环")
                        .font(NestFont.caption)
                        .foregroundStyle(NestColors.textTertiary)
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(NestColors.barTrack)
                        Capsule()
                            .fill(cycles >= rated ? NestColors.amber : (cycleProgress > 0.85 ? NestColors.persimmon : NestColors.celadon))
                            .frame(width: max(6, geo.size.width * CGFloat(cycleProgress)))
                    }
                }
                .frame(height: 5)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .nestBentoTile(cornerRadius: 12, padding: 14)
        }
    }

    // MARK: - 2A. Live Electrical & Fast-Charge Meter

    private func liveElectricalSection(_ bat: BatteryInfo) -> some View {
        let netWatts: Double? = {
            guard let mv = bat.voltageMv, let ma = bat.instantAmperageMa else { return nil }
            return (Double(mv) / 1000.0) * (Double(ma) / 1000.0)
        }()

        return VStack(alignment: .leading, spacing: 11) {
            Text("实时电学与供电仪表")
                .font(NestFont.captionMedium)
                .foregroundStyle(NestColors.textTertiary)

            if let w = netWatts {
                let sign = w >= 0 ? "+" : ""
                metricRow(
                    "电池端实时净功率",
                    String(format: "%@%.2f W", sign, w),
                    tint: w >= 0 ? NestColors.celadon : NestColors.textPrimary
                )
            }
            if let mv = bat.voltageMv {
                metricRow("电芯实时电压", String(format: "%.3f V", Double(mv) / 1000.0))
            }
            if let ma = bat.instantAmperageMa {
                let sign = ma > 0 ? "+" : ""
                metricRow("瞬时电流", "\(sign)\(ma) mA", tint: ma > 0 ? NestColors.celadon : NestColors.textPrimary)
            }
            if let aw = bat.adapterWatts {
                let modeLabel = (bat.isWirelessCharging == true) ? "无线充" : "有线电源"
                metricRow("充电器协商上限", "\(aw) W · \(modeLabel)")
            }
            if let av = bat.adapterVoltageMv, let ac = bat.adapterCurrentMa {
                metricRow("电源握手档位", String(format: "%.1f V · %.2f A", Double(av) / 1000.0, Double(ac) / 1000.0))
            }
            if let eta = estimatedTimeToFull(bat) {
                metricRow("预计充满还需", eta, tint: NestColors.cobalt)
            }

            if let temp = bat.temperatureC {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("电芯实时温度")
                            .font(NestFont.caption)
                            .foregroundStyle(NestColors.textSecondary)
                        Spacer()
                        Text(String(format: "%.1f °C · %@", temp, thermalZoneLabel(temp)))
                            .font(NestFont.captionMedium)
                            .monospacedDigit()
                            .foregroundStyle(thermalZoneColor(temp))
                    }
                    thermalGaugeBar(temp)
                }
                .padding(.top, 4)
            }
        }
    }

    // MARK: - 2B. Hidden Cell Lifetime Archive (BatteryData.LifetimeData)

    private func lifetimeArchiveSection(_ bat: BatteryInfo) -> some View {
        let hasLifetime = bat.lifetimeMaxTempC != nil
            || bat.lifetimeMinTempC != nil
            || bat.lifetimeAvgTempC != nil
            || bat.totalOperatingHours != nil
            || bat.timeAtHighSocHours != nil
            || (bat.batterySerial?.isEmpty == false)

        return VStack(alignment: .leading, spacing: 11) {
            Text("电芯生涯隐藏档案")
                .font(NestFont.captionMedium)
                .foregroundStyle(NestColors.textTertiary)

            if hasLifetime {
                if let serial = bat.batterySerial, !serial.isEmpty {
                    metricRow("电芯序列号", serial, mono: true)
                }
                if let maxT = bat.lifetimeMaxTempC {
                    metricRow("历史最高温度", String(format: "%.0f °C", maxT), tint: maxT >= 45 ? NestColors.amber : NestColors.textPrimary)
                }
                if let minT = bat.lifetimeMinTempC {
                    metricRow("历史最低温度", String(format: "%.0f °C", minT))
                }
                if let avgT = bat.lifetimeAvgTempC {
                    metricRow("平均工作温度", String(format: "%.1f °C", avgT))
                }
                if let opH = bat.totalOperatingHours {
                    metricRow("累计开机运行时长", formatHoursToDays(opH))
                }
                if let highH = bat.timeAtHighSocHours {
                    metricRow("满电高驻留累计", formatHoursToDays(highH))
                }
            } else {
                Text("当前 iOS 版本或模拟设备未暴露电芯 LifetimeData 扩展记录。")
                    .font(NestFont.caption)
                    .foregroundStyle(NestColors.textTertiary)
                    .lineSpacing(3)
            }

            NestHairlineDivider().padding(.vertical, 2)

            // Honest, tailored battery advice based on real cycle & health metrics
            VStack(alignment: .leading, spacing: 4) {
                Text("养护建议")
                    .font(NestFont.captionMedium)
                    .foregroundStyle(NestColors.textPrimary)
                Text(tailoredBatteryAdvice(bat))
                    .font(NestFont.caption)
                    .foregroundStyle(NestColors.textSecondary)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - 3. Long-Term Battery Health History

    private func batteryHistorySection(_ bat: BatteryInfo) -> some View {
        let snaps = store.historySummary?.snapshots ?? []
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("健康度与循环长期追踪")
                    .font(NestFont.captionMedium)
                    .foregroundStyle(NestColors.textTertiary)
                Spacer()
                Text(snaps.isEmpty ? "已开启插线自动打点" : "共记录 \(snaps.count) 次实机快照")
                    .font(NestFont.caption)
                    .monospacedDigit()
                    .foregroundStyle(NestColors.textTertiary)
            }

            if snaps.isEmpty {
                Text("每次通过 USB 连接 iPhone 时会自动记录一条电池健康与可用空间快照，长期追踪电池衰减曲线。")
                    .font(NestFont.caption)
                    .foregroundStyle(NestColors.textTertiary)
            } else {
                HStack(alignment: .bottom, spacing: 8) {
                    ForEach(snaps.suffix(10)) { snap in
                        let pct = max(10, min(100, snap.batteryHealthPct > 0 ? snap.batteryHealthPct : (bat.healthPercent ?? 85)))
                        VStack(spacing: 4) {
                            Text("\(pct)%")
                                .font(.system(size: 10).monospacedDigit())
                                .foregroundStyle(NestColors.textSecondary)
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(pct >= 80 ? NestColors.celadon : NestColors.amber)
                                .frame(height: max(12, CGFloat(pct) * 0.42))
                            Text(String(snap.timestamp.prefix(10).suffix(5)))
                                .font(.system(size: 9.5).monospacedDigit())
                                .foregroundStyle(NestColors.textTertiary)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: 76, alignment: .bottom)
            }
        }
    }

    // MARK: - Helpers

    private func thermalGaugeBar(_ temp: Double) -> some View {
        let clamped = max(10.0, min(45.0, temp))
        let frac = (clamped - 10.0) / 35.0
        return GeometryReader { geo in
            ZStack(alignment: .leading) {
                LinearGradient(
                    colors: [NestColors.cobalt.opacity(0.65), NestColors.celadon, NestColors.amber, NestColors.coral],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(height: 5)
                .clipShape(Capsule())

                Circle()
                    .fill(NestColors.textPrimary)
                    .frame(width: 9, height: 9)
                    .overlay(Circle().strokeBorder(.white, lineWidth: 1.5))
                    .offset(x: max(0, min(geo.size.width - 9, geo.size.width * CGFloat(frac) - 4.5)))
            }
        }
        .frame(height: 10)
    }

    private func thermalZoneLabel(_ t: Double) -> String {
        if t < 15 { return "偏冷" }
        if t <= 35 { return "理想温度" }
        if t <= 40 { return "偏温热" }
        return "高温降速"
    }

    private func thermalZoneColor(_ t: Double) -> Color {
        if t < 15 { return NestColors.cobalt }
        if t <= 35 { return NestColors.celadon }
        if t <= 40 { return NestColors.amber }
        return NestColors.coral
    }

    private func chargeStatusLine(_ bat: BatteryInfo) -> String {
        if bat.isCharging {
            if let w = bat.adapterWatts { return "充电中 · \(w)W 电源" }
            return "正在充电"
        }
        return bat.externalConnected ? "已接通电源（涓流/满电）" : "电池独立供电中"
    }

    private func estimatedTimeToFull(_ bat: BatteryInfo) -> String? {
        guard bat.isCharging,
              let cur = bat.rawCurrentCapacityMah,
              let maxCap = bat.nominalCapacityMah,
              let ma = bat.instantAmperageMa,
              ma > 120,
              maxCap > cur else {
            return nil
        }
        let remainingMah = Double(maxCap - cur)
        // Factor in CV taper above 80% (~1.25x real-world charge curve).
        let hours = (remainingMah / Double(ma)) * 1.25
        let mins = max(5, Int((hours * 60.0).rounded()))
        if mins >= 60 {
            return "约 \(mins / 60) 小时 \(mins % 60) 分钟"
        }
        return "约 \(mins) 分钟"
    }

    private func formatHoursToDays(_ hours: Int) -> String {
        if hours >= 48 {
            return "\(hours) 小时（约 \(hours / 24) 天）"
        }
        return "\(hours) 小时"
    }

    private func tailoredBatteryAdvice(_ bat: BatteryInfo) -> String {
        let health = bat.healthPercent ?? 90
        let cycles = bat.cycleCount ?? 0
        let rated = bat.ratedCycleCount ?? 500
        if health < 80 {
            return "当前最大容量已低于 80% 维修建议线，续航与高负载峰值性能可能出现明显下降，建议择期更换官方电芯。"
        }
        if cycles >= Int(Double(rated) * 0.85) {
            return "循环次数（\(cycles) 次）已接近苹果官标 \(rated) 次寿命里程碑，但当前 \(health)% 实测健康度表现不错；日常开启「80% 充电上限」并避免高温边充边玩可进一步延缓衰减。"
        }
        return "电芯健康度处于良好区间；保持 20%–80% 浅充浅放、避免在 38°C 以上环境长时间快充有助于延长循环寿命。"
    }

    private func metricRow(_ label: String, _ value: String, tint: Color? = nil, mono: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label)
                .font(NestFont.caption)
                .foregroundStyle(NestColors.textSecondary)
            Spacer(minLength: 10)
            Text(value)
                .font(mono ? NestFont.mono : NestFont.captionMedium)
                .monospacedDigit()
                .foregroundStyle(tint ?? NestColors.textPrimary)
                .lineLimit(1)
        }
    }
}
