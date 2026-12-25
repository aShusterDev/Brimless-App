#!/usr/bin/env swift
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: generate-icon.swift <output-icns-path> [--png <output-png-path>]\n", stderr)
    exit(1)
}

let outputICNS = URL(fileURLWithPath: CommandLine.arguments[1])
var outputPNG: URL?
if CommandLine.arguments.count >= 4, CommandLine.arguments[2] == "--png" {
    outputPNG = URL(fileURLWithPath: CommandLine.arguments[3])
}

/// Builds a smooth, precision isometric diamond/tile path with rounded corners.
func isometricTilePath(center: CGPoint, halfWidth: CGFloat, halfHeight: CGFloat, cornerRadius: CGFloat) -> CGPath {
    let top = CGPoint(x: center.x, y: center.y + halfHeight)
    let right = CGPoint(x: center.x + halfWidth, y: center.y)
    let bottom = CGPoint(x: center.x, y: center.y - halfHeight)
    let left = CGPoint(x: center.x - halfWidth, y: center.y)

    let path = CGMutablePath()
    let midTopLeft = CGPoint(x: (top.x + left.x) * 0.5, y: (top.y + left.y) * 0.5)
    path.move(to: midTopLeft)
    path.addArc(tangent1End: top, tangent2End: right, radius: cornerRadius)
    path.addArc(tangent1End: right, tangent2End: bottom, radius: cornerRadius)
    path.addArc(tangent1End: bottom, tangent2End: left, radius: cornerRadius)
    path.addArc(tangent1End: left, tangent2End: top, radius: cornerRadius)
    path.closeSubpath()
    return path
}

func renderPNGData(pixelSize: Int) throws -> Data {
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
    guard let ctx = CGContext(
        data: nil,
        width: pixelSize,
        height: pixelSize,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: bitmapInfo
    ) else {
        throw NSError(domain: "IconGen", code: 1)
    }

    let s = CGFloat(pixelSize)
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high

    // macOS squircle padding (~9.5% inset per Apple HIG)
    let inset = s * 0.095
    let rect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let radius = rect.width * 0.225
    let bgPath = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)

    // Soft outer squircle drop shadow
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -s * 0.018),
        blur: s * 0.04,
        color: CGColor(colorSpace: colorSpace, components: [0, 0, 0, 0.36])!
    )
    ctx.addPath(bgPath)
    ctx.setFillColor(CGColor(colorSpace: colorSpace, components: [0.07, 0.08, 0.10, 1])!)
    ctx.fillPath()
    ctx.restoreGState()

    // Clip to squircle interior
    ctx.saveGState()
    ctx.addPath(bgPath)
    ctx.clip()

    // Deep slate-obsidian vertical background gradient
    let bgColors = [
        CGColor(colorSpace: colorSpace, components: [0.14, 0.16, 0.20, 1])!,
        CGColor(colorSpace: colorSpace, components: [0.06, 0.07, 0.09, 1])!
    ] as CFArray
    if let grad = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            grad,
            start: CGPoint(x: rect.midX, y: rect.maxY),
            end: CGPoint(x: rect.midX, y: rect.minY),
            options: []
        )
    }

    // Subtle atmospheric teal-mint lift glow behind the floating planes
    let glowCenter = CGPoint(x: rect.midX, y: rect.midY + rect.height * 0.04)
    let glowColors = [
        CGColor(colorSpace: colorSpace, components: [0.24, 0.84, 0.72, 0.25])!,
        CGColor(colorSpace: colorSpace, components: [0.18, 0.66, 0.62, 0.07])!,
        CGColor(colorSpace: colorSpace, components: [0.10, 0.30, 0.35, 0.0])!
    ] as CFArray
    if let glow = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0.0, 0.55, 1.0]) {
        ctx.drawRadialGradient(
            glow,
            startCenter: glowCenter,
            startRadius: 0,
            endCenter: glowCenter,
            endRadius: rect.width * 0.52,
            options: []
        )
    }

    // Geometry for two layered floating planes lifting apart
    let tileHW = rect.width * 0.325
    let tileHH = rect.height * 0.185
    let tileCorner = rect.width * 0.055
    let bottomCenter = CGPoint(x: rect.midX, y: rect.midY - rect.height * 0.115)
    let topCenter = CGPoint(x: rect.midX, y: rect.midY + rect.height * 0.105)

    let bottomTile = isometricTilePath(center: bottomCenter, halfWidth: tileHW, halfHeight: tileHH, cornerRadius: tileCorner)
    let topTile = isometricTilePath(center: topCenter, halfWidth: tileHW, halfHeight: tileHH, cornerRadius: tileCorner)

    // --- 1. Bottom Foundation Plane (frosted dark slate glass) ---
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -s * 0.028),
        blur: s * 0.055,
        color: CGColor(colorSpace: colorSpace, components: [0, 0, 0, 0.55])!
    )
    ctx.addPath(bottomTile)
    ctx.setFillColor(CGColor(colorSpace: colorSpace, components: [0.18, 0.21, 0.26, 0.92])!)
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(bottomTile)
    ctx.clip()
    let bottomColors = [
        CGColor(colorSpace: colorSpace, components: [0.27, 0.31, 0.38, 0.88])!,
        CGColor(colorSpace: colorSpace, components: [0.14, 0.17, 0.22, 0.92])!
    ] as CFArray
    if let bGrad = CGGradient(colorsSpace: colorSpace, colors: bottomColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            bGrad,
            start: CGPoint(x: bottomCenter.x - tileHW, y: bottomCenter.y + tileHH),
            end: CGPoint(x: bottomCenter.x + tileHW, y: bottomCenter.y - tileHH),
            options: []
        )
    }
    ctx.restoreGState()

    // Crisp rim on bottom plane
    ctx.addPath(bottomTile)
    ctx.setStrokeColor(CGColor(colorSpace: colorSpace, components: [0.76, 0.84, 0.92, 0.32])!)
    ctx.setLineWidth(max(1.0, s * 0.008))
    ctx.strokePath()

    // --- 2. Subtle vertical air-gap sheen between planes ---
    let gapCenter = CGPoint(x: rect.midX, y: rect.midY - rect.height * 0.005)
    let gapGlowColors = [
        CGColor(colorSpace: colorSpace, components: [0.30, 0.92, 0.78, 0.24])!,
        CGColor(colorSpace: colorSpace, components: [0.30, 0.92, 0.78, 0.0])!
    ] as CFArray
    if let gapGrad = CGGradient(colorsSpace: colorSpace, colors: gapGlowColors, locations: [0.0, 1.0]) {
        ctx.drawRadialGradient(
            gapGrad,
            startCenter: gapCenter,
            startRadius: 0,
            endCenter: gapCenter,
            endRadius: tileHW * 0.95,
            options: []
        )
    }

    // --- 3. Top Lifted Plane (luminous crystalline mint-to-ice glass) ---
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -s * 0.035),
        blur: s * 0.06,
        color: CGColor(colorSpace: colorSpace, components: [0.0, 0.05, 0.06, 0.55])!
    )
    ctx.addPath(topTile)
    ctx.setFillColor(CGColor(colorSpace: colorSpace, components: [0.34, 0.88, 0.74, 0.90])!)
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(topTile)
    ctx.clip()
    let topColors = [
        CGColor(colorSpace: colorSpace, components: [0.90, 0.99, 0.97, 0.96])!,
        CGColor(colorSpace: colorSpace, components: [0.42, 0.90, 0.78, 0.92])!,
        CGColor(colorSpace: colorSpace, components: [0.16, 0.68, 0.60, 0.94])!
    ] as CFArray
    if let tGrad = CGGradient(colorsSpace: colorSpace, colors: topColors, locations: [0.0, 0.48, 1.0]) {
        ctx.drawLinearGradient(
            tGrad,
            start: CGPoint(x: topCenter.x - tileHW * 0.85, y: topCenter.y + tileHH),
            end: CGPoint(x: topCenter.x + tileHW * 0.85, y: topCenter.y - tileHH),
            options: []
        )
    }

    // Diagonal glass specular sweep across top plane
    let sheenPath = CGMutablePath()
    sheenPath.move(to: CGPoint(x: topCenter.x - tileHW, y: topCenter.y + tileHH * 0.25))
    sheenPath.addLine(to: CGPoint(x: topCenter.x + tileHW * 0.15, y: topCenter.y + tileHH * 1.1))
    sheenPath.addLine(to: CGPoint(x: topCenter.x + tileHW * 0.65, y: topCenter.y + tileHH * 0.7))
    sheenPath.addLine(to: CGPoint(x: topCenter.x - tileHW * 0.45, y: topCenter.y - tileHH * 0.15))
    sheenPath.closeSubpath()
    ctx.addPath(sheenPath)
    ctx.setFillColor(CGColor(colorSpace: colorSpace, components: [1, 1, 1, 0.22])!)
    ctx.fillPath()
    ctx.restoreGState()

    // Razor-sharp glass highlight border on top plane
    ctx.addPath(topTile)
    ctx.setStrokeColor(CGColor(colorSpace: colorSpace, components: [1, 1, 1, 0.65])!)
    ctx.setLineWidth(max(1.0, s * 0.0085))
    ctx.strokePath()

    // Outer squircle inner hairline highlight rim
    ctx.addPath(bgPath)
    ctx.setStrokeColor(CGColor(colorSpace: colorSpace, components: [1, 1, 1, 0.14])!)
    ctx.setLineWidth(max(1.0, s * 0.0075))
    ctx.strokePath()

    ctx.restoreGState()

    let mutableData = NSMutableData()
    guard let cgImage = ctx.makeImage(),
          let dest = CGImageDestinationCreateWithData(mutableData as CFMutableData, UTType.png.identifier as CFString, 1, nil) else {
        throw NSError(domain: "IconGen", code: 2)
    }
    CGImageDestinationAddImage(dest, cgImage, nil)
    guard CGImageDestinationFinalize(dest) else {
        throw NSError(domain: "IconGen", code: 3)
    }
    return mutableData as Data
}

// Standard Apple ICNS PNG chunk types (supported on all modern macOS versions)
let entries: [(String, Int)] = [
    ("icp4", 16),   // 16x16
    ("ic11", 32),   // 16x16@2x
    ("icp5", 32),   // 32x32
    ("ic12", 64),   // 32x32@2x
    ("ic07", 128),  // 128x128
    ("ic13", 256),  // 128x128@2x
    ("ic08", 256),  // 256x256
    ("ic14", 512),  // 256x256@2x
    ("ic09", 512),  // 512x512
    ("ic10", 1024)  // 512x512@2x
]

var renderedCache: [Int: Data] = [:]
var body = Data()

for (ostype, px) in entries {
    let png: Data
    if let cached = renderedCache[px] {
        png = cached
    } else {
        png = try renderPNGData(pixelSize: px)
        renderedCache[px] = png
    }

    body.append(contentsOf: ostype.utf8)
    var chunkLength = UInt32(png.count + 8).bigEndian
    withUnsafeBytes(of: &chunkLength) { body.append(contentsOf: $0) }
    body.append(png)
}

var icns = Data()
icns.append(contentsOf: "icns".utf8)
var totalLength = UInt32(body.count + 8).bigEndian
withUnsafeBytes(of: &totalLength) { icns.append(contentsOf: $0) }
icns.append(body)

try FileManager.default.createDirectory(
    at: outputICNS.deletingLastPathComponent(),
    withIntermediateDirectories: true
)
try icns.write(to: outputICNS)

if let outputPNG {
    let pngData = try renderedCache[512] ?? renderPNGData(pixelSize: 512)
    try FileManager.default.createDirectory(
        at: outputPNG.deletingLastPathComponent(),
        withIntermediateDirectories: true
    )
    try pngData.write(to: outputPNG)
    print("Generated PNG logo at \(outputPNG.path) (\(pngData.count) bytes)")
}

print("Generated icon at \(outputICNS.path) (\(icns.count) bytes)")
