import AppKit
import SwiftUI

/// Explicit alias to the `SwiftUI.State<Value>` property wrapper struct so the
/// project builds cleanly with standalone Command Line Tools on newer macOS SDKs
/// (where `@State` otherwise prefers the Xcode-only `SwiftUIMacros` plugin).
typealias ViewState<Value> = SwiftUI.State<Value>

struct AppIconImage: View {
    let path: String?
    let size: CGFloat

    var body: some View {
        Group {
            if let path, FileManager.default.fileExists(atPath: path) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: path))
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
    @ViewBuilder let content: () -> Content

    init(padding: CGFloat = 18, accentGlow: Bool = false, @ViewBuilder content: @escaping () -> Content) {
        self.padding = padding
        self.accentGlow = accentGlow
        self.content = content
    }

    var body: some View {
        content()
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor).opacity(0.76))
                    .shadow(
                        color: accentGlow ? BrimTheme.mint.opacity(0.08) : Color.black.opacity(0.04),
                        radius: accentGlow ? 16 : 8,
                        y: 3
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .strokeBorder(
                        accentGlow
                            ? AnyShapeStyle(
                                LinearGradient(
                                    colors: [BrimTheme.mint.opacity(0.28), Color.primary.opacity(0.07)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            : AnyShapeStyle(Color.primary.opacity(0.075)),
                        lineWidth: 1
                    )
            )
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
