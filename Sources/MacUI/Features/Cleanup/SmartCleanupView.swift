import AppKit
import DesignTokens
import DeviceModels
import SwiftUI

/// Dual iPhone + Mac Safety Cleaner Studio (Milestone 1).
/// - iPhone side: real com.apple.crashreportcopymobile logs, AFC transfer residue, HouseArrest shared docs (100% sandbox-compliant).
/// - Mac side: Mole-inspired 6-layer path validation + Dry-Run preview + /usr/bin/trash reversible cleanup (old iOS backups, .ipsw, Xcode symbols, safe caches).
public struct SmartCleanupView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var cleanupScopeNS
    let store: NestCleanAppStore
    @State private var activeScope: CleanupScopeTab = .all
    @State private var showConfirmExecute = false

    private enum CleanupScopeTab: String, CaseIterable, Identifiable {
        case all = "全部"
        case iphone = "iPhone 端"
        case mac = "Mac 端"
        var id: String { rawValue }
    }

    public init(store: NestCleanAppStore) {
        self.store = store
    }

    private var visibleItems: [CleanableItem] {
        guard let scan = store.cleanupScan else { return [] }
        switch activeScope {
        case .all: return scan.phoneItems + scan.macItems
        case .iphone: return scan.phoneItems
        case .mac: return scan.macItems
        }
    }

    private var selectedItems: [CleanableItem] {
        guard let scan = store.cleanupScan else { return [] }
        return (scan.phoneItems + scan.macItems).filter { store.selectedCleanupIDs.contains($0.id) }
    }

    private var selectedTotalBytes: Int64 {
        selectedItems.reduce(0) { $0 + $1.byteSize }
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerBar
            NestHairlineDivider()

            if store.isScanningCleanup && store.cleanupScan == nil {
                VStack(spacing: 12) {
                    ProgressView().controlSize(.regular)
                    Text("正在以只读模式扫描 iPhone 诊断日志、共享文档与 Mac 端 iOS 关联残留…")
                        .font(NestFont.body)
                        .foregroundStyle(NestColors.textSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        safetyBanner

                        if let res = store.lastCleanupResult {
                            receiptBanner(res)
                        }

                        if visibleItems.isEmpty {
                            emptyCleanState
                        } else {
                            VStack(spacing: 0) {
                                ForEach(visibleItems) { item in
                                    cleanupRow(item)
                                    NestHairlineDivider()
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 40)
                    .padding(.vertical, 20)
                }
            }

            NestHairlineDivider()
            bottomActionBar
        }
        .task {
            if store.cleanupScan == nil {
                await store.scanDualCleanup()
            }
        }
        .alert("确认执行安全清理？", isPresented: $showConfirmExecute) {
            Button("取消", role: .cancel) {}
            Button("确认清理（\(ByteFormat.gbString(selectedTotalBytes))）", role: .destructive) {
                Task { await store.executeDualCleanup(dryRun: false) }
            }
        } message: {
            Text("Mac 端项目将优先移入「废纸篓」以支持撤销；iPhone 端仅清理诊断日志与所选共享文档，绝不触碰系统分区与相机胶卷原图。")
        }
    }

    private var headerBar: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("双端安全清理")
                        .font(NestFont.pageTitle)
                        .foregroundStyle(NestColors.textPrimary)
                    if let scan = store.cleanupScan {
                        Text("iPhone \(ByteFormat.gbString(scan.phoneTotalBytes)) · Mac \(ByteFormat.gbString(scan.macTotalBytes))")
                            .font(NestFont.caption)
                            .monospacedDigit()
                            .foregroundStyle(NestColors.textTertiary)
                    }
                }
                Text("仅扫真实可安全释放项：手机崩溃日志 / 共享文档缓存 + Mac 旧备份 / 过期固件 / 调试符号。")
                    .font(NestFont.caption)
                    .foregroundStyle(NestColors.textTertiary)
            }

            Spacer()

            HStack(spacing: 2) {
                ForEach(CleanupScopeTab.allCases) { tab in
                    let active = activeScope == tab
                    Button {
                        withAnimation(reduceMotion ? nil : .spring(response: 0.26, dampingFraction: 0.82)) {
                            activeScope = tab
                        }
                    } label: {
                        Text(tab.rawValue)
                            .font(active ? NestFont.captionMedium : NestFont.caption)
                            .foregroundStyle(active ? NestColors.textPrimary : NestColors.textSecondary)
                            .padding(.horizontal, 11)
                            .frame(height: NestControlHeight.sm - 4)
                            .background {
                                if active {
                                    Capsule(style: .continuous)
                                        .fill(NestColors.elevatedSurface(for: scheme))
                                        .matchedGeometryEffect(id: "cleanupScopeThumb", in: cleanupScopeNS)
                                }
                            }
                            .contentShape(Capsule(style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(2)
            .frame(height: NestControlHeight.sm)
            .nestLiquidGlassCapsule()
            .animation(reduceMotion ? nil : .spring(response: 0.26, dampingFraction: 0.82), value: activeScope)

            Button {
                Task { await store.scanDualCleanup() }
            } label: {
                HStack(spacing: 5) {
                    if store.isScanningCleanup {
                        ProgressView().controlSize(.mini)
                    } else {
                        Image(systemName: "arrow.clockwise").font(.system(size: 11))
                    }
                    Text("重新扫描")
                }
            }
            .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
            .disabled(store.isScanningCleanup)
        }
        .padding(.horizontal, 40)
        .padding(.vertical, 16)
    }

    private var safetyBanner: some View {
        HStack(spacing: 12) {
            Circle().fill(NestColors.celadon).frame(width: 7, height: 7)
            Text("安全护城河：6 重路径与软链校验 · Mac 端全部移入废纸篓可撤回 · 手机端严守沙盒红线不删微信/照片私有库。")
                .font(NestFont.caption)
                .foregroundStyle(NestColors.textSecondary)
            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(NestColors.bentoTileFill(for: scheme), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func receiptBanner(_ res: CleanupExecuteResult) -> some View {
        HStack(spacing: 12) {
            Circle().fill(res.dryRun ? NestColors.cobalt : NestColors.celadon).frame(width: 7, height: 7)
            VStack(alignment: .leading, spacing: 2) {
                Text(res.dryRun
                     ? "预演校验完成：\(res.deletedCount) 项通过安全检查，预计可释放 \(ByteFormat.gbString(res.freedBytes))"
                     : "清理已完成：成功处理 \(res.deletedCount) 项，实测释放 \(ByteFormat.gbString(res.freedBytes))")
                    .font(NestFont.bodyMedium)
                    .foregroundStyle(NestColors.textPrimary)
                if res.skippedCount > 0 {
                    Text("已自动跳过 \(res.skippedCount) 项受保护或无权限条目。")
                        .font(NestFont.caption)
                        .foregroundStyle(NestColors.textTertiary)
                }
            }
            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(
            (res.dryRun ? NestColors.cobalt : NestColors.celadon).opacity(0.11),
            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
        )
    }

    private func cleanupRow(_ item: CleanableItem) -> some View {
        let checked = store.selectedCleanupIDs.contains(item.id)
        return HStack(spacing: 14) {
            Button {
                store.toggleCleanupItem(item.id)
            } label: {
                Image(systemName: checked ? "checkmark.square.fill" : "square")
                    .font(.system(size: 16))
                    .foregroundStyle(checked ? NestColors.persimmon : NestColors.textTertiary)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(item.scope == "iphone" ? "iPhone" : "Mac")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(item.scope == "iphone" ? NestColors.cobalt : NestColors.sand)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(
                            (item.scope == "iphone" ? NestColors.cobalt : NestColors.sand).opacity(0.14),
                            in: Capsule()
                        )
                    Text(item.title)
                        .font(NestFont.rowTitle)
                        .foregroundStyle(NestColors.textPrimary)
                        .lineLimit(1)
                    if item.reversible {
                        Text("移至废纸篓")
                            .font(.system(size: 10.5))
                            .foregroundStyle(NestColors.textTertiary)
                    }
                }
                Text("\(item.detail) · \(item.itemCount) 个文件")
                    .font(NestFont.caption)
                    .foregroundStyle(NestColors.textTertiary)
                    .lineLimit(1)
            }

            Spacer()

            if item.scope == "mac" {
                Button("访达显示") {
                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: item.path)])
                }
                .buttonStyle(.plain)
                .font(NestFont.caption)
                .foregroundStyle(NestColors.textSecondary)
                .padding(.trailing, 8)
            }

            Text(ByteFormat.gbString(item.byteSize))
                .font(NestFont.rowMetric)
                .foregroundStyle(NestColors.textPrimary)
                .frame(width: 82, alignment: .trailing)
        }
        .padding(.vertical, 12)
        .contentShape(Rectangle())
        .onTapGesture {
            store.toggleCleanupItem(item.id)
        }
    }

    private var emptyCleanState: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("当前范围非常干净，没有检测到可安全清理的残留文件。")
                .font(NestFont.rowTitle)
                .foregroundStyle(NestColors.textPrimary)
            Text("如需释放更大空间，建议前往「照片」无损归档大视频，或在「应用」整理不常用大户软件。")
                .font(NestFont.caption)
                .foregroundStyle(NestColors.textTertiary)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .nestBentoTile()
    }

    private var bottomActionBar: some View {
        HStack(spacing: 12) {
            Text("已勾选 \(selectedItems.count) 项 · 预计释放 \(ByteFormat.gbString(selectedTotalBytes))")
                .font(NestFont.bodyMedium)
                .monospacedDigit()
                .foregroundStyle(NestColors.textPrimary)

            Spacer()

            Button("安全预演（只看不删）") {
                Task { await store.executeDualCleanup(dryRun: true) }
            }
            .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
            .disabled(selectedItems.isEmpty || store.isExecutingCleanup)

            Button {
                showConfirmExecute = true
            } label: {
                HStack(spacing: 6) {
                    if store.isExecutingCleanup {
                        ProgressView().controlSize(.mini)
                    }
                    Text("安全清理所选项目")
                }
            }
            .buttonStyle(NestPrimaryButtonStyle(compact: true))
            .disabled(selectedItems.isEmpty || store.isExecutingCleanup)
        }
        .padding(.horizontal, 40)
        .padding(.vertical, 14)
    }
}
