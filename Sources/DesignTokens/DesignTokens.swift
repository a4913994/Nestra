import AppKit
import SwiftUI

public enum AmbientTone: Sendable {
    case seaGlass
    case cobalt
    case iris
    case forest
}

public enum SpaceBlockCategory: Sendable, Equatable {
    case app
    case otherApps
    case photos
    case system
    case available
}

/// Original "Warm Titanium & Signal Persimmon" (暖钛宣纸 × 阳极曜石 × 釉瓷朱砂) industrial palette for NestClean:
/// Inspired by precision industrial instruments (Leica / Braun / Apple Hardware):
/// - Warm Alabaster Titanium (#F6F5F1) in Light & Anodized Obsidian (#121316) in Dark
/// - Single <2% Signal Persimmon (#E05A36 / #C94826) precision accent for active dot, focus ring & tray counter
/// - Quiet architectural mineral tones for the Interactive Spatial Treemap
public enum NestColors {
    // MARK: - Window & Precision Surfaces

    public static func windowTint(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.071, green: 0.075, blue: 0.086).opacity(0.91) // #121316 Anodized Obsidian
            : Color(red: 0.965, green: 0.961, blue: 0.945).opacity(0.93) // #F6F5F1 Warm Alabaster Titanium
    }

    public static func bentoTileFill(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.042)
            : Color.white.opacity(0.78)
    }

    public static func elevatedSurface(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.065)
            : Color.white.opacity(0.86)
    }

    public static func glassRowFill(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.032)
            : Color.white.opacity(0.62)
    }

    public static func cardFill(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.106, green: 0.110, blue: 0.125).opacity(0.96) // #1B1C20 precision dark surface
            : Color.white.opacity(0.96)
    }

    public static func sidebarFill(for scheme: ColorScheme) -> Color { bentoTileFill(for: scheme) }
    public static func railSurface(for scheme: ColorScheme) -> Color { bentoTileFill(for: scheme) }

    public static func hairline(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.085)
            : Color(red: 0.10, green: 0.10, blue: 0.12).opacity(0.085)
    }

    public static func hoverFill(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.06)
            : Color.black.opacity(0.04)
    }

    public static func selectionFill(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.09)
            : Color.black.opacity(0.06)
    }

    public static func rimStroke(for scheme: ColorScheme) -> LinearGradient {
        if scheme == .dark {
            return LinearGradient(
                colors: [Color.white.opacity(0.11), Color.white.opacity(0.04)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        return LinearGradient(
            colors: [Color.black.opacity(0.06), Color.black.opacity(0.09)],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    // MARK: - Treemap Architectural Tile Tones (Calibrated for Both Light & Dark Modes)

    public static func treemapFill(for category: SpaceBlockCategory, scheme: ColorScheme, emphasized: Bool) -> Color {
        let boost: Double = emphasized ? 0.08 : 0.0
        if scheme == .dark {
            switch category {
            case .app:
                return Color(red: 0.21, green: 0.22, blue: 0.26).opacity(0.88 + boost)
            case .otherApps:
                return Color(red: 0.18, green: 0.19, blue: 0.22).opacity(0.82 + boost)
            case .photos:
                return Color(red: 0.17, green: 0.24, blue: 0.30).opacity(0.88 + boost)
            case .system:
                return Color(red: 0.14, green: 0.15, blue: 0.17).opacity(0.86 + boost)
            case .available:
                return Color.white.opacity(emphasized ? 0.05 : 0.02)
            }
        } else {
            switch category {
            case .app:
                return Color(red: 0.99, green: 0.99, blue: 0.98).opacity(emphasized ? 1.0 : 0.92)
            case .otherApps:
                return Color(red: 0.93, green: 0.92, blue: 0.90).opacity(emphasized ? 1.0 : 0.92)
            case .photos:
                return Color(red: 0.89, green: 0.93, blue: 0.96).opacity(emphasized ? 1.0 : 0.94)
            case .system:
                return Color(red: 0.88, green: 0.88, blue: 0.86).opacity(emphasized ? 1.0 : 0.90)
            case .available:
                return Color.black.opacity(emphasized ? 0.03 : 0.012)
            }
        }
    }

    // MARK: - Solid Tactile Primary CTA (Warm Alabaster in Dark / Deep Charcoal Ink in Light)

    public static func primaryActionFill(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.957, green: 0.953, blue: 0.937) // #F4F3EF warm titanium white
            : Color(red: 0.094, green: 0.098, blue: 0.106) // #18191B deep charcoal ink
    }

    public static func primaryActionLabel(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.071, green: 0.075, blue: 0.086)
            : Color.white
    }

    public static func primaryGradient(for scheme: ColorScheme) -> LinearGradient {
        let c = primaryActionFill(for: scheme)
        return LinearGradient(colors: [c, c], startPoint: .top, endPoint: .bottom)
    }

    // MARK: - Signature <2% Signal Persimmon & Quiet Mineral Semantics

    /// Signal Persimmon (釉瓷朱砂) — precision instrument focal dot (<2% area)
    public static let persimmon = Color(nsColor: NSColor(name: nil) { app in
        app.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.878, green: 0.353, blue: 0.212, alpha: 1) // #E05A36
            : NSColor(srgbRed: 0.788, green: 0.282, blue: 0.149, alpha: 1) // #C94826
    })

    /// Muted Celadon Sage — Battery health & verified status
    public static let celadon = Color(nsColor: NSColor(name: nil) { app in
        app.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.369, green: 0.710, blue: 0.612, alpha: 1) // #5EB59C
            : NSColor(srgbRed: 0.149, green: 0.518, blue: 0.431, alpha: 1) // #26846E
    })

    /// Slate Blue — Photos & Media accent
    public static let cobalt = Color(nsColor: NSColor(name: nil) { app in
        app.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.420, green: 0.616, blue: 0.784, alpha: 1) // #6B9DC8
            : NSColor(srgbRed: 0.216, green: 0.443, blue: 0.635, alpha: 1) // #3771A2
    })

    /// Warm Titanium Sand — Apps accent
    public static let sand = Color(nsColor: NSColor(name: nil) { app in
        app.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.761, green: 0.620, blue: 0.443, alpha: 1)
            : NSColor(srgbRed: 0.612, green: 0.451, blue: 0.251, alpha: 1)
    })

    public static let systemSlate = Color(nsColor: NSColor(name: nil) { app in
        app.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.38, green: 0.40, blue: 0.44, alpha: 1)
            : NSColor(srgbRed: 0.58, green: 0.60, blue: 0.62, alpha: 1)
    })

    public static let amber = Color(nsColor: NSColor(name: nil) { app in
        app.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.875, green: 0.675, blue: 0.322, alpha: 1)
            : NSColor(srgbRed: 0.710, green: 0.455, blue: 0.082, alpha: 1)
    })

    public static let coral = Color(nsColor: NSColor(name: nil) { app in
        app.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.886, green: 0.404, blue: 0.404, alpha: 1)
            : NSColor(srgbRed: 0.769, green: 0.200, blue: 0.200, alpha: 1)
    })

    // Backwards-compatible aliases
    public static let seaGlass = persimmon
    public static let seaCyan = cobalt
    public static let iris = sand
    public static let forest = celadon
    public static let accent = persimmon
    public static let emerald = celadon
    public static let glacier = cobalt
    public static let indigo = sand
    public static let brandAccent = persimmon
    public static let statusOnline = celadon
    public static let statusCaution = amber
    public static let statusDanger = coral
    public static let darkroomCanvas = Color.black

    // MARK: - Typography Ink Hierarchy

    public static let textPrimary = Color.primary
    public static let textSecondary = Color.primary.opacity(0.62)
    public static let textTertiary = Color.primary.opacity(0.42)
    public static let barTrack = Color.primary.opacity(0.085)
}

public enum NestSpacing {
    public static let xxs: CGFloat = 4
    public static let xs: CGFloat = 8
    public static let sm: CGFloat = 12
    public static let md: CGFloat = 16
    public static let lg: CGFloat = 24
    public static let xl: CGFloat = 32
}

public enum NestRadius {
    public static let control: CGFloat = 8
    public static let inner: CGFloat = 10
    public static let card: CGFloat = 12
    public static let modal: CGFloat = 16
}

public enum NestMotion {
    public static var drawer: Animation { .easeOut(duration: 0.20) }
    public static var standard: Animation { .easeOut(duration: 0.18) }
    public static var snappy: Animation { .easeOut(duration: 0.12) }
}
