import AppKit
import QuartzCore
import SwiftUI

/// Hardware-accelerated native macOS frosted glass vibrancy (composited by WindowServer at ~0% CPU).
struct VisualEffectBackdrop: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    let blendingMode: NSVisualEffectView.BlendingMode
    var state: NSVisualEffectView.State = .active

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = state
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
        nsView.state = state
    }
}

/// Configures the main window for true behind-window glass translucency and fluid macOS resizing.
/// Runs once per NSWindow to avoid triggering AppKit chrome invalidation on SwiftUI redraws.
struct MainWindowGlassConfigurator: NSViewRepresentable {
    final class Coordinator {
        var configuredWindowID: ObjectIdentifier?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            configureIfNeeded(view.window, coordinator: context.coordinator)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        if let window = nsView.window,
           context.coordinator.configuredWindowID != ObjectIdentifier(window) {
            DispatchQueue.main.async {
                configureIfNeeded(window, coordinator: context.coordinator)
            }
        }
    }

    private func configureIfNeeded(_ window: NSWindow?, coordinator: Coordinator) {
        guard let window else { return }
        let id = ObjectIdentifier(window)
        guard coordinator.configuredWindowID != id else { return }
        coordinator.configuredWindowID = id

        window.isOpaque = false
        window.backgroundColor = .clear
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.styleMask.insert(.fullSizeContentView)
        window.isMovableByWindowBackground = true
    }
}

enum BrimTheme {
    /// Luminous ice-mint highlight from the top edge of the Brimless logo fill
    static let ice = Color(red: 0.72, green: 0.98, blue: 0.92)
    /// Core signature mint from the Brimless logo
    static let mint = Color(red: 0.24, green: 0.86, blue: 0.72)
    /// Deep crystalline teal from the bottom of the Brimless vessel
    static let teal = Color(red: 0.11, green: 0.58, blue: 0.54)
    /// Cool oceanic cyan accent for subtle multi-tone glass depth
    static let cyan = Color(red: 0.20, green: 0.68, blue: 0.92)
    /// Soft violet for wired memory accent
    static let violet = Color(red: 0.58, green: 0.46, blue: 0.98)
    /// Rich emerald for readable text/icons on dark surfaces (~6.5:1 WCAG AA contrast)
    static let accentText = Color(red: 0.14, green: 0.72, blue: 0.59)

    /// Returns high-contrast ice-mint when macOS "Increase Contrast" is enabled.
    static func adaptiveAccentText(for contrast: ColorSchemeContrast) -> Color {
        contrast == .increased ? ice : accentText
    }

    static func cardBorderOpacity(for contrast: ColorSchemeContrast, accentGlow: Bool) -> Double {
        if contrast == .increased {
            return accentGlow ? 0.78 : 0.42
        }
        return accentGlow ? 0.46 : 0.18
    }

    static let mintGradient = LinearGradient(
        colors: [mint, teal],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let luminousGradient = LinearGradient(
        colors: [ice, mint, teal],
        startPoint: .top,
        endPoint: .bottom
    )

    static let ringGradient = LinearGradient(
        colors: [ice, mint, cyan.opacity(0.9), teal],
        startPoint: .topTrailing,
        endPoint: .bottomLeading
    )

    /// Warm amber-yellow for available software updates
    static let amber = Color(red: 0.98, green: 0.74, blue: 0.18)
    static let amberDeep = Color(red: 0.88, green: 0.56, blue: 0.08)
    static let amberText = Color(red: 0.86, green: 0.58, blue: 0.08)

    static let amberGradient = LinearGradient(
        colors: [Color(red: 1.0, green: 0.82, blue: 0.30), amberDeep],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let warningGradient = LinearGradient(
        colors: [Color(red: 1.0, green: 0.74, blue: 0.28), Color(red: 0.95, green: 0.50, blue: 0.18)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let dangerGradient = LinearGradient(
        colors: [Color(red: 0.98, green: 0.36, blue: 0.38), Color(red: 0.82, green: 0.18, blue: 0.24)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let smoothSpring = Animation.spring(response: 0.34, dampingFraction: 0.85)
    static let snappySpring = Animation.spring(response: 0.24, dampingFraction: 0.82)
    static let gentleSpring = Animation.spring(response: 0.52, dampingFraction: 0.86)
    /// Unhurried, silk-smooth spring specifically for collapsing and expanding the sidebar.
    static let sidebarSpring = Animation.spring(response: 0.52, dampingFraction: 0.90)
}

/// Tactile, butter-smooth button style with subtle press compression and hover lift.
struct BrimPrimaryButtonStyle: ButtonStyle {
    var tint: LinearGradient = BrimTheme.mintGradient
    var glowColor: Color = BrimTheme.mint

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ViewState private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Color(red: 0.04, green: 0.12, blue: 0.11))
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(tint)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(
                                LinearGradient(
                                    colors: [Color.white.opacity(isHovered ? 0.55 : 0.35), Color.white.opacity(0.08)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 1
                            )
                    )
                    .shadow(
                        color: glowColor.opacity(configuration.isPressed ? 0.18 : (isHovered ? 0.42 : 0.24)),
                        radius: configuration.isPressed ? 4 : (isHovered ? 14 : 9),
                        y: configuration.isPressed ? 1 : 3
                    )
            )
            .scaleEffect(reduceMotion ? 1.0 : (configuration.isPressed ? 0.965 : (isHovered ? 1.018 : 1.0)))
            .animation(reduceMotion ? nil : BrimTheme.snappySpring, value: configuration.isPressed)
            .animation(reduceMotion ? nil : BrimTheme.snappySpring, value: isHovered)
            .onHover { isHovered = $0 }
    }
}

/// Subtle, restrained hover & press micro-animation for secondary/grey buttons
/// ("Close", "Later", "GitHub", "Deselect All", icon buttons, etc.).
struct BrimSubtleButtonStyle: ButtonStyle {
    var cornerRadius: CGFloat = 8
    var hoverFillOpacity: Double = 0.085
    var restingFillOpacity: Double = 0.0
    var showHoverBorder: Bool = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @ViewState private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(isHovered || contrast == .increased ? Color.primary : Color.secondary)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Color.primary.opacity(isHovered ? hoverFillOpacity : restingFillOpacity))
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        Color.white.opacity(
                            contrast == .increased
                                ? (isHovered ? 0.40 : 0.24)
                                : (showHoverBorder && isHovered ? 0.14 : 0)
                        ),
                        lineWidth: 1
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .scaleEffect(reduceMotion ? 1.0 : (configuration.isPressed ? 0.96 : (isHovered ? 1.02 : 1.0)))
            .animation(reduceMotion ? nil : BrimTheme.snappySpring, value: isHovered)
            .animation(reduceMotion ? nil : BrimTheme.snappySpring, value: configuration.isPressed)
            .onHover { isHovered = $0 }
    }
}

/// Tactile hover/press micro-animation for pill-styled toggle/refresh buttons.
struct BrimTintedPillButtonStyle: ButtonStyle {
    var tint: Color = BrimTheme.mint
    var cornerRadius: CGFloat = 8

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @ViewState private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(tint.opacity(isHovered ? 0.21 : 0.13))
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        tint.opacity(contrast == .increased ? 0.68 : (isHovered ? 0.42 : 0.26)),
                        lineWidth: 1
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .scaleEffect(reduceMotion ? 1.0 : (configuration.isPressed ? 0.96 : (isHovered ? 1.02 : 1.0)))
            .animation(reduceMotion ? nil : BrimTheme.snappySpring, value: isHovered)
            .animation(reduceMotion ? nil : BrimTheme.snappySpring, value: configuration.isPressed)
            .onHover { isHovered = $0 }
    }
}

struct BrimDestructiveButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ViewState private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(BrimTheme.dangerGradient)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(
                                LinearGradient(
                                    colors: [Color.white.opacity(isHovered ? 0.40 : 0.22), Color.white.opacity(0.05)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 1
                            )
                    )
                    .shadow(
                        color: Color.red.opacity(configuration.isPressed ? 0.15 : (isHovered ? 0.36 : 0.20)),
                        radius: configuration.isPressed ? 4 : (isHovered ? 11 : 6),
                        y: configuration.isPressed ? 1 : 3
                    )
            )
            .scaleEffect(reduceMotion ? 1.0 : (configuration.isPressed ? 0.965 : (isHovered ? 1.018 : 1.0)))
            .animation(reduceMotion ? nil : BrimTheme.snappySpring, value: configuration.isPressed)
            .animation(reduceMotion ? nil : BrimTheme.snappySpring, value: isHovered)
            .onHover { isHovered = $0 }
    }
}

/// Task-aware modern loading animation style shared coherently across Brimless
/// (Quick Scan, Memory Flush, App Uninstall, System Junk, and Software Updates).
enum BrimLoaderTask: Equatable, Sendable {
    case scan
    case flush
    case clean
    case uninstall
    case update

    var accentColor: Color {
        switch self {
        case .scan: return BrimTheme.mint
        case .flush: return BrimTheme.ice
        case .clean: return BrimTheme.cyan
        case .uninstall: return Color.red
        case .update: return BrimTheme.amber
        }
    }

    var ringColors: [Color] {
        switch self {
        case .scan: return [BrimTheme.ice, BrimTheme.mint, BrimTheme.cyan, BrimTheme.mint.opacity(0.05)]
        case .flush: return [Color.white, BrimTheme.ice, BrimTheme.mint, BrimTheme.mint.opacity(0.05)]
        case .clean: return [BrimTheme.ice, BrimTheme.cyan, BrimTheme.mint, BrimTheme.cyan.opacity(0.05)]
        case .uninstall: return [Color(red: 1.0, green: 0.58, blue: 0.56), Color.red, Color(red: 0.84, green: 0.16, blue: 0.24), Color.red.opacity(0.05)]
        case .update: return [Color(red: 1.0, green: 0.90, blue: 0.52), BrimTheme.amber, BrimTheme.amberDeep, BrimTheme.amber.opacity(0.05)]
        }
    }

    var strokeDuration: Double {
        switch self {
        case .scan: return 1.15
        case .flush: return 0.95
        case .clean: return 1.05
        case .uninstall: return 1.0
        case .update: return 1.2
        }
    }
}

/// Sleek, GPU-composited orbital activity loader replacing legacy system spinners across Brimless.
/// Adapts its gradient palette and center-glyph micro-motion to each task while staying universally coherent.
struct BrimActivityLoader: View {
    let task: BrimLoaderTask
    var size: CGFloat = 20
    var lineWidth: CGFloat? = nil
    var icon: String? = nil
    var showHalo: Bool = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ViewState private var rotation: Double = 0
    @ViewState private var counterRotation: Double = 0
    @ViewState private var pulse = false

    private var resolvedLineWidth: CGFloat {
        lineWidth ?? max(2.0, size * 0.115)
    }

    var body: some View {
        ZStack {
            if showHalo {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [task.accentColor.opacity(pulse ? 0.28 : 0.14), Color.clear],
                            center: .center,
                            startRadius: size * 0.15,
                            endRadius: size * 0.72
                        )
                    )
                    .frame(width: size * 1.45, height: size * 1.45)
                    .scaleEffect(pulse ? 1.06 : 0.94)
            }

            // Subtle glass track
            Circle()
                .stroke(task.accentColor.opacity(0.16), lineWidth: resolvedLineWidth)
                .frame(width: size, height: size)

            // Primary luminous sweep arc
            Circle()
                .trim(from: 0.06, to: 0.74)
                .stroke(
                    AngularGradient(
                        gradient: Gradient(colors: task.ringColors),
                        center: .center
                    ),
                    style: StrokeStyle(lineWidth: resolvedLineWidth, lineCap: .round)
                )
                .frame(width: size, height: size)
                .rotationEffect(.degrees(rotation))

            // Secondary subtle inner counter-orbit on medium/large loaders
            if size >= 32 {
                Circle()
                    .trim(from: 0.12, to: 0.34)
                    .stroke(
                        task.accentColor.opacity(0.45),
                        style: StrokeStyle(lineWidth: max(1.4, resolvedLineWidth * 0.58), lineCap: .round)
                    )
                    .frame(width: size * 0.74, height: size * 0.74)
                    .rotationEffect(.degrees(counterRotation))
            }

            if let icon, size >= 24 {
                taskGlyph(icon)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
        .onAppear {
            guard !reduceMotion else {
                rotation = 0
                counterRotation = 0
                pulse = false
                return
            }
            rotation = 0
            counterRotation = 0
            withAnimation(.linear(duration: task.strokeDuration).repeatForever(autoreverses: false)) {
                rotation = 360
            }
            if size >= 32 {
                withAnimation(.linear(duration: task.strokeDuration * 1.65).repeatForever(autoreverses: false)) {
                    counterRotation = -360
                }
            }
            withAnimation(.easeInOut(duration: 0.85).repeatForever(autoreverses: true)) {
                pulse = true
            }
        }
        .onDisappear {
            pulse = false
        }
    }

    @ViewBuilder
    private func taskGlyph(_ symbol: String) -> some View {
        let iconSize = size * 0.37
        let yOffset: CGFloat = {
            switch task {
            case .flush: return pulse ? -2.2 : 1.8
            case .update: return pulse ? 2.2 : -1.8
            default: return 0
            }
        }()
        let angle: Double = (task == .uninstall) ? (pulse ? -7 : 7) : 0
        let scale: CGFloat = (task == .scan || task == .clean) ? (pulse ? 1.09 : 0.93) : 1.0

        Image(systemName: symbol)
            .font(.system(size: iconSize, weight: .semibold))
            .foregroundStyle(task.accentColor)
            .offset(y: yOffset)
            .rotationEffect(.degrees(angle))
            .scaleEffect(scale)
    }
}

/// Renders the exact Brimless app icon (from AppIcon.icns) cleanly inside the app UI,
/// using a single downsampled Retina bitmap so we never decode the full 1024px .icns repeatedly.
struct BrimlessLogoView: View {
    let size: CGFloat
    var showHolidayHat: Bool = false

    private static let cachedLogoImage: NSImage = {
        let targetPt: CGFloat = 80
        let px = Int(targetPt * 2) // 160x160 Retina — crisp up to 80pt at ~100 KB instead of 4+ MB
        guard let source = NSApp.applicationIconImage,
              let rep = NSBitmapImageRep(
                  bitmapDataPlanes: nil,
                  pixelsWide: px,
                  pixelsHigh: px,
                  bitsPerSample: 8,
                  samplesPerPixel: 4,
                  hasAlpha: true,
                  isPlanar: false,
                  colorSpaceName: .deviceRGB,
                  bytesPerRow: 0,
                  bitsPerPixel: 0
              ) else {
            return NSApp.applicationIconImage
        }
        rep.size = NSSize(width: targetPt, height: targetPt)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGraphicsContext.current?.imageInterpolation = .high
        source.draw(
            in: NSRect(x: 0, y: 0, width: targetPt, height: targetPt),
            from: .zero,
            operation: .copy,
            fraction: 1.0
        )
        NSGraphicsContext.restoreGraphicsState()

        let img = NSImage(size: NSSize(width: targetPt, height: targetPt))
        img.addRepresentation(rep)
        return img
    }()

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Image(nsImage: Self.cachedLogoImage)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: size, height: size)

            if showHolidayHat && HolidaySeason.isHolidayActive {
                SantaHatView(hatSize: size * 0.46)
                    .offset(x: size * 0.085, y: -size * 0.115)
                    .allowsHitTesting(false)
            }
        }
        .frame(width: size, height: size)
    }
}

/// Crisp, lightweight vector red Santa hat perched naturally on the top-right rounded shoulder
/// of the Brimless squircle icon during the holiday season.
struct SantaHatView: View {
    let hatSize: CGFloat

    var body: some View {
        Canvas { ctx, size in
            let w = size.width
            let h = size.height

            // Soft red hat body arching neatly above the fur cuff
            var hatBody = Path()
            hatBody.move(to: CGPoint(x: w * 0.14, y: h * 0.72))
            hatBody.addQuadCurve(
                to: CGPoint(x: w * 0.56, y: h * 0.14),
                control: CGPoint(x: w * 0.24, y: h * 0.18)
            )
            hatBody.addQuadCurve(
                to: CGPoint(x: w * 0.88, y: h * 0.46),
                control: CGPoint(x: w * 0.80, y: h * 0.16)
            )
            hatBody.addQuadCurve(
                to: CGPoint(x: w * 0.72, y: h * 0.72),
                control: CGPoint(x: w * 0.75, y: h * 0.50)
            )
            hatBody.closeSubpath()

            ctx.fill(
                hatBody,
                with: .linearGradient(
                    Gradient(colors: [
                        Color(red: 0.96, green: 0.22, blue: 0.24),
                        Color(red: 0.76, green: 0.09, blue: 0.13)
                    ]),
                    startPoint: CGPoint(x: w * 0.2, y: h * 0.1),
                    endPoint: CGPoint(x: w * 0.8, y: h * 0.75)
                )
            )

            // Gently curved white fur trim cuff hugging the squircle corner shoulder
            var cuff = Path()
            cuff.move(to: CGPoint(x: w * 0.08, y: h * 0.74))
            cuff.addQuadCurve(
                to: CGPoint(x: w * 0.76, y: h * 0.74),
                control: CGPoint(x: w * 0.42, y: h * 0.62)
            )
            ctx.stroke(
                cuff,
                with: .linearGradient(
                    Gradient(colors: [Color.white, Color(red: 0.88, green: 0.93, blue: 0.97)]),
                    startPoint: CGPoint(x: w * 0.42, y: h * 0.58),
                    endPoint: CGPoint(x: w * 0.42, y: h * 0.88)
                ),
                style: StrokeStyle(lineWidth: h * 0.21, lineCap: .round)
            )

            // Fluffy white pom-pom at tip
            let pomR = w * 0.12
            let pomRect = CGRect(x: w * 0.86 - pomR, y: h * 0.48 - pomR, width: pomR * 2, height: pomR * 2)
            ctx.fill(
                Circle().path(in: pomRect),
                with: .radialGradient(
                    Gradient(colors: [Color.white, Color(red: 0.86, green: 0.91, blue: 0.96)]),
                    center: CGPoint(x: pomRect.midX - pomR * 0.25, y: pomRect.midY - pomR * 0.25),
                    startRadius: 0,
                    endRadius: pomR * 1.2
                )
            )
        }
        .frame(width: hatSize, height: hatSize)
        .rotationEffect(.degrees(26))
        .shadow(color: Color.black.opacity(0.32), radius: 2.5, y: 1.2)
    }
}

/// Ultra-lean GPU-composited seasonal snowfall overlay (16 tiny pre-rendered sprite CALayers
/// driven by `CABasicAnimation` with `preferredFrameRateRange` capped at 24 fps).
/// Avoids full-window SwiftUI Canvas rasterization (saves ~100 MB IOSurface RAM & >10% CPU)
/// and pauses layer animations completely when the window is occluded, minimized, or hidden.
struct HolidaySnowOverlay: NSViewRepresentable {
    static let targetFPS: Float = 24.0
    static let particleCount: Int = 16

    func makeNSView(context: Context) -> SnowSpriteNSView {
        SnowSpriteNSView()
    }

    func updateNSView(_ nsView: SnowSpriteNSView, context: Context) {}
}

final class SnowSpriteNSView: NSView {
    private static let dotSprite: CGImage? = makeDotSprite()
    private static let starSprite: CGImage? = makeStarSprite()

    private let containerLayer = CALayer()
    private var flakeLayers: [CALayer] = []
    private var lastLayoutSize: CGSize = .zero

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.masksToBounds = true
        containerLayer.masksToBounds = true
        layer?.addSublayer(containerLayer)
        buildFlakeLayers()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil // Strictly pass-through for mouse events
    }

    private func buildFlakeLayers() {
        let count = HolidaySnowOverlay.particleCount
        for i in 0..<count {
            let isStar = (i % 3 == 0)
            let fl = CALayer()
            let size: CGFloat = isStar ? CGFloat(9 + (i % 3) * 2) : CGFloat(5 + (i % 4) * 2)
            fl.bounds = CGRect(x: 0, y: 0, width: size, height: size)
            fl.contents = isStar ? Self.starSprite : Self.dotSprite
            fl.contentsGravity = .resizeAspect
            fl.opacity = isStar ? 0.34 : 0.28
            containerLayer.addSublayer(fl)
            flakeLayers.append(fl)
        }
    }

    override func layout() {
        super.layout()
        let size = bounds.size
        guard size.width > 10, size.height > 10 else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        containerLayer.frame = bounds
        CATransaction.commit()

        if abs(size.width - lastLayoutSize.width) > 4 || abs(size.height - lastLayoutSize.height) > 4 {
            lastLayoutSize = size
            configureAnimations(for: size)
        }
    }

    private func configureAnimations(for size: CGSize) {
        let w = size.width
        let h = size.height
        let fps = HolidaySnowOverlay.targetFPS
        let rateRange = CAFrameRateRange(minimum: 15, maximum: fps, preferred: fps)

        for (i, fl) in flakeLayers.enumerated() {
            fl.removeAllAnimations()
            let d = Double(i)
            let isStar = (i % 3 == 0)
            let seedX = CGFloat((d * 0.61803398875).truncatingRemainder(dividingBy: 1.0))
            let xPos = seedX * w
            let duration = isStar ? (20.0 + Double((i * 5) % 9)) : (16.0 + Double((i * 7) % 10))
            let phaseFraction = (d * 0.37).truncatingRemainder(dividingBy: 1.0)

            CATransaction.begin()
            CATransaction.setDisableActions(true)
            fl.position = CGPoint(x: xPos, y: h + 12)
            CATransaction.commit()

            // Vertical fall animation (macOS AppKit y=h is top, y=0 is bottom)
            let fall = CABasicAnimation(keyPath: "position.y")
            fall.fromValue = h + 12
            fall.toValue = -12
            fall.duration = duration
            fall.repeatCount = .infinity
            fall.timeOffset = duration * phaseFraction
            fall.isRemovedOnCompletion = false
            fall.preferredFrameRateRange = rateRange
            fl.add(fall, forKey: "fall")

            // Gentle horizontal sway
            let amp = CGFloat(6 + (i * 3) % 9)
            let sway = CABasicAnimation(keyPath: "position.x")
            sway.fromValue = xPos - amp
            sway.toValue = xPos + amp
            sway.duration = 4.5 + Double(i % 4) * 1.1
            sway.autoreverses = true
            sway.repeatCount = .infinity
            sway.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            sway.timeOffset = Double(i) * 0.8
            sway.isRemovedOnCompletion = false
            sway.preferredFrameRateRange = rateRange
            fl.add(sway, forKey: "sway")

            if isStar {
                let spin = CABasicAnimation(keyPath: "transform.rotation.z")
                spin.fromValue = 0
                spin.toValue = Double.pi * 2
                spin.duration = 24.0 + Double(i % 3) * 4.0
                spin.repeatCount = .infinity
                spin.isRemovedOnCompletion = false
                spin.preferredFrameRateRange = rateRange
                fl.add(spin, forKey: "spin")
            }
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NotificationCenter.default.removeObserver(self)

        guard let window else {
            setPaused(true)
            return
        }

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(syncVisibilityState),
            name: NSWindow.didChangeOcclusionStateNotification,
            object: window
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(syncVisibilityState),
            name: NSWindow.didMiniaturizeNotification,
            object: window
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(syncVisibilityState),
            name: NSWindow.didDeminiaturizeNotification,
            object: window
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleAppHidden),
            name: NSApplication.didHideNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(syncVisibilityState),
            name: NSApplication.didUnhideNotification,
            object: nil
        )
        syncVisibilityState()
    }

    @objc private func handleAppHidden() {
        setPaused(true)
    }

    @objc private func syncVisibilityState() {
        guard let window else {
            setPaused(true)
            return
        }
        let isVisible = window.occlusionState.contains(.visible) && !NSApp.isHidden && !window.isMiniaturized
        setPaused(!isVisible)
    }

    private func setPaused(_ paused: Bool) {
        let targetSpeed: Float = paused ? 0 : 1
        guard containerLayer.speed != targetSpeed else { return }
        containerLayer.speed = targetSpeed
    }

    private static func makeDotSprite() -> CGImage? {
        let size = 16
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
            space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        let center = CGPoint(x: CGFloat(size) / 2, y: CGFloat(size) / 2)
        let colors = [
            CGColor(colorSpace: cs, components: [1, 1, 1, 1])!,
            CGColor(colorSpace: cs, components: [1, 1, 1, 0.7])!,
            CGColor(colorSpace: cs, components: [1, 1, 1, 0])!
        ] as CFArray
        if let grad = CGGradient(colorsSpace: cs, colors: colors, locations: [0, 0.55, 1]) {
            ctx.drawRadialGradient(grad, startCenter: center, startRadius: 0, endCenter: center, endRadius: CGFloat(size) * 0.45, options: [])
        }
        return ctx.makeImage()
    }

    private static func makeStarSprite() -> CGImage? {
        let size = 20
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
            space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        let c = CGFloat(size) / 2
        let r = CGFloat(size) * 0.38
        ctx.setStrokeColor(CGColor(colorSpace: cs, components: [1, 1, 1, 1])!)
        ctx.setLineWidth(1.6)
        ctx.setLineCap(.round)
        for k in 0..<3 {
            let angle = CGFloat(k) * (.pi / 3.0)
            let dx = cos(angle) * r
            let dy = sin(angle) * r
            ctx.move(to: CGPoint(x: c - dx, y: c - dy))
            ctx.addLine(to: CGPoint(x: c + dx, y: c + dy))
        }
        ctx.strokePath()
        return ctx.makeImage()
    }
}

/// Crisp minimalist open-brim vector icon rendered as a native Retina NSImage so it displays
/// cleanly inside macOS MenuBarExtra AND SwiftUI Settings previews.
struct BrimlessMenuBarIcon: View {
    var alertNSColor: NSColor? = nil

    private static let templateImage: NSImage = makeIconImage(tintColor: nil)
    private static let orangeImage: NSImage = makeIconImage(tintColor: NSColor.systemOrange)
    private static let redImage: NSImage = makeIconImage(tintColor: NSColor.systemRed)

    static func image(for alertNSColor: NSColor?) -> NSImage {
        if alertNSColor == NSColor.systemRed { return redImage }
        if alertNSColor == NSColor.systemOrange { return orangeImage }
        return templateImage
    }

    private static func makeIconImage(tintColor: NSColor?) -> NSImage {
        let size = NSSize(width: 16, height: 16)
        let img = NSImage(size: size, flipped: false) { bounds in
            let w = bounds.width
            let h = bounds.height
            let strokeW: CGFloat = 1.45

            let drawColor = tintColor ?? NSColor.black
            drawColor.setStroke()
            drawColor.setFill()

            let left = w * 0.16
            let right = w * 0.84
            let bottom = h * 0.14
            let top = h * 0.62
            let r = w * 0.16

            let vessel = NSBezierPath()
            vessel.lineWidth = strokeW
            vessel.lineCapStyle = .round
            vessel.lineJoinStyle = .round
            vessel.move(to: NSPoint(x: left, y: top))
            vessel.line(to: NSPoint(x: left, y: bottom + r))
            vessel.curve(
                to: NSPoint(x: left + r, y: bottom),
                controlPoint1: NSPoint(x: left, y: bottom),
                controlPoint2: NSPoint(x: left, y: bottom)
            )
            vessel.line(to: NSPoint(x: right - r, y: bottom))
            vessel.curve(
                to: NSPoint(x: right, y: bottom + r),
                controlPoint1: NSPoint(x: right, y: bottom),
                controlPoint2: NSPoint(x: right, y: bottom)
            )
            vessel.line(to: NSPoint(x: right, y: top))
            vessel.stroke()

            // Two rising bars evaporating above the open brim (y=0 is bottom when flipped: false)
            NSBezierPath(
                roundedRect: NSRect(x: w * 0.29, y: h * 0.68, width: w * 0.42, height: 1.55),
                xRadius: 0.78,
                yRadius: 0.78
            ).fill()
            NSBezierPath(
                roundedRect: NSRect(x: w * 0.38, y: h * 0.83, width: w * 0.24, height: 1.45),
                xRadius: 0.72,
                yRadius: 0.72
            ).fill()

            // Calm bottom liquid fill inside vessel
            NSBezierPath(
                roundedRect: NSRect(x: w * 0.29, y: h * 0.26, width: w * 0.42, height: h * 0.19),
                xRadius: 1.4,
                yRadius: 1.4
            ).fill()

            return true
        }
        img.isTemplate = (tintColor == nil)
        return img
    }

    private var resolvedImage: NSImage {
        if alertNSColor == NSColor.systemRed { return Self.redImage }
        if alertNSColor == NSColor.systemOrange { return Self.orangeImage }
        return Self.templateImage
    }

    var body: some View {
        Image(nsImage: resolvedImage)
            .renderingMode(alertNSColor == nil ? .template : .original)
    }
}

/// Non-template colored status dot for macOS MenuBarExtra so mint/orange/red stays vividly colored.
struct MenuBarStatusDot: View {
    let pressure: MemoryPressureLevel

    private static let mintDot: NSImage = makeDot(NSColor(calibratedRed: 0.24, green: 0.86, blue: 0.72, alpha: 1))
    private static let orangeDot: NSImage = makeDot(NSColor.systemOrange)
    private static let redDot: NSImage = makeDot(NSColor.systemRed)

    private static func makeDot(_ color: NSColor) -> NSImage {
        let size = NSSize(width: 8, height: 8)
        let img = NSImage(size: size, flipped: false) { bounds in
            color.setFill()
            NSBezierPath(ovalIn: bounds.insetBy(dx: 0.6, dy: 0.6)).fill()
            return true
        }
        img.isTemplate = false
        return img
    }

    var body: some View {
        let img: NSImage = {
            switch pressure {
            case .normal: return Self.mintDot
            case .warning: return Self.orangeDot
            case .critical: return Self.redDot
            }
        }()
        Image(nsImage: img)
            .renderingMode(.original)
    }
}

/// Translucent frosted glass backdrop with delicate dual-tone mint & cyan aurora wash.
/// Composited natively on GPU with zero background timers or CPU overhead.
struct BrimAmbientCanvas<Content: View>: View {
    @Environment(HolidayController.self) private var holiday
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var includeBackdrop: Bool = true
    @ViewBuilder let content: () -> Content

    var body: some View {
        ZStack {
            if includeBackdrop {
                VisualEffectBackdrop(material: .hudWindow, blendingMode: .behindWindow)
                    .ignoresSafeArea()
            }

            // Delicate top-right mint atmospheric glow
            RadialGradient(
                colors: [
                    BrimTheme.mint.opacity(0.115),
                    BrimTheme.teal.opacity(0.035),
                    Color.clear
                ],
                center: UnitPoint(x: 0.85, y: 0.06),
                startRadius: 10,
                endRadius: 420
            )
            .allowsHitTesting(false)

            // Subtle bottom-left cool cyan counterpoint glow
            RadialGradient(
                colors: [
                    BrimTheme.cyan.opacity(0.065),
                    Color.clear
                ],
                center: UnitPoint(x: 0.12, y: 0.94),
                startRadius: 10,
                endRadius: 360
            )
            .allowsHitTesting(false)

            content()

            if holiday.shouldShowSnow && !reduceMotion {
                HolidaySnowOverlay()
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.45), value: holiday.shouldShowSnow)
    }
}

/// Tactile animated Settings icon button placed next to hardware info in the sidebar footer
/// (and in the collapsed sidebar icon rail). Rotates smoothly on hover and glows mint when active.
struct AnimatedSettingsIconButton: View {
    let isActive: Bool
    var compactWidth: CGFloat = 30
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ViewState private var isHovered = false
    @ViewState private var isPressed = false

    var body: some View {
        Button(action: action) {
            Image(systemName: isActive || isHovered ? "gearshape.fill" : "gearshape")
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(
                    isActive
                        ? BrimTheme.ice
                        : (isHovered ? Color.primary : Color.secondary.opacity(0.75))
                )
                .rotationEffect(.degrees(reduceMotion ? 0 : (isHovered ? 45 : (isActive ? 20 : 0))))
                .scaleEffect(reduceMotion ? 1.0 : (isPressed ? 0.90 : (isHovered ? 1.07 : 1.0)))
                .frame(width: compactWidth, height: 30)
                .background(
                    RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                        .fill(
                            isActive
                                ? BrimTheme.mint.opacity(isHovered ? 0.28 : 0.20)
                                : Color.primary.opacity(isHovered ? 0.11 : 0.055)
                        )
                        .shadow(
                            color: isActive ? BrimTheme.mint.opacity(0.24) : Color.clear,
                            radius: isActive ? 7 : 0,
                            y: 2
                        )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                        .strokeBorder(
                            isActive
                                ? BrimTheme.mint.opacity(isHovered ? 0.55 : 0.38)
                                : Color.white.opacity(isHovered ? 0.22 : 0.10),
                            lineWidth: 1
                        )
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Settings (⌘,)")
        .accessibilityLabel("Settings")
        .accessibilityHint("Opens Brimless menu bar, update, and appearance preferences")
        .accessibilityAddTraits(isActive ? .isSelected : [])
        .animation(reduceMotion ? nil : BrimTheme.snappySpring, value: isHovered)
        .animation(reduceMotion ? nil : BrimTheme.snappySpring, value: isPressed)
        .animation(reduceMotion ? nil : BrimTheme.snappySpring, value: isActive)
        .onHover { isHovered = $0 }
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in isPressed = true }
                .onEnded { _ in isPressed = false }
        )
    }
}
