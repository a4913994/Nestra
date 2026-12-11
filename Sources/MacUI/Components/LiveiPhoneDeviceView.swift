import DesignTokens
import DeviceModels
import IPCClient
import SwiftUI

/// Living physical iPhone chassis mirroring the REAL connected iPhone Home Screen (`springboardservices`):
/// - Renders the real iPhone wallpaper (`wallpaperImage`) with adaptive light/dark text contrast
/// - Renders exact real multi-page Home Screen layouts (`homeScreenLayout`): Widgets + 4-column real HD App icons + 2×2 Folders + real Dock
/// - Supports clicking real pagination dots, `‹ / ›` page buttons, OR swiping left/right across the iPhone screen
/// - Automatically flips to the exact page & highlights the icon/folder when hovering a Heavy App card on the left!
public struct LiveiPhoneDeviceView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let overview: DeviceOverview?
    let topApps: [InstalledApp]
    let homeScreenLayout: HomeScreenLayout?
    let client: NestCleanClient?
    let isWaitingMode: Bool
    let highlightedBundleID: String?
    let stagedBundleIDs: Set<String>
    let wallpaperImage: NSImage?
    let wallpaperIsLight: Bool
    let onHoverApp: ((InstalledApp?) -> Void)?
    let onTapApp: ((InstalledApp) -> Void)?
    let onTapBattery: (() -> Void)?
    let onTapOpenHomeScreenStudio: (() -> Void)?

    @State private var currentPageIndex: Int = 0
    @State private var dragOffsetX: CGFloat = 0

    public init(
        overview: DeviceOverview?,
        topApps: [InstalledApp] = [],
        homeScreenLayout: HomeScreenLayout? = nil,
        client: NestCleanClient? = nil,
        isWaitingMode: Bool = false,
        highlightedBundleID: String? = nil,
        stagedBundleIDs: Set<String> = [],
        wallpaperImage: NSImage? = nil,
        wallpaperIsLight: Bool = false,
        onHoverApp: ((InstalledApp?) -> Void)? = nil,
        onTapApp: ((InstalledApp) -> Void)? = nil,
        onTapBattery: (() -> Void)? = nil,
        onTapOpenHomeScreenStudio: (() -> Void)? = nil
    ) {
        self.overview = overview
        self.topApps = topApps
        self.homeScreenLayout = homeScreenLayout
        self.client = client
        self.isWaitingMode = isWaitingMode
        self.highlightedBundleID = highlightedBundleID
        self.stagedBundleIDs = stagedBundleIDs
        self.wallpaperImage = wallpaperImage
        self.wallpaperIsLight = wallpaperIsLight
        self.onHoverApp = onHoverApp
        self.onTapApp = onTapApp
        self.onTapBattery = onTapBattery
        self.onTapOpenHomeScreenStudio = onTapOpenHomeScreenStudio
    }

    private var onLightWallpaper: Bool {
        !isWaitingMode && wallpaperImage != nil && wallpaperIsLight
    }

    private var labelInk: Color {
        onLightWallpaper ? Color(white: 0.12) : .white.opacity(0.92)
    }

    private var labelShadow: Color {
        onLightWallpaper ? Color.white.opacity(0.78) : Color.black.opacity(0.55)
    }

    private var realPages: [[HomeScreenNode]] {
        homeScreenLayout?.pages ?? []
    }

    private var safePageIndex: Int {
        guard !realPages.isEmpty else { return 0 }
        return max(0, min(realPages.count - 1, currentPageIndex))
    }

    public var body: some View {
        ZStack {
            hardwareSideButtons

            ZStack {
                RoundedRectangle(cornerRadius: 40, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: scheme == .dark
                                ? [
                                    Color(red: 0.42, green: 0.44, blue: 0.47),
                                    Color(red: 0.25, green: 0.27, blue: 0.30),
                                    Color(red: 0.36, green: 0.38, blue: 0.42)
                                ]
                                : [
                                    Color(red: 0.78, green: 0.77, blue: 0.75),
                                    Color(red: 0.62, green: 0.61, blue: 0.60),
                                    Color(red: 0.72, green: 0.71, blue: 0.70)
                                ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )

                RoundedRectangle(cornerRadius: 38, style: .continuous)
                    .fill(Color(red: 0.04, green: 0.04, blue: 0.05))
                    .padding(2.5)

                screenInterior
                    .clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
                    .padding(7.5)
            }
            .frame(width: 226, height: 436)
            .shadow(
                color: .black.opacity(scheme == .dark ? 0.46 : 0.16),
                radius: 26,
                x: 0,
                y: 14
            )
        }
        .onChange(of: highlightedBundleID) { _, newID in
            guard let target = newID, !realPages.isEmpty else { return }
            if let pageIdx = pageIndex(containing: target), pageIdx != safePageIndex {
                withAnimation(reduceMotion ? nil : .spring(response: 0.30, dampingFraction: 0.90)) {
                    currentPageIndex = pageIdx
                }
            }
        }
        .onChange(of: realPages.count) { _, newCount in
            if currentPageIndex >= newCount {
                currentPageIndex = max(0, newCount - 1)
            }
        }
    }

    private var hardwareSideButtons: some View {
        ZStack {
            VStack(spacing: 8) {
                Capsule().fill(Color.secondary.opacity(0.45)).frame(width: 2.5, height: 18)
                Capsule().fill(Color.secondary.opacity(0.45)).frame(width: 2.5, height: 32)
                Capsule().fill(Color.secondary.opacity(0.45)).frame(width: 2.5, height: 32)
            }
            .offset(x: -114, y: -74)

            Capsule()
                .fill(Color.secondary.opacity(0.45))
                .frame(width: 2.5, height: 48)
                .offset(x: 114, y: -56)
        }
    }

    private var screenInterior: some View {
        ZStack {
            if !isWaitingMode, let wp = wallpaperImage {
                Image(nsImage: wp)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 212, height: 422)
                    .clipped()
                    .overlay(
                        LinearGradient(
                            colors: wallpaperIsLight
                                ? [Color.black.opacity(0.06), Color.clear, Color.black.opacity(0.10)]
                                : [Color.black.opacity(0.20), Color.black.opacity(0.06), Color.black.opacity(0.28)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            } else {
                LinearGradient(
                    colors: isWaitingMode
                        ? [
                            Color(red: 0.12, green: 0.14, blue: 0.17),
                            Color(red: 0.07, green: 0.08, blue: 0.10)
                        ]
                        : [
                            Color(red: 0.21, green: 0.29, blue: 0.36),
                            Color(red: 0.13, green: 0.18, blue: 0.24),
                            Color(red: 0.08, green: 0.10, blue: 0.14)
                        ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }

            VStack(spacing: 0) {
                // Status bar + Dynamic Island
                ZStack {
                    HStack {
                        Text(formattedClock)
                            .font(.system(size: 10, weight: .semibold).monospacedDigit())
                            .foregroundStyle(labelInk)
                        Spacer()
                        Button {
                            onTapBattery?()
                        } label: {
                            HStack(spacing: 3) {
                                if let bat = overview?.battery {
                                    Text("\(bat.levelPercent)%")
                                        .font(.system(size: 9, weight: .semibold).monospacedDigit())
                                        .foregroundStyle(labelInk.opacity(0.92))
                                    Image(systemName: bat.isCharging ? "battery.100.bolt" : "battery.100")
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(bat.levelPercent <= 20 ? NestColors.amber : labelInk)
                                } else {
                                    Image(systemName: "wifi")
                                        .font(.system(size: 9))
                                        .foregroundStyle(labelInk.opacity(0.6))
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .help("点击查看电池与硬件档案")
                    }
                    .padding(.horizontal, 13)

                    Capsule()
                        .fill(Color.black)
                        .frame(width: 48, height: 14)
                        .overlay(alignment: .trailing) {
                            Circle()
                                .fill(Color(red: 0.14, green: 0.20, blue: 0.34))
                                .frame(width: 5, height: 5)
                                .padding(.trailing, 4.5)
                        }
                }
                .padding(.top, 8)

                if isWaitingMode || overview == nil {
                    Spacer()
                    VStack(spacing: 10) {
                        ZStack {
                            Circle()
                                .strokeBorder(NestColors.persimmon.opacity(0.45), lineWidth: 1)
                                .frame(width: 54, height: 54)
                            Image(systemName: "cable.connector")
                                .font(.system(size: 20, weight: .light))
                                .foregroundStyle(.white.opacity(0.88))
                        }
                        Text("等待连接")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(.white.opacity(0.9))
                        Text("插上数据线即自动识别")
                            .font(.system(size: 10))
                            .foregroundStyle(.white.opacity(0.55))
                    }
                    Spacer()
                } else if !realPages.isEmpty, let layout = homeScreenLayout {
                    realHomeScreenMirror(layout: layout)
                } else {
                    fallbackTopAppsMirror
                }

                Capsule()
                    .fill(onLightWallpaper ? Color.black.opacity(0.35) : Color.white.opacity(0.5))
                    .frame(width: 56, height: 3)
                    .padding(.bottom, 6)
            }
        }
    }

    // MARK: - 1:1 Real Multi-Page iPhone Home Screen Mirror (Interactive Swiping + Page Dots + Real Dock!)

    private func realHomeScreenMirror(layout: HomeScreenLayout) -> some View {
        let udid = overview?.device.udid
        let pages = layout.pages
        let pageNodes = pages.indices.contains(safePageIndex) ? pages[safePageIndex] : []
        let widgets = pageNodes.filter { $0.type == "widget" }
        let gridNodes = Array(pageNodes.filter { $0.type != "widget" }.prefix(widgets.isEmpty ? 24 : 20))

        return VStack(spacing: 0) {
            // Swipeable Real Page Stage
            VStack(spacing: 7) {
                if !widgets.isEmpty {
                    ForEach(Array(widgets.prefix(1).enumerated()), id: \.offset) { _, w in
                        HStack(spacing: 5) {
                            Image(systemName: "rectangle.3.group")
                                .font(.system(size: 9))
                                .foregroundStyle(NestColors.cobalt)
                            Text(w.displayName)
                                .font(.system(size: 8.5, weight: .medium))
                                .foregroundStyle(labelInk)
                                .lineLimit(1)
                            Spacer()
                        }
                        .padding(.horizontal, 8)
                        .frame(height: 36)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .strokeBorder(onLightWallpaper ? Color.black.opacity(0.08) : Color.white.opacity(0.18), lineWidth: 0.5)
                        )
                    }
                }

                if let client {
                    LazyVGrid(
                        columns: Array(repeating: GridItem(.flexible(), spacing: 6, alignment: .top), count: 4),
                        alignment: .leading,
                        spacing: 6
                    ) {
                        ForEach(Array(gridNodes.enumerated()), id: \.offset) { _, node in
                            if node.type == "folder" {
                                realFolderIcon(node: node, udid: udid, client: client)
                            } else {
                                realAppNodeIcon(node: node, udid: udid, client: client, size: 28, showLabel: true)
                            }
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 11)
            .padding(.top, 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .offset(x: dragOffsetX)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 18)
                    .onChanged { value in
                        guard abs(value.translation.width) > abs(value.translation.height) else { return }
                        dragOffsetX = max(-36, min(36, value.translation.width * 0.35))
                    }
                    .onEnded { value in
                        let dx = value.translation.width
                        withAnimation(reduceMotion ? nil : .spring(response: 0.30, dampingFraction: 0.90)) {
                            dragOffsetX = 0
                            if dx < -24 && safePageIndex < pages.count - 1 {
                                currentPageIndex = safePageIndex + 1
                            } else if dx > 24 && safePageIndex > 0 {
                                currentPageIndex = safePageIndex - 1
                            }
                        }
                    }
            )

            // Interactive iOS Page Indicator Capsule + Subtle Left/Right Chevrons
            if pages.count > 1 {
                HStack(spacing: 5) {
                    Button {
                        withAnimation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.90)) {
                            currentPageIndex = max(0, safePageIndex - 1)
                        }
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 7.5, weight: .bold))
                            .foregroundStyle(labelInk.opacity(safePageIndex > 0 ? 0.8 : 0.25))
                            .frame(width: 12, height: 14)
                    }
                    .buttonStyle(.plain)
                    .disabled(safePageIndex == 0)

                    HStack(spacing: 4) {
                        ForEach(0..<pages.count, id: \.self) { idx in
                            let active = idx == safePageIndex
                            Button {
                                withAnimation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.90)) {
                                    currentPageIndex = idx
                                }
                            } label: {
                                Circle()
                                    .fill(active ? NestColors.persimmon : labelInk.opacity(0.32))
                                    .frame(width: active ? 4.8 : 3.6, height: active ? 4.8 : 3.6)
                                    .padding(.vertical, 3)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Button {
                        withAnimation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.90)) {
                            currentPageIndex = min(pages.count - 1, safePageIndex + 1)
                        }
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 7.5, weight: .bold))
                            .foregroundStyle(labelInk.opacity(safePageIndex < pages.count - 1 ? 0.8 : 0.25))
                            .frame(width: 12, height: 14)
                    }
                    .buttonStyle(.plain)
                    .disabled(safePageIndex >= pages.count - 1)
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 1.5)
                .background(.ultraThinMaterial, in: Capsule(style: .continuous))
                .padding(.bottom, 6)
            }

            // Real Physical iPhone Dock (`layout.dock`)
            if let client, !layout.dock.isEmpty {
                HStack(spacing: 11) {
                    ForEach(Array(layout.dock.prefix(4).enumerated()), id: \.offset) { _, dockNode in
                        realAppNodeIcon(node: dockNode, udid: udid, client: client, size: 30, showLabel: false)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(onLightWallpaper ? Color.black.opacity(0.08) : Color.white.opacity(0.20), lineWidth: 0.5)
                )
                .padding(.horizontal, 10)
                .padding(.bottom, 8)
            }
        }
    }

    private func realAppNodeIcon(
        node: HomeScreenNode,
        udid: String?,
        client: NestCleanClient,
        size: CGFloat,
        showLabel: Bool
    ) -> some View {
        let bid = node.bundleID ?? ""
        let matchedInstalled = topApps.first { $0.bundleID == bid }
        let isHighlighted = !bid.isEmpty && highlightedBundleID == bid
        let isStaged = !bid.isEmpty && stagedBundleIDs.contains(bid)

        return VStack(spacing: 2) {
            ZStack(alignment: .topTrailing) {
                if !bid.isEmpty {
                    DeviceAppIconView(
                        bundleID: bid,
                        appName: node.displayName,
                        udid: udid,
                        client: client,
                        size: size
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
                            .strokeBorder(
                                isHighlighted || isStaged ? NestColors.persimmon : Color.clear,
                                lineWidth: isHighlighted ? 2.2 : 1.5
                            )
                    )
                    .scaleEffect(!reduceMotion && isHighlighted ? 1.12 : 1.0)
                    .animation(reduceMotion ? nil : NestMotion.snappy, value: isHighlighted)
                } else {
                    RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
                        .fill(Color.white.opacity(0.22))
                        .frame(width: size, height: size)
                }

                if isStaged {
                    Circle()
                        .fill(NestColors.persimmon)
                        .frame(width: 7, height: 7)
                        .offset(x: 2, y: -2)
                }
            }

            if showLabel {
                Text(node.displayName)
                    .font(.system(size: 7.0, weight: (isHighlighted || onLightWallpaper) ? .semibold : .medium))
                    .foregroundStyle(isHighlighted ? NestColors.persimmon : labelInk)
                    .shadow(color: labelShadow, radius: 1.5, y: 0.5)
                    .lineLimit(1)
                    .frame(height: 9)
            }
        }
        .frame(height: showLabel ? 39 : size, alignment: .top)
        .contentShape(Rectangle())
        .onTapGesture {
            if let app = matchedInstalled {
                onTapApp?(app)
            } else {
                onTapOpenHomeScreenStudio?()
            }
        }
        .onHover { h in
            if let app = matchedInstalled {
                onHoverApp?(h ? app : nil)
            }
        }
    }

    private func realFolderIcon(node: HomeScreenNode, udid: String?, client: NestCleanClient) -> some View {
        let children = Array((node.children ?? []).prefix(4))
        let containsHighlighted = highlightedBundleID != nil &&
            (node.children?.contains(where: { $0.bundleID == highlightedBundleID }) == true)

        return VStack(spacing: 2) {
            LazyVGrid(columns: [GridItem(.fixed(10), spacing: 2), GridItem(.fixed(10), spacing: 2)], spacing: 2) {
                ForEach(Array(children.enumerated()), id: \.offset) { _, ch in
                    if let bid = ch.bundleID {
                        DeviceAppIconView(
                            bundleID: bid,
                            appName: ch.displayName,
                            udid: udid,
                            client: client,
                            size: 10
                        )
                    } else {
                        RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                            .fill(Color.white.opacity(0.3))
                            .frame(width: 10, height: 10)
                    }
                }
            }
            .frame(width: 28, height: 28)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(
                        containsHighlighted ? NestColors.persimmon : (onLightWallpaper ? Color.black.opacity(0.10) : Color.white.opacity(0.22)),
                        lineWidth: containsHighlighted ? 2.0 : 0.5
                    )
            )
            .scaleEffect(!reduceMotion && containsHighlighted ? 1.10 : 1.0)
            .animation(reduceMotion ? nil : NestMotion.snappy, value: containsHighlighted)

            Text(node.displayName)
                .font(.system(size: 7.0, weight: (containsHighlighted || onLightWallpaper) ? .semibold : .medium))
                .foregroundStyle(containsHighlighted ? NestColors.persimmon : labelInk)
                .shadow(color: labelShadow, radius: 1.5, y: 0.5)
                .lineLimit(1)
                .frame(height: 9)
        }
        .frame(height: 39, alignment: .top)
        .contentShape(Rectangle())
        .onTapGesture {
            onTapOpenHomeScreenStudio?()
        }
        .help("文件夹「\(node.displayName)」（\(node.children?.count ?? 0) 个应用）· 点击进入主屏整理")
    }

    // MARK: - Fallback before HomeScreenLayout finishes hydrating

    private var fallbackTopAppsMirror: some View {
        let gridApps = Array(topApps.prefix(16))
        let dockApps = Array(topApps.dropFirst(16).prefix(4))
        let effectiveDock = dockApps.isEmpty ? Array(topApps.prefix(4)) : dockApps
        let udid = overview?.device.udid

        return VStack(spacing: 0) {
            if let client, !gridApps.isEmpty {
                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 4),
                    spacing: 10
                ) {
                    ForEach(gridApps) { app in
                        let node = HomeScreenNode(type: "app", bundleID: app.bundleID, displayName: app.name, category: app.category)
                        realAppNodeIcon(node: node, udid: udid, client: client, size: 30, showLabel: true)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 14)
            } else {
                Spacer()
                ProgressView().controlSize(.small).tint(.white)
            }

            Spacer(minLength: 6)

            if let client, !effectiveDock.isEmpty {
                HStack(spacing: 9) {
                    ForEach(effectiveDock) { app in
                        let node = HomeScreenNode(type: "app", bundleID: app.bundleID, displayName: app.name, category: app.category)
                        realAppNodeIcon(node: node, udid: udid, client: client, size: 30, showLabel: false)
                    }
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .padding(.horizontal, 10)
                .padding(.bottom, 8)
            }
        }
    }

    private func pageIndex(containing bundleID: String) -> Int? {
        for (idx, page) in realPages.enumerated() {
            for node in page {
                if node.bundleID == bundleID { return idx }
                if let children = node.children, children.contains(where: { $0.bundleID == bundleID }) {
                    return idx
                }
            }
        }
        return nil
    }

    private var formattedClock: String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: Date())
    }
}
