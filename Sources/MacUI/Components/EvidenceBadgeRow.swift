import DesignTokens
import DeviceModels
import SwiftUI

public struct EvidenceBadgeRow: View {
    let item: EvidenceItem

    public init(item: EvidenceItem) {
        self.item = item
    }

    private var badgeLabel: String {
        switch item.kind {
        case .observation: return "观测事实"
        case .derivation: return "算法推导"
        case .inference: return "启发推断"
        case .unknown: return "待确认"
        }
    }

    private var badgeColor: Color {
        switch item.kind {
        case .observation: return .green
        case .derivation: return .blue
        case .inference: return .orange
        case .unknown: return .secondary
        }
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text(badgeLabel)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(badgeColor)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(badgeColor.opacity(0.14), in: Capsule())

                Text(item.source)
                    .font(.caption2.monospaced())
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Text(item.summary)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color(nsColor: .quaternaryLabelColor).opacity(0.14), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
    }
}
