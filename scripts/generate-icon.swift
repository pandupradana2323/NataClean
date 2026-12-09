#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: generate-icon.swift <output-icns-path>\n", stderr)
    exit(1)
}

let outputIcnsPath = CommandLine.arguments[1]
let fm = FileManager.default
let tempDir = fm.temporaryDirectory.appendingPathComponent("nataclean-icon-\(UUID().uuidString)", isDirectory: true)
let iconsetDir = tempDir.appendingPathComponent("AppIcon.iconset", isDirectory: true)

try fm.createDirectory(at: iconsetDir, withIntermediateDirectories: true)
defer { try? fm.removeItem(at: tempDir) }

let specs: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

func drawSparkle(in ctx: CGContext, center: CGPoint, radius: CGFloat, color: CGColor) {
    let inner = radius * 0.28
    let path = CGMutablePath()
    path.move(to: CGPoint(x: center.x, y: center.y + radius))
    path.addQuadCurve(to: CGPoint(x: center.x + radius, y: center.y), control: CGPoint(x: center.x + inner, y: center.y + inner))
    path.addQuadCurve(to: CGPoint(x: center.x, y: center.y - radius), control: CGPoint(x: center.x + inner, y: center.y - inner))
    path.addQuadCurve(to: CGPoint(x: center.x - radius, y: center.y), control: CGPoint(x: center.x - inner, y: center.y - inner))
    path.addQuadCurve(to: CGPoint(x: center.x, y: center.y + radius), control: CGPoint(x: center.x - inner, y: center.y + inner))
    path.closeSubpath()

    ctx.saveGState()
    ctx.setFillColor(color)
    ctx.addPath(path)
    ctx.fillPath()
    ctx.restoreGState()
}

func renderIcon(pixelSize: Int, to url: URL) throws {
    let size = CGFloat(pixelSize)
    guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
          let ctx = CGContext(
              data: nil,
              width: pixelSize,
              height: pixelSize,
              bitsPerComponent: 8,
              bytesPerRow: 0,
              space: colorSpace,
              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
          ) else {
        throw NSError(domain: "IconGen", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to create CGContext"])
    }

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    // macOS app icon squircle padding (~10% inset)
    let inset = size * 0.08
    let cardRect = CGRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
    let cornerRadius = cardRect.width * 0.225
    let squirclePath = CGPath(roundedRect: cardRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

    // Subtle drop shadow under squircle
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -size * 0.02), blur: size * 0.04, color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.28))
    ctx.setFillColor(CGColor(red: 0.06, green: 0.56, blue: 0.62, alpha: 1.0))
    ctx.addPath(squirclePath)
    ctx.fillPath()
    ctx.restoreGState()

    // Clip to squircle and draw rich teal-to-indigo gradient
    ctx.saveGState()
    ctx.addPath(squirclePath)
    ctx.clip()

    let colors = [
        CGColor(red: 0.04, green: 0.72, blue: 0.68, alpha: 1.0),
        CGColor(red: 0.08, green: 0.45, blue: 0.85, alpha: 1.0),
        CGColor(red: 0.24, green: 0.27, blue: 0.78, alpha: 1.0)
    ] as CFArray
    let locations: [CGFloat] = [0.0, 0.55, 1.0]
    if let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: locations) {
        ctx.drawLinearGradient(
            gradient,
            start: CGPoint(x: cardRect.minX, y: cardRect.maxY),
            end: CGPoint(x: cardRect.maxX, y: cardRect.minY),
            options: []
        )
    }

    // Subtle top highlight glow
    let highlightColors = [
        CGColor(red: 1, green: 1, blue: 1, alpha: 0.24),
        CGColor(red: 1, green: 1, blue: 1, alpha: 0.0)
    ] as CFArray
    if let highlight = CGGradient(colorsSpace: colorSpace, colors: highlightColors, locations: [0.0, 1.0]) {
        ctx.drawRadialGradient(
            highlight,
            startCenter: CGPoint(x: size * 0.32, y: size * 0.78),
            startRadius: 0,
            endCenter: CGPoint(x: size * 0.32, y: size * 0.78),
            endRadius: size * 0.55,
            options: []
        )
    }
    ctx.restoreGState()

    // Crisp inner border highlight
    ctx.saveGState()
    ctx.addPath(squirclePath)
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.22))
    ctx.setLineWidth(max(1, size * 0.012))
    ctx.strokePath()
    ctx.restoreGState()

    // Geometric disk + sweeping ring motif + sparkles
    let center = CGPoint(x: size * 0.5, y: size * 0.47)
    let ringRadius = size * 0.23
    ctx.saveGState()
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.92))
    ctx.setLineWidth(max(1.5, size * 0.055))
    ctx.setLineCap(.round)
    ctx.addArc(center: center, radius: ringRadius, startAngle: .pi * 0.18, endAngle: .pi * 1.65, clockwise: false)
    ctx.strokePath()
    ctx.restoreGState()

    // Sparkles representing clean Mac
    let white = CGColor(red: 1, green: 1, blue: 1, alpha: 0.98)
    let softWhite = CGColor(red: 0.85, green: 0.98, blue: 1.0, alpha: 0.92)
    drawSparkle(in: ctx, center: CGPoint(x: size * 0.52, y: size * 0.50), radius: size * 0.14, color: white)
    drawSparkle(in: ctx, center: CGPoint(x: size * 0.70, y: size * 0.70), radius: size * 0.085, color: softWhite)
    drawSparkle(in: ctx, center: CGPoint(x: size * 0.31, y: size * 0.67), radius: size * 0.055, color: softWhite)

    guard let image = ctx.makeImage() else {
        throw NSError(domain: "IconGen", code: 2, userInfo: [NSLocalizedDescriptionKey: "Failed to make CGImage"])
    }
    let bitmapRep = NSBitmapImageRep(cgImage: image)
    guard let pngData = bitmapRep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "IconGen", code: 3, userInfo: [NSLocalizedDescriptionKey: "Failed to encode PNG"])
    }
    try pngData.write(to: url)
}

for (filename, px) in specs {
    try renderIcon(pixelSize: px, to: iconsetDir.appendingPathComponent(filename))
}

let outputURL = URL(fileURLWithPath: outputIcnsPath)
try fm.createDirectory(at: outputURL.deletingLastPathComponent(), withIntermediateDirectories: true)

let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", iconsetDir.path, "-o", outputURL.path]
try process.run()
process.waitUntilExit()

if process.terminationStatus != 0 {
    fputs("iconutil failed with exit code \(process.terminationStatus)\n", stderr)
    exit(process.terminationStatus)
}
