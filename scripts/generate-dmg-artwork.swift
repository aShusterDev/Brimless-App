#!/usr/bin/env swift
import AppKit
import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Generates:
// 1. <outDir>/dmg-bg-1x.png (660x400) & <outDir>/dmg-bg-2x.png (1320x800) — clean DMG Finder background
// 2. <outDir>/install-guide.png (1320x800) — README drag-to-Applications visual preview (with Brimless & Applications icons)

let outDir = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "assets", isDirectory: true)
let logoPath = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : "assets/logo.png"
try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

func renderArtwork(scale: CGFloat, includeIconsForReadme: Bool) -> CGImage? {
    let logicalW: CGFloat = 660
    let logicalH: CGFloat = 400
    let pxW = Int(logicalW * scale)
    let pxH = Int(logicalH * scale)

    let cs = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(
        data: nil,
        width: pxW,
        height: pxH,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: cs,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return nil }

    ctx.scaleBy(x: scale, y: scale)
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high

    func rgba(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat) -> CGColor {
        CGColor(colorSpace: cs, components: [r, g, b, a])!
    }

    let w = logicalW
    let h = logicalH

    // 1. Deep obsidian-slate gradient backdrop
    let bgColors = [rgba(0.115, 0.14, 0.17, 1), rgba(0.055, 0.068, 0.088, 1)] as CFArray
    if let grad = CGGradient(colorsSpace: cs, colors: bgColors, locations: [0, 1]) {
        ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: h), end: CGPoint(x: w, y: 0), options: [])
    }

    // 2. Atmospheric mint & cyan aurora glows
    let glows: [(CGPoint, CGFloat, [CGColor])] = [
        (CGPoint(x: w * 0.27, y: h * 0.45), 210, [rgba(0.24, 0.86, 0.72, 0.22), rgba(0.11, 0.58, 0.54, 0.05), rgba(0.08, 0.14, 0.18, 0)]),
        (CGPoint(x: w * 0.74, y: h * 0.45), 210, [rgba(0.20, 0.68, 0.92, 0.18), rgba(0.15, 0.44, 0.68, 0.04), rgba(0.08, 0.12, 0.18, 0)])
    ]
    for (center, radius, cols) in glows {
        if let g = CGGradient(colorsSpace: cs, colors: cols as CFArray, locations: [0, 0.5, 1]) {
            ctx.drawRadialGradient(g, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
        }
    }

    // Icon centers in CoreGraphics coordinates (y=0 bottom, y=400 top).
    // Finder icon center at top-down y=206 corresponds to CG y = 400 - 206 = 194.
    let leftCenter = CGPoint(x: 175, y: 194)
    let rightCenter = CGPoint(x: 485, y: 194)

    // 3. Soft frosted landing pads behind Brimless & Applications icons
    for (center, tint) in [(leftCenter, rgba(0.24, 0.86, 0.72, 0.24)), (rightCenter, rgba(0.20, 0.68, 0.92, 0.24))] {
        let padSize: CGFloat = 128
        let padRect = CGRect(x: center.x - padSize * 0.5, y: center.y - padSize * 0.5, width: padSize, height: padSize)
        let padPath = CGPath(roundedRect: padRect, cornerWidth: 26, cornerHeight: 26, transform: nil)
        ctx.addPath(padPath)
        ctx.setFillColor(rgba(1, 1, 1, 0.04))
        ctx.fillPath()

        ctx.saveGState()
        ctx.addPath(padPath)
        ctx.setStrokeColor(tint)
        ctx.setLineWidth(1.2)
        if center == rightCenter {
            ctx.setLineDash(phase: 0, lengths: [6, 5])
        }
        ctx.strokePath()
        ctx.restoreGState()
    }

    // 4. Sleek glowing mint arrow pointing left -> right from Brimless to Applications
    let arrowStartX: CGFloat = 272
    let arrowEndX: CGFloat = 388
    let arrowY: CGFloat = leftCenter.y

    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: 12, color: rgba(0.24, 0.86, 0.72, 0.45))

    // Tapered luminous pill shaft + crisp chevron head
    let shaftPath = CGMutablePath()
    shaftPath.move(to: CGPoint(x: arrowStartX, y: arrowY))
    shaftPath.addLine(to: CGPoint(x: arrowEndX - 10, y: arrowY))
    ctx.addPath(shaftPath)
    ctx.setStrokeColor(rgba(0.32, 0.92, 0.78, 0.92))
    ctx.setLineWidth(4.0)
    ctx.setLineCap(.round)
    ctx.strokePath()

    // Subtle trail dashes behind arrow for motion feel
    for (dx, alpha) in [(-14.0, 0.50), (-26.0, 0.25)] {
        ctx.setFillColor(rgba(0.32, 0.92, 0.78, alpha))
        ctx.fillEllipse(in: CGRect(x: arrowStartX + dx - 2.2, y: arrowY - 2.2, width: 4.4, height: 4.4))
    }

    // Arrowhead
    let head = CGMutablePath()
    head.move(to: CGPoint(x: arrowEndX - 20, y: arrowY + 13))
    head.addLine(to: CGPoint(x: arrowEndX, y: arrowY))
    head.addLine(to: CGPoint(x: arrowEndX - 20, y: arrowY - 13))
    ctx.addPath(head)
    ctx.setStrokeColor(rgba(0.76, 0.99, 0.93, 1.0))
    ctx.setLineWidth(4.0)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.strokePath()
    ctx.restoreGState()

    // 5. Crisp centered top header text
    func drawCenteredText(_ text: String, y: CGFloat, fontSize: CGFloat, weight: NSFont.Weight, color: NSColor, kern: CGFloat = 0) {
        let font = NSFont.systemFont(ofSize: fontSize, weight: weight)
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color, .kern: kern]
        let attrStr = NSAttributedString(string: text, attributes: attrs)
        let line = CTLineCreateWithAttributedString(attrStr)
        let lineW = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.textPosition = CGPoint(x: (w - lineW) * 0.5, y: y)
        CTLineDraw(line, ctx)
        ctx.restoreGState()
    }

    drawCenteredText(
        "Install Brimless",
        y: h - 62,
        fontSize: 25,
        weight: .semibold,
        color: NSColor(calibratedRed: 0.95, green: 0.99, blue: 0.98, alpha: 1),
        kern: -0.5
    )

    drawCenteredText(
        "Drag Brimless into your Applications folder",
        y: h - 88,
        fontSize: 13.5,
        weight: .regular,
        color: NSColor(calibratedRed: 0.72, green: 0.80, blue: 0.83, alpha: 0.88)
    )

    drawCenteredText(
        "Universal · Apple Silicon & Intel · macOS 14 Sonoma+",
        y: 26,
        fontSize: 11,
        weight: .medium,
        color: NSColor(calibratedRed: 0.62, green: 0.72, blue: 0.76, alpha: 0.62)
    )

    // 6. Subtle pill backing behind Finder's filename label zone on the DMG background
    // so Finder labels stay legible in both Light Mode and Dark Mode macOS.
    if !includeIconsForReadme {
        for (center, pillW) in [(leftCenter, CGFloat(116)), (rightCenter, CGFloat(110))] {
            let pillH: CGFloat = 24
            let pillRect = CGRect(x: center.x - pillW * 0.5, y: center.y - 96, width: pillW, height: pillH)
            let pillPath = CGPath(roundedRect: pillRect, cornerWidth: 12, cornerHeight: 12, transform: nil)
            ctx.saveGState()
            ctx.addPath(pillPath)
            ctx.setFillColor(rgba(0.70, 0.79, 0.83, 0.45))
            ctx.fillPath()
            ctx.addPath(pillPath)
            ctx.setStrokeColor(rgba(1, 1, 1, 0.22))
            ctx.setLineWidth(0.8)
            ctx.strokePath()
            ctx.restoreGState()
        }
    }

    // 7. Optional icons & labels for the website / README install-guide graphic
    if includeIconsForReadme {
        // Draw Brimless logo on left pad
        if let logoImg = NSImage(contentsOfFile: logoPath),
           let cgLogo = logoImg.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            let iconSize: CGFloat = 108
            ctx.draw(cgLogo, in: CGRect(x: leftCenter.x - iconSize * 0.5, y: leftCenter.y - iconSize * 0.5, width: iconSize, height: iconSize))
        }

        // Draw crisp vector macOS blue Applications folder icon on right pad
        do {
            let fw: CGFloat = 96
            let fh: CGFloat = 76
            let fx = rightCenter.x - fw * 0.5
            let fy = rightCenter.y - fh * 0.5 - 2

            // Back folder tab
            let tabPath = CGMutablePath()
            tabPath.move(to: CGPoint(x: fx + 8, y: fy + fh))
            tabPath.addLine(to: CGPoint(x: fx + 34, y: fy + fh))
            tabPath.addQuadCurve(to: CGPoint(x: fx + 44, y: fy + fh - 10), control: CGPoint(x: fx + 40, y: fy + fh))
            tabPath.addLine(to: CGPoint(x: fx + fw - 10, y: fy + fh - 10))
            tabPath.addQuadCurve(to: CGPoint(x: fx + fw, y: fy + fh - 20), control: CGPoint(x: fx + fw, y: fy + fh - 10))
            tabPath.addLine(to: CGPoint(x: fx + fw, y: fy + 10))
            tabPath.addQuadCurve(to: CGPoint(x: fx + fw - 10, y: fy), control: CGPoint(x: fx + fw, y: fy))
            tabPath.addLine(to: CGPoint(x: fx + 10, y: fy))
            tabPath.addQuadCurve(to: CGPoint(x: fx, y: fy + 10), control: CGPoint(x: fx, y: fy))
            tabPath.addLine(to: CGPoint(x: fx, y: fy + fh - 8))
            tabPath.addQuadCurve(to: CGPoint(x: fx + 8, y: fy + fh), control: CGPoint(x: fx, y: fy + fh))
            tabPath.closeSubpath()

            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 0, height: -4), blur: 10, color: rgba(0, 0, 0, 0.38))
            ctx.addPath(tabPath)
            ctx.setFillColor(rgba(0.24, 0.58, 0.92, 1))
            ctx.fillPath()
            ctx.restoreGState()

            // Front bright macOS folder body
            let frontRect = CGRect(x: fx, y: fy, width: fw, height: fh - 13)
            let frontPath = CGPath(roundedRect: frontRect, cornerWidth: 10, cornerHeight: 10, transform: nil)
            ctx.saveGState()
            ctx.addPath(frontPath)
            ctx.clip()
            let folderColors = [rgba(0.45, 0.78, 0.99, 1), rgba(0.24, 0.60, 0.94, 1)] as CFArray
            if let fg = CGGradient(colorsSpace: cs, colors: folderColors, locations: [0, 1]) {
                ctx.drawLinearGradient(fg, start: CGPoint(x: frontRect.midX, y: frontRect.maxY), end: CGPoint(x: frontRect.midX, y: frontRect.minY), options: [])
            }
            ctx.restoreGState()

            // Crisp top highlight rim on folder
            ctx.addPath(frontPath)
            ctx.setStrokeColor(rgba(1, 1, 1, 0.35))
            ctx.setLineWidth(1.0)
            ctx.strokePath()

            // Subtle embossed Applications "A" mark in center
            let aFont = NSFont.systemFont(ofSize: 30, weight: .semibold)
            let aAttrs: [NSAttributedString.Key: Any] = [
                .font: aFont,
                .foregroundColor: NSColor(calibratedRed: 0.14, green: 0.42, blue: 0.74, alpha: 0.55)
            ]
            let aLine = CTLineCreateWithAttributedString(NSAttributedString(string: "A", attributes: aAttrs))
            let aw = CGFloat(CTLineGetTypographicBounds(aLine, nil, nil, nil))
            ctx.saveGState()
            ctx.textMatrix = .identity
            ctx.textPosition = CGPoint(x: frontRect.midX - aw * 0.5, y: frontRect.midY - 10)
            CTLineDraw(aLine, ctx)
            ctx.restoreGState()
        }

        // Labels below each icon
        func drawLabel(_ text: String, centerX: CGFloat, y: CGFloat) {
            let font = NSFont.systemFont(ofSize: 13, weight: .medium)
            let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor(calibratedRed: 0.92, green: 0.96, blue: 0.97, alpha: 0.94)]
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attrs))
            let lw = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
            ctx.saveGState()
            ctx.textMatrix = .identity
            ctx.textPosition = CGPoint(x: centerX - lw * 0.5, y: y)
            CTLineDraw(line, ctx)
            ctx.restoreGState()
        }
        drawLabel("Brimless.app", centerX: leftCenter.x, y: leftCenter.y - 88)
        drawLabel("Applications", centerX: rightCenter.x, y: rightCenter.y - 88)
    }

    return ctx.makeImage()
}

func savePNG(_ img: CGImage, to url: URL, dpi: Int) throws {
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        throw NSError(domain: "DMGArt", code: 1)
    }
    let props: [CFString: Any] = [
        kCGImagePropertyDPIWidth: dpi,
        kCGImagePropertyDPIHeight: dpi
    ]
    CGImageDestinationAddImage(dest, img, props as CFDictionary)
    guard CGImageDestinationFinalize(dest) else { throw NSError(domain: "DMGArt", code: 2) }
}

if let bg1x = renderArtwork(scale: 1, includeIconsForReadme: false) {
    try savePNG(bg1x, to: outDir.appendingPathComponent("dmg-bg-1x.png"), dpi: 72)
}
if let bg2x = renderArtwork(scale: 2, includeIconsForReadme: false) {
    try savePNG(bg2x, to: outDir.appendingPathComponent("dmg-bg-2x.png"), dpi: 144)
}
if let guide = renderArtwork(scale: 2, includeIconsForReadme: true) {
    try savePNG(guide, to: outDir.appendingPathComponent("install-guide.png"), dpi: 144)
}
print("Generated DMG artwork & README install guide cleanly!")
