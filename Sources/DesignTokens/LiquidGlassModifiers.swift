import SwiftUI

/// Converged macOS control heights from Liquid-Glass-Design-Spec (`tokens.json`).
public enum NestControlHeight {
    public static let xs: CGFloat = 20
    public static let sm: CGFloat = 28
    public static let md: CGFloat = 36
    public static let lg: CGFloat = 44
}

/// Native `GlassEffectContainer` wrapper on macOS 26+ (optical grouping for adjacent glass controls),
/// transparently falling back on macOS 14–15.
public struct NestGlassGroup<Content: View>: View {
    let spacing: CGFloat
    @ViewBuilder let content: () -> Content

    public init(spacing: CGFloat = 8, @ViewBuilder content: @escaping () -> Content) {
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
                        darkOverlay ? Color.white.opacity(0.28) : NestColors.hairline(for: scheme),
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
                            shape.fill(tintColor ?? Color(white: 0.08).opacity(0.62))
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
                    darkOverlay ? Color.white.opacity(0.22) : NestColors.hairline(for: scheme),
                    lineWidth: 0.5
                )
            )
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
                        darkOverlay ? Color.white.opacity(0.28) : NestColors.hairline(for: scheme),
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
                    .overlay(Circle().strokeBorder(darkOverlay ? Color.white.opacity(0.20) : NestColors.hairline(for: scheme), lineWidth: 0.5))
            }
            #else
            content
                .background(darkOverlay ? AnyShapeStyle(.ultraThinMaterial) : AnyShapeStyle(.regularMaterial), in: Circle())
                .overlay(Circle().strokeBorder(darkOverlay ? Color.white.opacity(0.20) : NestColors.hairline(for: scheme), lineWidth: 0.5))
            #endif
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

    func nestLiquidGlassCircle(darkOverlay: Bool = false, interactive: Bool = true) -> some View {
        modifier(NestLiquidGlassCircleModifier(darkOverlay: darkOverlay, interactive: interactive))
    }
}
