import AppKit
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
struct MainWindowGlassConfigurator: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            configure(view.window)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            configure(nsView.window)
        }
    }

    private func configure(_ window: NSWindow?) {
        guard let window else { return }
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
    /// Rich emerald for readable text/icons on both light and dark surfaces
    static let accentText = Color(red: 0.14, green: 0.72, blue: 0.59)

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
}

/// Tactile, butter-smooth button style with subtle press compression and hover lift.
struct BrimPrimaryButtonStyle: ButtonStyle {
    var tint: LinearGradient = BrimTheme.mintGradient
    var glowColor: Color = BrimTheme.mint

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
            .scaleEffect(configuration.isPressed ? 0.965 : (isHovered ? 1.018 : 1.0))
            .animation(BrimTheme.snappySpring, value: configuration.isPressed)
            .animation(BrimTheme.snappySpring, value: isHovered)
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

    @ViewState private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(isHovered ? Color.primary : Color.secondary)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Color.primary.opacity(isHovered ? hoverFillOpacity : restingFillOpacity))
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        Color.white.opacity(showHoverBorder && isHovered ? 0.14 : 0),
                        lineWidth: 1
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.96 : (isHovered ? 1.02 : 1.0))
            .animation(BrimTheme.snappySpring, value: isHovered)
            .animation(BrimTheme.snappySpring, value: configuration.isPressed)
            .onHover { isHovered = $0 }
    }
}

/// Tactile hover/press micro-animation for pill-styled toggle/refresh buttons.
struct BrimTintedPillButtonStyle: ButtonStyle {
    var tint: Color = BrimTheme.mint
    var cornerRadius: CGFloat = 8

    @ViewState private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(tint.opacity(isHovered ? 0.21 : 0.13))
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(tint.opacity(isHovered ? 0.42 : 0.26), lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.96 : (isHovered ? 1.02 : 1.0))
            .animation(BrimTheme.snappySpring, value: isHovered)
            .animation(BrimTheme.snappySpring, value: configuration.isPressed)
            .onHover { isHovered = $0 }
    }
}

struct BrimDestructiveButtonStyle: ButtonStyle {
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
            .scaleEffect(configuration.isPressed ? 0.965 : (isHovered ? 1.018 : 1.0))
            .animation(BrimTheme.snappySpring, value: configuration.isPressed)
            .animation(BrimTheme.snappySpring, value: isHovered)
            .onHover { isHovered = $0 }
    }
}

/// Renders the exact Brimless app icon (from AppIcon.icns) cleanly inside the app UI,
/// with an automatic festive red Santa hat through January 15, 2027.
struct BrimlessLogoView: View {
    let size: CGFloat
    var showHolidayHat: Bool = false

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: size, height: size)

            if showHolidayHat && HolidaySeason.isHolidayActive {
                SantaHatView(hatSize: size * 0.62)
                    .offset(x: size * 0.14, y: -size * 0.16)
                    .allowsHitTesting(false)
            }
        }
        .frame(width: size, height: size)
    }
}

/// Crisp, lightweight vector red Santa hat perched on the Brimless logo during the holiday season.
struct SantaHatView: View {
    let hatSize: CGFloat

    var body: some View {
        Canvas { ctx, size in
            let w = size.width
            let h = size.height

            // Soft drop shadow beneath hat
            var hatBody = Path()
            hatBody.move(to: CGPoint(x: w * 0.12, y: h * 0.70))
            hatBody.addQuadCurve(
                to: CGPoint(x: w * 0.62, y: h * 0.14),
                control: CGPoint(x: w * 0.24, y: h * 0.16)
            )
            hatBody.addQuadCurve(
                to: CGPoint(x: w * 0.88, y: h * 0.44),
                control: CGPoint(x: w * 0.82, y: h * 0.16)
            )
            hatBody.addQuadCurve(
                to: CGPoint(x: w * 0.72, y: h * 0.70),
                control: CGPoint(x: w * 0.74, y: h * 0.48)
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

            // Fluffy white fur trim cuff
            let cuffRect = CGRect(x: w * 0.07, y: h * 0.62, width: w * 0.70, height: h * 0.22)
            let cuffPath = RoundedRectangle(cornerRadius: h * 0.11, style: .continuous).path(in: cuffRect)
            ctx.fill(
                cuffPath,
                with: .linearGradient(
                    Gradient(colors: [Color.white, Color(red: 0.88, green: 0.93, blue: 0.97)]),
                    startPoint: CGPoint(x: cuffRect.midX, y: cuffRect.minY),
                    endPoint: CGPoint(x: cuffRect.midX, y: cuffRect.maxY)
                )
            )

            // Fluffy white pom-pom at tip
            let pomR = w * 0.125
            let pomRect = CGRect(x: w * 0.85 - pomR, y: h * 0.46 - pomR, width: pomR * 2, height: pomR * 2)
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
        .rotationEffect(.degrees(14))
        .shadow(color: Color.black.opacity(0.32), radius: 3, y: 1.5)
    }
}

/// Ultra-lightweight GPU Canvas falling snow overlay active automatically through January 15, 2027.
/// Gentle 30fps snowfall with 15 subtle particles mixing 6-point snowflakes and soft round snow.
struct HolidaySnowOverlay: View {
    private struct Flake {
        let xSeed: Double
        let ySeed: Double
        let radius: Double
        let speed: Double
        let driftAmp: Double
        let driftFreq: Double
        let opacity: Double
        let isStarFlake: Bool
        let spinSpeed: Double
    }

    private static let flakes: [Flake] = (0..<15).map { i in
        let fi = Double(i)
        let xSeed = (fi * 0.413 + 0.09).truncatingRemainder(dividingBy: 1.0)
        let ySeed = (fi * 0.618 + 0.05).truncatingRemainder(dividingBy: 1.0)
        let isStar = (i % 5 == 0 || i % 5 == 2) // 6 delicate snowflakes + 9 round snow dots
        let radius = isStar ? (3.0 + Double(i % 3) * 0.85) : (1.15 + Double(i % 3) * 0.55)
        let speed = 0.015 + Double(i % 5) * 0.0055
        let driftAmp = 7.0 + Double(i % 4) * 5.0
        let driftFreq = 0.38 + Double(i % 3) * 0.22
        let opacity = isStar ? (0.24 + Double(i % 3) * 0.09) : (0.16 + Double(i % 4) * 0.08)
        let spinSpeed = (i % 2 == 0 ? 1.0 : -1.0) * (0.22 + Double(i % 3) * 0.12)
        return Flake(
            xSeed: xSeed,
            ySeed: ySeed,
            radius: radius,
            speed: speed,
            driftAmp: driftAmp,
            driftFreq: driftFreq,
            opacity: opacity,
            isStarFlake: isStar,
            spinSpeed: spinSpeed
        )
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            Canvas { ctx, size in
                guard size.width > 0, size.height > 0 else { return }
                for flake in Self.flakes {
                    let yProgress = (flake.ySeed + t * flake.speed).truncatingRemainder(dividingBy: 1.0)
                    let y = yProgress * (size.height + 24) - 12
                    let sway = sin(t * flake.driftFreq + flake.xSeed * 12.0) * flake.driftAmp
                    let x = flake.xSeed * size.width + sway
                    let r = flake.radius
                    let color = Color.white.opacity(flake.opacity)

                    if flake.isStarFlake {
                        let baseAngle = t * flake.spinSpeed + flake.xSeed * 6.28
                        var star = Path()
                        for k in 0..<3 {
                            let angle = baseAngle + Double(k) * (.pi / 3.0)
                            let dx = cos(angle) * r
                            let dy = sin(angle) * r
                            star.move(to: CGPoint(x: x - dx, y: y - dy))
                            star.addLine(to: CGPoint(x: x + dx, y: y + dy))
                        }
                        ctx.stroke(
                            star,
                            with: .color(color),
                            style: StrokeStyle(lineWidth: 0.9, lineCap: .round)
                        )
                    } else {
                        let rect = CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)
                        ctx.fill(Circle().path(in: rect), with: .color(color))
                    }
                }
            }
        }
        .clipped()
        .allowsHitTesting(false)
    }
}

/// Crisp minimalist open-brim vector template icon for the macOS menu bar.
struct BrimlessMenuBarIcon: View {
    var body: some View {
        Canvas { ctx, size in
            let w = size.width
            let h = size.height
            let strokeW: CGFloat = 1.45

            var vessel = Path()
            let left = w * 0.18
            let right = w * 0.82
            let top = h * 0.36
            let bottom = h * 0.86
            let r = w * 0.16

            vessel.move(to: CGPoint(x: left, y: top))
            vessel.addLine(to: CGPoint(x: left, y: bottom - r))
            vessel.addQuadCurve(to: CGPoint(x: left + r, y: bottom), control: CGPoint(x: left, y: bottom))
            vessel.addLine(to: CGPoint(x: right - r, y: bottom))
            vessel.addQuadCurve(to: CGPoint(x: right, y: bottom - r), control: CGPoint(x: right, y: bottom))
            vessel.addLine(to: CGPoint(x: right, y: top))

            ctx.stroke(vessel, with: .foreground, style: StrokeStyle(lineWidth: strokeW, lineCap: .round, lineJoin: .round))

            let bar1 = RoundedRectangle(cornerRadius: 1).path(in: CGRect(x: w * 0.30, y: h * 0.25, width: w * 0.40, height: 1.5))
            let bar2 = RoundedRectangle(cornerRadius: 1).path(in: CGRect(x: w * 0.38, y: h * 0.10, width: w * 0.24, height: 1.4))
            ctx.fill(bar1, with: .foreground)
            ctx.fill(bar2, with: .foreground)

            let fill = RoundedRectangle(cornerRadius: 1.5).path(in: CGRect(x: w * 0.30, y: h * 0.58, width: w * 0.40, height: h * 0.16))
            ctx.fill(fill, with: .foreground)
        }
        .frame(width: 15, height: 15)
    }
}

/// Translucent frosted glass backdrop with delicate dual-tone mint & cyan aurora wash.
/// Composited natively on GPU with zero background timers or CPU overhead.
struct BrimAmbientCanvas<Content: View>: View {
    @Environment(HolidayController.self) private var holiday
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

            if holiday.shouldShowSnow {
                HolidaySnowOverlay()
                    .ignoresSafeArea()
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.45), value: holiday.shouldShowSnow)
    }
}

/// Tactile animated snowflake toggle button (matching the Software Updater trash button style).
/// Visible only during the holiday window (through January 15, 2027).
struct AnimatedSnowToggleButton: View {
    let isOn: Bool
    var compactWidth: CGFloat = 30
    let action: () -> Void

    @ViewState private var isHovered = false
    @ViewState private var isPressed = false

    var body: some View {
        Button(action: action) {
            Image(systemName: isOn ? "snowflake" : "snowflake.slash")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(
                    isOn
                        ? (isHovered ? BrimTheme.ice : BrimTheme.cyan)
                        : (isHovered ? Color.primary.opacity(0.8) : Color.secondary.opacity(0.6))
                )
                .rotationEffect(.degrees(isHovered ? (isOn ? 25 : -10) : 0))
                .scaleEffect(isPressed ? 0.90 : (isHovered ? 1.07 : 1.0))
                .frame(width: compactWidth, height: 30)
                .background(
                    RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                        .fill(
                            isOn
                                ? BrimTheme.cyan.opacity(isHovered ? 0.22 : 0.14)
                                : Color.primary.opacity(isHovered ? 0.09 : 0.05)
                        )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                        .strokeBorder(
                            isOn
                                ? BrimTheme.ice.opacity(isHovered ? 0.42 : 0.25)
                                : Color.white.opacity(0.09),
                            lineWidth: 1
                        )
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(isOn ? "Turn off holiday snow" : "Turn on holiday snow")
        .animation(BrimTheme.snappySpring, value: isHovered)
        .animation(BrimTheme.snappySpring, value: isPressed)
        .animation(BrimTheme.snappySpring, value: isOn)
        .onHover { isHovered = $0 }
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in isPressed = true }
                .onEnded { _ in isPressed = false }
        )
    }
}
