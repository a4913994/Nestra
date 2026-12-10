import CoreGraphics
import DesignTokens
import DeviceModels
import IPCClient
import SwiftUI

/// Input block for the pure Squarified Treemap spatial storage engine.
public struct SpaceTreemapItem: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let detail: String
    public let bytes: Int64
    public let displayBytes: Int64
    public let category: SpaceBlockCategory
    public let bundleID: String?
    public let symbol: String?

    public init(
        id: String,
        title: String,
        detail: String,
        bytes: Int64,
        displayBytes: Int64? = nil,
        category: SpaceBlockCategory,
        bundleID: String? = nil,
        symbol: String? = nil
    ) {
        self.id = id
        self.title = title
        self.detail = detail
        self.bytes = max(0, bytes)
        self.displayBytes = max(0, displayBytes ?? bytes)
        self.category = category
        self.bundleID = bundleID
        self.symbol = symbol
    }
}

public struct SpaceTreemapRect: Identifiable, Equatable, Sendable {
    public var id: String { item.id }
    public let item: SpaceTreemapItem
    public let rect: CGRect
}

/// Pure, deterministic Squarified Treemap layout algorithm (Bruls–Huizing–van Wijk):
/// Produces balanced, non-overlapping, gap-padded architectural storage blocks proportional to real bytes.
public enum SpaceTreemapLayout {
    public static func layout(
        items: [SpaceTreemapItem],
        in bounds: CGRect,
        gap: CGFloat = 6
    ) -> [SpaceTreemapRect] {
        guard bounds.width > 20, bounds.height > 20 else { return [] }
        let positive = items.filter { $0.bytes > 0 }.sorted { $0.bytes > $1.bytes }
        guard !positive.isEmpty else { return [] }

        let totalBytes = Double(positive.reduce(Int64(0)) { $0 + $1.bytes })
        guard totalBytes > 0 else { return [] }

        let totalArea = Double(bounds.width * bounds.height)
        let weighted: [(SpaceTreemapItem, Double)] = positive.map {
            ($0, Double($0.bytes) / totalBytes * totalArea)
        }

        var result: [SpaceTreemapRect] = []
        squarify(remaining: weighted, rect: bounds, out: &result)

        let halfGap = gap / 2
        return result.map { entry in
            let inset = entry.rect.insetBy(dx: halfGap, dy: halfGap)
            let safe = CGRect(
                x: inset.origin.x,
                y: inset.origin.y,
                width: max(4, inset.width),
                height: max(4, inset.height)
            )
            return SpaceTreemapRect(item: entry.item, rect: safe)
        }
    }

    private static func squarify(
        remaining: [(SpaceTreemapItem, Double)],
        rect: CGRect,
        out: inout [SpaceTreemapRect]
    ) {
        guard !remaining.isEmpty, rect.width > 1, rect.height > 1 else { return }
        if remaining.count == 1 {
            out.append(SpaceTreemapRect(item: remaining[0].0, rect: rect))
            return
        }

        let shortSide = Double(min(rect.width, rect.height))
        var row: [(SpaceTreemapItem, Double)] = [remaining[0]]
        var idx = 1

        while idx < remaining.count {
            let candidate = row + [remaining[idx]]
            if worstAspectRatio(row: candidate, side: shortSide) <= worstAspectRatio(row: row, side: shortSide) {
                row = candidate
                idx += 1
            } else {
                break
            }
        }

        let rowArea = row.reduce(0.0) { $0 + $1.1 }
        let horizontal = rect.width >= rect.height

        if horizontal {
            let colWidth = CGFloat(rowArea / Double(rect.height))
            var y = rect.minY
            for (item, area) in row {
                let h = CGFloat(area / Double(max(1, colWidth)))
                out.append(SpaceTreemapRect(item: item, rect: CGRect(x: rect.minX, y: y, width: colWidth, height: h)))
                y += h
            }
            let nextRect = CGRect(x: rect.minX + colWidth, y: rect.minY, width: max(0, rect.width - colWidth), height: rect.height)
            squarify(remaining: Array(remaining[idx...]), rect: nextRect, out: &out)
        } else {
            let rowHeight = CGFloat(rowArea / Double(rect.width))
            var x = rect.minX
            for (item, area) in row {
                let w = CGFloat(area / Double(max(1, rowHeight)))
                out.append(SpaceTreemapRect(item: item, rect: CGRect(x: x, y: rect.minY, width: w, height: rowHeight)))
                x += w
            }
            let nextRect = CGRect(x: rect.minX, y: rect.minY + rowHeight, width: rect.width, height: max(0, rect.height - rowHeight))
            squarify(remaining: Array(remaining[idx...]), rect: nextRect, out: &out)
        }
    }

    private static func worstAspectRatio(row: [(SpaceTreemapItem, Double)], side: Double) -> Double {
        let sum = row.reduce(0.0) { $0 + $1.1 }
        guard sum > 0, side > 0 else { return .greatestFiniteMagnitude }
        let s2 = side * side
        let sum2 = sum * sum
        var worst = 0.0
        for (_, area) in row where area > 0 {
            let r1 = (s2 * area) / sum2
            let r2 = sum2 / (s2 * area)
            worst = max(worst, max(r1, r2))
        }
        return worst
    }
}

/// Interactive Spatial Storage Map (Direct Manipulation Treemap):
/// - Displays real iPhone storage as proportional architectural blocks with real HD App PNG icons
/// - Bidirectional hover sync with the live iPhone screen on the right
/// - Clicking an App block stages/unstages it straight into the cross-page Staging Tray
public struct InteractiveSpaceMapView: View {
    @Environment(\.colorScheme) private var scheme
    let items: [SpaceTreemapItem]
    let udid: String?
    let client: NestCleanClient
    let stagedBundleIDs: Set<String>
    @Binding var highlightedBundleID: String?
    @Binding var hoveredItem: SpaceTreemapItem?
    let onTapItem: (SpaceTreemapItem) -> Void

    public init(
        items: [SpaceTreemapItem],
        udid: String?,
        client: NestCleanClient,
        stagedBundleIDs: Set<String>,
        highlightedBundleID: Binding<String?>,
        hoveredItem: Binding<SpaceTreemapItem?>,
        onTapItem: @escaping (SpaceTreemapItem) -> Void
    ) {
        self.items = items
        self.udid = udid
        self.client = client
        self.stagedBundleIDs = stagedBundleIDs
        self._highlightedBundleID = highlightedBundleID
        self._hoveredItem = hoveredItem
        self.onTapItem = onTapItem
    }

    public var body: some View {
        GeometryReader { geo in
            let tiles = SpaceTreemapLayout.layout(
                items: items,
                in: CGRect(origin: .zero, size: geo.size),
                gap: 6
            )
            ZStack(alignment: .topLeading) {
                ForEach(tiles) { tile in
                    tileView(tile)
                        .frame(width: tile.rect.width, height: tile.rect.height)
                        .position(x: tile.rect.midX, y: tile.rect.midY)
                }
            }
        }
    }

    private func tileView(_ tile: SpaceTreemapRect) -> some View {
        let item = tile.item
        let isHovered = hoveredItem?.id == item.id || (item.bundleID != nil && highlightedBundleID == item.bundleID)
        let isStaged = item.bundleID.map { stagedBundleIDs.contains($0) } ?? false
        let w = tile.rect.width
        let h = tile.rect.height
        let showFull = w >= 118 && h >= 76
        let showMedium = !showFull && w >= 68 && h >= 52

        return ZStack(alignment: .topLeading) {
            if item.category == .available {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(NestColors.treemapFill(for: .available, scheme: scheme, emphasized: isHovered))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(
                                NestColors.textTertiary.opacity(isHovered ? 0.55 : 0.30),
                                style: StrokeStyle(lineWidth: 1, dash: [4, 3])
                            )
                    )
            } else {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(NestColors.treemapFill(for: item.category, scheme: scheme, emphasized: isHovered))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(
                                isStaged
                                    ? NestColors.persimmon
                                    : (isHovered ? NestColors.persimmon.opacity(0.65) : NestColors.hairline(for: scheme)),
                                lineWidth: isStaged ? 1.5 : (isHovered ? 1.2 : 0.75)
                            )
                    )
            }

            // Adaptive content density based on exact rectangle dimensions (0 overflow / 0 overlap!)
            if showFull {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .top) {
                        if let bid = item.bundleID {
                            DeviceAppIconView(bundleID: bid, appName: item.title, udid: udid, client: client, size: 28)
                        } else if let sym = item.symbol {
                            Image(systemName: sym)
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(categoryIconColor(item.category))
                                .frame(width: 24, height: 24)
                        }
                        Spacer()
                        if isStaged {
                            Circle()
                                .fill(NestColors.persimmon)
                                .frame(width: 8, height: 8)
                        }
                    }

                    Spacer(minLength: 4)

                    Text(item.title)
                        .font(NestFont.bodyMedium)
                        .foregroundStyle(item.category == .available ? NestColors.textSecondary : NestColors.textPrimary)
                        .lineLimit(1)
                    Text(ByteFormat.gbString(item.displayBytes))
                        .font(NestFont.captionMedium)
                        .foregroundStyle(item.category == .available ? NestColors.celadon : NestColors.textSecondary)
                        .lineLimit(1)
                }
                .padding(11)
            } else if showMedium {
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        if let bid = item.bundleID {
                            DeviceAppIconView(bundleID: bid, appName: item.title, udid: udid, client: client, size: 20)
                        } else if let sym = item.symbol {
                            Image(systemName: sym)
                                .font(.system(size: 12))
                                .foregroundStyle(categoryIconColor(item.category))
                        }
                        Spacer()
                        if isStaged {
                            Circle().fill(NestColors.persimmon).frame(width: 6, height: 6)
                        }
                    }
                    Spacer(minLength: 0)
                    Text(ByteFormat.gbString(item.displayBytes))
                        .font(NestFont.captionMedium)
                        .foregroundStyle(NestColors.textPrimary)
                        .lineLimit(1)
                }
                .padding(8)
            } else if w >= 30 && h >= 30 {
                if let bid = item.bundleID {
                    DeviceAppIconView(bundleID: bid, appName: item.title, udid: udid, client: client, size: 18)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let sym = item.symbol {
                    Image(systemName: sym)
                        .font(.system(size: 11))
                        .foregroundStyle(categoryIconColor(item.category))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .onTapGesture { onTapItem(item) }
        .onHover { hovering in
            if hovering {
                hoveredItem = item
                highlightedBundleID = item.bundleID
            } else {
                if hoveredItem?.id == item.id { hoveredItem = nil }
                if item.bundleID != nil && highlightedBundleID == item.bundleID { highlightedBundleID = nil }
            }
        }
    }

    private func categoryIconColor(_ category: SpaceBlockCategory) -> Color {
        switch category {
        case .app: return NestColors.sand
        case .otherApps: return NestColors.textSecondary
        case .photos: return NestColors.cobalt
        case .system: return NestColors.textTertiary
        case .available: return NestColors.celadon
        }
    }
}
