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

    // Soft drop shadow
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -s * 0.018),
        blur: s * 0.04,
        color: CGColor(colorSpace: colorSpace, components: [0, 0, 0, 0.35])!
    )
    ctx.addPath(bgPath)
    ctx.setFillColor(CGColor(colorSpace: colorSpace, components: [0.08, 0.09, 0.11, 1])!)
    ctx.fillPath()
    ctx.restoreGState()

    // Background obsidian gradient
    ctx.saveGState()
    ctx.addPath(bgPath)
    ctx.clip()

    let bgColors = [
        CGColor(colorSpace: colorSpace, components: [0.15, 0.17, 0.20, 1])!,
        CGColor(colorSpace: colorSpace, components: [0.07, 0.08, 0.10, 1])!
    ] as CFArray
    if let grad = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            grad,
            start: CGPoint(x: rect.midX, y: rect.maxY),
            end: CGPoint(x: rect.midX, y: rect.minY),
            options: []
        )
    }

    // Subtle radial mint glow
    let glowColors = [
        CGColor(colorSpace: colorSpace, components: [0.20, 0.78, 0.62, 0.24])!,
        CGColor(colorSpace: colorSpace, components: [0.20, 0.78, 0.62, 0.0])!
    ] as CFArray
    if let glow = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0.0, 1.0]) {
        ctx.drawRadialGradient(
            glow,
            startCenter: CGPoint(x: rect.midX, y: rect.midY),
            startRadius: 0,
            endCenter: CGPoint(x: rect.midX, y: rect.midY),
            endRadius: rect.width * 0.48,
            options: []
        )
    }

    // Minimalist hairline rim
    ctx.addPath(bgPath)
    ctx.setStrokeColor(CGColor(colorSpace: colorSpace, components: [1, 1, 1, 0.14])!)
    ctx.setLineWidth(max(1.0, s * 0.008))
    ctx.strokePath()

    // Center minimalist gauge ring
    let center = CGPoint(x: rect.midX, y: rect.midY)
    let ringRadius = rect.width * 0.285
    let strokeWidth = max(1.5, rect.width * 0.075)

    // Track circle
    ctx.beginPath()
    ctx.addArc(center: center, radius: ringRadius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
    ctx.setStrokeColor(CGColor(colorSpace: colorSpace, components: [1, 1, 1, 0.11])!)
    ctx.setLineWidth(strokeWidth)
    ctx.strokePath()

    // Active sweep arc
    let arcPath = CGMutablePath()
    arcPath.addArc(
        center: center,
        radius: ringRadius,
        startAngle: .pi * 0.55,
        endAngle: -.pi * 0.85,
        clockwise: true
    )
    let strokedArc = arcPath.copy(
        strokingWithWidth: strokeWidth,
        lineCap: .round,
        lineJoin: .round,
        miterLimit: 10
    )

    ctx.saveGState()
    ctx.addPath(strokedArc)
    ctx.clip()
    let arcColors = [
        CGColor(colorSpace: colorSpace, components: [0.22, 0.85, 0.68, 1])!,
        CGColor(colorSpace: colorSpace, components: [0.92, 0.99, 0.97, 1])!
    ] as CFArray
    if let arcGrad = CGGradient(colorsSpace: colorSpace, colors: arcColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            arcGrad,
            start: CGPoint(x: rect.minX, y: rect.minY),
            end: CGPoint(x: rect.maxX, y: rect.maxY),
            options: []
        )
    }
    ctx.restoreGState()

    // Minimalist center dot
    let dotRadius = max(1.0, rect.width * 0.055)
    ctx.setFillColor(CGColor(colorSpace: colorSpace, components: [0.96, 0.98, 0.99, 0.95])!)
    ctx.fillEllipse(in: CGRect(
        x: center.x - dotRadius,
        y: center.y - dotRadius,
        width: dotRadius * 2,
        height: dotRadius * 2
    ))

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
