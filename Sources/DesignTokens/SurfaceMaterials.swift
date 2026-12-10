import SwiftUI

/// Whisper-quiet obsidian/porcelain background wash over native behind-window glass (0.0% idle CPU).
public struct AmbientBackdropView: View {
    @Environment(\.colorScheme) private var scheme
    let tone: AmbientTone

    public init(tone: AmbientTone = .seaGlass) {
        self.tone = tone
    }

    public var body: some View {
        ZStack {
            NestColors.windowTint(for: scheme)
            RadialGradient(
                colors: [
                    NestColors.celadon.opacity(scheme == .dark ? 0.055 : 0.045),
                    Color.clear
                ],
                center: UnitPoint(x: 0.22, y: 0.14),
                startRadius: 20,
                endRadius: 540
            )
        }
        .allowsHitTesting(false)
    }
}

/// Quiet museum-grade Bento tile (subtle 4% elevation, crisp 0.5pt border, zero heavy glow).
public struct NestBentoTileModifier: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    let cornerRadius: CGFloat
    let padding: CGFloat

    public init(cornerRadius: CGFloat = 12, padding: CGFloat = 16) {
        self.cornerRadius = cornerRadius
        self.padding = padding
    }

    public func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(NestColors.bentoTileFill(for: scheme))
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(NestColors.hairline(for: scheme), lineWidth: 0.75)
            )
    }
}

public struct NestGlassCardModifier: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    let cornerRadius: CGFloat
    let padding: CGFloat

    public init(cornerRadius: CGFloat = NestRadius.card, padding: CGFloat = NestSpacing.md) {
        self.cornerRadius = cornerRadius
        self.padding = padding
    }

    public func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(NestColors.bentoTileFill(for: scheme))
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(NestColors.hairline(for: scheme), lineWidth: 0.75)
            )
    }
}

/// Elevated floating sheet/popover glass surface.
public struct NestFloatingGlassModifier: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    let cornerRadius: CGFloat

    public init(cornerRadius: CGFloat = NestRadius.modal) {
        self.cornerRadius = cornerRadius
    }

    public func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(NestColors.cardFill(for: scheme))
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(NestColors.rimStroke(for: scheme), lineWidth: 0.75)
            )
            .shadow(color: .black.opacity(scheme == .dark ? 0.50 : 0.16), radius: 32, y: 14)
    }
}

/// Tactile solid Porcelain Ivory (Dark) / Obsidian Ink (Light) capsule primary CTA — zero cheap neon glow.
public struct NestPrimaryButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var isEnabled
    let compact: Bool

    public init(compact: Bool = false) {
        self.compact = compact
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(compact ? NestFont.captionMedium : NestFont.bodyMedium)
            .foregroundStyle(isEnabled ? NestColors.primaryActionLabel(for: scheme) : NestColors.textTertiary)
            .padding(.horizontal, compact ? 14 : 18)
            .padding(.vertical, compact ? 6 : 8)
            .background {
                Capsule()
                    .fill(
                        isEnabled
                            ? NestColors.primaryActionFill(for: scheme).opacity(configuration.isPressed ? 0.85 : 1.0)
                            : NestColors.elevatedSurface(for: scheme)
                    )
            }
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(NestMotion.snappy, value: configuration.isPressed)
    }
}

public typealias NestHeroPillButtonStyle = NestPrimaryButtonStyle
public typealias NestEmeraldButtonStyle = NestPrimaryButtonStyle

/// Quiet secondary capsule/rounded control button.
public struct NestSubtleGlassButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var scheme
    let compact: Bool

    public init(compact: Bool = false) {
        self.compact = compact
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(compact ? NestFont.captionMedium : NestFont.bodyMedium)
            .foregroundStyle(NestColors.textPrimary)
            .padding(.horizontal, compact ? 12 : 15)
            .padding(.vertical, compact ? 5.5 : 7.5)
            .background(
                Capsule()
                    .fill(configuration.isPressed ? NestColors.selectionFill(for: scheme) : NestColors.elevatedSurface(for: scheme))
            )
            .overlay(
                Capsule()
                    .strokeBorder(NestColors.hairline(for: scheme), lineWidth: 0.75)
            )
            .scaleEffect(configuration.isPressed ? 0.985 : 1.0)
            .animation(NestMotion.snappy, value: configuration.isPressed)
    }
}

/// Subtle hairline divider (0.5pt).
public struct NestHairlineDivider: View {
    @Environment(\.colorScheme) private var scheme
    let vertical: Bool

    public init(vertical: Bool = false) {
        self.vertical = vertical
    }

    public var body: some View {
        Rectangle()
            .fill(NestColors.hairline(for: scheme))
            .frame(width: vertical ? 0.5 : nil, height: vertical ? nil : 0.5)
    }
}

/// Restrained mineral checkbox.
public struct NestCheckCircle: View {
    @Environment(\.colorScheme) private var scheme
    let isSelected: Bool

    public init(isSelected: Bool) {
        self.isSelected = isSelected
    }

    public var body: some View {
        ZStack {
            if isSelected {
                RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                    .fill(NestColors.celadon)
                    .frame(width: 16, height: 16)
                Image(systemName: "checkmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white)
            } else {
                RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                    .fill(Color.clear)
                    .frame(width: 16, height: 16)
                    .overlay(
                        RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                            .strokeBorder(NestColors.textTertiary.opacity(0.65), lineWidth: 1.1)
                    )
            }
        }
    }
}

/// Minimal celadon switch.
public struct NestMinimalSwitch: View {
    @Environment(\.colorScheme) private var scheme
    @Binding var isOn: Bool

    public init(isOn: Binding<Bool>) {
        self._isOn = isOn
    }

    public var body: some View {
        Button {
            withAnimation(NestMotion.snappy) { isOn.toggle() }
        } label: {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule()
                    .fill(isOn ? NestColors.celadon : NestColors.elevatedSurface(for: scheme))
                    .frame(width: 32, height: 18)
                    .overlay(
                        Capsule().strokeBorder(
                            isOn ? Color.clear : NestColors.hairline(for: scheme),
                            lineWidth: 0.75
                        )
                    )
                Circle()
                    .fill(Color.white)
                    .frame(width: 14, height: 14)
                    .shadow(color: .black.opacity(0.18), radius: 1, y: 0.5)
                    .padding(2)
            }
        }
        .buttonStyle(.plain)
    }
}

public struct NestCategoryIconBadge: View {
    @Environment(\.colorScheme) private var scheme
    let symbol: String
    let tint: Color

    public init(symbol: String, tint: Color) {
        self.symbol = symbol
        self.tint = tint
    }

    public var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(tint.opacity(scheme == .dark ? 0.14 : 0.11))
                .frame(width: 32, height: 32)
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(tint)
        }
    }
}

public extension View {
    func nestBentoTile(cornerRadius: CGFloat = 12, padding: CGFloat = 16) -> some View {
        modifier(NestBentoTileModifier(cornerRadius: cornerRadius, padding: padding))
    }

    func nestGlassCard(cornerRadius: CGFloat = NestRadius.card, padding: CGFloat = NestSpacing.md) -> some View {
        modifier(NestGlassCardModifier(cornerRadius: cornerRadius, padding: padding))
    }

    func nestFloatingGlass(cornerRadius: CGFloat = NestRadius.modal) -> some View {
        modifier(NestFloatingGlassModifier(cornerRadius: cornerRadius))
    }
}
