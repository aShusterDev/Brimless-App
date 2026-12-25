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

/// Renders the exact Brimless app icon (from AppIcon.icns) cleanly inside the app UI.
struct BrimlessLogoView: View {
    let size: CGFloat

    var body: some View {
        Image(nsImage: NSApp.applicationIconImage)
            .resizable()
            .interpolation(.high)
            .aspectRatio(contentMode: .fit)
            .frame(width: size, height: size)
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
    var includeBackdrop: Bool = true
    @ViewBuilder let content: () -> Content

    var body: some View {
        ZStack {
            if includeBackdrop {
                VisualEffectBackdrop(material: .underWindowBackground, blendingMode: .behindWindow)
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
        }
    }
}
