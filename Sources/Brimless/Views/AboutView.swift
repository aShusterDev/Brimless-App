import AppKit
import SwiftUI

/// Configures About Brimless to sit completely flush (no close/minimize/zoom traffic lights,
/// transparent glass backing, draggable anywhere by background).
private struct FlushAboutWindowConfigurator: NSViewRepresentable {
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
}

struct AboutView: View {
    @Bindable var updateService: UpdateService
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [BrimTheme.mint.opacity(0.28), Color.clear],
                            center: .center,
                            startRadius: 8,
                            endRadius: 56
                        )
                    )
                    .frame(width: 102, height: 102)

                BrimlessLogoView(size: 80, showHolidayHat: true)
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

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Automatic Updates")
                        .font(.system(size: 12, weight: .semibold))
                    Text("Check every 15 minutes while Brimless is open")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("", isOn: $updateService.automaticUpdatesEnabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .tint(BrimTheme.mint)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(0.045))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.075), lineWidth: 1)
            )

            HairlineDivider()

            HStack(spacing: 10) {
                Button {
                    NSWorkspace.shared.open(UpdateService.repoPageURL)
                } label: {
                    Text("GitHub")
                        .font(.system(size: 12, weight: .medium))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                }
                .buttonStyle(BrimSubtleButtonStyle(cornerRadius: 8, hoverFillOpacity: 0.09, showHoverBorder: true))

                Spacer()

                Button {
                    dismiss()
                } label: {
                    Text("Close")
                        .font(.system(size: 12.5, weight: .medium))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7.5)
                }
                .buttonStyle(BrimSubtleButtonStyle(cornerRadius: 9, hoverFillOpacity: 0.09, showHoverBorder: true))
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
        .padding(.top, 2)
        .padding(.bottom, 22)
        .frame(width: 396)
        .fixedSize(horizontal: false, vertical: true)
        .background {
            ZStack {
                BrimAmbientCanvas { Color.clear }
                FlushAboutWindowConfigurator()
            }
            .ignoresSafeArea()
        }
    }
}
