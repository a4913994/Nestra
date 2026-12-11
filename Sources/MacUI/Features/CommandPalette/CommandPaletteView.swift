import DesignTokens
import DeviceModels
import SwiftUI

public struct CommandPaletteItem: Identifiable, Sendable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let symbol: String
    public let shortcut: String?
    public let keywords: [String]

    public init(
        id: String,
        title: String,
        subtitle: String,
        symbol: String,
        shortcut: String? = nil,
        keywords: [String]
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.symbol = symbol
        self.shortcut = shortcut
        self.keywords = keywords
    }

    public func matches(query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty { return true }
        return title.lowercased().contains(q)
            || subtitle.lowercased().contains(q)
            || keywords.contains(where: { $0.lowercased().contains(q) })
    }
}

/// Pure, testable selection math for ↑/↓ keyboard navigation with wrap-around.
public enum CommandPaletteSelection {
    public static func move(current: Int, delta: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        let normalized = ((current + delta) % count + count) % count
        return normalized
    }
}

/// Instant-open ⌘K Command Palette (0ms appear, full ↑/↓/⏎/ESC navigation, monochrome architectural glass).
public struct CommandPaletteView: View {
    @Environment(\.colorScheme) private var scheme
    let store: NestCleanAppStore
    let onSelectTab: (WorkspaceTab) -> Void
    let onClose: () -> Void

    @State private var query = ""
    @State private var selectedIndex = 0
    @FocusState private var searchFocused: Bool

    public init(
        store: NestCleanAppStore,
        onSelectTab: @escaping (WorkspaceTab) -> Void,
        onClose: @escaping () -> Void
    ) {
        self.store = store
        self.onSelectTab = onSelectTab
        self.onClose = onClose
    }

    public static let catalog: [CommandPaletteItem] = [
        CommandPaletteItem(id: "rescue", title: "开始清理已勾选项", subtitle: "先存原图到 Mac，核对完整后移入最近删除", symbol: "bolt", shortcut: "⌘⏎", keywords: ["clean", "rescue", "大视频", "清理", "释放"]),
        CommandPaletteItem(id: "tab.triage", title: "前往：概览", subtitle: "查看可腾出空间与清理记录", symbol: "circle.grid.2x2", shortcut: "⌘1", keywords: ["overview", "triage", "概览", "首页"]),
        CommandPaletteItem(id: "tab.media", title: "前往：照片", subtitle: "浏览照片墙、大视频、相似连拍与地点", symbol: "photo.on.rectangle", shortcut: "⌘2", keywords: ["photos", "media", "照片", "相册", "大视频"]),
        CommandPaletteItem(id: "tab.apps", title: "前往：应用", subtitle: "按体积排序卸载应用或整理主屏幕", symbol: "square.stack.3d.up", shortcut: "⌘3", keywords: ["apps", "uninstall", "应用", "主屏幕"]),
        CommandPaletteItem(id: "tab.vault", title: "前往：备份", subtitle: "设置外接盘加密备份与浏览设备文件", symbol: "externaldrive", shortcut: "⌘4", keywords: ["backup", "vault", "files", "备份", "外接盘", "文件"]),
        CommandPaletteItem(id: "cinema", title: "照片智能去重与废片筛选", subtitle: "在照片页内直接离线找出相似连拍与模糊图并批量处理", symbol: "sparkles.rectangle.stack", keywords: ["cinema", "compare", "duplicates", "去重", "对比", "相似", "连拍"]),
        CommandPaletteItem(id: "drawer.hardware", title: "查看设备信息与线缆速率", subtitle: "电池健康度、循环次数与 USB 传输速率", symbol: "info.circle", shortcut: "⌥⌘I", keywords: ["battery", "usb", "电池", "线缆", "硬件"]),
        CommandPaletteItem(id: "drawer.homescreen", title: "整理主屏幕", subtitle: "按类别自动整理并保存还原点", symbol: "apps.iphone", keywords: ["homescreen", "springboard", "主屏幕", "桌面"]),
        CommandPaletteItem(id: "toggle.theme", title: "切换深色 / 浅色外观", subtitle: "切换深色或浅色玻璃风格", symbol: "circle.lefthalf.filled", keywords: ["theme", "dark", "light", "浅色", "深色", "外观"]),
        CommandPaletteItem(id: "toggle.sandbox", title: "切换体验模式", subtitle: "无数据线时预览界面，插线自动切换真机", symbol: "iphone", shortcut: "⌘⇧D", keywords: ["demo", "sandbox", "体验", "预览"]),
        CommandPaletteItem(id: "restart.daemon", title: "重新连接本地服务", subtitle: "连接异常时重启后台设备连接服务", symbol: "arrow.clockwise", keywords: ["daemon", "restart", "重启", "重连"]),
        CommandPaletteItem(id: "replay.onboarding", title: "返回设备连接页", subtitle: "重新检测数据线连接与信任状态", symbol: "cable.connector", keywords: ["onboarding", "connect", "连接", "引导"]),
    ]

    private var filtered: [CommandPaletteItem] {
        Self.catalog.filter { $0.matches(query: query) }
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 14, weight: .regular))
                    .foregroundStyle(NestColors.textTertiary)
                TextField("输入命令或搜索…", text: $query)
                    .textFieldStyle(.plain)
                    .font(NestFont.rowTitle)
                    .focused($searchFocused)
                    .onSubmit {
                        executeSelected()
                    }
                    .onChange(of: query) { _, _ in
                        selectedIndex = 0
                    }
                Text("ESC")
                    .font(NestFont.mono)
                    .foregroundStyle(NestColors.textTertiary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 13)

            NestHairlineDivider()

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(Array(filtered.enumerated()), id: \.element.id) { idx, item in
                            let isHighlighted = idx == selectedIndex
                            Button {
                                execute(item)
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: item.symbol)
                                        .font(.system(size: 14, weight: isHighlighted ? .medium : .regular))
                                        .foregroundStyle(isHighlighted ? NestColors.seaGlass : NestColors.textTertiary)
                                        .frame(width: 22)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.title)
                                            .font(NestFont.rowTitle)
                                            .foregroundStyle(NestColors.textPrimary)
                                        Text(item.subtitle)
                                            .font(NestFont.caption)
                                            .foregroundStyle(NestColors.textTertiary)
                                    }
                                    Spacer()
                                    if let sc = item.shortcut {
                                        Text(sc)
                                            .font(NestFont.mono)
                                            .foregroundStyle(NestColors.textTertiary)
                                    }
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(
                                    isHighlighted ? NestColors.selectionFill(for: scheme) : Color.clear,
                                    in: RoundedRectangle(cornerRadius: NestRadius.inner, style: .continuous)
                                )
                                .contentShape(RoundedRectangle(cornerRadius: NestRadius.inner, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .id(item.id)
                        }
                    }
                    .padding(6)
                }
                .onChange(of: selectedIndex) { _, newIdx in
                    if filtered.indices.contains(newIdx) {
                        proxy.scrollTo(filtered[newIdx].id, anchor: .center)
                    }
                }
            }
            .frame(maxHeight: 336)
        }
        .frame(width: 520)
        .nestFloatingGlass(cornerRadius: NestRadius.modal)
        .onAppear {
            selectedIndex = 0
            searchFocused = true
        }
        .onKeyPress(.upArrow) {
            selectedIndex = CommandPaletteSelection.move(current: selectedIndex, delta: -1, count: filtered.count)
            return .handled
        }
        .onKeyPress(.downArrow) {
            selectedIndex = CommandPaletteSelection.move(current: selectedIndex, delta: 1, count: filtered.count)
            return .handled
        }
        .onKeyPress(.escape) {
            onClose()
            return .handled
        }
    }

    private func executeSelected() {
        guard filtered.indices.contains(selectedIndex) else { return }
        execute(filtered[selectedIndex])
    }

    private func execute(_ item: CommandPaletteItem) {
        onClose()
        switch item.id {
        case "rescue":
            onSelectTab(.triage)
            store.startRescueTransaction()
        case "tab.triage":
            onSelectTab(.triage)
        case "tab.media":
            onSelectTab(.media)
        case "tab.apps":
            onSelectTab(.apps)
        case "tab.vault":
            onSelectTab(.vault)
        case "cinema":
            store.router.navigate(to: .photos(.duplicates))
        case "drawer.hardware":
            store.showHardwareReport = true
        case "drawer.homescreen":
            store.router.navigate(to: .homeScreen)
        case "toggle.theme":
            store.appearanceMode = (store.appearanceMode == .lightGlass) ? .darkGlass : .lightGlass
        case "toggle.sandbox":
            Task {
                if store.isSandboxPreview {
                    await store.exitSandboxPreview()
                } else {
                    await store.enterSandboxPreview()
                }
            }
        case "restart.daemon":
            Task { await store.restartDaemon() }
        case "replay.onboarding":
            store.resetOnboardingForDemo()
        default:
            break
        }
    }
}
