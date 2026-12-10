#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

// Generates a crisp macOS squircle AppIcon.iconset (16..1024px) for NestClean.
guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: generate_icon.swift <output.iconset>\n", stderr)
    exit(1)
}

let iconsetURL = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: iconsetURL, withIntermediateDirectories: true)

let specs: [(name: String, px: Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024),
]

func renderIcon(size: Int) -> Data? {
    let s = CGFloat(size)
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: size,
        pixelsHigh: size,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else { return nil }

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    guard let ctx = NSGraphicsContext.current?.cgContext else { return nil }

    // macOS HIG icon canvas margin (~10% inset for continuous squircle)
    let inset = s * 0.095
    let rect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let corner = rect.width * 0.225
    let squircle = CGPath(roundedRect: rect, cornerWidth: corner, cornerHeight: corner, transform: nil)

    // Subtle elevation shadow
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.02), blur: s * 0.04, color: NSColor.black.withAlphaComponent(0.28).cgColor)
    ctx.addPath(squircle)
    ctx.setFillColor(NSColor(srgbRed: 0.08, green: 0.34, blue: 0.35, alpha: 1).cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    // Deep teal vertical metallic gradient inside squircle
    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.clip()
    let colors = [
        NSColor(srgbRed: 0.14, green: 0.56, blue: 0.54, alpha: 1).cgColor,
        NSColor(srgbRed: 0.07, green: 0.32, blue: 0.34, alpha: 1).cgColor,
        NSColor(srgbRed: 0.05, green: 0.17, blue: 0.21, alpha: 1).cgColor,
    ] as CFArray
    if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0.0, 0.55, 1.0]) {
        ctx.drawLinearGradient(
            grad,
            start: CGPoint(x: rect.midX, y: rect.maxY),
            end: CGPoint(x: rect.midX, y: rect.minY),
            options: []
        )
    }

    // Subtle specular top rim
    ctx.addPath(squircle)
    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.26).cgColor)
    ctx.setLineWidth(max(1, s * 0.012))
    ctx.strokePath()

    // Crisp geometric iPhone silhouette centered inside squircle
    let phoneW = rect.width * 0.38
    let phoneH = rect.height * 0.62
    let phoneRect = CGRect(
        x: rect.midX - phoneW / 2,
        y: rect.midY - phoneH / 2,
        width: phoneW,
        height: phoneH
    )
    let phonePath = CGPath(roundedRect: phoneRect, cornerWidth: phoneW * 0.22, cornerHeight: phoneW * 0.22, transform: nil)
    ctx.setFillColor(NSColor.white.withAlphaComponent(0.94).cgColor)
    ctx.addPath(phonePath)
    ctx.fillPath()

    // Inner dark glass screen
    let screenInset = phoneW * 0.09
    let screenRect = phoneRect.insetBy(dx: screenInset, dy: screenInset)
    let screenPath = CGPath(roundedRect: screenRect, cornerWidth: screenRect.width * 0.16, cornerHeight: screenRect.width * 0.16, transform: nil)
    ctx.setFillColor(NSColor(srgbRed: 0.06, green: 0.22, blue: 0.26, alpha: 1).cgColor)
    ctx.addPath(screenPath)
    ctx.fillPath()

    // Dynamic Island pill
    let islandW = screenRect.width * 0.38
    let islandH = max(2, screenRect.height * 0.06)
    let islandRect = CGRect(
        x: screenRect.midX - islandW / 2,
        y: screenRect.maxY - screenRect.height * 0.12,
        width: islandW,
        height: islandH
    )
    ctx.setFillColor(NSColor.black.cgColor)
    ctx.addPath(CGPath(roundedRect: islandRect, cornerWidth: islandH / 2, cornerHeight: islandH / 2, transform: nil))
    ctx.fillPath()

    // Clean check-sparkle emblem inside screen
    let checkRadius = screenRect.width * 0.26
    let center = CGPoint(x: screenRect.midX, y: screenRect.midY - screenRect.height * 0.04)
    ctx.setFillColor(NSColor(srgbRed: 0.28, green: 0.80, blue: 0.74, alpha: 1).cgColor)
    ctx.fillEllipse(in: CGRect(x: center.x - checkRadius, y: center.y - checkRadius, width: checkRadius * 2, height: checkRadius * 2))

    ctx.setStrokeColor(NSColor.white.cgColor)
    ctx.setLineWidth(max(1.5, s * 0.022))
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.beginPath()
    ctx.move(to: CGPoint(x: center.x - checkRadius * 0.42, y: center.y + checkRadius * 0.02))
    ctx.addLine(to: CGPoint(x: center.x - checkRadius * 0.10, y: center.y - checkRadius * 0.30))
    ctx.addLine(to: CGPoint(x: center.x + checkRadius * 0.45, y: center.y + checkRadius * 0.34))
    ctx.strokePath()

    ctx.restoreGState()
    NSGraphicsContext.restoreGraphicsState()

    return rep.representation(using: .png, properties: [:])
}

for spec in specs {
    if let data = renderIcon(size: spec.px) {
        try data.write(to: iconsetURL.appendingPathComponent(spec.name))
    }
}
