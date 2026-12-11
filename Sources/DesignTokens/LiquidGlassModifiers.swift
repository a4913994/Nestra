import SwiftUI

/// Converged macOS control heights & radii from Duoasa/Liquid-Glass-Design-Spec (`tokens.json`).
public enum NestControlHeight {
    public static let xs: CGFloat = 20
    public static let sm: CGFloat = 28
    public static let md: CGFloat = 36
    public static let lg: CGFloat = 44
}

public enum NestGlassRadius {
    public static let xs: CGFloat = 8
    public static let sm: CGFloat = 10
    public static let md: CGFloat = 12
    public static let lg: CGFloat = 14
    public static let xl: CGFloat = 16
    public static let xxl: CGFloat = 22
}

/// Native `GlassEffectContainer` wrapper on macOS 26+ (optical grouping for adjacent glass controls),
/// transparently falling back on macOS 14–15.
public struct NestGlassGroup<Content: View>: View {
    let spacing: CGFloat
    @ViewBuilder let content: () -> Content

    public init(spacing: CGFloat = 10, @ViewBuilder content: @escaping () -> Content) {
        self.spacing = spacing
        self.content = content
    }

    public var body: some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) {
                content()
            }
        } else {
            content()
        }
        #else
        content()
        #endif
    }
}

/// Four-state macOS 26+ Liquid Glass capsule surface following Duoasa/Liquid-Glass-Design-Spec:
/// 1. macOS 26+ & !reduceTransparency -> native `.glassEffect` (with macOS 27 `separatesTint` dark split-composition)
/// 2. macOS 14–15 & !reduceTransparency -> `.regularMaterial` / `.ultraThinMaterial` + 0.5pt rim
/// 3. reduceTransparency -> solid high-contrast fill + 0.5pt border
/// 4. reduceMotion -> zero hover/press scale animations
public struct NestLiquidGlassCapsuleModifier: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    let darkOverlay: Bool
    let interactive: Bool
    let tintColor: Color?

    public init(darkOverlay: Bool = false, interactive: Bool = false, tintColor: Color? = nil) {
        self.darkOverlay = darkOverlay
        self.interactive = interactive
        self.tintColor = tintColor
    }

    public func body(content: Content) -> some View {
        let shape = Capsule(style: .continuous)
        if reduceTransparency {
            content
                .background(
                    shape.fill(
                        darkOverlay
                            ? Color(white: 0.14)
                            : (scheme == .dark ? Color(white: 0.16) : Color.white)
                    )
                )
                .overlay(
                    shape.strokeBorder(
                        darkOverlay ? Color.white.opacity(0.30) : NestColors.hairline(for: scheme),
                        lineWidth: 0.5
                    )
                )
        } else {
            #if compiler(>=6.2)
            if #available(macOS 26.0, *) {
                if darkOverlay {
                    // macOS 27 separatesTint rule: draw dark tint underneath, then clear refractive glass on top!
                    content
                        .background {
                            shape.fill(tintColor ?? Color(white: 0.08).opacity(0.64))
                        }
                        .glassEffect(
                            interactive ? .clear.interactive(true) : .clear,
                            in: shape
                        )
                        .overlay {
                            if contrast == .increased {
                                shape.strokeBorder(Color.white.opacity(0.30), lineWidth: 0.5)
                            }
                        }
                } else {
                    let baseGlass: Glass = {
                        if let tintColor {
                            return interactive ? .regular.tint(tintColor).interactive(true) : .regular.tint(tintColor)
                        }
                        return interactive ? .regular.interactive(true) : .regular
                    }()
                    content
                        .glassEffect(baseGlass, in: shape)
                        .overlay {
                            if contrast == .increased {
                                shape.strokeBorder(NestColors.hairline(for: scheme), lineWidth: 0.5)
                            }
                        }
                }
            } else {
                legacyMaterialCapsule(content: content, shape: shape)
            }
            #else
            legacyMaterialCapsule(content: content, shape: shape)
            #endif
        }
    }

    private func legacyMaterialCapsule(content: Content, shape: Capsule) -> some View {
        content
            .background(darkOverlay ? AnyShapeStyle(.ultraThinMaterial) : AnyShapeStyle(.regularMaterial), in: shape)
            .overlay(
                shape.strokeBorder(
                    darkOverlay ? Color.white.opacity(0.24) : NestColors.hairline(for: scheme),
                    lineWidth: 0.5
                )
            )
    }
}

/// Four-state macOS 26+ Liquid Glass native `RoundedRectangle(cornerRadius:, style: .continuous)` modifier.
/// Used for `44pt / radius.lg (14pt)` Primary/Secondary Glass Buttons & compact `36pt / 10pt` glass actions.
public struct NestLiquidGlassRoundedRectModifier: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    let cornerRadius: CGFloat
    let darkOverlay: Bool
    let interactive: Bool
    let tintColor: Color?

    public init(
        cornerRadius: CGFloat = NestGlassRadius.lg,
        darkOverlay: Bool = false,
        interactive: Bool = true,
        tintColor: Color? = nil
    ) {
        self.cornerRadius = cornerRadius
        self.darkOverlay = darkOverlay
        self.interactive = interactive
        self.tintColor = tintColor
    }

    public func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if reduceTransparency {
            content
                .background(
                    shape.fill(
                        tintColor ?? (darkOverlay
                            ? Color(white: 0.14)
                            : (scheme == .dark ? Color(white: 0.16) : Color.white))
                    )
                )
                .overlay(
                    shape.strokeBorder(
                        darkOverlay ? Color.white.opacity(0.30) : NestColors.hairline(for: scheme),
                        lineWidth: 0.5
                    )
                )
        } else {
            #if compiler(>=6.2)
            if #available(macOS 26.0, *) {
                if darkOverlay {
                    content
                        .background { shape.fill(tintColor ?? Color(white: 0.08).opacity(0.64)) }
                        .glassEffect(interactive ? .clear.interactive(true) : .clear, in: shape)
                        .overlay {
                            if contrast == .increased {
                                shape.strokeBorder(Color.white.opacity(0.30), lineWidth: 0.5)
                            }
                        }
                } else {
                    let baseGlass: Glass = {
                        if let tintColor {
                            return interactive ? .clear.tint(tintColor).interactive(true) : .clear.tint(tintColor)
                        }
                        return interactive ? .regular.interactive(true) : .regular
                    }()
                    content
                        .glassEffect(baseGlass, in: shape)
                        .overlay {
                            if contrast == .increased {
                                shape.strokeBorder(NestColors.hairline(for: scheme), lineWidth: 0.5)
                            }
                        }
                }
            } else {
                content
                    .background(darkOverlay ? AnyShapeStyle(.ultraThinMaterial) : AnyShapeStyle(.regularMaterial), in: shape)
                    .overlay(shape.strokeBorder(darkOverlay ? Color.white.opacity(0.24) : NestColors.hairline(for: scheme), lineWidth: 0.5))
            }
            #else
            content
                .background(darkOverlay ? AnyShapeStyle(.ultraThinMaterial) : AnyShapeStyle(.regularMaterial), in: shape)
                .overlay(shape.strokeBorder(darkOverlay ? Color.white.opacity(0.24) : NestColors.hairline(for: scheme), lineWidth: 0.5))
            #endif
        }
    }
}

/// Four-state macOS 26+ Liquid Glass Circle surface (for 28×28 / 38×38 floating icon buttons).
public struct NestLiquidGlassCircleModifier: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    let darkOverlay: Bool
    let interactive: Bool

    public init(darkOverlay: Bool = false, interactive: Bool = true) {
        self.darkOverlay = darkOverlay
        self.interactive = interactive
    }

    public func body(content: Content) -> some View {
        if reduceTransparency {
            content
                .background(
                    Circle().fill(darkOverlay ? Color(white: 0.16) : NestColors.elevatedSurface(for: scheme))
                )
                .overlay(
                    Circle().strokeBorder(
                        darkOverlay ? Color.white.opacity(0.30) : NestColors.hairline(for: scheme),
                        lineWidth: 0.5
                    )
                )
        } else {
            #if compiler(>=6.2)
            if #available(macOS 26.0, *) {
                if darkOverlay {
                    content
                        .background { Circle().fill(Color(white: 0.08).opacity(0.58)) }
                        .glassEffect(interactive ? .clear.interactive(true) : .clear, in: Circle())
                } else {
                    content
                        .glassEffect(interactive ? .regular.interactive(true) : .regular, in: Circle())
                }
            } else {
                content
                    .background(darkOverlay ? AnyShapeStyle(.ultraThinMaterial) : AnyShapeStyle(.regularMaterial), in: Circle())
                    .overlay(Circle().strokeBorder(darkOverlay ? Color.white.opacity(0.24) : NestColors.hairline(for: scheme), lineWidth: 0.5))
            }
            #else
            content
                .background(darkOverlay ? AnyShapeStyle(.ultraThinMaterial) : AnyShapeStyle(.regularMaterial), in: Circle())
                .overlay(Circle().strokeBorder(darkOverlay ? Color.white.opacity(0.24) : NestColors.hairline(for: scheme), lineWidth: 0.5))
            #endif
        }
    }
}

/// Luminous Liquid Glass Micro-Badge (`components.md §3`):
/// - Height: `NestControlHeight.xs` (`20pt`), `Capsule(style: .continuous)`, horizontal padding `8pt`
/// - Typography: `10pt semibold`
/// - Material: `.glassEffect(.clear.tint(tint.opacity(0.32)), in: Capsule())` on macOS 26+, solid fallback on reduceTransparency
public struct NestGlassMicroBadge: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    let text: String
    let tint: Color
    let systemImage: String?

    public init(_ text: String, tint: Color, systemImage: String? = nil) {
        self.text = text
        self.tint = tint
        self.systemImage = systemImage
    }

    public var body: some View {
        let label = HStack(spacing: 3.5) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 8.5, weight: .semibold))
            }
            Text(text)
                .font(.system(size: 10, weight: .semibold))
                .lineLimit(1)
        }
        .foregroundStyle(reduceTransparency ? Color.white : (scheme == .dark ? Color.white.opacity(0.95) : tint))
        .padding(.horizontal, 8)
        .frame(height: NestControlHeight.xs)

        if reduceTransparency {
            label.background(Capsule(style: .continuous).fill(tint))
        } else {
            #if compiler(>=6.2)
            if #available(macOS 26.0, *) {
                label
                    .background(Capsule(style: .continuous).fill(tint.opacity(scheme == .dark ? 0.24 : 0.13)))
                    .glassEffect(.clear.tint(tint.opacity(scheme == .dark ? 0.28 : 0.14)), in: Capsule(style: .continuous))
            } else {
                label
                    .background(Capsule(style: .continuous).fill(tint.opacity(scheme == .dark ? 0.22 : 0.13)))
                    .overlay(Capsule(style: .continuous).strokeBorder(tint.opacity(0.32), lineWidth: 0.5))
            }
            #else
            label
                .background(Capsule(style: .continuous).fill(tint.opacity(scheme == .dark ? 0.22 : 0.13)))
                .overlay(Capsule(style: .continuous).strokeBorder(tint.opacity(0.32), lineWidth: 0.5))
            #endif
        }
    }
}

/// Luminous 6×6 Status Pill Indicator Dot (`components.md §2`: `shadow radius 3, opacity 0.65`).
public struct NestStatusGlowDot: View {
    let color: Color

    public init(_ color: Color) {
        self.color = color
    }

    public var body: some View {
        Circle()
            .fill(color)
            .frame(width: 6, height: 6)
            .shadow(color: color.opacity(0.65), radius: 3, x: 0, y: 0)
    }
}

/// Single-layer non-glass Inset Reading Card (`components.md §4` — NEVER glass-on-glass!):
/// - Converged `radius.lg = 14pt`, matte inset fill (high-contrast opaque on `reduceTransparency`), `0.5pt` hairline outline.
public struct NestInsetCard<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    let padding: CGFloat
    let accentStroke: Color?
    @ViewBuilder let content: () -> Content

    public init(padding: CGFloat = 14, accentStroke: Color? = nil, @ViewBuilder content: @escaping () -> Content) {
        self.padding = padding
        self.accentStroke = accentStroke
        self.content = content
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: NestGlassRadius.lg, style: .continuous)
        let fill: Color = {
            if reduceTransparency {
                return scheme == .dark ? Color(white: 0.14) : Color.white
            }
            return scheme == .dark ? Color.black.opacity(0.24) : Color.white.opacity(0.76)
        }()
        let strokeColor: Color = {
            if let accentStroke { return accentStroke }
            if contrast == .increased {
                return scheme == .dark ? Color.white.opacity(0.30) : Color.black.opacity(0.28)
            }
            return scheme == .dark ? Color.white.opacity(0.075) : Color.black.opacity(0.08)
        }()

        content()
            .padding(padding)
            .background(shape.fill(fill))
            .overlay(shape.strokeBorder(strokeColor, lineWidth: 0.5))
    }
}

/// Converged `0.5pt` inset hairline divider inside `NestInsetCard` (`components.md §4`: `10pt` horizontal inset).
public struct NestInsetHairline: View {
    @Environment(\.colorScheme) private var scheme

    public init() {}

    public var body: some View {
        Rectangle()
            .fill(scheme == .dark ? Color.white.opacity(0.075) : Color.black.opacity(0.08))
            .frame(height: 0.5)
            .padding(.horizontal, 10)
    }
}

/// Soft vertical scroll edge fade mask (`components.md §4`: `8pt` top fade, `14pt` bottom fade)
/// so scrollable inspector/modal content never looks abruptly hard-clipped.
public struct NestScrollEdgeFadeModifier: ViewModifier {
    let topFade: CGFloat
    let bottomFade: CGFloat

    public init(topFade: CGFloat = 8, bottomFade: CGFloat = 14) {
        self.topFade = topFade
        self.bottomFade = bottomFade
    }

    public func body(content: Content) -> some View {
        content.mask {
            GeometryReader { geo in
                let h = max(1, geo.size.height)
                let topStop = min(0.12, topFade / h)
                let botStop = max(0.88, 1.0 - bottomFade / h)
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0),
                        .init(color: .black, location: topStop),
                        .init(color: .black, location: botStop),
                        .init(color: .clear, location: 1),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
        }
    }
}

public extension View {
    func nestLiquidGlassCapsule(
        darkOverlay: Bool = false,
        interactive: Bool = false,
        tint: Color? = nil
    ) -> some View {
        modifier(NestLiquidGlassCapsuleModifier(darkOverlay: darkOverlay, interactive: interactive, tintColor: tint))
    }

    func nestLiquidGlassRoundedRect(
        cornerRadius: CGFloat = NestGlassRadius.lg,
        darkOverlay: Bool = false,
        interactive: Bool = true,
        tint: Color? = nil
    ) -> some View {
        modifier(NestLiquidGlassRoundedRectModifier(cornerRadius: cornerRadius, darkOverlay: darkOverlay, interactive: interactive, tintColor: tint))
    }

    func nestLiquidGlassCircle(darkOverlay: Bool = false, interactive: Bool = true) -> some View {
        modifier(NestLiquidGlassCircleModifier(darkOverlay: darkOverlay, interactive: interactive))
    }

    func nestScrollEdgeFade(top: CGFloat = 8, bottom: CGFloat = 14) -> some View {
        modifier(NestScrollEdgeFadeModifier(topFade: top, bottomFade: bottom))
    }
}

// MARK: - Streaming Motion Primitives (Zero Raw Fractions, Zero Idle CPU when unmounted, 100% reduceMotion-safe!)

/// Safari/Linear-grade 2pt luminous hairline progress sweep along a toolbar divider:
/// - Smoothly fills with a traveling specular highlight while streaming
/// - Flashes Celadon completion glow when `isCompleting == true`
/// - Mount ONLY while active/completing so settled idle CPU stays strictly 0.0%!
public struct NestLiquidProgressHairline: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let progress: Double
    let isCompleting: Bool
    let tint: Color

    @State private var shimmerOffset: CGFloat = -0.3

    public init(progress: Double, isCompleting: Bool = false, tint: Color = NestColors.persimmon) {
        self.progress = progress
        self.isCompleting = isCompleting
        self.tint = tint
    }

    public var body: some View {
        let clamped = max(0.06, min(1.0, isCompleting ? 1.0 : progress))
        let activeColor = isCompleting ? NestColors.celadon : tint

        GeometryReader { geo in
            let fillW = max(18, geo.size.width * CGFloat(clamped))
            ZStack(alignment: .leading) {
                Rectangle()
                    .fill(activeColor.opacity(0.12))
                ZStack(alignment: .leading) {
                    LinearGradient(
                        colors: [activeColor.opacity(0.75), activeColor],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    if !reduceMotion && !isCompleting {
                        LinearGradient(
                            colors: [.clear, Color.white.opacity(0.65), .clear],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .frame(width: 72)
                        .offset(x: shimmerOffset * fillW)
                    }
                }
                .frame(width: fillW)
                .clipShape(Capsule(style: .continuous))
                .shadow(color: activeColor.opacity(0.45), radius: 4, y: 0)
                .animation(reduceMotion ? nil : .spring(response: 0.44, dampingFraction: 0.88), value: clamped)
            }
        }
        .frame(height: 2)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.linear(duration: 1.25).repeatForever(autoreverses: false)) {
                shimmerOffset = 1.15
            }
        }
    }
}

/// Sleek circular progress arc wrapping a 28×28 Liquid Glass circle button while streaming.
public struct NestCircularProgressRing: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let progress: Double
    let isCompleted: Bool
    let tint: Color

    public init(progress: Double, isCompleted: Bool = false, tint: Color = NestColors.persimmon) {
        self.progress = progress
        self.isCompleted = isCompleted
        self.tint = tint
    }

    public var body: some View {
        let clamped = max(0.08, min(1.0, isCompleted ? 1.0 : progress))
        let color = isCompleted ? NestColors.celadon : tint
        Circle()
            .trim(from: 0, to: CGFloat(clamped))
            .stroke(color, style: StrokeStyle(lineWidth: 1.75, lineCap: .round))
            .rotationEffect(.degrees(-90))
            .padding(1)
            .shadow(color: color.opacity(0.45), radius: 2.5)
            .animation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.88), value: clamped)
    }
}

/// 3-bar fluid wave indicator replacing raw "10/40" counters in section headers (zero CPU when unmounted).
public struct NestStreamingWaveIndicator: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let tint: Color
    @State private var pulsing = false

    public init(tint: Color = NestColors.persimmon) {
        self.tint = tint
    }

    public var body: some View {
        HStack(spacing: 2.2) {
            ForEach(0..<3, id: \.self) { idx in
                let activeHeight: CGFloat = idx == 1 ? 10 : 7
                let restHeight: CGFloat = idx == 1 ? 4 : 5
                Capsule(style: .continuous)
                    .fill(tint.opacity(0.85))
                    .frame(width: 2.2, height: reduceMotion ? 7 : (pulsing ? activeHeight : restHeight))
                    .animation(
                        reduceMotion
                            ? nil
                            : .easeInOut(duration: 0.55)
                                .repeatForever(autoreverses: true)
                                .delay(Double(idx) * 0.14),
                        value: pulsing
                    )
            }
        }
        .frame(height: 11)
        .onAppear {
            if !reduceMotion { pulsing = true }
        }
    }
}

/// Soft breathing skeleton shimmer capsule replacing static "统计中" text while sizes stream in.
public struct NestShimmerBar: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let width: CGFloat
    let height: CGFloat
    @State private var glow = false

    public init(width: CGFloat = 46, height: CGFloat = 11) {
        self.width = width
        self.height = height
    }

    public var body: some View {
        Capsule(style: .continuous)
            .fill(
                scheme == .dark
                    ? Color.white.opacity(reduceMotion ? 0.10 : (glow ? 0.16 : 0.07))
                    : Color.black.opacity(reduceMotion ? 0.08 : (glow ? 0.13 : 0.05))
            )
            .frame(width: width, height: height)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 0.85).repeatForever(autoreverses: true)) {
                    glow = true
                }
            }
    }
}
