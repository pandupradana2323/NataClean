#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

enum BannerTheme {
    case dark
    case light
}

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

func drawAppIcon(in ctx: CGContext, rect: CGRect, colorSpace: CGColorSpace) {
    let cornerRadius = rect.width * 0.225
    let squirclePath = CGPath(roundedRect: rect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

    // Soft shadow
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -rect.height * 0.04),
        blur: rect.width * 0.10,
        color: CGColor(red: 0.03, green: 0.20, blue: 0.35, alpha: 0.32)
    )
    ctx.setFillColor(CGColor(red: 0.06, green: 0.56, blue: 0.62, alpha: 1.0))
    ctx.addPath(squirclePath)
    ctx.fillPath()
    ctx.restoreGState()

    // Gradient fill
    ctx.saveGState()
    ctx.addPath(squirclePath)
    ctx.clip()

    let colors = [
        CGColor(red: 0.04, green: 0.72, blue: 0.68, alpha: 1.0),
        CGColor(red: 0.08, green: 0.45, blue: 0.85, alpha: 1.0),
        CGColor(red: 0.24, green: 0.27, blue: 0.78, alpha: 1.0)
    ] as CFArray
    if let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0.0, 0.55, 1.0]) {
        ctx.drawLinearGradient(
            gradient,
            start: CGPoint(x: rect.minX, y: rect.maxY),
            end: CGPoint(x: rect.maxX, y: rect.minY),
            options: []
        )
    }

    let highlightColors = [
        CGColor(red: 1, green: 1, blue: 1, alpha: 0.24),
        CGColor(red: 1, green: 1, blue: 1, alpha: 0.0)
    ] as CFArray
    if let highlight = CGGradient(colorsSpace: colorSpace, colors: highlightColors, locations: [0.0, 1.0]) {
        ctx.drawRadialGradient(
            highlight,
            startCenter: CGPoint(x: rect.minX + rect.width * 0.32, y: rect.minY + rect.height * 0.78),
            startRadius: 0,
            endCenter: CGPoint(x: rect.minX + rect.width * 0.32, y: rect.minY + rect.height * 0.78),
            endRadius: rect.width * 0.58,
            options: []
        )
    }
    ctx.restoreGState()

    // Inner border highlight
    ctx.saveGState()
    ctx.addPath(squirclePath)
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.24))
    ctx.setLineWidth(1.8)
    ctx.strokePath()
    ctx.restoreGState()

    // Sweeping arc
    let center = CGPoint(x: rect.midX, y: rect.minY + rect.height * 0.47)
    let ringRadius = rect.width * 0.25
    ctx.saveGState()
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.94))
    ctx.setLineWidth(rect.width * 0.06)
    ctx.setLineCap(.round)
    ctx.addArc(center: center, radius: ringRadius, startAngle: .pi * 0.18, endAngle: .pi * 1.65, clockwise: false)
    ctx.strokePath()
    ctx.restoreGState()

    // Sparkles
    let white = CGColor(red: 1, green: 1, blue: 1, alpha: 0.98)
    let softWhite = CGColor(red: 0.85, green: 0.98, blue: 1.0, alpha: 0.92)
    drawSparkle(in: ctx, center: CGPoint(x: rect.minX + rect.width * 0.52, y: rect.minY + rect.height * 0.50), radius: rect.width * 0.15, color: white)
    drawSparkle(in: ctx, center: CGPoint(x: rect.minX + rect.width * 0.72, y: rect.minY + rect.height * 0.72), radius: rect.width * 0.09, color: softWhite)
    drawSparkle(in: ctx, center: CGPoint(x: rect.minX + rect.width * 0.30, y: rect.minY + rect.height * 0.69), radius: rect.width * 0.06, color: softWhite)
}

func renderBanner(theme: BannerTheme, to url: URL) throws {
    let width = 1280
    let height = 400
    let w = CGFloat(width)
    let h = CGFloat(height)

    guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
          let ctx = CGContext(
              data: nil,
              width: width,
              height: height,
              bitsPerComponent: 8,
              bytesPerRow: 0,
              space: colorSpace,
              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
          ) else {
        throw NSError(domain: "BannerGen", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to create CGContext"])
    }

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    // Rounded canvas card
    let cardRect = CGRect(x: 0, y: 0, width: w, height: h)
    let cardPath = CGPath(roundedRect: cardRect.insetBy(dx: 1, dy: 1), cornerWidth: 24, cornerHeight: 24, transform: nil)

    ctx.saveGState()
    ctx.addPath(cardPath)
    ctx.clip()

    // Background fill
    switch theme {
    case .dark:
        ctx.setFillColor(CGColor(red: 0.051, green: 0.067, blue: 0.090, alpha: 1.0)) // #0D1117
        ctx.fill(cardRect)

        // Subtle radial accents
        let tealGlow = [
            CGColor(red: 0.04, green: 0.72, blue: 0.68, alpha: 0.22),
            CGColor(red: 0.04, green: 0.72, blue: 0.68, alpha: 0.0)
        ] as CFArray
        if let g1 = CGGradient(colorsSpace: colorSpace, colors: tealGlow, locations: [0.0, 1.0]) {
            ctx.drawRadialGradient(g1, startCenter: CGPoint(x: 200, y: 205), startRadius: 0, endCenter: CGPoint(x: 200, y: 205), endRadius: 340, options: [])
        }
        let indigoGlow = [
            CGColor(red: 0.24, green: 0.27, blue: 0.78, alpha: 0.22),
            CGColor(red: 0.24, green: 0.27, blue: 0.78, alpha: 0.0)
        ] as CFArray
        if let g2 = CGGradient(colorsSpace: colorSpace, colors: indigoGlow, locations: [0.0, 1.0]) {
            ctx.drawRadialGradient(g2, startCenter: CGPoint(x: 1120, y: 310), startRadius: 0, endCenter: CGPoint(x: 1120, y: 310), endRadius: 360, options: [])
        }

    case .light:
        ctx.setFillColor(CGColor(red: 0.965, green: 0.973, blue: 0.980, alpha: 1.0)) // #F6F8FA
        ctx.fill(cardRect)

        let tealGlow = [
            CGColor(red: 0.04, green: 0.72, blue: 0.68, alpha: 0.14),
            CGColor(red: 0.04, green: 0.72, blue: 0.68, alpha: 0.0)
        ] as CFArray
        if let g1 = CGGradient(colorsSpace: colorSpace, colors: tealGlow, locations: [0.0, 1.0]) {
            ctx.drawRadialGradient(g1, startCenter: CGPoint(x: 200, y: 205), startRadius: 0, endCenter: CGPoint(x: 200, y: 205), endRadius: 330, options: [])
        }
        let blueGlow = [
            CGColor(red: 0.08, green: 0.45, blue: 0.85, alpha: 0.10),
            CGColor(red: 0.08, green: 0.45, blue: 0.85, alpha: 0.0)
        ] as CFArray
        if let g2 = CGGradient(colorsSpace: colorSpace, colors: blueGlow, locations: [0.0, 1.0]) {
            ctx.drawRadialGradient(g2, startCenter: CGPoint(x: 1100, y: 300), startRadius: 0, endCenter: CGPoint(x: 1100, y: 300), endRadius: 360, options: [])
        }
    }

    // Subtle hairline grid dots on right
    let dotColor: CGColor = theme == .dark
        ? CGColor(red: 1, green: 1, blue: 1, alpha: 0.06)
        : CGColor(red: 0.08, green: 0.14, blue: 0.22, alpha: 0.06)
    ctx.setFillColor(dotColor)
    for gx in stride(from: 940, through: 1240, by: 28) {
        for gy in stride(from: 48, through: 356, by: 28) {
            ctx.fillEllipse(in: CGRect(x: CGFloat(gx), y: CGFloat(gy), width: 2.5, height: 2.5))
        }
    }

    ctx.restoreGState()

    // Border stroke
    ctx.saveGState()
    ctx.addPath(cardPath)
    let borderColor: CGColor = theme == .dark
        ? CGColor(red: 1, green: 1, blue: 1, alpha: 0.11)
        : CGColor(red: 0.10, green: 0.14, blue: 0.20, alpha: 0.11)
    ctx.setStrokeColor(borderColor)
    ctx.setLineWidth(1.5)
    ctx.strokePath()
    ctx.restoreGState()

    // App Icon on left
    let iconSize: CGFloat = 176
    let iconRect = CGRect(x: 96, y: (h - iconSize) / 2, width: iconSize, height: iconSize)
    drawAppIcon(in: ctx, rect: iconRect, colorSpace: colorSpace)

    // Typography via NSGraphicsContext
    let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: false)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = nsCtx

    let textX: CGFloat = 318
    let titleColor: NSColor = theme == .dark
        ? NSColor(calibratedRed: 0.96, green: 0.97, blue: 0.99, alpha: 1.0)
        : NSColor(calibratedRed: 0.09, green: 0.12, blue: 0.16, alpha: 1.0)
    let subtitleColor: NSColor = theme == .dark
        ? NSColor(calibratedRed: 0.62, green: 0.68, blue: 0.76, alpha: 1.0)
        : NSColor(calibratedRed: 0.34, green: 0.40, blue: 0.48, alpha: 1.0)

    let titleFont = NSFont.systemFont(ofSize: 72, weight: .bold)
    let titleAttrs: [NSAttributedString.Key: Any] = [
        .font: titleFont,
        .foregroundColor: titleColor,
        .kern: -1.4
    ]
    let titleStr = NSAttributedString(string: "NataClean", attributes: titleAttrs)
    titleStr.draw(at: NSPoint(x: textX, y: 204))

    let subtitleFont = NSFont.systemFont(ofSize: 24, weight: .medium)
    let subtitleAttrs: [NSAttributedString.Key: Any] = [
        .font: subtitleFont,
        .foregroundColor: subtitleColor
    ]
    let subtitleStr = NSAttributedString(
        string: "Native macOS Cleaner, Performance Booster & Menu Bar Monitor",
        attributes: subtitleAttrs
    )
    subtitleStr.draw(at: NSPoint(x: textX + 2, y: 158))

    // Minimal pills
    let pills = ["macOS 14+", "Universal", "SwiftUI", "Free & Open Source"]
    let pillFont = NSFont.monospacedSystemFont(ofSize: 15, weight: .medium)
    let pillTextColor: NSColor = theme == .dark
        ? NSColor(calibratedRed: 0.48, green: 0.90, blue: 0.88, alpha: 1.0)
        : NSColor(calibratedRed: 0.04, green: 0.44, blue: 0.56, alpha: 1.0)
    let pillBgColor: CGColor = theme == .dark
        ? CGColor(red: 0.04, green: 0.72, blue: 0.68, alpha: 0.14)
        : CGColor(red: 0.04, green: 0.58, blue: 0.66, alpha: 0.10)
    let pillBorderColor: CGColor = theme == .dark
        ? CGColor(red: 0.04, green: 0.72, blue: 0.68, alpha: 0.34)
        : CGColor(red: 0.04, green: 0.58, blue: 0.66, alpha: 0.28)

    var cursorX = textX + 2
    let pillY: CGFloat = 94
    let pillH: CGFloat = 34
    for pill in pills {
        let attr = NSAttributedString(string: pill, attributes: [.font: pillFont, .foregroundColor: pillTextColor])
        let size = attr.size()
        let pillW = size.width + 26
        let pillRect = CGRect(x: cursorX, y: pillY, width: pillW, height: pillH)
        let pillPath = CGPath(roundedRect: pillRect, cornerWidth: pillH / 2, cornerHeight: pillH / 2, transform: nil)

        ctx.saveGState()
        ctx.addPath(pillPath)
        ctx.setFillColor(pillBgColor)
        ctx.fillPath()
        ctx.addPath(pillPath)
        ctx.setStrokeColor(pillBorderColor)
        ctx.setLineWidth(1.0)
        ctx.strokePath()
        ctx.restoreGState()

        attr.draw(at: NSPoint(x: cursorX + 13, y: pillY + (pillH - size.height) / 2))
        cursorX += pillW + 10
    }

    NSGraphicsContext.restoreGraphicsState()

    guard let image = ctx.makeImage() else {
        throw NSError(domain: "BannerGen", code: 2, userInfo: [NSLocalizedDescriptionKey: "Failed to make CGImage"])
    }
    let bitmapRep = NSBitmapImageRep(cgImage: image)
    guard let pngData = bitmapRep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "BannerGen", code: 3, userInfo: [NSLocalizedDescriptionKey: "Failed to encode PNG"])
    }
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try pngData.write(to: url)
}

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let assetsDir = root.appendingPathComponent("assets", isDirectory: true)
try renderBanner(theme: .dark, to: assetsDir.appendingPathComponent("nataclean-banner-dark.png"))
try renderBanner(theme: .light, to: assetsDir.appendingPathComponent("nataclean-banner-light.png"))
print("Generated banners in \(assetsDir.path)")
