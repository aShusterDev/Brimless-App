#!/usr/bin/env swift
import AppKit
import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Generates a crisp 2400x1500 (1200x750 @2x Retina) hero showcase image of Brimless
// for the GitHub README (assets/app-preview.png).

let outPath = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "assets/app-preview.png"
let logoPath = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : "docs/assets/logo.png"

let scale: CGFloat = 2.0
let w: CGFloat = 1200
let h: CGFloat = 750
let pxW = Int(w * scale)
let pxH = Int(h * scale)

let cs = CGColorSpaceCreateDeviceRGB()
guard let ctx = CGContext(
    data: nil, width: pxW, height: pxH, bitsPerComponent: 8, bytesPerRow: 0,
    space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
) else { exit(1) }

ctx.scaleBy(x: scale, y: scale)
ctx.setAllowsAntialiasing(true)
ctx.setShouldAntialias(true)
ctx.interpolationQuality = .high

func rgba(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat) -> CGColor {
    CGColor(colorSpace: cs, components: [r, g, b, a])!
}

func fillRoundRect(_ r: CGRect, radius: CGFloat, color: CGColor) {
    let p = CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil)
    ctx.addPath(p)
    ctx.setFillColor(color)
    ctx.fillPath()
}

func strokeRoundRect(_ r: CGRect, radius: CGFloat, color: CGColor, width: CGFloat = 1) {
    let p = CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil)
    ctx.addPath(p)
    ctx.setStrokeColor(color)
    ctx.setLineWidth(width)
    ctx.strokePath()
}

func drawText(_ text: String, x: CGFloat, y: CGFloat, size: CGFloat, weight: NSFont.Weight, color: NSColor, alignRight: Bool = false, centerX: Bool = false) {
    let font = NSFont.systemFont(ofSize: size, weight: weight)
    let attr = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color])
    let line = CTLineCreateWithAttributedString(attr)
    let tw = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
    var drawX = x
    if alignRight { drawX = x - tw }
    if centerX { drawX = x - tw * 0.5 }
    ctx.saveGState()
    ctx.textMatrix = .identity
    ctx.textPosition = CGPoint(x: drawX, y: y)
    CTLineDraw(line, ctx)
    ctx.restoreGState()
}

// 1. Rich obsidian-emerald macOS wallpaper backdrop
let bgGrad = CGGradient(colorsSpace: cs, colors: [rgba(0.055, 0.082, 0.105, 1), rgba(0.032, 0.045, 0.062, 1)] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(bgGrad, start: CGPoint(x: 0, y: h), end: CGPoint(x: w, y: 0), options: [])

let glows: [(CGPoint, CGFloat, [CGColor])] = [
    (CGPoint(x: w * 0.22, y: h * 0.80), 420, [rgba(0.24, 0.86, 0.72, 0.22), rgba(0.11, 0.58, 0.54, 0.05), rgba(0, 0, 0, 0)]),
    (CGPoint(x: w * 0.82, y: h * 0.26), 440, [rgba(0.20, 0.68, 0.92, 0.18), rgba(0.10, 0.35, 0.58, 0.04), rgba(0, 0, 0, 0)]),
    (CGPoint(x: w * 0.55, y: h * 0.52), 380, [rgba(0.24, 0.86, 0.72, 0.10), rgba(0, 0, 0, 0)])
]
for (c, rad, cols) in glows {
    let g = CGGradient(colorsSpace: cs, colors: cols as CFArray, locations: cols.count == 3 ? [0, 0.5, 1] : [0, 1])!
    ctx.drawRadialGradient(g, startCenter: c, startRadius: 0, endCenter: c, endRadius: rad, options: [])
}

// 2. Top macOS Menu Bar Strip
let mbRect = CGRect(x: 78, y: h - 66, width: w - 156, height: 32)
fillRoundRect(mbRect, radius: 10, color: rgba(0.09, 0.12, 0.15, 0.82))
strokeRoundRect(mbRect, radius: 10, color: rgba(1, 1, 1, 0.12), width: 1)
drawText("Brimless", x: mbRect.minX + 20, y: mbRect.minY + 11, size: 12, weight: .semibold, color: NSColor(white: 0.95, alpha: 0.95))
drawText("File    View    Window", x: mbRect.minX + 92, y: mbRect.minY + 11, size: 12, weight: .regular, color: NSColor(white: 0.75, alpha: 0.75))

// Highlighted Brimless Menu Bar Pill on right
let mbPill = CGRect(x: mbRect.maxX - 156, y: mbRect.minY + 5, width: 78, height: 22)
fillRoundRect(mbPill, radius: 6, color: rgba(0.24, 0.86, 0.72, 0.18))
strokeRoundRect(mbPill, radius: 6, color: rgba(0.24, 0.86, 0.72, 0.45), width: 1)
drawText("●  64%", x: mbPill.midX, y: mbPill.minY + 6.5, size: 11.5, weight: .semibold, color: NSColor(calibratedRed: 0.72, green: 0.98, blue: 0.92, alpha: 1), centerX: true)
drawText("9:41 AM", x: mbRect.maxX - 18, y: mbRect.minY + 11, size: 12, weight: .medium, color: NSColor(white: 0.86, alpha: 0.85), alignRight: true)

// 3. Main Glass Brimless Window
let winRect = CGRect(x: 78, y: 54, width: w - 156, height: h - 138)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -20), blur: 55, color: rgba(0, 0, 0, 0.65))
fillRoundRect(winRect, radius: 22, color: rgba(0.085, 0.115, 0.140, 0.94))
ctx.restoreGState()

// Clip window contents
let winPath = CGPath(roundedRect: winRect, cornerWidth: 22, cornerHeight: 22, transform: nil)
ctx.saveGState()
ctx.addPath(winPath)
ctx.clip()

// Subtle interior aurora washes inside window
let winGlow1 = CGGradient(colorsSpace: cs, colors: [rgba(0.24, 0.86, 0.72, 0.14), rgba(0, 0, 0, 0)] as CFArray, locations: [0, 1])!
ctx.drawRadialGradient(winGlow1, startCenter: CGPoint(x: winRect.maxX - 120, y: winRect.maxY - 60), startRadius: 0, endCenter: CGPoint(x: winRect.maxX - 120, y: winRect.maxY - 60), endRadius: 360, options: [])
let winGlow2 = CGGradient(colorsSpace: cs, colors: [rgba(0.20, 0.68, 0.92, 0.09), rgba(0, 0, 0, 0)] as CFArray, locations: [0, 1])!
ctx.drawRadialGradient(winGlow2, startCenter: CGPoint(x: winRect.minX + 260, y: winRect.minY + 40), startRadius: 0, endCenter: CGPoint(x: winRect.minX + 260, y: winRect.minY + 40), endRadius: 300, options: [])

// Sidebar background
let sbW: CGFloat = 232
let sbRect = CGRect(x: winRect.minX, y: winRect.minY, width: sbW, height: winRect.height)
fillRoundRect(sbRect, radius: 0, color: rgba(0.055, 0.075, 0.095, 0.72))
ctx.setFillColor(rgba(1, 1, 1, 0.085))
ctx.fill(CGRect(x: sbRect.maxX - 1, y: winRect.minY, width: 1, height: winRect.height))

// Traffic lights
let tlColors = [rgba(1.0, 0.37, 0.34, 1), rgba(1.0, 0.74, 0.18, 1), rgba(0.16, 0.78, 0.25, 1)]
for (i, c) in tlColors.enumerated() {
    ctx.setFillColor(c)
    ctx.fillEllipse(in: CGRect(x: sbRect.minX + 20 + CGFloat(i) * 19, y: winRect.maxY - 28, width: 11.5, height: 11.5))
}

// Sidebar Brand + Clean Snow-Free Logo
if let logo = NSImage(contentsOfFile: logoPath),
   let cgLogo = logo.cgImage(forProposedRect: nil, context: nil, hints: nil) {
    ctx.draw(cgLogo, in: CGRect(x: sbRect.minX + 20, y: winRect.maxY - 82, width: 32, height: 32))
}
drawText("Brimless", x: sbRect.minX + 62, y: winRect.maxY - 68, size: 16, weight: .semibold, color: NSColor(white: 0.96, alpha: 1))
drawText("Free · Open Source", x: sbRect.minX + 62, y: winRect.maxY - 81, size: 10, weight: .medium, color: NSColor(calibratedRed: 0.24, green: 0.86, blue: 0.72, alpha: 0.9))

// Sidebar Nav Items
let navItems: [(String, String, Bool, NSColor)] = [
    ("Quick Scan", "●", false, NSColor(calibratedRed: 0.24, green: 0.86, blue: 0.72, alpha: 1)),
    ("Memory", "64%", true, NSColor(calibratedRed: 0.24, green: 0.86, blue: 0.72, alpha: 1)),
    ("Applications", "42", false, NSColor(white: 0.65, alpha: 0.85)),
    ("Software Updater", "✓", false, NSColor(calibratedRed: 0.24, green: 0.86, blue: 0.72, alpha: 1)),
    ("System Junk", "2.4 GB", false, NSColor(white: 0.65, alpha: 0.85)),
    ("Startup Items", "4", false, NSColor(white: 0.65, alpha: 0.85))
]
for (idx, item) in navItems.enumerated() {
    let rowY = winRect.maxY - 134 - CGFloat(idx) * 42
    let rowRect = CGRect(x: sbRect.minX + 12, y: rowY, width: sbW - 24, height: 34)
    if item.2 {
        fillRoundRect(rowRect, radius: 10, color: rgba(0.24, 0.86, 0.72, 0.18))
        strokeRoundRect(rowRect, radius: 10, color: rgba(0.24, 0.86, 0.72, 0.36), width: 1)
    }
    drawText(item.0, x: rowRect.minX + 14, y: rowRect.minY + 12, size: 13, weight: item.2 ? .semibold : .medium, color: item.2 ? .white : NSColor(white: 0.72, alpha: 0.92))
    drawText(item.1, x: rowRect.maxX - 12, y: rowRect.minY + 12.5, size: 11.5, weight: .semibold, color: item.3, alignRight: true)
}

// Sidebar Hardware Footer (unified with Battery & Thermal micro-pills)
ctx.setFillColor(rgba(1, 1, 1, 0.08))
ctx.fill(CGRect(x: sbRect.minX + 16, y: winRect.minY + 104, width: sbW - 32, height: 1))
drawText("●  Apple M3", x: sbRect.minX + 18, y: winRect.minY + 82, size: 11.5, weight: .semibold, color: NSColor(calibratedRed: 0.24, green: 0.86, blue: 0.72, alpha: 1))
drawText("16.00 GB Unified Memory", x: sbRect.minX + 18, y: winRect.minY + 66, size: 10.5, weight: .medium, color: NSColor(white: 0.62, alpha: 0.85))
drawText("macOS Sonoma+", x: sbRect.minX + 18, y: winRect.minY + 52, size: 10, weight: .regular, color: NSColor(white: 0.45, alpha: 0.85))

let tempPillW: CGFloat = 76
let batPillW = (sbW - 36 - 6) - tempPillW
let batPill = CGRect(x: sbRect.minX + 18, y: winRect.minY + 18, width: batPillW, height: 24)
fillRoundRect(batPill, radius: 12, color: rgba(0.24, 0.86, 0.72, 0.14))
strokeRoundRect(batPill, radius: 12, color: rgba(0.24, 0.86, 0.72, 0.36), width: 1)
drawText("84%  ·  96% Health", x: batPill.midX, y: batPill.minY + 7.5, size: 10, weight: .semibold, color: NSColor(calibratedRed: 0.45, green: 0.94, blue: 0.84, alpha: 1), centerX: true)

let tempPill = CGRect(x: batPill.maxX + 6, y: winRect.minY + 18, width: tempPillW, height: 24)
fillRoundRect(tempPill, radius: 12, color: rgba(1, 1, 1, 0.055))
strokeRoundRect(tempPill, radius: 12, color: rgba(1, 1, 1, 0.12), width: 1)
drawText("Cool", x: tempPill.midX, y: tempPill.minY + 7.5, size: 10.5, weight: .semibold, color: NSColor(calibratedRed: 0.45, green: 0.92, blue: 0.82, alpha: 0.95), centerX: true)

// 4. Main Detail Area: Memory + Active Applications (Morph Quit)
let mainX = sbRect.maxX + 30
let mainW = winRect.maxX - mainX - 30

// Header
drawText("Memory", x: mainX, y: winRect.maxY - 56, size: 26, weight: .semibold, color: .white)
drawText("Live physical memory usage and one-click cache flush.", x: mainX, y: winRect.maxY - 76, size: 13, weight: .regular, color: NSColor(white: 0.65, alpha: 0.9))

// Overview Glass Card
let card1 = CGRect(x: mainX, y: winRect.maxY - 318, width: mainW, height: 222)
fillRoundRect(card1, radius: 18, color: rgba(0.13, 0.17, 0.20, 0.65))
strokeRoundRect(card1, radius: 18, color: rgba(0.24, 0.86, 0.72, 0.34), width: 1.2)

// Memory Gauge Ring (left of card1)
let ringCenter = CGPoint(x: card1.minX + 106, y: card1.midY)
let ringRadius: CGFloat = 68

// Glow behind ring
let ringHalo = CGGradient(colorsSpace: cs, colors: [rgba(0.24, 0.86, 0.72, 0.24), rgba(0, 0, 0, 0)] as CFArray, locations: [0, 1])!
ctx.drawRadialGradient(ringHalo, startCenter: ringCenter, startRadius: 12, endCenter: ringCenter, endRadius: 96, options: [])

// Track ring
ctx.addArc(center: ringCenter, radius: ringRadius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
ctx.setStrokeColor(rgba(1, 1, 1, 0.09))
ctx.setLineWidth(12)
ctx.strokePath()

// Active mint-cyan 64% arc
ctx.saveGState()
ctx.setShadow(offset: .zero, blur: 12, color: rgba(0.24, 0.86, 0.72, 0.5))
ctx.addArc(center: ringCenter, radius: ringRadius, startAngle: .pi * 0.5, endAngle: .pi * 0.5 - .pi * 2 * 0.64, clockwise: true)
ctx.setStrokeColor(rgba(0.24, 0.86, 0.72, 1))
ctx.setLineWidth(12)
ctx.setLineCap(.round)
ctx.strokePath()
ctx.restoreGState()

drawText("64%", x: ringCenter.x, y: ringCenter.y + 4, size: 30, weight: .bold, color: .white, centerX: true)
drawText("10.24 GB used", x: ringCenter.x, y: ringCenter.y - 14, size: 10.5, weight: .medium, color: NSColor(white: 0.68, alpha: 0.9), centerX: true)
drawText("● Normal", x: ringCenter.x, y: ringCenter.y - 31, size: 10.5, weight: .semibold, color: NSColor(calibratedRed: 0.24, green: 0.86, blue: 0.72, alpha: 1), centerX: true)

// 4 Metric Tiles (right of ring)
let tileAreaX = card1.minX + 214
let tileAreaW = card1.maxX - tileAreaX - 24
let tileW = (tileAreaW - 12) * 0.5
let tileH: CGFloat = 52
let tiles: [(String, String, CGColor, Int, Int)] = [
    ("App Memory", "6.42 GB", rgba(0.20, 0.68, 0.92, 1), 0, 0),
    ("Wired", "2.28 GB", rgba(0.58, 0.46, 0.98, 1), 1, 0),
    ("Compressed", "1.54 GB", rgba(0.98, 0.74, 0.18, 1), 0, 1),
    ("Cached Files", "3.18 GB", rgba(0.24, 0.86, 0.72, 1), 1, 1)
]
for t in tiles {
    let tx = tileAreaX + CGFloat(t.3) * (tileW + 12)
    let ty = card1.maxY - 24 - tileH - CGFloat(t.4) * (tileH + 10)
    let tr = CGRect(x: tx, y: ty, width: tileW, height: tileH)
    fillRoundRect(tr, radius: 11, color: rgba(1, 1, 1, 0.04))
    strokeRoundRect(tr, radius: 11, color: rgba(1, 1, 1, 0.09), width: 1)
    fillRoundRect(CGRect(x: tr.minX + 11, y: tr.minY + 13, width: 4.5, height: 26), radius: 2.2, color: t.2)
    drawText(t.0, x: tr.minX + 25, y: tr.minY + 30, size: 11, weight: .medium, color: NSColor(white: 0.66, alpha: 0.9))
    drawText(t.1, x: tr.minX + 25, y: tr.minY + 12, size: 14.5, weight: .semibold, color: .white)
}

// Composition bar
let barY = card1.minY + 68
let barTrack = CGRect(x: tileAreaX, y: barY, width: tileAreaW, height: 6)
fillRoundRect(barTrack, radius: 3, color: rgba(1, 1, 1, 0.08))
let usedW = tileAreaW * 0.64
fillRoundRect(CGRect(x: tileAreaX, y: barY, width: usedW * 0.60, height: 6), radius: 3, color: rgba(0.20, 0.68, 0.92, 1))
fillRoundRect(CGRect(x: tileAreaX + usedW * 0.60 + 3, y: barY, width: usedW * 0.22, height: 6), radius: 3, color: rgba(0.58, 0.46, 0.98, 1))
fillRoundRect(CGRect(x: tileAreaX + usedW * 0.82 + 6, y: barY, width: usedW * 0.16, height: 6), radius: 3, color: rgba(0.98, 0.74, 0.18, 1))

// Available + Flush Memory Button
drawText("Available: 5.76 GB of 16.00 GB", x: tileAreaX, y: card1.minY + 36, size: 12.5, weight: .semibold, color: .white)
drawText("Flushing releases purgeable disk & inactive caches.", x: tileAreaX, y: card1.minY + 20, size: 11, weight: .regular, color: NSColor(white: 0.62, alpha: 0.88))

let flushBtn = CGRect(x: card1.maxX - 156, y: card1.minY + 18, width: 132, height: 34)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -4), blur: 16, color: rgba(0.24, 0.86, 0.72, 0.35))
fillRoundRect(flushBtn, radius: 10, color: rgba(0.24, 0.86, 0.72, 1))
ctx.restoreGState()
drawText("↑ Flush Memory", x: flushBtn.midX, y: flushBtn.minY + 12, size: 12.5, weight: .semibold, color: NSColor(calibratedRed: 0.03, green: 0.12, blue: 0.11, alpha: 1), centerX: true)

// Active Applications Card (bottom)
drawText("Active Applications", x: mainX + 2, y: card1.minY - 26, size: 13, weight: .semibold, color: NSColor(white: 0.68, alpha: 0.9))
drawText("Memory Footprint", x: mainX + mainW - 2, y: card1.minY - 26, size: 11.5, weight: .regular, color: NSColor(white: 0.52, alpha: 0.85), alignRight: true)

let card2 = CGRect(x: mainX, y: winRect.minY + 26, width: mainW, height: card1.minY - 36 - (winRect.minY + 26))
fillRoundRect(card2, radius: 16, color: rgba(0.13, 0.17, 0.20, 0.56))
strokeRoundRect(card2, radius: 16, color: rgba(1, 1, 1, 0.10), width: 1)

let appsData: [(String, String, CGFloat, CGColor, String, Bool)] = [
    ("Google Chrome", "2.48 GB", 1.0, rgba(0.26, 0.52, 0.96, 1), "C", true),
    ("Figma", "1.34 GB", 0.56, rgba(0.64, 0.35, 1.0, 1), "F", false),
    ("Spotify", "642.5 MB", 0.28, rgba(0.11, 0.73, 0.33, 1), "S", false),
    ("Slack", "410.2 MB", 0.19, rgba(0.88, 0.12, 0.35, 1), "Sl", false)
]
let rowH = card2.height / CGFloat(appsData.count)
for (idx, app) in appsData.enumerated() {
    let ry = card2.maxY - CGFloat(idx + 1) * rowH
    let rr = CGRect(x: card2.minX, y: ry, width: card2.width, height: rowH)
    if app.5 {
        fillRoundRect(CGRect(x: rr.minX + 1, y: rr.minY + 1, width: rr.width - 2, height: rr.height - 2), radius: 12, color: rgba(0.24, 0.86, 0.72, 0.08))
    }
    if idx > 0 {
        ctx.setFillColor(rgba(1, 1, 1, 0.07))
        ctx.fill(CGRect(x: rr.minX + 56, y: rr.maxY, width: rr.width - 72, height: 1))
    }
    let av = CGRect(x: rr.minX + 18, y: rr.midY - 13, width: 26, height: 26)
    fillRoundRect(av, radius: 7, color: app.3)
    drawText(app.4, x: av.midX, y: av.minY + 8, size: 11.5, weight: .bold, color: .white, centerX: true)

    let nameX = av.maxX + 14
    drawText(app.0, x: nameX, y: rr.midY + 4, size: 13, weight: .semibold, color: .white)
    if app.5 {
        drawText("· \(app.1)", x: nameX + 104, y: rr.midY + 4.5, size: 11.5, weight: .medium, color: NSColor(white: 0.65, alpha: 0.9))
    }
    let trackW = rr.width - 170
    let trackR = CGRect(x: nameX, y: rr.midY - 11, width: trackW, height: 4.5)
    fillRoundRect(trackR, radius: 2.2, color: rgba(1, 1, 1, 0.09))
    fillRoundRect(CGRect(x: nameX, y: rr.midY - 11, width: trackW * app.2, height: 4.5), radius: 2.2, color: rgba(0.24, 0.86, 0.72, 0.95))

    if app.5 {
        let qPill = CGRect(x: rr.maxX - 72, y: rr.midY - 12, width: 52, height: 24)
        fillRoundRect(qPill, radius: 7, color: rgba(0.98, 0.36, 0.38, 0.18))
        strokeRoundRect(qPill, radius: 7, color: rgba(0.98, 0.36, 0.38, 0.45), width: 1)
        drawText("Quit", x: qPill.midX, y: qPill.minY + 7.5, size: 11.5, weight: .semibold, color: NSColor(calibratedRed: 1.0, green: 0.42, blue: 0.42, alpha: 1), centerX: true)
    } else {
        drawText(app.1, x: rr.maxX - 20, y: rr.midY - 4, size: 12.5, weight: .medium, color: NSColor(white: 0.68, alpha: 0.9), alignRight: true)
    }
}

ctx.restoreGState()
strokeRoundRect(winRect, radius: 22, color: rgba(1, 1, 1, 0.16), width: 1.2)

// Save crisp Retina PNG
let outURL = URL(fileURLWithPath: outPath)
try FileManager.default.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)
guard let img = ctx.makeImage(),
      let dest = CGImageDestinationCreateWithURL(outURL as CFURL, UTType.png.identifier as CFString, 1, nil) else {
    exit(2)
}
CGImageDestinationAddImage(dest, img, [kCGImagePropertyDPIWidth: 144, kCGImagePropertyDPIHeight: 144] as CFDictionary)
guard CGImageDestinationFinalize(dest) else { exit(3) }
print("Generated high-res README preview at \(outPath)")
