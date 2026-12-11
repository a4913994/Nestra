import AppKit
import CloudClient
import DesignTokens
import DeviceModels
import SwiftUI

/// Right-hand 340pt Master-Detail App Inspector following Liquid-Glass-Design-Spec:
/// - Single-layer inset cards with 0.5pt hairline dividers
/// - Binary vs Documents & Data proportional breakdown
/// - Honest, exact in-app cleanup playbook tailored to popular Chinese & global iOS apps
/// - Live embedded HouseArrest Shared Documents file manager (per-file Export & Delete!)
public struct AppDetailInspectorView: View {
    @Environment(\.colorScheme) private var scheme
    let app: InstalledApp
    let store: NestCleanAppStore
    let onRequestUninstall: (InstalledApp) -> Void

    @State private var pendingDeleteFile: DeviceFileEntry?

    public init(
        app: InstalledApp,
        store: NestCleanAppStore,
        onRequestUninstall: @escaping (InstalledApp) -> Void
    ) {
        self.app = app
        self.store = store
        self.onRequestUninstall = onRequestUninstall
    }

    private var dataRatioPct: Int {
        guard app.totalDiskBytes > 0 else { return 0 }
        return Int((Double(app.dynamicDiskBytes) / Double(app.totalDiskBytes) * 100.0).rounded())
    }

    public var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // 1. Header Identity
                    HStack(alignment: .top, spacing: 14) {
                        DeviceAppIconView(
                            bundleID: app.bundleID,
                            appName: app.name,
                            udid: store.overview?.device.udid,
                            client: store.client,
                            size: 52
                        )

                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Text(app.name)
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(NestColors.textPrimary)
                                    .lineLimit(1)
                                if app.isDemotedApp {
                                    badge("云端空壳", tint: NestColors.amber)
                                }
                            }

                            HStack(spacing: 6) {
                                Text(app.category)
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundStyle(NestColors.textSecondary)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(NestColors.bentoTileFill(for: scheme), in: Capsule())
                                Text("v\(app.version)\(app.buildVersion.isEmpty ? "" : " (\(app.buildVersion))")")
                                    .font(NestFont.caption)
                                    .monospacedDigit()
                                    .foregroundStyle(NestColors.textTertiary)
                                    .lineLimit(1)
                            }

                            Button {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(app.bundleID, forType: .string)
                                store.showToast(.info, "已拷贝 \(app.bundleID)")
                            } label: {
                                HStack(spacing: 4) {
                                    Text(app.bundleID)
                                        .font(.system(size: 10.5, design: .monospaced))
                                        .foregroundStyle(NestColors.textTertiary)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                    Image(systemName: "doc.on.doc")
                                        .font(.system(size: 9))
                                        .foregroundStyle(NestColors.textTertiary.opacity(0.8))
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    // 2. Cloud Store Status Banner (Delisted Warning / Newer Version / Stale Over 1 Year)
                    if let storeMeta = store.cloudAppMetadata[app.bundleID]?.store {
                        if storeMeta.delisted {
                            HStack(spacing: 8) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .font(.system(size: 12))
                                    .foregroundStyle(NestColors.amber)
                                Text("已从当前区 App Store 下架，卸载后可能无法重新下载！")
                                    .font(NestFont.captionMedium)
                                    .foregroundStyle(NestColors.amber)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(11)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(NestColors.amber.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        } else if let latest = storeMeta.latestVersion, !latest.isEmpty, latest != app.version {
                            HStack(spacing: 8) {
                                Circle().fill(NestColors.celadon).frame(width: 6, height: 6)
                                Text("App Store 线上最新 v\(latest)\(storeMeta.staleOverYear ? "（已超 1 年未更新）" : "")")
                                    .font(NestFont.caption)
                                    .foregroundStyle(NestColors.textSecondary)
                                Spacer()
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(NestColors.bentoTileFill(for: scheme), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        }
                    }

                    // 3. Storage Breakdown Card (Binary vs Documents & Data + Bloat Ratio)
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .firstTextBaseline) {
                            Text("空间占用拆解")
                                .font(NestFont.captionMedium)
                                .foregroundStyle(NestColors.textTertiary)
                            if app.staticDiskBytes > 0 && app.dynamicDiskBytes > app.staticDiskBytes * 2 {
                                let ratio = Double(app.dynamicDiskBytes) / Double(app.staticDiskBytes)
                                Text(String(format: "文稿是本体 %.1f×", ratio))
                                    .font(.system(size: 10, weight: .semibold).monospacedDigit())
                                    .foregroundStyle(NestColors.persimmon)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 1.5)
                                    .background(NestColors.persimmon.opacity(0.12), in: Capsule())
                            }
                            Spacer()
                            Text(app.totalDiskBytes > 0 ? ByteFormat.gbString(app.totalDiskBytes) : "统计中")
                                .font(.system(size: 17, weight: .semibold).monospacedDigit())
                                .foregroundStyle(NestColors.textPrimary)
                        }

                        if app.totalDiskBytes > 0 {
                            let staticFrac = Double(app.staticDiskBytes) / Double(max(1, app.totalDiskBytes))
                            let dynFrac = Double(app.dynamicDiskBytes) / Double(max(1, app.totalDiskBytes))

                            GeometryReader { geo in
                                let w = geo.size.width
                                HStack(spacing: 2) {
                                    if app.staticDiskBytes > 0 {
                                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                                            .fill(NestColors.systemSlate.opacity(0.75))
                                            .frame(width: max(4, w * CGFloat(staticFrac)))
                                    }
                                    if app.dynamicDiskBytes > 0 {
                                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                                            .fill(NestColors.sand)
                                            .frame(width: max(4, w * CGFloat(dynFrac)))
                                    }
                                }
                            }
                            .frame(height: 7)
                            .clipShape(Capsule())

                            VStack(spacing: 6) {
                                breakdownRow(color: NestColors.systemSlate.opacity(0.75), label: "程序本体（重装即可恢复）", value: ByteFormat.gbString(app.staticDiskBytes))
                                breakdownRow(color: NestColors.sand, label: "文稿与缓存（占 \(dataRatioPct)%）", value: ByteFormat.gbString(app.dynamicDiskBytes))
                            }
                        }
                    }
                    .padding(14)
                    .background(NestColors.bentoTileFill(for: scheme), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(NestColors.hairline(for: scheme), lineWidth: 0.5))

                    // 3. Embedded Live Shared Documents File Manager (HouseArrest VendDocuments)
                    if app.fileSharingEnabled {
                        sharedDocumentsManagerCard
                    }

                    // 4. Tailored App-Specific In-Phone Cleanup Playbook (Cloud Hot-Updated first, offline fallback!)
                    if let cloudPB = store.cloudAppMetadata[app.bundleID]?.playbook {
                        playbookCard(
                            title: cloudPB.title,
                            steps: cloudPB.steps,
                            isCloud: true,
                            dataSafety: cloudPB.dataSafety
                        )
                    } else if let playbook = Self.cleanupPlaybook(for: app) {
                        playbookCard(
                            title: playbook.title,
                            steps: playbook.steps,
                            isCloud: false,
                            dataSafety: app.hasICloudSync ? "cloud_safe" : nil
                        )
                    }

                    // 5. Technical Specs & Home Screen Location Inset Card (0.5pt hairlines)
                    VStack(spacing: 0) {
                        specRow("主屏位置", store.homeScreenLocationLabel(for: app.bundleID))
                        cardHairline
                        specRow("iCloud 数据同步", app.hasICloudSync ? "已启用 iCloud 容器" : "仅本地沙盒（卸载前注意备份）")
                        if let seller = store.cloudAppMetadata[app.bundleID]?.store?.sellerName, !seller.isEmpty {
                            cardHairline
                            specRow("开发商", seller)
                        }
                        if !app.minimumOSVersion.isEmpty {
                            cardHairline
                            specRow("最低系统要求", "iOS \(app.minimumOSVersion)")
                        }
                        if !app.builtWithSDK.isEmpty {
                            cardHairline
                            specRow("编译 SDK", app.builtWithSDK)
                        }
                        cardHairline
                        specRow("文件共享接口", app.fileSharingEnabled ? "已开放（可直接管理文件）" : "未开放（受 iOS 沙盒保护）")
                        if app.groupContainerCount > 0 {
                            cardHairline
                            specRow("共享容器组", "\(app.groupContainerCount) 个 App Group")
                        }
                        if !app.signerIdentity.isEmpty {
                            cardHairline
                            specRow("签名来源", shortSignerLabel(app.signerIdentity))
                        }
                    }
                    .background(NestColors.bentoTileFill(for: scheme), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(NestColors.hairline(for: scheme), lineWidth: 0.5))
                }
                .padding(20)
            }

            // Bottom Anchored Action Footer
            NestHairlineDivider()
            HStack(spacing: 10) {
                Button("在主屏查看") {
                    store.router.navigate(to: .homeScreen)
                }
                .buttonStyle(NestSubtleGlassButtonStyle(compact: true))

                Spacer()

                Button {
                    onRequestUninstall(app)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "trash").font(.system(size: 11))
                        Text("卸载此应用")
                    }
                    .font(NestFont.captionMedium)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 13)
                    .frame(height: NestControlHeight.sm)
                    .background(NestColors.coral, in: Capsule(style: .continuous))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .task(id: app.bundleID) {
            if app.fileSharingEnabled && store.appSharedFiles[app.bundleID] == nil {
                await store.loadAppSharedFiles(bundleID: app.bundleID)
            }
        }
        .alert("删除共享文件？", isPresented: Binding(
            get: { pendingDeleteFile != nil },
            set: { if !$0 { pendingDeleteFile = nil } }
        )) {
            Button("取消", role: .cancel) { pendingDeleteFile = nil }
            Button("永久删除", role: .destructive) {
                if let f = pendingDeleteFile {
                    pendingDeleteFile = nil
                    Task { await store.deleteAppSharedFile(bundleID: app.bundleID, remotePath: f.path) }
                }
            }
        } message: {
            if let f = pendingDeleteFile {
                Text("将从「\(app.name)」的共享文档目录中直接删除「\(f.name)」（\(ByteFormat.gbString(f.byteSize))），此操作不可恢复。")
            }
        }
    }

    // MARK: - Embedded Shared Documents File Manager

    private var sharedDocumentsManagerCard: some View {
        let files = store.appSharedFiles[app.bundleID]
        let isLoading = store.loadingSharedFilesBundleID == app.bundleID

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "folder.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(NestColors.cobalt)
                    Text("共享文档目录")
                        .font(NestFont.captionMedium)
                        .foregroundStyle(NestColors.textPrimary)
                }
                Spacer()
                if let files {
                    let sumBytes = files.reduce(Int64(0)) { $0 + $1.byteSize }
                    Text("\(files.count) 项 · \(ByteFormat.gbString(sumBytes))")
                        .font(.system(size: 10.5).monospacedDigit())
                        .foregroundStyle(NestColors.textTertiary)
                }
                Button {
                    Task { await store.loadAppSharedFiles(bundleID: app.bundleID) }
                } label: {
                    Image(systemName: "arrow.clockwise").font(.system(size: 10))
                        .foregroundStyle(NestColors.textTertiary)
                }
                .buttonStyle(.plain)
            }

            if isLoading {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.mini)
                    Text("正在读取 /Documents 文件列表…")
                        .font(NestFont.caption)
                        .foregroundStyle(NestColors.textTertiary)
                }
            } else if let files, !files.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(files.prefix(12).enumerated()), id: \.element.path) { idx, entry in
                        HStack(spacing: 8) {
                            Image(systemName: entry.isDirectory ? "folder" : "doc")
                                .font(.system(size: 11))
                                .foregroundStyle(NestColors.textTertiary)
                                .frame(width: 14)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(entry.name)
                                    .font(NestFont.captionMedium)
                                    .foregroundStyle(NestColors.textPrimary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                Text(ByteFormat.gbString(entry.byteSize))
                                    .font(.system(size: 10).monospacedDigit())
                                    .foregroundStyle(NestColors.textTertiary)
                            }
                            Spacer()
                            if !entry.isDirectory {
                                Button {
                                    Task { await store.exportAppSharedFile(bundleID: app.bundleID, remotePath: entry.path) }
                                } label: {
                                    Image(systemName: "arrow.down.circle")
                                        .font(.system(size: 12))
                                        .foregroundStyle(NestColors.textSecondary)
                                }
                                .buttonStyle(.plain)
                                .help("导出到 Mac")

                                Button {
                                    pendingDeleteFile = entry
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.system(size: 11))
                                        .foregroundStyle(NestColors.coral)
                                }
                                .buttonStyle(.plain)
                                .help("从此应用删除")
                            }
                        }
                        .padding(.vertical, 6)
                        if idx < min(files.count, 12) - 1 {
                            Rectangle().fill(NestColors.hairline(for: scheme)).frame(height: 0.5)
                        }
                    }
                    if files.count > 12 {
                        Text("另有 \(files.count - 12) 个文件…")
                            .font(.system(size: 10.5))
                            .foregroundStyle(NestColors.textTertiary)
                            .padding(.top, 4)
                    }
                }
            } else {
                Text("当前共享文档目录为空。")
                    .font(NestFont.caption)
                    .foregroundStyle(NestColors.textTertiary)
            }
        }
        .padding(14)
        .background(NestColors.bentoTileFill(for: scheme), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(NestColors.cobalt.opacity(0.28), lineWidth: 0.6))
    }

    // MARK: - Helpers & Tailored Playbooks

    private func playbookCard(title: String, steps: String, isCloud: Bool, dataSafety: String?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: isCloud ? "cloud" : "sparkles")
                    .font(.system(size: 11))
                    .foregroundStyle(NestColors.persimmon)
                Text(title)
                    .font(NestFont.captionMedium)
                    .foregroundStyle(NestColors.textPrimary)
                    .lineLimit(2)
                Spacer(minLength: 4)
                if isCloud {
                    Text("云端攻略")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(NestColors.cobalt)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(NestColors.cobalt.opacity(0.12), in: Capsule())
                }
            }
            if let safety = dataSafety {
                let (label, color): (String, Color) = {
                    switch safety {
                    case "local_only": return ("本地核心数据 · 切勿盲目直接卸载", NestColors.amber)
                    case "cloud_safe": return ("云端同步账号 · 卸载重装安全", NestColors.celadon)
                    default: return ("部分云同步 · 卸载前注意核对", NestColors.textTertiary)
                    }
                }()
                Text(label)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(color)
            }
            Text(steps)
                .font(NestFont.caption)
                .foregroundStyle(NestColors.textSecondary)
                .lineSpacing(3.5)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(NestColors.bentoTileFill(for: scheme), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(NestColors.hairline(for: scheme), lineWidth: 0.5))
    }

    private var cardHairline: some View {
        Rectangle()
            .fill(NestColors.hairline(for: scheme))
            .frame(height: 0.5)
            .padding(.horizontal, 12)
    }

    private func badge(_ text: String, tint: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 6)
            .padding(.vertical, 1.5)
            .background(tint.opacity(0.14), in: Capsule())
    }

    private func breakdownRow(color: Color, label: String, value: String) -> some View {
        HStack {
            HStack(spacing: 6) {
                Circle().fill(color).frame(width: 6, height: 6)
                Text(label).font(NestFont.caption).foregroundStyle(NestColors.textSecondary)
            }
            Spacer()
            Text(value).font(NestFont.captionMedium).monospacedDigit().foregroundStyle(NestColors.textPrimary)
        }
    }

    private func specRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).font(NestFont.caption).foregroundStyle(NestColors.textTertiary)
            Spacer(minLength: 8)
            Text(value)
                .font(NestFont.captionMedium)
                .foregroundStyle(NestColors.textPrimary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
    }

    private func shortSignerLabel(_ raw: String) -> String {
        if raw.contains("Apple iPhone OS Application Signing") { return "App Store 官方签名" }
        if raw.contains("Apple Development") { return "开发者测试签名" }
        if raw.contains("iPhone Distribution") { return "企业 / 分发签名" }
        return raw
    }

    private struct CleanupPlaybook {
        let title: String
        let steps: String
    }

    private static func cleanupPlaybook(for app: InstalledApp) -> CleanupPlaybook? {
        let b = app.bundleID.lowercased()
        let n = app.name.lowercased()
        if b.contains("tencent.xin") || n == "微信" {
            return CleanupPlaybook(
                title: "微信安全瘦身指引（不丢聊天记录）",
                steps: "1. 在 iPhone 打开微信 →「我」→「设置」→「通用」→「存储空间」；\n2. 先点击「清理缓存」（通常立刻腾出 1–3 GB，不影响任何聊天记录）；\n3. 点击「管理聊天记录」，按体积排序清理群聊视频与历史原图。"
            )
        }
        if b.contains("tencent.ww") || n.contains("企业微信") {
            return CleanupPlaybook(
                title: "企业微信瘦身指引",
                steps: "打开企业微信 →「我」→「设置」→「通用」→「存储空间」→ 清理缓存与旧工作群文件，可快速释放数 GB。"
            )
        }
        if b.contains("aweme") || b.contains("douyin") || n.contains("抖音") {
            return CleanupPlaybook(
                title: "抖音 / 抖音精选瘦身指引",
                steps: "打开抖音 →「我」→ 右上角「≡」→「设置」→「清理占用空间」→ 清理临时缓存与离线视频，绝不影响账号与收藏。"
            )
        }
        if b.contains("xingin.discover") || n.contains("小红书") {
            return CleanupPlaybook(
                title: "小红书瘦身指引",
                steps: "打开小红书 →「我」→ 左上角「≡」→「设置」→「通用设置」→「清理缓存」，可安全清掉海量图片与视频预览缓存。"
            )
        }
        if b.contains("taobao") || n.contains("淘宝") {
            return CleanupPlaybook(
                title: "淘宝瘦身指引",
                steps: "打开淘宝 →「我的淘宝」→ 右上角「设置」→「通用」→「清除缓存」，轻松回收 1 GB+ 商品预览缓存。"
            )
        }
        if b.contains("alipay") || n.contains("支付宝") {
            return CleanupPlaybook(
                title: "支付宝瘦身指引",
                steps: "打开支付宝 →「我的」→ 右上角「设置」→「通用」→「存储空间管理」→ 清理缓存与小程序临时文件。"
            )
        }
        if b.contains("ding") || n.contains("钉") {
            return CleanupPlaybook(
                title: "钉钉 / 蚂蚁钉瘦身指引",
                steps: "打开应用 → 头像 →「设置」→「通用」→「清理缓存」，并按会话清理过期群文件。"
            )
        }
        if app.dynamicDiskBytes >= 500_000_000 && app.dynamicDiskBytes > app.staticDiskBytes {
            return CleanupPlaybook(
                title: "文稿与缓存占比较高",
                steps: "该应用的数据占用（\(ByteFormat.gbString(app.dynamicDiskBytes))）已超过本体。建议先在应用「设置」中清理缓存；若账号数据均在云端，直接卸载后重装也能彻底瘦身。"
            )
        }
        return nil
    }
}
