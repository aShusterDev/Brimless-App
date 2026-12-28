import AppKit
import SwiftUI

/// Explicit alias to the `SwiftUI.State<Value>` property wrapper struct so the
/// project builds cleanly with standalone Command Line Tools on newer macOS SDKs
/// (where `@State` otherwise prefers the Xcode-only `SwiftUIMacros` plugin).
typealias ViewState<Value> = SwiftUI.State<Value>

/// Memory-lean in-memory icon cache: downsamples every macOS app icon once into a single
/// crisp Retina 96×96px bitmap (~36 KB) instead of retaining NSWorkspace's multi-rep
/// 1024×1024 bitmaps (~5.5 MB each), capping total cache RAM strictly under 6 MB.
@MainActor
final class AppIconCache {
    static let shared = AppIconCache()
    private let cache = NSCache<NSString, NSImage>()

    private init() {
        cache.countLimit = 120
        cache.totalCostLimit = 6 * 1024 * 1024 // 6 MB hard ceiling
    }

    func icon(forPath path: String) -> NSImage? {
        let key = path as NSString
        if let cached = cache.object(forKey: key) {
            return cached
        }
        guard FileManager.default.fileExists(atPath: path) else { return nil }
        let rawIcon = NSWorkspace.shared.icon(forFile: path)
        let small = Self.downsample(rawIcon, pointSize: 48)
        let costBytes = 96 * 96 * 4
        cache.setObject(small, forKey: key, cost: costBytes)
        return small
    }

    private static func downsample(_ source: NSImage, pointSize: CGFloat) -> NSImage {
        let px = Int(pointSize * 2) // Retina 2x
        guard let rep = NSBitmapImageRep(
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
            source.size = NSSize(width: pointSize, height: pointSize)
            return source
        }
        rep.size = NSSize(width: pointSize, height: pointSize)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGraphicsContext.current?.imageInterpolation = .high
        source.draw(
            in: NSRect(x: 0, y: 0, width: pointSize, height: pointSize),
            from: .zero,
            operation: .copy,
            fraction: 1.0
        )
        NSGraphicsContext.restoreGraphicsState()

        let result = NSImage(size: NSSize(width: pointSize, height: pointSize))
        result.addRepresentation(rep)
        return result
    }
}

struct AppIconImage: View {
    let path: String?
    let size: CGFloat

    var body: some View {
        Group {
            if let path, let image = AppIconCache.shared.icon(forPath: path) {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
            } else {
                Image(systemName: "app.dashed")
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(.secondary)
                    .padding(size * 0.15)
            }
        }
        .frame(width: size, height: size)
    }
}

struct MinimalCheckbox: View {
    let isChecked: Bool
    var isMixed: Bool = false
    var label: String = "Select item"
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    private var isActive: Bool { isChecked || isMixed }

    var body: some View {
        Button(action: action) {
            ZStack {
                RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                    .fill(isActive ? AnyShapeStyle(BrimTheme.mintGradient) : AnyShapeStyle(Color.primary.opacity(0.03)))
                    .overlay(
                        RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                            .strokeBorder(
                                isActive
                                    ? BrimTheme.mint.opacity(0.95)
                                    : Color.secondary.opacity(contrast == .increased ? 0.85 : 0.45),
                                lineWidth: contrast == .increased ? 1.5 : 1.25
                            )
                    )
                    .frame(width: 16, height: 16)

                if isChecked {
                    Image(systemName: "checkmark")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(Color(red: 0.04, green: 0.14, blue: 0.12))
                        .transition(.scale.combined(with: .opacity))
                } else if isMixed {
                    Image(systemName: "minus")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(Color(red: 0.04, green: 0.14, blue: 0.12))
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .frame(width: 22, height: 22)
            .contentShape(Rectangle())
            .animation(reduceMotion ? nil : BrimTheme.snappySpring, value: isChecked)
            .animation(reduceMotion ? nil : BrimTheme.snappySpring, value: isMixed)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityValue(isChecked ? "Selected" : (isMixed ? "Partially selected" : "Not selected"))
        .accessibilityHint("Toggles selection for this item")
    }
}

struct HairlineDivider: View {
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Rectangle()
            .fill(Color.primary.opacity(contrast == .increased ? 0.22 : 0.075))
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}

struct SubtleCard<Content: View>: View {
    let padding: CGFloat
    var accentGlow: Bool = false
    var glowTint: Color = BrimTheme.mint
    @ViewBuilder let content: () -> Content

    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        padding: CGFloat = 18,
        accentGlow: Bool = false,
        glowTint: Color = BrimTheme.mint,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.padding = padding
        self.accentGlow = accentGlow
        self.glowTint = glowTint
        self.content = content
    }

    var body: some View {
        content()
            .padding(padding)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color(nsColor: .controlBackgroundColor).opacity(contrast == .increased ? 0.68 : 0.46))
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    accentGlow ? glowTint.opacity(0.095) : Color.white.opacity(0.055),
                                    Color.white.opacity(0.015),
                                    accentGlow ? glowTint.opacity(0.065) : Color.clear
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                }
                .shadow(
                    color: accentGlow ? glowTint.opacity(0.16) : Color.black.opacity(0.09),
                    radius: accentGlow ? 16 : 8,
                    y: 4
                )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                (accentGlow ? glowTint : Color.white).opacity(BrimTheme.cardBorderOpacity(for: contrast, accentGlow: accentGlow)),
                                accentGlow ? glowTint.opacity(contrast == .increased ? 0.45 : 0.24) : Color.white.opacity(contrast == .increased ? 0.22 : 0.06),
                                Color.primary.opacity(contrast == .increased ? 0.16 : 0.06)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: contrast == .increased ? 1.25 : 1
                    )
            )
            .animation(reduceMotion ? nil : BrimTheme.smoothSpring, value: glowTint)
    }
}

struct StatusBanner: View {
    let icon: String
    let text: String
    let tint: Color

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: icon)
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(tint)
            Text(text)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(.primary)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(tint.opacity(0.12))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(tint.opacity(0.26), lineWidth: 1)
        )
    }
}

struct BrimHelpPopoverButton<Content: View>: View {
    let label: String
    var hint: String = "Opens detailed explanation"
    var width: CGFloat = 310
    @ViewBuilder let content: () -> Content

    @ViewState private var isPresented = false

    var body: some View {
        Button {
            isPresented.toggle()
        } label: {
            Image(systemName: "questionmark.circle")
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(isPresented ? BrimTheme.accentText : .secondary)
                .padding(3)
        }
        .buttonStyle(BrimSubtleButtonStyle(cornerRadius: 999, hoverFillOpacity: 0.12))
        .accessibilityLabel(label)
        .accessibilityHint(hint)
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 10) {
                content()
            }
            .padding(16)
            .frame(width: width)
        }
    }
}

extension View {
    /// Insets scrollbars inside the rounded window corners so indicators never clip at the chrome edge.
    func brimScrollIndicatorInset() -> some View {
        self
            .contentMargins(.vertical, 12, for: .scrollIndicators)
            .contentMargins(.trailing, 4, for: .scrollIndicators)
    }
}
