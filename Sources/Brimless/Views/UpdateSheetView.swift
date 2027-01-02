import AppKit
import SwiftUI

/// Configures the Software Update window to be completely flush (hides close/minimize/zoom
/// traffic lights, transparent glass backing, draggable by background) and smoothly resizes
/// the NSWindow to fit dynamic content changes without clipping or bottom gaps.
private struct FlushUpdateWindowConfigurator: NSViewRepresentable {
    let layoutKey: String

    final class Coordinator {
        var configuredWindowID: ObjectIdentifier?
        var lastLayoutKey: String?
        var hasSizedOnce = false
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        context.coordinator.lastLayoutKey = layoutKey
        DispatchQueue.main.async {
            configureIfNeeded(view.window, coordinator: context.coordinator)
            resizeToFit(view.window, coordinator: context.coordinator)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        let needsConfig = nsView.window.map { ObjectIdentifier($0) != context.coordinator.configuredWindowID } ?? false
        let needsResize = context.coordinator.lastLayoutKey != layoutKey
        guard needsConfig || needsResize else { return }
        context.coordinator.lastLayoutKey = layoutKey
        DispatchQueue.main.async {
            configureIfNeeded(nsView.window, coordinator: context.coordinator)
            resizeToFit(nsView.window, coordinator: context.coordinator)
        }
    }

    private func configureIfNeeded(_ window: NSWindow?, coordinator: Coordinator) {
        guard let window else { return }
        let id = ObjectIdentifier(window)
        guard coordinator.configuredWindowID != id else { return }
        coordinator.configuredWindowID = id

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

    private var isErrorState: Bool {
        if case .error = updateService.status { return true }
        return false
    }

    private var statusLayoutKey: String {
        switch updateService.status {
        case .idle: return "idle"
        case .checking: return "checking"
        case .upToDate(let v): return "upToDate-\(v)"
        case .available(let r): return "available-\(r.version)-\(r.conciseBullets.count)"
        case .downloading: return "downloading"
        case .extracting: return "extracting"
        case .installing: return "installing-\(updateService.canRetryTermination)"
        case .error(let m): return "error-\(m.count)"
        }
    }

    var body: some View {
        VStack(spacing: 18) {
            HStack(spacing: 14) {
                BrimlessLogoView(size: 46)
                VStack(alignment: .leading, spacing: 2) {
                    Text(BrimStrings.localized("update_sheet.title"))
                        .font(.system(size: 16.5, weight: .semibold))
                        .tracking(-0.2)
                    Text(BrimStrings.format("update_sheet.installed_format", updateService.currentVersion))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                Spacer()
            }

            HairlineDivider()

            statusBody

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
        .animation(BrimTheme.smoothSpring, value: statusLayoutKey)
        .onDisappear {
            updateService.dismissUpdatePromptIfNeeded()
        }
    }

    @ViewBuilder
    private var statusBody: some View {
        switch updateService.status {
        case .idle, .checking:
            VStack(spacing: 14) {
                BrimActivityLoader(task: .update, size: 54, lineWidth: 3.5, icon: "arrow.triangle.2.circlepath", showHalo: true)
                Text(BrimStrings.localized("update_sheet.checking"))
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 20)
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
                Text(BrimStrings.localized("update_sheet.up_to_date_title"))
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
                VStack(spacing: 9) {
                    ZStack {
                        Circle()
                            .fill(BrimTheme.amber.opacity(0.18))
                            .frame(width: 56, height: 56)
                        Image(systemName: "arrow.down.circle.fill")
                            .font(.system(size: 29))
                            .foregroundStyle(BrimTheme.amberGradient)
                    }

                    Text(BrimStrings.localized("update_sheet.available_title"))
                        .font(.system(size: 15.5, weight: .semibold))

                    Text(BrimStrings.ltrIsolate("v\(updateService.currentVersion) → v\(release.version)"))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(BrimTheme.amberText)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(BrimTheme.amber.opacity(0.18)))
                        .monospacedDigit()
                }

                let bullets = release.conciseBullets
                if !bullets.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(BrimStrings.localized("update_sheet.whats_new"))
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.secondary)

                        let bulletList = VStack(alignment: .leading, spacing: 7) {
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

                        if bullets.count > 4 {
                            ScrollView(.vertical, showsIndicators: true) {
                                bulletList
                            }
                            .frame(maxHeight: 172)
                        } else {
                            bulletList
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

        case .downloading(let receivedBytes, let expectedBytes):
            VStack(spacing: 14) {
                BrimActivityLoader(task: .update, size: 52, lineWidth: 3.5, icon: "arrow.down", showHalo: true)

                VStack(spacing: 4) {
                    Text(downloadHeadline)
                        .font(.system(size: 14.5, weight: .semibold))
                    Text(downloadProgressSubtitle(received: receivedBytes, expected: expectedBytes))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }

                if expectedBytes > 0 {
                    let fraction = min(max(Double(receivedBytes) / Double(expectedBytes), 0.0), 1.0)
                    ProgressView(value: fraction)
                        .progressViewStyle(.linear)
                        .tint(BrimTheme.mint)
                        .frame(maxWidth: 320)
                } else {
                    ProgressView()
                        .progressViewStyle(.linear)
                        .tint(BrimTheme.mint)
                        .frame(maxWidth: 320)
                }
            }
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity)

        case .extracting(let progress):
            VStack(spacing: 14) {
                BrimActivityLoader(task: .update, size: 52, lineWidth: 3.5, icon: "checkmark.shield", showHalo: true)

                VStack(spacing: 4) {
                    Text(BrimStrings.localized("update_sheet.verifying_title"))
                        .font(.system(size: 14.5, weight: .semibold))
                    Text(progress > 0 ? "\(Int((progress * 100).rounded()))%" : BrimStrings.localized("update_sheet.verifying_subtitle"))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }

                if progress > 0 {
                    ProgressView(value: progress)
                        .progressViewStyle(.linear)
                        .tint(BrimTheme.mint)
                        .frame(maxWidth: 320)
                } else {
                    ProgressView()
                        .progressViewStyle(.linear)
                        .tint(BrimTheme.mint)
                        .frame(maxWidth: 320)
                }
            }
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity)

        case .installing:
            VStack(spacing: 14) {
                BrimActivityLoader(task: .update, size: 52, lineWidth: 3.5, icon: "arrow.triangle.2.circlepath", showHalo: true)

                VStack(spacing: 4) {
                    Text(BrimStrings.localized("update_sheet.installing_title"))
                        .font(.system(size: 14.5, weight: .semibold))
                    Text(BrimStrings.localized("update_sheet.installing_subtitle"))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity)

        case .error(let message):
            VStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(BrimTheme.amber.opacity(0.16))
                        .frame(width: 52, height: 52)
                    Image(systemName: "wifi.exclamationmark")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(BrimTheme.amberText)
                }
                Text(BrimStrings.localized("update_sheet.error_title"))
                    .font(.system(size: 14.5, weight: .semibold))
                Text(message)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
        }
    }

    private var downloadHeadline: String {
        if let ver = updateService.availableUpdate?.version {
            return "Downloading Brimless v\(ver)…"
        }
        return BrimStrings.localized("update_sheet.downloading_generic")
    }

    private func downloadProgressSubtitle(received: Int64, expected: Int64) -> String {
        let fmt = ByteCountFormatter()
        fmt.countStyle = .file
        if expected > 0 {
            let pct = Int((min(Double(received) / Double(expected), 1.0) * 100).rounded())
            return "\(fmt.string(fromByteCount: received)) of \(fmt.string(fromByteCount: expected)) (\(pct)%)"
        } else if received > 0 {
            return "\(fmt.string(fromByteCount: received)) downloaded"
        }
        return "Connecting to signed update download…"
    }

    @ViewBuilder
    private var footerButtons: some View {
        HStack(spacing: 10) {
            if !updateService.status.isBusy {
                Button {
                    NSWorkspace.shared.open(UpdateService.releasesPageURL)
                } label: {
                    Text(isErrorState ? BrimStrings.localized("update_sheet.open_releases") : BrimStrings.localized("update_sheet.full_notes"))
                        .font(.system(size: 12, weight: .medium))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                }
                .buttonStyle(BrimSubtleButtonStyle(cornerRadius: 8, hoverFillOpacity: 0.09, showHoverBorder: true))
            }

            Spacer()

            switch updateService.status {
            case .available(let release):
                if !release.isInformationOnly {
                    Button {
                        updateService.skipAvailableUpdate()
                        dismiss()
                    } label: {
                        Text("Skip")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(BrimSubtleButtonStyle(cornerRadius: 9, hoverFillOpacity: 0.08, showHoverBorder: false))
                    .help("Hide the update badge for v\(release.version) until a newer version ships")
                }

                Button {
                    updateService.dismissUpdatePromptIfNeeded()
                    dismiss()
                } label: {
                    Text(BrimStrings.localized("action.later"))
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
                        Image(systemName: release.isInformationOnly ? "arrow.up.right" : "arrow.down.circle.fill")
                            .font(.system(size: 12.5, weight: .semibold))
                            .flipsForRightToLeftLayoutDirection(release.isInformationOnly)
                        Text(release.isInformationOnly ? BrimStrings.localized("update_sheet.view_release") : BrimStrings.localized("update_sheet.update_and_relaunch"))
                            .font(.system(size: 12.5, weight: .semibold))
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .fixedSize()
                }
                .buttonStyle(BrimPrimaryButtonStyle(tint: BrimTheme.amberGradient, glowColor: BrimTheme.amber))

            case .checking, .downloading:
                if updateService.canCancelCurrentOperation {
                    Button {
                        updateService.cancelActiveUpdate()
                    } label: {
                        Text(BrimStrings.localized("action.cancel"))
                            .font(.system(size: 12.5, weight: .medium))
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(BrimSubtleButtonStyle(cornerRadius: 9, hoverFillOpacity: 0.09, showHoverBorder: true))
                    .keyboardShortcut(.cancelAction)
                } else {
                    Button {
                        dismiss()
                    } label: {
                        Text(BrimStrings.localized("action.hide"))
                            .font(.system(size: 12.5, weight: .medium))
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(BrimSubtleButtonStyle(cornerRadius: 9, hoverFillOpacity: 0.09, showHoverBorder: true))
                }

            case .extracting:
                Text(BrimStrings.localized("update_sheet.keep_open"))
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)

            case .installing:
                if updateService.canRetryTermination {
                    Button {
                        updateService.retryApplicationTermination()
                    } label: {
                        Text(BrimStrings.localized("update_sheet.retry_relaunch"))
                            .font(.system(size: 12.5, weight: .semibold))
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(BrimPrimaryButtonStyle(tint: BrimTheme.amberGradient, glowColor: BrimTheme.amber))
                } else {
                    Text(BrimStrings.localized("update_sheet.relaunching_shortly"))
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }

            case .error:
                Button {
                    dismiss()
                } label: {
                    Text(BrimStrings.localized("action.close"))
                        .font(.system(size: 12.5, weight: .medium))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                }
                .buttonStyle(BrimSubtleButtonStyle(cornerRadius: 9, hoverFillOpacity: 0.09, showHoverBorder: true))
                .keyboardShortcut(.cancelAction)

                Button {
                    Task { await updateService.checkForUpdates(silent: false) }
                } label: {
                    Text(BrimStrings.localized("action.try_again"))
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
                    Text(BrimStrings.localized("action.done"))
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
