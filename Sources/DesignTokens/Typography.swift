import SwiftUI

/// Strict 5-tier Chinese + Latin desktop typography scale for NestClean.
/// Never drops below 11.5pt so Chinese strokes stay crisp on macOS Retina & standard displays.
public enum NestFont {
    /// Sculptural hero numeric display (e.g. "25.1 GB")
    public static let heroMetric = Font.system(size: 34, weight: .light, design: .default).monospacedDigit()
    /// Workspace or sheet page title
    public static let pageTitle = Font.system(size: 20, weight: .semibold, design: .default)
    /// Primary list row titles, section headings, primary CTA labels
    public static let rowTitle = Font.system(size: 13.5, weight: .medium, design: .default)
    /// Primary list row numeric values (right-aligned sizes, percentages)
    public static let rowMetric = Font.system(size: 13.5, weight: .medium, design: .default).monospacedDigit()
    /// Comfortable reading body copy & secondary controls
    public static let body = Font.system(size: 12.5, weight: .regular, design: .default)
    /// Body-sized emphasized label (buttons, active tab pills)
    public static let bodyMedium = Font.system(size: 12.5, weight: .medium, design: .default)
    /// Metadata, timestamps, counts (strict 11.5pt floor for Chinese clarity)
    public static let caption = Font.system(size: 11.5, weight: .regular, design: .default)
    /// Caption-sized medium label / numeric metadata
    public static let captionMedium = Font.system(size: 11.5, weight: .medium, design: .default).monospacedDigit()
    /// Technical paths, checksums, keyboard shortcut hints (11.5pt floor)
    public static let mono = Font.system(size: 11.5, weight: .regular, design: .monospaced)
}
