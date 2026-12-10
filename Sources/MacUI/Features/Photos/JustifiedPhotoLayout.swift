import CoreGraphics
import Foundation

public struct PhotoLayoutItem: Identifiable, Sendable {
    public let id: String
    public let aspectRatio: CGFloat // width / height

    public init(id: String, aspectRatio: CGFloat) {
        self.id = id
        self.aspectRatio = max(0.55, min(2.2, aspectRatio))
    }
}

public struct JustifiedPhotoRow: Identifiable, Sendable {
    public let id: Int
    public let height: CGFloat
    public let items: [(item: PhotoLayoutItem, width: CGFloat)]
}

/// Pure-value aspect-ratio row packer (Justified Photo Wall like Yado & Apple Photos)
/// so rows align flush on both edges without cropping subjects into rigid squares.
public enum JustifiedPhotoPacker {
    public static func pack(
        items: [PhotoLayoutItem],
        containerWidth: CGFloat,
        targetRowHeight: CGFloat = 178,
        spacing: CGFloat = 8
    ) -> [JustifiedPhotoRow] {
        guard containerWidth > 120, !items.isEmpty else { return [] }

        var rows: [JustifiedPhotoRow] = []
        var current: [PhotoLayoutItem] = []
        var currentRatioSum: CGFloat = 0

        for item in items {
            current.append(item)
            currentRatioSum += item.aspectRatio
            let availableWidth = containerWidth - CGFloat(max(0, current.count - 1)) * spacing
            let idealRowHeight = availableWidth / max(0.1, currentRatioSum)

            if idealRowHeight <= targetRowHeight {
                let rowHeight = max(110, min(targetRowHeight * 1.15, idealRowHeight))
                let sized = current.map { ($0, max(60, rowHeight * $0.aspectRatio)) }
                rows.append(JustifiedPhotoRow(id: rows.count, height: rowHeight, items: sized))
                current = []
                currentRatioSum = 0
            }
        }

        if !current.isEmpty {
            let rowHeight = targetRowHeight
            let sized = current.map { ($0, min(containerWidth, max(80, rowHeight * $0.aspectRatio))) }
            rows.append(JustifiedPhotoRow(id: rows.count, height: rowHeight, items: sized))
        }
        return rows
    }
}
