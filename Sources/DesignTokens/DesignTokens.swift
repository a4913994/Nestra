import AppKit
import SwiftUI

public enum AmbientTone: Sendable {
    case seaGlass
    case cobalt
    case iris
    case forest
}

/// Original "Obsidian Ink & Celadon" (松烟墨 × 青瓷釉) museum-grade mineral palette for NestClean:
/// - Zero cheap neon glows, zero CleanMyMac purple/pink, zero Yado warm terracotta
/// - Deep calm Obsidian Slate (#161A1E) in Dark & Rice-Paper Porcelain (#F5F6F3) in Light
/// - Solid tactile Porcelain Ivory / Obsidian Ink capsule primary actions
/// - Restrained low-saturation mineral semantics (Celadon / Slate Blue / Warm Sand / Mist)
public enum NestColors {
    // MARK: - Window & Bento Surfaces

    public static func windowTint(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.086, green: 0.102, blue: 0.118).opacity(0.89) // #161A1E Obsidian Slate
            : Color(red: 0.961, green: 0.965, blue: 0.953).opacity(0.91) // #F5F6F3 Rice-Paper Porcelain
    }

    public static func bentoTileFill(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.042)
            : Color.white.opacity(0.74)
    }

    public static func elevatedSurface(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.065)
            : Color.white.opacity(0.84)
    }

    public static func glassRowFill(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.032)
            : Color.white.opacity(0.60)
    }

    public static func cardFill(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.114, green: 0.133, blue: 0.153).opacity(0.94) // #1D2227 elevated obsidian
            : Color.white.opacity(0.94)
    }

    public static func sidebarFill(for scheme: ColorScheme) -> Color {
        bentoTileFill(for: scheme)
    }

    public static func railSurface(for scheme: ColorScheme) -> Color {
        bentoTileFill(for: scheme)
    }

    public static func hairline(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.075)
            : Color.black.opacity(0.075)
    }

    public static func hoverFill(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.055)
            : Color.black.opacity(0.04)
    }

    public static func selectionFill(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.085)
            : Color.black.opacity(0.065)
    }

    public static func rimStroke(for scheme: ColorScheme) -> LinearGradient {
        if scheme == .dark {
            return LinearGradient(
                colors: [Color.white.opacity(0.10), Color.white.opacity(0.04)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        return LinearGradient(
            colors: [Color.black.opacity(0.05), Color.black.opacity(0.08)],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    // MARK: - Solid Tactile Porcelain Ivory / Obsidian Ink Primary CTA (Zero Neon Glow)

    public static func primaryActionFill(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.949, green: 0.953, blue: 0.933) // #F2F3EE warm porcelain ivory
            : Color(red: 0.094, green: 0.110, blue: 0.125) // #181C20 deep obsidian ink
    }

    public static func primaryActionLabel(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.086, green: 0.102, blue: 0.118)
            : Color.white
    }

    public static func primaryGradient(for scheme: ColorScheme) -> LinearGradient {
        let c = primaryActionFill(for: scheme)
        return LinearGradient(colors: [c, c], startPoint: .top, endPoint: .bottom)
    }

    // MARK: - Low-Saturation Mineral Semantic Palette

    /// Celadon Glaze (青瓷釉) — signature brand accent, battery health, active tab underline, reclaim highlight
    public static let celadon = Color(nsColor: NSColor(name: nil) { app in
        app.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.388, green: 0.729, blue: 0.651, alpha: 1) // #63BAA6
            : NSColor(srgbRed: 0.165, green: 0.541, blue: 0.471, alpha: 1) // #2A8A78
    })

    /// Slate Mountain Blue (远山蓝) — Photos & Videos
    public static let cobalt = Color(nsColor: NSColor(name: nil) { app in
        app.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.420, green: 0.620, blue: 0.784, alpha: 1) // #6B9EC8
            : NSColor(srgbRed: 0.231, green: 0.455, blue: 0.651, alpha: 1) // #3B74A6
    })

    /// Warm Mineral Sand (暖砂岩) — Applications storage
    public static let sand = Color(nsColor: NSColor(name: nil) { app in
        app.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.784, green: 0.616, blue: 0.424, alpha: 1) // #C89D6C
            : NSColor(srgbRed: 0.659, green: 0.463, blue: 0.243, alpha: 1) // #A8763E
    })

    /// Neutral Mist Slate — System & Other
    public static let systemSlate = Color(nsColor: NSColor(name: nil) { app in
        app.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.361, green: 0.400, blue: 0.439, alpha: 1) // #5C6670
            : NSColor(srgbRed: 0.600, green: 0.635, blue: 0.667, alpha: 1) // #99A2AA
    })

    /// Muted Ochre — Real cautions
    public static let amber = Color(nsColor: NSColor(name: nil) { app in
        app.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.863, green: 0.678, blue: 0.341, alpha: 1) // #DCAD57
            : NSColor(srgbRed: 0.710, green: 0.455, blue: 0.082, alpha: 1) // #B57415
    })

    /// Muted Vermilion — Errors & destructive actions
    public static let coral = Color(nsColor: NSColor(name: nil) { app in
        app.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.878, green: 0.424, blue: 0.424, alpha: 1) // #E06C6C
            : NSColor(srgbRed: 0.769, green: 0.220, blue: 0.220, alpha: 1) // #C43838
    })

    // Compatibility aliases mapped cleanly to mineral palette
    public static let seaGlass = celadon
    public static let seaCyan = cobalt
    public static let iris = sand
    public static let forest = celadon
    public static let accent = celadon
    public static let emerald = celadon
    public static let glacier = cobalt
    public static let indigo = sand
    public static let brandAccent = celadon
    public static let statusOnline = celadon
    public static let statusCaution = amber
    public static let statusDanger = coral
    public static let darkroomCanvas = Color.black

    // MARK: - Typography Ink Hierarchy

    public static let textPrimary = Color.primary
    public static let textSecondary = Color.primary.opacity(0.64)
    public static let textTertiary = Color.primary.opacity(0.42)
    public static let barTrack = Color.primary.opacity(0.09)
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
