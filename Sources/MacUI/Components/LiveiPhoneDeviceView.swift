import AppKit
import DesignTokens
import DeviceModels
import IPCClient
import SwiftUI

/// Living physical iPhone chassis with native macOS 120Hz Trackpad SpringBoard physics:
/// - Native `ScrollView(.horizontal)` + `.scrollTargetBehavior(.paging)` + `.scrollPosition(id:)` for 1:1 two-finger Trackpad swiping & rubber-band edge bounce
/// - Interactive `.scrollTransition` depth + subtle real-wallpaper perspective parallax across pages
/// - Horizontal two-finger Trackpad swipe works EVEN when the pointer rests directly over the bottom Dock!
/// - Real iOS 15+ drag-scrubbing across the bottom Page Indicator capsule (`• • • • • •`)
/// - Bidirectional auto-page-follow when hovering Heavy App cards on the left
public struct LiveiPhoneDeviceView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let overview: DeviceOverview?
    let topApps: [InstalledApp]
    let homeScreenLayout: HomeScreenLayout?
    let client: NestraClient?
    let isWaitingMode: Bool
    let highlightedBundleID: String?
    let stagedBundleIDs: Set<String>
    let wallpaperImage: NSImage?
    let wallpaperIsLight: Bool
    let onHoverApp: ((InstalledApp?) -> Void)?
    let onTapApp: ((InstalledApp) -> Void)?
    let onTapBattery: (() -> Void)?
    let onTapOpenHomeScreenStudio: (() -> Void)?

    @State private var scrolledPageID: Int? = 0

    private let screenWidth: CGFloat = 211
    private let screenHeight: CGFloat = 421

    public init(
        overview: DeviceOverview?,
        topApps: [InstalledApp] = [],
        homeScreenLayout: HomeScreenLayout? = nil,
        client: NestraClient? = nil,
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
        return max(0, min(realPages.count - 1, scrolledPageID ?? 0))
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
                jumpToPage(pageIdx)
            }
        }
        .onChange(of: realPages.count) { _, newCount in
            if (scrolledPageID ?? 0) >= newCount {
                scrolledPageID = max(0, newCount - 1)
            }
        }
    }

    private func jumpToPage(_ target: Int) {
        let clamped = max(0, min(max(0, realPages.count - 1), target))
        guard clamped != safePageIndex else { return }
        withAnimation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.88)) {
            scrolledPageID = clamped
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
        let parallaxOffset: CGFloat = {
            guard !reduceMotion, realPages.count > 1 else { return 0 }
            let center = CGFloat(realPages.count - 1) / 2.0
            return (center - CGFloat(safePageIndex)) * 4.0
        }()

        return ZStack {
            // Layer 1: Real iPhone Wallpaper with subtle iOS Perspective Parallax
            if !isWaitingMode, let wp = wallpaperImage {
                Image(nsImage: wp)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: screenWidth + 36, height: screenHeight)
                    .offset(x: parallaxOffset)
                    .animation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.90), value: safePageIndex)
                    .frame(width: screenWidth, height: screenHeight)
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
            } else if isWaitingMode {
                LinearGradient(
                    colors: [
                        Color(red: 0.12, green: 0.14, blue: 0.17),
                        Color(red: 0.07, green: 0.08, blue: 0.10)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            } else {
                // Studio Desert Titanium / Midnight Aurora synthetic wallpaper for Experience Mode
                ZStack {
                    LinearGradient(
                        colors: [
                            Color(red: 0.13, green: 0.19, blue: 0.29),
                            Color(red: 0.22, green: 0.24, blue: 0.34),
                            Color(red: 0.12, green: 0.13, blue: 0.18)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    RadialGradient(
                        colors: [Color(red: 0.88, green: 0.45, blue: 0.30).opacity(0.45), .clear],
                        center: UnitPoint(x: 0.82, y: 0.24),
                        startRadius: 10,
                        endRadius: 185
                    )
                    RadialGradient(
                        colors: [Color(red: 0.26, green: 0.62, blue: 0.66).opacity(0.42), .clear],
                        center: UnitPoint(x: 0.18, y: 0.72),
                        startRadius: 10,
                        endRadius: 190
                    )
                }
                .frame(width: screenWidth + 36, height: screenHeight)
                .offset(x: parallaxOffset)
                .animation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.90), value: safePageIndex)
                .frame(width: screenWidth, height: screenHeight)
                .clipped()
            }

            // Layer 2: Status Bar + Dynamic Island + Paged Home Screen + Floating Dock
            VStack(spacing: 0) {
                statusBarAndDynamicIsland
                    .padding(.top, 8)

                if isWaitingMode || overview == nil {
                    waitingPlaceholder
                } else if !realPages.isEmpty, let layout = homeScreenLayout {
                    nativeSpringBoardPager(layout: layout)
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

    private var statusBarAndDynamicIsland: some View {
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
    }

    private var waitingPlaceholder: some View {
        VStack(spacing: 10) {
            Spacer()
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
            Spacer()
        }
    }

    // MARK: - Native 120Hz macOS Trackpad Paging Engine + Floating Real Dock & Scrubbable Page Dots

    private func nativeSpringBoardPager(layout: HomeScreenLayout) -> some View {
        let udid = overview?.device.udid
        let pages = layout.pages
        let rm = reduceMotion

        return ZStack(alignment: .bottom) {
            // Native 120Hz Horizontal Paged ScrollView (1:1 Mac Trackpad two-finger swipe + rubber-band edge bounce!)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 0) {
                    ForEach(Array(pages.enumerated()), id: \.offset) { idx, pageNodes in
                        singleRealPageView(pageNodes: pageNodes, udid: udid)
                            .frame(width: screenWidth)
                            .frame(maxHeight: .infinity, alignment: .top)
                            .scrollTransition(.interactive, axis: .horizontal) { content, phase in
                                content
                                    .scaleEffect(rm || phase.isIdentity ? 1.0 : 0.95)
                                    .opacity(phase.isIdentity ? 1.0 : 0.78)
                            }
                            .id(idx)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $scrolledPageID)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            // Bottom Floating Page Indicator Pill (Scrubbable!) + Real Physical iPhone Dock (Trackpad-Swipe Enabled!)
            VStack(spacing: 6) {
                if pages.count > 1 {
                    scrubbablePageIndicator(pageCount: pages.count)
                }

                if let client, !layout.dock.isEmpty {
                    floatingRealDock(dock: layout.dock, udid: udid, client: client)
                }
            }
            .padding(.bottom, 8)
            // Forward horizontal two-finger Trackpad swipes even when pointer is directly over the Dock or Page Dots!
            .background {
                TrackpadHorizontalSwipeCatcher { direction in
                    jumpToPage(safePageIndex + direction)
                }
            }
        }
    }

    private func singleRealPageView(pageNodes: [HomeScreenNode], udid: String?) -> some View {
        let widgets = pageNodes.filter { $0.type == "widget" }
        let gridNodes = Array(pageNodes.filter { $0.type != "widget" }.prefix(widgets.isEmpty ? 24 : 20))

        return VStack(spacing: 7) {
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
                            realAppNodeIcon(node: node, udid: udid, client: client, size: 28, showLabel: true, isDockItem: false)
                        }
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 11)
        .padding(.top, 10)
        .padding(.bottom, 78) // Clearance for floating Page Dots + Real Dock
    }

    /// Real iOS 15+ Scrubbable Page Indicator Pill (tap dot, click chevron, OR drag horizontally across dots to scrub!)
    private func scrubbablePageIndicator(pageCount: Int) -> some View {
        HStack(spacing: 5) {
            Button { jumpToPage(safePageIndex - 1) } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 7.5, weight: .bold))
                    .foregroundStyle(labelInk.opacity(safePageIndex > 0 ? 0.8 : 0.25))
                    .frame(width: 12, height: 14)
            }
            .buttonStyle(.plain)
            .disabled(safePageIndex == 0)

            GeometryReader { geo in
                HStack(spacing: 4.5) {
                    ForEach(0..<pageCount, id: \.self) { idx in
                        let active = idx == safePageIndex
                        Button { jumpToPage(idx) } label: {
                            Circle()
                                .fill(active ? NestColors.persimmon : labelInk.opacity(0.32))
                                .frame(width: active ? 5.0 : 3.6, height: active ? 5.0 : 3.6)
                                .padding(.vertical, 3)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 6)
                        .onChanged { value in
                            let w = max(1, geo.size.width)
                            let frac = max(0, min(0.999, value.location.x / w))
                            let idx = Int(frac * CGFloat(pageCount))
                            if idx != safePageIndex {
                                jumpToPage(idx)
                            }
                        }
                )
            }
            .frame(width: CGFloat(pageCount) * 9.5 + 4, height: 14)

            Button { jumpToPage(safePageIndex + 1) } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 7.5, weight: .bold))
                    .foregroundStyle(labelInk.opacity(safePageIndex < pageCount - 1 ? 0.8 : 0.25))
                    .frame(width: 12, height: 14)
            }
            .buttonStyle(.plain)
            .disabled(safePageIndex >= pageCount - 1)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 2)
        .background(.ultraThinMaterial, in: Capsule(style: .continuous))
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(onLightWallpaper ? Color.black.opacity(0.08) : Color.white.opacity(0.18), lineWidth: 0.5)
        )
        .help("双指左右滑动或拖动页码胶囊切屏")
    }

    private func floatingRealDock(dock: [HomeScreenNode], udid: String?, client: NestraClient) -> some View {
        HStack(spacing: 12) {
            ForEach(Array(dock.prefix(4).enumerated()), id: \.offset) { _, dockNode in
                DockHoverIconView(
                    node: dockNode,
                    udid: udid,
                    client: client,
                    isHighlighted: !(dockNode.bundleID ?? "").isEmpty && highlightedBundleID == dockNode.bundleID,
                    onTap: {
                        if let bid = dockNode.bundleID, let app = topApps.first(where: { $0.bundleID == bid }) {
                            onTapApp?(app)
                        } else {
                            onTapOpenHomeScreenStudio?()
                        }
                    }
                )
            }
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 7.5)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: onLightWallpaper
                            ? [Color.white.opacity(0.65), Color.black.opacity(0.10)]
                            : [Color.white.opacity(0.32), Color.white.opacity(0.10)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.65
                )
        )
        .shadow(color: .black.opacity(onLightWallpaper ? 0.10 : 0.28), radius: 10, y: 4)
        .padding(.horizontal, 10)
    }

    private func realAppNodeIcon(
        node: HomeScreenNode,
        udid: String?,
        client: NestraClient,
        size: CGFloat,
        showLabel: Bool,
        isDockItem: Bool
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
            if !isDockItem, let app = matchedInstalled {
                onHoverApp?(h ? app : nil)
            }
        }
    }

    private func realFolderIcon(node: HomeScreenNode, udid: String?, client: NestraClient) -> some View {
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
                        realAppNodeIcon(node: node, udid: udid, client: client, size: 30, showLabel: true, isDockItem: false)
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
                        realAppNodeIcon(node: node, udid: udid, client: client, size: 30, showLabel: false, isDockItem: true)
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

/// Isolated Dock icon with subtle macOS-grade hover elevation (zero parent redraw!).
private struct DockHoverIconView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let node: HomeScreenNode
    let udid: String?
    let client: NestraClient
    let isHighlighted: Bool
    let onTap: () -> Void

    @State private var isHovered = false

    var body: some View {
        let bid = node.bundleID ?? ""
        Group {
            if !bid.isEmpty {
                DeviceAppIconView(
                    bundleID: bid,
                    appName: node.displayName,
                    udid: udid,
                    client: client,
                    size: 31
                )
            } else {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.white.opacity(0.25))
                    .frame(width: 31, height: 31)
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 31 * 0.225, style: .continuous)
                .strokeBorder(isHighlighted ? NestColors.persimmon : Color.clear, lineWidth: 2)
        )
        .scaleEffect(!reduceMotion && (isHovered || isHighlighted) ? 1.09 : 1.0)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: isHovered || isHighlighted)
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
        .onHover { isHovered = $0 }
        .help(node.displayName)
    }
}

/// Lightweight AppKit bridge that catches ONLY horizontal two-finger Trackpad swipes when the cursor
/// rests directly over the Dock or Page Indicator (while passing clicks & vertical scroll 100% untouched!).
private struct TrackpadHorizontalSwipeCatcher: NSViewRepresentable {
    let onSwipePage: (Int) -> Void

    func makeNSView(context: Context) -> HorizontalSwipeNSView {
        let v = HorizontalSwipeNSView()
        v.onSwipePage = onSwipePage
        return v
    }

    func updateNSView(_ nsView: HorizontalSwipeNSView, context: Context) {
        nsView.onSwipePage = onSwipePage
    }

    final class HorizontalSwipeNSView: NSView {
        var onSwipePage: ((Int) -> Void)?
        private var monitor: Any?
        private var accumulatedX: CGFloat = 0
        private var triggeredInCurrentGesture = false

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window != nil && monitor == nil {
                monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
                    guard let self, let win = self.window, event.window === win else { return event }
                    let pt = self.convert(event.locationInWindow, from: nil)
                    guard self.bounds.contains(pt) else { return event }

                    let dx = event.scrollingDeltaX
                    let dy = event.scrollingDeltaY
                    guard abs(dx) > abs(dy) * 1.15 else { return event }

                    if !event.momentumPhase.isEmpty {
                        return nil
                    }
                    if event.phase == .began || event.phase == .mayBegin {
                        self.accumulatedX = 0
                        self.triggeredInCurrentGesture = false
                    }
                    if !self.triggeredInCurrentGesture {
                        self.accumulatedX += dx
                        if self.accumulatedX <= -18 {
                            self.triggeredInCurrentGesture = true
                            DispatchQueue.main.async { self.onSwipePage?(1) }
                        } else if self.accumulatedX >= 18 {
                            self.triggeredInCurrentGesture = true
                            DispatchQueue.main.async { self.onSwipePage?(-1) }
                        }
                    }
                    if event.phase == .ended || event.phase == .cancelled {
                        self.accumulatedX = 0
                        self.triggeredInCurrentGesture = false
                    }
                    return nil
                }
            } else if window == nil, let m = monitor {
                NSEvent.removeMonitor(m)
                monitor = nil
            }
        }

        override func viewWillMove(toWindow newWindow: NSWindow?) {
            super.viewWillMove(toWindow: newWindow)
            if newWindow == nil, let m = monitor {
                NSEvent.removeMonitor(m)
                monitor = nil
            }
        }
    }
}
