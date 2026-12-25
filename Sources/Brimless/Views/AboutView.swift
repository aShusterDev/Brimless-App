import AppKit
import SwiftUI

/// Configures About Brimless to sit completely flush (no close/minimize/zoom traffic lights,
/// draggable anywhere by background, exact content height with zero bottom bar).
private struct FlushAboutWindowConfigurator: NSViewRepresentable {
    let targetWidth: CGFloat
    let targetHeight: CGFloat

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            configure(view.window)
            resizeToFit(view.window)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            configure(nsView.window)
            resizeToFit(nsView.window)
        }
    }

    private func configure(_ window: NSWindow?) {
        guard let window else { return }
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        window.styleMask.insert(.fullSizeContentView)
        window.isMovableByWindowBackground = true
        window.isOpaque = false
        window.backgroundColor = .clear

        window.standardWindowButton(.closeButton)?.isHidden = true
        window.standardWindowButton(.miniaturizeButton)?.isHidden = true
        window.standardWindowButton(.zoomButton)?.isHidden = true
    }

    private func resizeToFit(_ window: NSWindow?) {
        guard let window, targetHeight > 100 else { return }
        let newWidth = ceil(targetWidth)
        let newHeight = ceil(targetHeight)
        let targetSize = NSSize(width: newWidth, height: newHeight)
        window.minSize = targetSize
        window.maxSize = targetSize

        let currentFrame = window.frame
        guard abs(currentFrame.height - newHeight) > 0.5 || abs(currentFrame.width - newWidth) > 0.5 else {
            return
        }
        let newOriginY = currentFrame.maxY - newHeight
        let newOriginX = currentFrame.midX - newWidth * 0.5
        window.setFrame(NSRect(x: newOriginX, y: newOriginY, width: newWidth, height: newHeight), display: true, animate: false)
    }
}

struct AboutView: View {
    let updateService: UpdateService
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismiss) private var dismiss
    @ViewState private var measuredHeight: CGFloat = 0

    var body: some View {
        BrimAmbientCanvas {
            VStack(spacing: 16) {
                ZStack {
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [BrimTheme.mint.opacity(0.28), Color.clear],
                                center: .center,
                                startRadius: 8,
                                endRadius: 68
                            )
                        )
                        .frame(width: 120, height: 120)

                    BrimlessLogoView(size: 82, showHolidayHat: true)
                        .shadow(color: BrimTheme.mint.opacity(0.22), radius: 14, y: 5)
                }

                VStack(spacing: 5) {
                    Text("Brimless")
                        .font(.system(size: 22, weight: .semibold))
                        .tracking(-0.4)

                    Text("Version \(updateService.currentVersion)")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(BrimTheme.accentText)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(BrimTheme.mint.opacity(0.14)))
                        .monospacedDigit()
                }

                Text("A lightweight macOS utility to flush memory, uninstall apps cleanly, and keep your Mac clutter-free.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 8)

                HStack(spacing: 10) {
                    Label(SystemInfo.chipName, systemImage: "cpu")
                    Text("·")
                    Text(SystemInfo.isAppleSilicon ? "Apple Silicon" : "Intel")
                }
                .font(.system(size: 11))
                .foregroundStyle(.tertiary)

                HairlineDivider()

                HStack(spacing: 10) {
                    Button {
                        NSWorkspace.shared.open(UpdateService.repoPageURL)
                    } label: {
                        Text("GitHub")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    Button {
                        dismiss()
                    } label: {
                        Text("Close")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7.5)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.cancelAction)

                    Button {
                        openWindow(id: "updates")
                        NSApp.activate(ignoringOtherApps: true)
                        Task { await updateService.checkForUpdates(silent: false) }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.triangle.2.circlepath")
                                .font(.system(size: 11.5, weight: .semibold))
                            Text("Check for Updates…")
                                .font(.system(size: 12.5, weight: .semibold))
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7.5)
                        .fixedSize()
                    }
                    .buttonStyle(BrimPrimaryButtonStyle())
                }

                Text("MIT License · Open Source")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.quaternary)
            }
            .padding(.horizontal, 26)
            .padding(.vertical, 24)
            .frame(width: 396)
            .fixedSize(horizontal: false, vertical: true)
            .background(
                GeometryReader { proxy in
                    Color.clear
                        .onAppear { measuredHeight = proxy.size.height }
                        .onChange(of: proxy.size.height) { _, newHeight in
                            measuredHeight = newHeight
                        }
                }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .frame(width: 396)
        .frame(height: measuredHeight > 0 ? measuredHeight : nil)
        .ignoresSafeArea()
        .background(FlushAboutWindowConfigurator(targetWidth: 396, targetHeight: measuredHeight))
    }
}
