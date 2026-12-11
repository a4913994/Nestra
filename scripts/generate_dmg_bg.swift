#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

// Programmatically renders a commercial-grade 660x420 (@2x = 1320x840) Dark Aurora DMG installer background
// aligned with Liquid-Glass-Design-Spec (`surfaces.md §5`: icons at {176, 224} -> {484, 224}).
guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: generate_dmg_bg.swift <output.png>\n", stderr)
    exit(2)
}

let outPath = CommandLine.arguments[1]
let width = 1320
let height = 840

let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: width,
    pixelsHigh: height,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
)!

NSGraphicsContext.saveGraphicsState()
let ctx = NSGraphicsContext(bitmapImageRep: rep)!
NSGraphicsContext.current = ctx
let cg = ctx.cgContext

// Flip to top-left origin scaled 2x so coordinates match 660x420pt
cg.translateBy(x: 0, y: CGFloat(height))
cg.scaleBy(x: 2.0, y: -2.0)

let colorSpace = CGColorSpaceCreateDeviceRGB()

// 1. Anodized Obsidian base gradient
let bgGrad = CGGradient(
    colorsSpace: colorSpace,
    colors: [
        CGColor(red: 0.062, green: 0.068, blue: 0.085, alpha: 1.0),
        CGColor(red: 0.090, green: 0.095, blue: 0.115, alpha: 1.0),
    ] as CFArray,
    locations: [0.0, 1.0]
)!
cg.drawLinearGradient(bgGrad, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 0, y: 420), options: [])

// 2. Subtle Dark Micro-Aurora radial glows (cobalt + warm persimmon edge)
let topGlow = CGGradient(
    colorsSpace: colorSpace,
    colors: [
        CGColor(red: 0.24, green: 0.44, blue: 0.88, alpha: 0.22),
        CGColor(red: 0.24, green: 0.44, blue: 0.88, alpha: 0.0),
    ] as CFArray,
    locations: [0.0, 1.0]
)!
cg.drawRadialGradient(
    topGlow,
    startCenter: CGPoint(x: 330, y: 40),
    startRadius: 0,
    endCenter: CGPoint(x: 330, y: 60),
    endRadius: 340,
    options: [.drawsBeforeStartLocation]
)

let accentGlow = CGGradient(
    colorsSpace: colorSpace,
    colors: [
        CGColor(red: 0.88, green: 0.35, blue: 0.21, alpha: 0.12),
        CGColor(red: 0.88, green: 0.35, blue: 0.21, alpha: 0.0),
    ] as CFArray,
    locations: [0.0, 1.0]
)!
cg.drawRadialGradient(
    accentGlow,
    startCenter: CGPoint(x: 176, y: 224),
    startRadius: 0,
    endCenter: CGPoint(x: 176, y: 224),
    endRadius: 175,
    options: [.drawsBeforeStartLocation]
)

// 3. Minimalist dashed arrow from NestClean.app ({176, 224}) -> Applications ({484, 224})
cg.saveGState()
cg.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.28))
cg.setLineWidth(2.0)
cg.setLineCap(.round)
cg.setLineDash(phase: 0, lengths: [6, 6])
cg.move(to: CGPoint(x: 258, y: 210))
cg.addLine(to: CGPoint(x: 396, y: 210))
cg.strokePath()

// Arrowhead
cg.setLineDash(phase: 0, lengths: [])
cg.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.45))
cg.move(to: CGPoint(x: 386, y: 201))
cg.addLine(to: CGPoint(x: 398, y: 210))
cg.addLine(to: CGPoint(x: 386, y: 219))
cg.strokePath()
cg.restoreGState()

// 4. Typography (flip text back to normal upright coordinates)
cg.saveGState()
cg.translateBy(x: 0, y: 420)
cg.scaleBy(x: 1, y: -1)

let titleStyle = NSMutableParagraphStyle()
titleStyle.alignment = .center
let titleAttrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 22, weight: .semibold),
    .foregroundColor: NSColor(white: 0.96, alpha: 1.0),
    .paragraphStyle: titleStyle,
    .kern: -0.4,
]
NSString(string: "NestClean").draw(in: NSRect(x: 0, y: 342, width: 660, height: 32), withAttributes: titleAttrs)

let subAttrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 12.5, weight: .regular),
    .foregroundColor: NSColor(white: 0.68, alpha: 1.0),
    .paragraphStyle: titleStyle,
]
NSString(string: "将左侧图标拖入 Applications 即可完成安装").draw(in: NSRect(x: 0, y: 66, width: 660, height: 22), withAttributes: subAttrs)
cg.restoreGState()

NSGraphicsContext.restoreGraphicsState()

guard let pngData = rep.representation(using: .png, properties: [:]) else {
    fputs("Failed to encode PNG\n", stderr)
    exit(1)
}
try pngData.write(to: URL(fileURLWithPath: outPath))
