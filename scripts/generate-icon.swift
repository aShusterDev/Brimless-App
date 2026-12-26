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
let forceNoSnow = CommandLine.arguments.contains("--no-snow")
let fullBleed = CommandLine.arguments.contains("--full-bleed")
if let idx = CommandLine.arguments.firstIndex(of: "--png"), idx + 1 < CommandLine.arguments.count {
    outputPNG = URL(fileURLWithPath: CommandLine.arguments[idx + 1])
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

    // macOS squircle padding (~9.5% inset per Apple HIG), or full-bleed for crisp web/UI icons
    let inset = fullBleed ? (s * 0.01) : (s * 0.095)
    let rect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let radius = rect.width * 0.225
    let bgPath = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)

    // Outer soft drop shadow (omitted in full-bleed mode so CSS controls shadows cleanly)
    if !fullBleed {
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
    }

    // Clip to squircle interior
    ctx.saveGState()
    ctx.addPath(bgPath)
    ctx.clip()

    // Deep obsidian-slate vertical background gradient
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

    // Subtle atmospheric mint glow centered inside the vessel
    let glowCenter = CGPoint(x: rect.midX, y: rect.midY - rect.height * 0.03)
    let glowColors = [
        CGColor(colorSpace: colorSpace, components: [0.22, 0.86, 0.72, 0.24])!,
        CGColor(colorSpace: colorSpace, components: [0.15, 0.62, 0.56, 0.07])!,
        CGColor(colorSpace: colorSpace, components: [0.08, 0.20, 0.24, 0.0])!
    ] as CFArray
    if let glow = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0.0, 0.52, 1.0]) {
        ctx.drawRadialGradient(
            glow,
            startCenter: glowCenter,
            startRadius: 0,
            endCenter: glowCenter,
            endRadius: rect.width * 0.52,
            options: []
        )
    }

    // --- Precision Open-Top Memory Chamber ("Brimless": open top, calm low fill, zero overflow) ---
    let vesselW = rect.width * 0.58
    let vesselH = rect.height * 0.44
    let vesselX = rect.midX - vesselW * 0.5
    let vesselBottomY = rect.midY - rect.height * 0.255
    let vesselTopY = vesselBottomY + vesselH
    let bottomCornerR = vesselW * 0.22
    let strokeW = max(1.5, rect.width * 0.030)

    // Symmetrical subtle dashed "brim" reference line across the open top (shows headroom below the brim!)
    ctx.saveGState()
    ctx.setStrokeColor(CGColor(colorSpace: colorSpace, components: [0.80, 0.90, 0.94, 0.24])!)
    ctx.setLineWidth(max(1.0, rect.width * 0.008))
    ctx.setLineCap(.round)
    let brimInset = strokeW * 1.6
    let brimStartX = vesselX + brimInset
    let brimSpan = vesselW - brimInset * 2
    let dashCount = 7
    let dashLen = brimSpan * 0.072
    let gapLen = (brimSpan - CGFloat(dashCount) * dashLen) / CGFloat(dashCount - 1)
    for i in 0..<dashCount {
        let x0 = brimStartX + CGFloat(i) * (dashLen + gapLen)
        ctx.move(to: CGPoint(x: x0, y: vesselTopY))
        ctx.addLine(to: CGPoint(x: x0 + dashLen, y: vesselTopY))
    }
    ctx.strokePath()
    ctx.restoreGState()

    // Closed interior clip shape for subtle glass chamber backing
    let interiorPath = CGMutablePath()
    interiorPath.move(to: CGPoint(x: vesselX, y: vesselTopY))
    interiorPath.addLine(to: CGPoint(x: vesselX, y: vesselBottomY + bottomCornerR))
    interiorPath.addArc(
        center: CGPoint(x: vesselX + bottomCornerR, y: vesselBottomY + bottomCornerR),
        radius: bottomCornerR,
        startAngle: .pi,
        endAngle: .pi * 1.5,
        clockwise: false
    )
    interiorPath.addLine(to: CGPoint(x: vesselX + vesselW - bottomCornerR, y: vesselBottomY))
    interiorPath.addArc(
        center: CGPoint(x: vesselX + vesselW - bottomCornerR, y: vesselBottomY + bottomCornerR),
        radius: bottomCornerR,
        startAngle: .pi * 1.5,
        endAngle: 0,
        clockwise: false
    )
    interiorPath.addLine(to: CGPoint(x: vesselX + vesselW, y: vesselTopY))
    interiorPath.closeSubpath()

    ctx.saveGState()
    ctx.addPath(interiorPath)
    ctx.clip()
    let glassBgColors = [
        CGColor(colorSpace: colorSpace, components: [1, 1, 1, 0.00])!,
        CGColor(colorSpace: colorSpace, components: [0.65, 0.80, 0.88, 0.06])!,
        CGColor(colorSpace: colorSpace, components: [0.40, 0.60, 0.68, 0.11])!
    ] as CFArray
    if let glassGrad = CGGradient(colorsSpace: colorSpace, colors: glassBgColors, locations: [0.0, 0.55, 1.0]) {
        ctx.drawLinearGradient(
            glassGrad,
            start: CGPoint(x: rect.midX, y: vesselTopY),
            end: CGPoint(x: rect.midX, y: vesselBottomY),
            options: []
        )
    }
    ctx.restoreGState()

    // --- Calm Freed-Memory Fill (precision inset pill-bottom chamber fill at ~44% height) ---
    let innerGap = strokeW * 1.15
    let innerRect = CGRect(
        x: vesselX + innerGap,
        y: vesselBottomY + innerGap,
        width: vesselW - innerGap * 2,
        height: vesselH * 0.44
    )
    let innerBottomR = max(2, bottomCornerR - innerGap)
    let innerTopR = rect.width * 0.028

    let fillPath = CGMutablePath()
    fillPath.move(to: CGPoint(x: innerRect.minX + innerTopR, y: innerRect.maxY))
    fillPath.addLine(to: CGPoint(x: innerRect.maxX - innerTopR, y: innerRect.maxY))
    fillPath.addArc(
        center: CGPoint(x: innerRect.maxX - innerTopR, y: innerRect.maxY - innerTopR),
        radius: innerTopR,
        startAngle: .pi * 0.5,
        endAngle: 0,
        clockwise: true
    )
    fillPath.addLine(to: CGPoint(x: innerRect.maxX, y: innerRect.minY + innerBottomR))
    fillPath.addArc(
        center: CGPoint(x: innerRect.maxX - innerBottomR, y: innerRect.minY + innerBottomR),
        radius: innerBottomR,
        startAngle: 0,
        endAngle: -.pi * 0.5,
        clockwise: true
    )
    fillPath.addLine(to: CGPoint(x: innerRect.minX + innerBottomR, y: innerRect.minY))
    fillPath.addArc(
        center: CGPoint(x: innerRect.minX + innerBottomR, y: innerRect.minY + innerBottomR),
        radius: innerBottomR,
        startAngle: -.pi * 0.5,
        endAngle: -.pi,
        clockwise: true
    )
    fillPath.addLine(to: CGPoint(x: innerRect.minX, y: innerRect.maxY - innerTopR))
    fillPath.addArc(
        center: CGPoint(x: innerRect.minX + innerTopR, y: innerRect.maxY - innerTopR),
        radius: innerTopR,
        startAngle: .pi,
        endAngle: .pi * 0.5,
        clockwise: true
    )
    fillPath.closeSubpath()

    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: 0),
        blur: s * 0.032,
        color: CGColor(colorSpace: colorSpace, components: [0.22, 0.88, 0.74, 0.35])!
    )
    ctx.addPath(fillPath)
    ctx.setFillColor(CGColor(colorSpace: colorSpace, components: [0.24, 0.84, 0.70, 0.94])!)
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(fillPath)
    ctx.clip()
    let liquidColors = [
        CGColor(colorSpace: colorSpace, components: [0.76, 0.99, 0.93, 0.98])!,
        CGColor(colorSpace: colorSpace, components: [0.26, 0.86, 0.72, 0.96])!,
        CGColor(colorSpace: colorSpace, components: [0.10, 0.56, 0.50, 0.98])!
    ] as CFArray
    if let lGrad = CGGradient(colorsSpace: colorSpace, colors: liquidColors, locations: [0.0, 0.42, 1.0]) {
        ctx.drawLinearGradient(
            lGrad,
            start: CGPoint(x: innerRect.midX, y: innerRect.maxY),
            end: CGPoint(x: innerRect.midX, y: innerRect.minY),
            options: []
        )
    }
    ctx.restoreGState()

    // Crisp luminous top edge highlight on the calm memory bar
    ctx.addPath(fillPath)
    ctx.setStrokeColor(CGColor(colorSpace: colorSpace, components: [0.95, 1.0, 0.99, 0.55])!)
    ctx.setLineWidth(max(0.8, rect.width * 0.007))
    ctx.strokePath()

    // --- Open-Top U-Shaped Vessel Outline (fades cleanly at upper tips -> truly brimless) ---
    let uStrokePath = CGMutablePath()
    uStrokePath.move(to: CGPoint(x: vesselX, y: vesselTopY))
    uStrokePath.addLine(to: CGPoint(x: vesselX, y: vesselBottomY + bottomCornerR))
    uStrokePath.addArc(
        center: CGPoint(x: vesselX + bottomCornerR, y: vesselBottomY + bottomCornerR),
        radius: bottomCornerR,
        startAngle: .pi,
        endAngle: .pi * 1.5,
        clockwise: false
    )
    uStrokePath.addLine(to: CGPoint(x: vesselX + vesselW - bottomCornerR, y: vesselBottomY))
    uStrokePath.addArc(
        center: CGPoint(x: vesselX + vesselW - bottomCornerR, y: vesselBottomY + bottomCornerR),
        radius: bottomCornerR,
        startAngle: .pi * 1.5,
        endAngle: 0,
        clockwise: false
    )
    uStrokePath.addLine(to: CGPoint(x: vesselX + vesselW, y: vesselTopY))

    let strokedU = uStrokePath.copy(
        strokingWithWidth: strokeW,
        lineCap: .round,
        lineJoin: .round,
        miterLimit: 10
    )

    ctx.saveGState()
    ctx.addPath(strokedU)
    ctx.clip()
    let vesselStrokeColors = [
        CGColor(colorSpace: colorSpace, components: [0.85, 0.94, 0.96, 0.25])!,
        CGColor(colorSpace: colorSpace, components: [0.90, 0.95, 0.98, 0.88])!,
        CGColor(colorSpace: colorSpace, components: [0.76, 0.85, 0.92, 0.96])!
    ] as CFArray
    if let vsGrad = CGGradient(colorsSpace: colorSpace, colors: vesselStrokeColors, locations: [0.0, 0.45, 1.0]) {
        ctx.drawLinearGradient(
            vsGrad,
            start: CGPoint(x: rect.midX, y: vesselTopY + strokeW),
            end: CGPoint(x: rect.midX, y: vesselBottomY - strokeW),
            options: []
        )
    }
    ctx.restoreGState()

    // --- Sleek Upright Lifted Memory/App Bars Evaporating Upward Out of the Open Brim ---
    // Three aligned horizontal translucent bars rising higher, narrowing & fading — unmistakably
    // reads as "lifting away bloat & flushing memory up and out past the brim".
    struct RisingBar {
        let y: CGFloat
        let width: CGFloat
        let height: CGFloat
        let alpha: CGFloat
    }

    let bars: [RisingBar] = [
        RisingBar(
            y: vesselTopY - rect.height * 0.055,
            width: innerRect.width * 0.72,
            height: rect.height * 0.058,
            alpha: 0.92
        ),
        RisingBar(
            y: vesselTopY + rect.height * 0.055,
            width: innerRect.width * 0.48,
            height: rect.height * 0.048,
            alpha: 0.68
        ),
        RisingBar(
            y: vesselTopY + rect.height * 0.145,
            width: innerRect.width * 0.26,
            height: rect.height * 0.038,
            alpha: 0.42
        )
    ]

    for bar in bars {
        let bRect = CGRect(
            x: rect.midX - bar.width * 0.5,
            y: bar.y - bar.height * 0.5,
            width: bar.width,
            height: bar.height
        )
        let bPath = CGPath(
            roundedRect: bRect,
            cornerWidth: bar.height * 0.5,
            cornerHeight: bar.height * 0.5,
            transform: nil
        )

        ctx.saveGState()
        ctx.setShadow(
            offset: CGSize(width: 0, height: -s * 0.006),
            blur: s * 0.022,
            color: CGColor(colorSpace: colorSpace, components: [0.22, 0.88, 0.74, bar.alpha * 0.35])!
        )
        ctx.addPath(bPath)
        ctx.clip()

        let barColors = [
            CGColor(colorSpace: colorSpace, components: [0.92, 1.0, 0.98, bar.alpha])!,
            CGColor(colorSpace: colorSpace, components: [0.36, 0.90, 0.78, bar.alpha * 0.88])!
        ] as CFArray
        if let barGrad = CGGradient(colorsSpace: colorSpace, colors: barColors, locations: [0.0, 1.0]) {
            ctx.drawLinearGradient(
                barGrad,
                start: CGPoint(x: bRect.midX, y: bRect.maxY),
                end: CGPoint(x: bRect.midX, y: bRect.minY),
                options: []
            )
        }
        ctx.restoreGState()

        ctx.addPath(bPath)
        ctx.setStrokeColor(CGColor(colorSpace: colorSpace, components: [1, 1, 1, bar.alpha * 0.55])!)
        ctx.setLineWidth(max(0.75, s * 0.005))
        ctx.strokePath()
    }

    // Subtle holiday snow effect baked into the icon through January 15, 2027
    var holidayCutoffComps = DateComponents()
    holidayCutoffComps.year = 2027
    holidayCutoffComps.month = 1
    holidayCutoffComps.day = 16
    let isHolidayIcon = !forceNoSnow && ((Calendar(identifier: .gregorian).date(from: holidayCutoffComps).map { Date() < $0 }) ?? false)

    if isHolidayIcon {
        // Delicate frosted winter shimmer at the top of the squircle
        let frostColors = [
            CGColor(colorSpace: colorSpace, components: [0.88, 0.97, 1.0, 0.16])!,
            CGColor(colorSpace: colorSpace, components: [0.80, 0.94, 1.0, 0.0])!
        ] as CFArray
        if let frostGrad = CGGradient(colorsSpace: colorSpace, colors: frostColors, locations: [0.0, 1.0]) {
            ctx.drawLinearGradient(
                frostGrad,
                start: CGPoint(x: rect.midX, y: rect.maxY),
                end: CGPoint(x: rect.midX, y: rect.maxY - rect.height * 0.28),
                options: []
            )
        }

        // Crisp minimalist snowflakes & drifting snow dots cleanly separated around the open-brim chamber
        let snowDots: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (0.24, 0.89, 0.014, 0.82),
            (0.13, 0.87, 0.010, 0.62),
            (0.73, 0.89, 0.014, 0.84),
            (0.86, 0.82, 0.011, 0.72),
            (0.13, 0.54, 0.011, 0.56),
            (0.86, 0.44, 0.012, 0.58),
            (0.21, 0.16, 0.011, 0.48),
            (0.80, 0.17, 0.012, 0.52),
            (0.62, 0.90, 0.009, 0.56),
            (0.15, 0.34, 0.009, 0.44)
        ]
        for (nx, ny, nr, alpha) in snowDots {
            let cx = rect.minX + rect.width * nx
            let cy = rect.minY + rect.height * ny
            let r = max(0.8, rect.width * nr)
            ctx.setFillColor(CGColor(colorSpace: colorSpace, components: [0.95, 0.99, 1.0, alpha])!)
            ctx.fillEllipse(in: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
        }

        // Two tiny geometric 6-point winter snow stars floating cleanly in their own open space
        let starSpecs: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (0.15, 0.73, 0.029, 0.86),
            (0.85, 0.66, 0.026, 0.84)
        ]
        for (sx, sy, sr, alpha) in starSpecs {
            let center = CGPoint(x: rect.minX + rect.width * sx, y: rect.minY + rect.height * sy)
            let arm = max(1.2, rect.width * sr)
            ctx.saveGState()
            ctx.setStrokeColor(CGColor(colorSpace: colorSpace, components: [0.95, 0.99, 1.0, alpha])!)
            ctx.setLineWidth(max(0.7, rect.width * 0.007))
            ctx.setLineCap(.round)
            for k in 0..<3 {
                let angle = CGFloat(k) * (.pi / 3.0)
                let dx = cos(angle) * arm
                let dy = sin(angle) * arm
                ctx.move(to: CGPoint(x: center.x - dx, y: center.y - dy))
                ctx.addLine(to: CGPoint(x: center.x + dx, y: center.y + dy))
            }
            ctx.strokePath()
            ctx.restoreGState()
        }
    }

    // Subtle outer squircle hairline rim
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
