import AppKit
import SwiftUI

/// Configures the Software Update window to be completely flush (hides close/minimize/zoom
/// traffic lights, transparent glass backing, draggable by background) and smoothly resizes
/// the NSWindow to fit dynamic content changes without clipping or bottom gaps.
private struct FlushUpdateWindowConfigurator: NSViewRepresentable {
    let layoutKey: String

    final class Coordinator {
        var hasSizedOnce = false
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            configure(view.window)
            resizeToFit(view.window, coordinator: context.coordinator)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            configure(nsView.window)
            resizeToFit(nsView.window, coordinator: context.coordinator)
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

    private func resizeToFit(_ window: NSWindow?, coordinator: Coordinator) {
        guard let window, let contentView = window.contentView else { return }
        contentView.layoutSubtreeIfNeeded()
        let fitting = contentView.fittingSize
        guard fitting.width > 100, fitting.height > 100 else { return }

        let newWidth = max(448, ceil(fitting.width))
        let newHeight = ceil(fitting.height)
        let currentFrame = window.frame

        guard abs(currentFrame.height - newHeight) > 0.5 || abs(currentFrame.width - newWidth) > 0.5 else {
            coordinator.hasSizedOnce = true
            return
        }

        // Keep the top-center of the popup anchored as height expands or contracts smoothly
        let newOriginY = currentFrame.maxY - newHeight
        let newOriginX = currentFrame.midX - newWidth * 0.5
        let targetFrame = NSRect(x: newOriginX, y: newOriginY, width: newWidth, height: newHeight)
        let shouldAnimate = coordinator.hasSizedOnce
        coordinator.hasSizedOnce = true
        window.setFrame(targetFrame, display: true, animate: shouldAnimate)
    }
}

struct UpdateSheetView: View {
    @Bindable var updateService: UpdateService
    @Environment(\.dismiss) private var dismiss

    private var statusLayoutKey: String {
        switch updateService.status {
        case .idle: return "idle"
        case .checking: return "checking"
        case .upToDate(let v): return "upToDate-\(v)"
        case .available(let r): return "available-\(r.version)-\(r.conciseBullets.count)"
        case .downloading(let r): return "downloading-\(r.version)"
        case .installing(let r): return "installing-\(r.version)"
        case .error(let m): return "error-\(m.count)"
        }
    }

    var body: some View {
        VStack(spacing: 18) {
            HStack(spacing: 14) {
                BrimlessLogoView(size: 46)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Software Update")
                        .font(.system(size: 16.5, weight: .semibold))
                        .tracking(-0.2)
                    Text("Installed: v\(updateService.currentVersion)")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                Spacer()
            }

            HairlineDivider()

            statusBody

            automaticUpdatesRow

            HairlineDivider()

            footerButtons
        }
        .padding(.horizontal, 24)
        .padding(.top, 0)
        .padding(.bottom, 24)
        .frame(width: 448)
        .fixedSize(horizontal: false, vertical: true)
        .background {
            ZStack {
                BrimAmbientCanvas { Color.clear }
                FlushUpdateWindowConfigurator(layoutKey: statusLayoutKey)
            }
            .ignoresSafeArea()
        }
        .animation(BrimTheme.smoothSpring, value: updateService.status)
    }

    private var automaticUpdatesRow: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Automatic Updates")
                    .font(.system(size: 12.5, weight: .semibold))
                Text("Check for new Brimless releases in the background")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Toggle("", isOn: $updateService.automaticUpdatesEnabled)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .tint(BrimTheme.mint)
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.07), lineWidth: 1)
        )
    }

    @ViewBuilder
    private var statusBody: some View {
        switch updateService.status {
        case .idle, .checking:
            VStack(spacing: 12) {
                ProgressView()
                    .controlSize(.regular)
                    .tint(BrimTheme.mint)
                Text("Checking GitHub for the latest Brimless release…")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 24)
            .frame(maxWidth: .infinity)

        case .upToDate(let latest):
            VStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(BrimTheme.mint.opacity(0.16))
                        .frame(width: 58, height: 58)
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 30))
                        .foregroundStyle(BrimTheme.mintGradient)
                }
                Text("Brimless is Up to Date")
                    .font(.system(size: 15.5, weight: .semibold))
                Text("Version \(updateService.currentVersion) is the latest available release (v\(latest)).")
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)

        case .available(let release):
            VStack(spacing: 16) {
                // Centered yellow/amber hero matching the green Up to Date layout
                VStack(spacing: 9) {
                    ZStack {
                        Circle()
                            .fill(BrimTheme.amber.opacity(0.18))
                            .frame(width: 56, height: 56)
                        Image(systemName: "arrow.down.circle.fill")
                            .font(.system(size: 29))
                            .foregroundStyle(BrimTheme.amberGradient)
                    }

                    Text("Update Available")
                        .font(.system(size: 15.5, weight: .semibold))

                    Text("v\(updateService.currentVersion) → v\(release.version)")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(BrimTheme.amberText)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(BrimTheme.amber.opacity(0.18)))
                        .monospacedDigit()
                }

                // Concise bullet-point summary of bug fixes & changes
                let bullets = release.conciseBullets
                if !bullets.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("What's New")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.secondary)

                        VStack(alignment: .leading, spacing: 7) {
                            ForEach(Array(bullets.enumerated()), id: \.offset) { _, bullet in
                                HStack(alignment: .top, spacing: 8) {
                                    Circle()
                                        .fill(BrimTheme.amber)
                                        .frame(width: 5.5, height: 5.5)
                                        .padding(.top, 5)
                                    Text(bullet)
                                        .font(.system(size: 12))
                                        .foregroundStyle(.primary.opacity(0.9))
                                        .fixedSize(horizontal: false, vertical: true)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(BrimTheme.amber.opacity(0.08))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .strokeBorder(BrimTheme.amber.opacity(0.24), lineWidth: 1)
                    )
                }
            }
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity)

        case .downloading(let release):
            VStack(spacing: 12) {
                ProgressView()
                    .controlSize(.regular)
                    .tint(BrimTheme.amber)
                Text("Downloading Brimless v\(release.version)…")
                    .font(.system(size: 13.5, weight: .medium))
                Text("Fetching the Universal release from GitHub.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 20)
            .frame(maxWidth: .infinity)

        case .installing(let release):
            VStack(spacing: 12) {
                ProgressView()
                    .controlSize(.regular)
                    .tint(BrimTheme.amber)
                Text("Installing v\(release.version) & Relaunching…")
                    .font(.system(size: 13.5, weight: .medium))
                Text("Brimless will reopen automatically in a moment.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 20)
            .frame(maxWidth: .infinity)

        case .error(let message):
            VStack(spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 28))
                    .foregroundStyle(.orange)
                Text("Couldn't Check for Updates")
                    .font(.system(size: 14.5, weight: .semibold))
                Text(message)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private var footerButtons: some View {
        HStack(spacing: 10) {
            Button {
                NSWorkspace.shared.open(UpdateService.releasesPageURL)
            } label: {
                Text("Full Notes on GitHub")
                    .font(.system(size: 12, weight: .medium))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
            }
            .buttonStyle(BrimSubtleButtonStyle(cornerRadius: 8, hoverFillOpacity: 0.09, showHoverBorder: true))

            Spacer()

            switch updateService.status {
            case .available(let release):
                Button {
                    dismiss()
                } label: {
                    Text("Later")
                        .font(.system(size: 12.5, weight: .medium))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                }
                .buttonStyle(BrimSubtleButtonStyle(cornerRadius: 9, hoverFillOpacity: 0.09, showHoverBorder: true))
                .keyboardShortcut(.cancelAction)

                Button {
                    Task { await updateService.installUpdate(release) }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.down.circle.fill")
                            .font(.system(size: 12.5, weight: .semibold))
                        Text("Update & Relaunch")
                            .font(.system(size: 12.5, weight: .semibold))
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .fixedSize()
                }
                .buttonStyle(BrimPrimaryButtonStyle(tint: BrimTheme.amberGradient, glowColor: BrimTheme.amber))

            case .downloading, .installing:
                EmptyView()

            case .error:
                Button {
                    dismiss()
                } label: {
                    Text("Close")
                        .font(.system(size: 12.5, weight: .medium))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                }
                .buttonStyle(BrimSubtleButtonStyle(cornerRadius: 9, hoverFillOpacity: 0.09, showHoverBorder: true))
                .keyboardShortcut(.cancelAction)

                Button {
                    Task { await updateService.checkForUpdates(silent: false) }
                } label: {
                    Text("Try Again")
                        .font(.system(size: 12.5, weight: .semibold))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .fixedSize()
                }
                .buttonStyle(BrimPrimaryButtonStyle())

            default:
                Button {
                    dismiss()
                } label: {
                    Text("Done")
                        .font(.system(size: 12.5, weight: .semibold))
                        .padding(.horizontal, 20)
                        .padding(.vertical, 8)
                        .fixedSize()
                }
                .buttonStyle(BrimPrimaryButtonStyle())
                .keyboardShortcut(.cancelAction)
            }
        }
    }
}
