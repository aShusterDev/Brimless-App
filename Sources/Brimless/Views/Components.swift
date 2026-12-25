import AppKit
import SwiftUI

/// Explicit alias to the `SwiftUI.State<Value>` property wrapper struct so the
/// project builds cleanly with standalone Command Line Tools on newer macOS SDKs
/// (where `@State` otherwise prefers the Xcode-only `SwiftUIMacros` plugin).
typealias ViewState<Value> = SwiftUI.State<Value>

/// Fast in-memory icon cache so scrolling through Applications never performs
/// disk reads or LaunchServices icon lookups on the main thread.
@MainActor
final class AppIconCache {
    static let shared = AppIconCache()
    private let cache = NSCache<NSString, NSImage>()

    private init() {
        cache.countLimit = 400
    }

    func icon(forPath path: String) -> NSImage? {
        let key = path as NSString
        if let cached = cache.object(forKey: key) {
            return cached
        }
        guard FileManager.default.fileExists(atPath: path) else { return nil }
        let icon = NSWorkspace.shared.icon(forFile: path)
        icon.size = NSSize(width: 64, height: 64)
        cache.setObject(icon, forKey: key)
        return icon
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
    let action: () -> Void

    private var isActive: Bool { isChecked || isMixed }

    var body: some View {
        Button(action: action) {
            ZStack {
                RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                    .fill(isActive ? AnyShapeStyle(BrimTheme.mintGradient) : AnyShapeStyle(Color.primary.opacity(0.03)))
                    .overlay(
                        RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                            .strokeBorder(
                                isActive ? BrimTheme.mint.opacity(0.9) : Color.secondary.opacity(0.45),
                                lineWidth: 1.25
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
            .animation(BrimTheme.snappySpring, value: isChecked)
            .animation(BrimTheme.snappySpring, value: isMixed)
        }
        .buttonStyle(.plain)
    }
}

struct HairlineDivider: View {
    var body: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.075))
            .frame(height: 1)
    }
}

struct SubtleCard<Content: View>: View {
    let padding: CGFloat
    var accentGlow: Bool = false
    var glowTint: Color = BrimTheme.mint
    @ViewBuilder let content: () -> Content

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
                        .fill(.ultraThinMaterial)
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    accentGlow ? glowTint.opacity(0.085) : Color.white.opacity(0.045),
                                    Color.clear,
                                    accentGlow ? glowTint.opacity(0.065) : Color.clear
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                }
                .shadow(
                    color: accentGlow ? glowTint.opacity(0.18) : Color.black.opacity(0.10),
                    radius: accentGlow ? 20 : 10,
                    y: 4
                )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                accentGlow ? glowTint.opacity(0.46) : Color.white.opacity(0.18),
                                accentGlow ? glowTint.opacity(0.24) : Color.white.opacity(0.06),
                                Color.primary.opacity(0.06)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            )
            .animation(BrimTheme.smoothSpring, value: glowTint)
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
