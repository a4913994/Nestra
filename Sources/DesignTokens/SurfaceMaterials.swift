import SwiftUI

/// Pure, whisper-quiet warm titanium / anodized obsidian canvas wash with subtle static top luminance
/// so foreground macOS 26+ Liquid Glass controls have authentic optical refraction depth (0.0% idle CPU).
public struct AmbientBackdropView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let tone: AmbientTone

    public init(tone: AmbientTone = .seaGlass) {
        self.tone = tone
    }

    public var body: some View {
        ZStack {
            NestColors.windowTint(for: scheme)
            if !reduceTransparency {
                RadialGradient(
                    colors: [
                        scheme == .dark
                            ? Color(red: 0.24, green: 0.34, blue: 0.56).opacity(0.085)
                            : Color(red: 0.90, green: 0.87, blue: 0.82).opacity(0.32),
                        .clear,
                    ],
                    center: .top,
                    startRadius: 20,
                    endRadius: 460
                )
            }
        }
        .allowsHitTesting(false)
    }
}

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
            .shadow(color: .black.opacity(scheme == .dark ? 0.52 : 0.16), radius: 32, y: 14)
    }
}

/// Solid tactile Warm Alabaster (Dark) / Charcoal Ink (Light) capsule primary CTA (4-state reduceMotion compliant).
public struct NestPrimaryButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let compact: Bool

    public init(compact: Bool = false) {
        self.compact = compact
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(compact ? NestFont.captionMedium : NestFont.bodyMedium)
            .foregroundStyle(isEnabled ? NestColors.primaryActionLabel(for: scheme) : NestColors.textTertiary)
            .padding(.horizontal, compact ? 14 : 18)
            .frame(height: compact ? NestControlHeight.sm : NestControlHeight.md)
            .background {
                Capsule(style: .continuous)
                    .fill(
                        isEnabled
                            ? NestColors.primaryActionFill(for: scheme).opacity(configuration.isPressed ? 0.85 : 1.0)
                            : NestColors.elevatedSurface(for: scheme)
                    )
            }
            .scaleEffect(!reduceMotion && configuration.isPressed ? 0.985 : 1.0)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.09), value: configuration.isPressed)
    }
}

public typealias NestHeroPillButtonStyle = NestPrimaryButtonStyle
public typealias NestEmeraldButtonStyle = NestPrimaryButtonStyle

/// Native macOS 26+ Liquid Glass Secondary Capsule Button (4-state fallback + reduceMotion compliant).
public struct NestSubtleGlassButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let compact: Bool

    public init(compact: Bool = false) {
        self.compact = compact
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(compact ? NestFont.captionMedium : NestFont.bodyMedium)
            .foregroundStyle(isEnabled ? NestColors.textPrimary : NestColors.textTertiary)
            .padding(.horizontal, compact ? 12 : 15)
            .frame(height: compact ? NestControlHeight.sm : NestControlHeight.md)
            .nestLiquidGlassCapsule(interactive: isEnabled)
            .opacity(isEnabled ? (configuration.isPressed ? 0.88 : 1.0) : 0.55)
            .scaleEffect(!reduceMotion && configuration.isPressed ? 0.985 : 1.0)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.09), value: configuration.isPressed)
    }
}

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

/// Precision industrial checkbox (Signal Persimmon checked state).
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
                    .fill(NestColors.persimmon)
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
