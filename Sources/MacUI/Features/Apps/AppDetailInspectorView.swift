import AppKit
import DesignTokens
import DeviceModels
import NativeBridges
import SwiftUI

/// Right-hand 360pt Master-Detail App Inspector strictly aligned with Duoasa/Liquid-Glass-Design-Spec:
/// - Single-layer `NestInsetCard` (`radius.lg = 14pt`, NEVER glass-on-glass) + `NestInsetHairline` (`0.5pt`, `10pt` inset)
/// - Soft vertical scroll edge fade (`8pt` top / `14pt` bottom `.mask`) per `components.md §4`
/// - Above-the-fold compact Decision Ribbon (Data Safety + Home Screen Location)
/// - Collapsible `44pt` Technical Specs Disclosure (`chevron.down` 180° rotation, `reduceMotion`-safe)
/// - Footer actions optically grouped in `NestGlassGroup(spacing: 10)` with restrained tinted coral glass Uninstall CTA
public struct AppDetailInspectorView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let app: InstalledApp
    let store: NestCleanAppStore
    let onRequestUninstall: (InstalledApp) -> Void
    let onDismiss: (() -> Void)?

    @State private var pendingDeleteFile: DeviceFileEntry?
    @State private var isTechSpecsExpanded = false
    @State private var isUninstallHovered = false

    public init(
        app: InstalledApp,
        store: NestCleanAppStore,
        onRequestUninstall: @escaping (InstalledApp) -> Void,
        onDismiss: (() -> Void)? = nil
    ) {
        self.app = app
        self.store = store
        self.onRequestUninstall = onRequestUninstall
        self.onDismiss = onDismiss
    }

    private var dataRatioPct: Int {
        guard app.totalDiskBytes > 0 else { return 0 }
        return Int((Double(app.dynamicDiskBytes) / Double(app.totalDiskBytes) * 100.0).rounded())
    }

    private var isUninstallingThisApp: Bool {
        store.uninstallingBundleID == app.bundleID
    }

    private var isStaged: Bool {
        store.stagedBundleIDs.contains(app.bundleID)
    }

    private var isVisibleOnHomeScreen: Bool {
        store.isAppVisibleOnHomeScreen(app.bundleID)
    }

    public var body: some View {
        let storeMeta = store.localAppStoreMeta[app.bundleID]
        let localKB = LocalAppKnowledgeBase.lookup(bundleID: app.bundleID, appName: app.name)
        let isEN = NestL10n.shared.isEnglish

        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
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
                                    NestGlassMicroBadge("云端空壳", tint: NestColors.amber)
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

                        if let onDismiss {
                            Spacer(minLength: 4)
                            Button(action: onDismiss) {
                                Image(systemName: "xmark")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(NestColors.textSecondary)
                                    .frame(width: NestControlHeight.sm, height: NestControlHeight.sm)
                                    .nestLiquidGlassCircle(interactive: true)
                            }
                            .buttonStyle(.plain)
                            .help("关闭详情，返回全宽主屏（Esc）")
                        }
                    }

                    // 2. Above-the-Fold Compact Decision Ribbon (Data Safety + Home Screen Location)
                    HStack(spacing: 6) {
                        let (safetyText, safetyColor) = safetySummary(kb: localKB)
                        HStack(spacing: 5) {
                            NestStatusGlowDot(safetyColor)
                            Text(safetyText)
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(NestColors.textSecondary)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 9)
                        .frame(height: 24)
                        .background(NestColors.bentoTileFill(for: scheme), in: Capsule())

                        HStack(spacing: 4) {
                            Image(systemName: isVisibleOnHomeScreen ? "apps.iphone" : "square.grid.2x2")
                                .font(.system(size: 9.5))
                                .foregroundStyle(NestColors.textTertiary)
                            Text(shortHomeScreenLabel)
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(NestColors.textSecondary)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 9)
                        .frame(height: 24)
                        .background(NestColors.bentoTileFill(for: scheme), in: Capsule())
                        Spacer(minLength: 0)
                    }

                    // 3. Direct Local App Store Status Banner (Delisted Warning / Clickable Newer Version + Rating)
                    if let storeMeta {
                        if storeMeta.delisted {
                            NestInsetCard(padding: 11, accentStroke: NestColors.amber.opacity(0.45)) {
                                HStack(spacing: 8) {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .font(.system(size: 12))
                                        .foregroundStyle(NestColors.amber)
                                    Text(L("已从当前区 App Store 下架，卸载后可能无法重新下载！", "Appears delisted from the App Store — reinstalling may not be possible!"))
                                        .font(NestFont.captionMedium)
                                        .foregroundStyle(NestColors.amber)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        } else if let latest = storeMeta.latestVersion, !latest.isEmpty, latest != app.version {
                            NestInsetCard(padding: 10) {
                                HStack(spacing: 7) {
                                    NestStatusGlowDot(NestColors.celadon)
                                    Text(L("App Store 最新 v\(latest)\(storeMeta.staleOverYear ? " · 超1年未更" : "")", "App Store v\(latest)\(storeMeta.staleOverYear ? " · >1yr old" : "")"))
                                        .font(NestFont.caption)
                                        .foregroundStyle(NestColors.textSecondary)
                                        .lineLimit(1)
                                    Spacer()
                                    if let rating = storeMeta.averageRating, rating > 0 {
                                        Text(String(format: "★ %.1f", rating))
                                            .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                                            .foregroundStyle(NestColors.textTertiary)
                                    }
                                    if let urlStr = storeMeta.trackViewURL, let url = URL(string: urlStr) {
                                        Button {
                                            NSWorkspace.shared.open(url)
                                        } label: {
                                            Image(systemName: "arrow.up.right.square")
                                                .font(.system(size: 11))
                                                .foregroundStyle(NestColors.cobalt)
                                        }
                                        .buttonStyle(.plain)
                                        .help(L("在浏览器中查看 App Store 页面", "Open App Store page"))
                                    }
                                }
                            }
                        }
                    }

                    // 4. Storage Breakdown Single-Layer Inset Card (`radius.lg = 14pt`)
                    NestInsetCard(padding: 14) {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(L("空间占用拆解", "Storage Breakdown"))
                                    .font(NestFont.captionMedium)
                                    .foregroundStyle(NestColors.textTertiary)
                                if app.staticDiskBytes > 0 && app.dynamicDiskBytes > app.staticDiskBytes * 2 {
                                    let ratio = Double(app.dynamicDiskBytes) / Double(app.staticDiskBytes)
                                    NestGlassMicroBadge(L(String(format: "文稿 %.1f×", ratio), String(format: "Data %.1f×", ratio)), tint: NestColors.persimmon)
                                }
                                Spacer()
                                Text(app.totalDiskBytes > 0 ? ByteFormat.gbString(app.totalDiskBytes) : L("统计中", "Calculating"))
                                    .font(.system(size: 17, weight: .semibold).monospacedDigit())
                                    .contentTransition(.numericText())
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
                                    .animation(reduceMotion ? nil : .spring(response: 0.30, dampingFraction: 0.88), value: app.bundleID)
                                }
                                .frame(height: 7)
                                .clipShape(Capsule())

                                VStack(spacing: 6) {
                                    breakdownRow(color: NestColors.systemSlate.opacity(0.75), label: L("程序本体（重装即可恢复）", "App Binary (Reinstallable)"), value: ByteFormat.gbString(app.staticDiskBytes))
                                    breakdownRow(color: NestColors.sand, label: L("文稿与缓存（占 \(dataRatioPct)%）", "Documents & Cache (\(dataRatioPct)%)"), value: ByteFormat.gbString(app.dynamicDiskBytes))
                                }
                            }
                        }
                    }

                    // 5. Embedded Live Shared Documents File Manager (HouseArrest VendDocuments)
                    if app.fileSharingEnabled {
                        sharedDocumentsManagerCard
                    }

                    // 6. Rich 100% Local App Encyclopedia Playbook (70+ apps, Bilingual!)
                    if let kb = localKB {
                        playbookCard(
                            title: isEN ? kb.playbookTitleEN : kb.playbookTitleZH,
                            bloatReason: isEN ? kb.bloatReasonEN : kb.bloatReasonZH,
                            steps: isEN ? kb.playbookStepsEN : kb.playbookStepsZH,
                            hasLocalKB: true
                        )
                    } else if let playbook = Self.genericCleanupPlaybook(for: app) {
                        playbookCard(
                            title: playbook.title,
                            bloatReason: nil,
                            steps: playbook.steps,
                            hasLocalKB: false
                        )
                    }

                    // 7. Collapsible Technical Specs Inset Card (`components.md §4`: `44pt` disclosure header + 180° chevron)
                    NestInsetCard(padding: 0) {
                        VStack(spacing: 0) {
                            Button {
                                withAnimation(reduceMotion ? nil : .timingCurve(0.22, 1, 0.36, 1, duration: 0.24)) {
                                    isTechSpecsExpanded.toggle()
                                }
                            } label: {
                                HStack(spacing: 10) {
                                    ZStack {
                                        Circle()
                                            .fill(NestColors.cobalt.opacity(0.16))
                                            .frame(width: 22, height: 22)
                                        Image(systemName: "info")
                                            .font(.system(size: 10.5, weight: .semibold))
                                            .foregroundStyle(NestColors.cobalt)
                                    }
                                    Text(L("技术规格与容器详情", "Technical Specs & Containers"))
                                        .font(NestFont.captionMedium)
                                        .foregroundStyle(NestColors.textPrimary)
                                    Spacer()
                                    Image(systemName: "chevron.down")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(NestColors.textTertiary)
                                        .rotationEffect(.degrees(isTechSpecsExpanded ? 180 : 0))
                                }
                                .padding(.horizontal, 14)
                                .frame(height: NestControlHeight.lg)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            if isTechSpecsExpanded {
                                NestInsetHairline()
                                specRow(L("主屏位置", "Home Screen"), store.homeScreenLocationLabel(for: app.bundleID))
                                NestInsetHairline()
                                specRow(L("iCloud 数据同步", "iCloud Sync"), app.hasICloudSync ? L("已启用 iCloud 容器", "iCloud Container Enabled") : L("仅本地沙盒", "Local Sandbox Only"))
                                if let devLabel = (isEN ? localKB?.developerEN : localKB?.developerZH) ?? storeMeta?.sellerName, !devLabel.isEmpty {
                                    NestInsetHairline()
                                    specRow(L("开发商", "Developer"), devLabel)
                                }
                                if !app.minimumOSVersion.isEmpty {
                                    NestInsetHairline()
                                    specRow(L("最低系统要求", "Minimum iOS"), "iOS \(app.minimumOSVersion)")
                                }
                                if !app.builtWithSDK.isEmpty {
                                    NestInsetHairline()
                                    specRow(L("编译 SDK", "Built with SDK"), app.builtWithSDK)
                                }
                                NestInsetHairline()
                                specRow(L("文件共享接口", "File Sharing"), app.fileSharingEnabled ? L("已开放（支持文件管理）", "Enabled (Manageable)") : L("未开放（受沙盒保护）", "Sandboxed"))
                                if app.groupContainerCount > 0 {
                                    NestInsetHairline()
                                    specRow(L("共享容器组", "App Groups"), L("\(app.groupContainerCount) 个 App Group", "\(app.groupContainerCount) App Groups"))
                                }
                                if !app.signerIdentity.isEmpty {
                                    NestInsetHairline()
                                    specRow(L("签名来源", "Signer"), shortSignerLabel(app.signerIdentity))
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 18)
                .padding(.bottom, 24)
            }
            .nestScrollEdgeFade(top: 8, bottom: 14)

            // Bottom Anchored Liquid Glass Action Footer (`NestGlassGroup(spacing: 10)`)
            NestHairlineDivider()
            NestGlassGroup(spacing: 10) {
                HStack(spacing: 8) {
                    if onDismiss == nil {
                        if isVisibleOnHomeScreen {
                            Button {
                                store.focusAppOnHomeScreen(app.bundleID)
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "apps.iphone").font(.system(size: 10.5))
                                    Text(L("主屏定位", "Locate"))
                                }
                            }
                            .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                            .help(L("跳转到「主屏」并高亮定位此应用", "Locate and highlight on Home Screen"))
                        } else {
                            Button {} label: {
                                Text(L("位于资源库", "App Library"))
                            }
                            .buttonStyle(NestSubtleGlassButtonStyle(compact: true))
                            .disabled(true)
                            .help(L("此应用已从主屏幕隐藏，仅保存在 App 资源库中", "Hidden from Home Screen (App Library only)"))
                        }
                    }

                    Button {
                        store.toggleStagedApp(app.bundleID)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: isStaged ? "checkmark.circle.fill" : "plus.circle")
                                .font(.system(size: 10.5))
                                .foregroundStyle(isStaged ? NestColors.persimmon : NestColors.textSecondary)
                            Text(isStaged ? L("已勾选", "Staged") : L("批量勾选", "Stage"))
                        }
                    }
                    .buttonStyle(NestSubtleGlassButtonStyle(compact: true))

                    Spacer(minLength: 4)

                    // Restrained Tinted Coral Glass Uninstall Button (escalates on hover, never screams solid red at rest!)
                    Button {
                        onRequestUninstall(app)
                    } label: {
                        HStack(spacing: 5) {
                            if isUninstallingThisApp {
                                ProgressView().controlSize(.mini)
                            } else {
                                Image(systemName: "trash").font(.system(size: 10.5))
                            }
                            Text(isUninstallingThisApp ? L("卸载中…", "Removing…") : L("卸载", "Uninstall"))
                        }
                        .font(NestFont.captionMedium)
                        .foregroundStyle(isUninstallHovered ? Color.white : NestColors.coral)
                        .padding(.horizontal, 12)
                        .frame(height: NestControlHeight.sm)
                        .nestLiquidGlassCapsule(
                            interactive: !isUninstallingThisApp,
                            tint: isUninstallHovered ? NestColors.coral : NestColors.coral.opacity(0.16)
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(NestColors.coral.opacity(isUninstallHovered ? 0 : 0.34), lineWidth: 0.5)
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(isUninstallingThisApp)
                    .onHover { isUninstallHovered = $0 }
                }
            }
            .padding(.horizontal, 18)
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

        return NestInsetCard(padding: 14, accentStroke: NestColors.cobalt.opacity(0.28)) {
            VStack(alignment: .leading, spacing: 10) {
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
                        pickAndUploadSharedFiles(for: app.bundleID)
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "arrow.up.circle").font(.system(size: 10.5))
                            Text("传入")
                                .font(.system(size: 10.5, weight: .medium))
                        }
                        .foregroundStyle(NestColors.cobalt)
                    }
                    .buttonStyle(.plain)
                    .disabled(store.isUploadingFiles)
                    .help("从 Mac 选择文件直接传入「\(app.name)」共享文档目录")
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
                        ForEach(Array(files.prefix(10).enumerated()), id: \.element.path) { idx, entry in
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
                            if idx < min(files.count, 10) - 1 {
                                NestInsetHairline()
                            }
                        }
                        if files.count > 10 {
                            Text("另有 \(files.count - 10) 个文件…")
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
        }
    }

    // MARK: - Helpers & Tailored Playbooks

    private var shortHomeScreenLabel: String {
        let full = store.homeScreenLocationLabel(for: app.bundleID)
        if full.contains("资源库") { return "仅在 App 资源库" }
        return full
    }

    private func safetySummary(kb: LocalAppKnowledge?) -> (String, Color) {
        if let safety = kb?.dataSafety {
            switch safety {
            case .localOnly: return (L("本地核心数据 · 谨慎卸载", "Local Data · Uninstall Caution"), NestColors.amber)
            case .cloudSafe: return (L("云端同步 · 重装安全", "Cloud Synced · Safe Reinstall"), NestColors.celadon)
            case .mixed: return (L("部分云同步", "Partially Cloud Synced"), NestColors.cobalt)
            }
        }
        return app.hasICloudSync
            ? (L("已接入 iCloud 容器", "iCloud Enabled"), NestColors.celadon)
            : (L("本地沙盒存储", "Local Sandbox"), NestColors.textTertiary)
    }

    private func playbookCard(title: String, bloatReason: String?, steps: String, hasLocalKB: Bool) -> some View {
        NestInsetCard(padding: 14) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: hasLocalKB ? "book.closed" : "sparkles")
                        .font(.system(size: 11))
                        .foregroundStyle(NestColors.persimmon)
                    Text(title)
                        .font(NestFont.captionMedium)
                        .foregroundStyle(NestColors.textPrimary)
                        .lineLimit(2)
                    Spacer(minLength: 4)
                    if hasLocalKB {
                        NestGlassMicroBadge(L("本地百科", "Local Guide"), tint: NestColors.cobalt)
                    }
                }
                if let bloatReason, !bloatReason.isEmpty {
                    Text(L("主要占用来源：\(bloatReason)", "Main bloat source: \(bloatReason)"))
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(NestColors.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(steps)
                    .font(NestFont.caption)
                    .foregroundStyle(NestColors.textSecondary)
                    .lineSpacing(3.2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func breakdownRow(color: Color, label: String, value: String) -> some View {
        HStack {
            HStack(spacing: 6) {
                Circle().fill(color).frame(width: 6, height: 6)
                Text(label).font(NestFont.caption).foregroundStyle(NestColors.textSecondary)
            }
            Spacer()
            Text(value)
                .font(NestFont.captionMedium)
                .monospacedDigit()
                .contentTransition(.numericText())
                .foregroundStyle(NestColors.textPrimary)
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
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }

    private func pickAndUploadSharedFiles(for bundleID: String) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.prompt = "传入此应用"
        if panel.runModal() == .OK, !panel.urls.isEmpty {
            let urls = panel.urls
            Task { await store.uploadFilesToAppSharedDocs(bundleID: bundleID, urls: urls) }
        }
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

    private static func genericCleanupPlaybook(for app: InstalledApp) -> CleanupPlaybook? {
        if app.dynamicDiskBytes >= 800_000_000 && app.dynamicDiskBytes > app.staticDiskBytes {
            return CleanupPlaybook(
                title: L("文稿与缓存明显偏高", "High Documents & Cache Ratio"),
                steps: L(
                    "此应用的文稿与缓存（\(ByteFormat.gbString(app.dynamicDiskBytes))）远超程序本体（\(ByteFormat.gbString(app.staticDiskBytes))）。若账号数据已同步至云端，可在 App 内清理缓存或卸载重装。",
                    "Documents & cache (\(ByteFormat.gbString(app.dynamicDiskBytes))) far exceed app binary (\(ByteFormat.gbString(app.staticDiskBytes))). Clear in-app cache or reinstall if cloud-synced."
                )
            )
        }
        return nil
    }
}
