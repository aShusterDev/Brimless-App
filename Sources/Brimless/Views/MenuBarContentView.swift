import AppKit
import SwiftUI

/// Keeps the macOS MenuBarExtra (.window) NSPanel pinned directly beneath the menu bar
/// and tightly sized to its current SwiftUI content whenever sections are toggled in Settings.
private struct MenuBarPopoverResizer: NSViewRepresentable {
    let layoutKey: String

    final class Coordinator: NSObject {
        weak var window: NSWindow?
        var observer: NSObjectProtocol?

        func attach(to window: NSWindow?) {
            guard let window, self.window !== window else { return }
            detach()
            self.window = window
            observer = NotificationCenter.default.addObserver(
                forName: NSWindow.didBecomeKeyNotification,
                object: window,
                queue: .main
            ) { [weak window] _ in
                Task { @MainActor in
                    MenuBarPopoverResizer.fitWindow(window)
                }
            }
        }

        func detach() {
            if let observer {
                NotificationCenter.default.removeObserver(observer)
                self.observer = nil
            }
        }

        deinit { detach() }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            context.coordinator.attach(to: view.window)
            Self.fitWindow(view.window)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            context.coordinator.attach(to: nsView.window)
            Self.fitWindow(nsView.window)
        }
    }

    @MainActor
    static func fitWindow(_ window: NSWindow?) {
        guard let window, let contentView = window.contentView else { return }
        contentView.layoutSubtreeIfNeeded()
        let fitting = contentView.fittingSize
        guard fitting.width > 100, fitting.height > 80 else { return }

        let targetWidth = max(288, ceil(fitting.width))
        let targetHeight = ceil(fitting.height)
        let targetSize = NSSize(width: targetWidth, height: targetHeight)
        window.minSize = targetSize
        window.maxSize = targetSize

        let current = window.frame
        // Always pin the top edge right underneath the macOS menu bar so shrinking never drops the popover downward
        let menuBarBottomY = (window.screen?.visibleFrame.maxY ?? current.maxY) - 6
        let newOriginY = menuBarBottomY - targetHeight

        if abs(current.height - targetHeight) > 0.5
            || abs(current.width - targetWidth) > 0.5
            || abs(current.origin.y - newOriginY) > 1.0 {
            let targetFrame = NSRect(x: current.origin.x, y: newOriginY, width: targetWidth, height: targetHeight)
            window.setFrame(targetFrame, display: true, animate: false)
            window.invalidateShadow()
        }
    }
}

struct MenuBarContentView: View {
    let settings: AppSettingsService
    let memoryService: MemoryService
    let softwareUpdater: SoftwareUpdaterService
    let junkCleaner: JunkCleanerService
    let updateService: UpdateService
    @Environment(\.openWindow) private var openWindow

    private var snap: MemorySnapshot { memoryService.snapshot }

    private var pressureColor: Color {
        switch snap.pressure {
        case .normal: return BrimTheme.mint
        case .warning: return Color.orange
        case .critical: return Color.red
        }
    }

    private var popoverLayoutKey: String {
        "\(settings.showQuickScanButton)-\(settings.showHealthBadges)-\(settings.showTopApps)-\(min(3, memoryService.topApps.count))-\(memoryService.lastFlush != nil)-\(updateService.availableUpdate?.version ?? "")"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header
            HStack(spacing: 8) {
                BrimlessLogoView(size: 22)
                Text("Brimless")
                    .font(.system(size: 13.5, weight: .semibold))
                Spacer()
                HStack(spacing: 5) {
                    Circle()
                        .fill(pressureColor)
                        .frame(width: 6.5, height: 6.5)
                    Text("\(snap.usagePercent)% RAM")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(snap.pressure == .normal ? BrimTheme.accentText : pressureColor)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                }
            }

            // Memory Bar
            VStack(alignment: .leading, spacing: 5.5) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.primary.opacity(0.1))
                        Capsule()
                            .fill(
                                snap.pressure == .critical
                                    ? AnyShapeStyle(BrimTheme.dangerGradient)
                                    : (snap.pressure == .warning
                                        ? AnyShapeStyle(BrimTheme.warningGradient)
                                        : AnyShapeStyle(BrimTheme.mintGradient))
                            )
                            .frame(width: max(8, geo.size.width * snap.usageFraction))
                            .animation(BrimTheme.gentleSpring, value: snap.usageFraction)
                    }
                }
                .frame(height: 6)

                HStack {
                    Text("\(ByteFormat.memoryString(snap.usedBytes)) used")
                    Spacer()
                    Text("\(ByteFormat.memoryString(snap.availableBytes)) free")
                }
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .monospacedDigit()
            }

            if let flush = memoryService.lastFlush {
                Text(flush.headline)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(BrimTheme.accentText)
                    .lineLimit(2)
            }

            // Primary Actions: Flush Memory + optional Quick Scan
            HStack(spacing: 8) {
                Button {
                    Task { await memoryService.flushMemory() }
                } label: {
                    HStack(spacing: 5) {
                        Spacer(minLength: 0)
                        if memoryService.isFlushing {
                            BrimActivityLoader(task: .flush, size: 13, lineWidth: 1.9)
                        } else {
                            Image(systemName: "arrow.up.to.line.compact")
                                .font(.system(size: 11, weight: .bold))
                        }
                        Text(memoryService.isFlushing ? "Flushing…" : "Flush Memory")
                            .font(.system(size: 12, weight: .semibold))
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 7.5)
                }
                .buttonStyle(BrimPrimaryButtonStyle())
                .disabled(memoryService.isFlushing)

                if settings.showQuickScanButton {
                    Button {
                        openMain(destination: .quickScan, autoStartScan: true)
                    } label: {
                        HStack(spacing: 5) {
                            Spacer(minLength: 0)
                            Image(systemName: "sparkle.magnifyingglass")
                                .font(.system(size: 11, weight: .semibold))
                            Text("Quick Scan")
                                .font(.system(size: 12, weight: .semibold))
                            Spacer(minLength: 0)
                        }
                        .foregroundStyle(BrimTheme.accentText)
                        .padding(.vertical, 7.5)
                    }
                    .buttonStyle(BrimTintedPillButtonStyle(tint: BrimTheme.mint, cornerRadius: 9))
                }
            }

            // Optional Junk & Update Quick-Jump Badges
            if settings.showHealthBadges {
                HStack(spacing: 8) {
                    let junkBytes = junkCleaner.totalSelectedBytes
                    let junkElevated = junkBytes >= QuickScanService.elevatedCacheBytes
                    Button {
                        openMain(destination: .junk)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "sparkles")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(junkElevated ? BrimTheme.amberText : BrimTheme.accentText)
                            Text("Junk")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                            Spacer(minLength: 2)
                            Text(junkBytes > 0 ? ByteFormat.compactShort(junkBytes) : "Clean")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(junkElevated ? BrimTheme.amberText : BrimTheme.accentText)
                                .monospacedDigit()
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6.5)
                    }
                    .buttonStyle(BrimSubtleButtonStyle(cornerRadius: 8, hoverFillOpacity: 0.10, restingFillOpacity: 0.05, showHoverBorder: true))

                    let updateCount = softwareUpdater.updates.count
                    Button {
                        openMain(destination: .softwareUpdater)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.down.app")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(updateCount > 0 ? BrimTheme.amberText : BrimTheme.accentText)
                            Text("Updates")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                            Spacer(minLength: 2)
                            Text(updateCount > 0 ? "\(updateCount)" : "None")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(updateCount > 0 ? BrimTheme.amberText : BrimTheme.accentText)
                                .monospacedDigit()
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6.5)
                    }
                    .buttonStyle(BrimSubtleButtonStyle(cornerRadius: 8, hoverFillOpacity: 0.10, restingFillOpacity: 0.05, showHoverBorder: true))
                }
            }

            // Optional Top 3 Active Memory Apps with Morph Quit
            if settings.showTopApps && !memoryService.topApps.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Top Active Apps")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 2)

                    VStack(spacing: 0) {
                        let topThree = Array(memoryService.topApps.prefix(3))
                        ForEach(Array(topThree.enumerated()), id: \.element.id) { idx, app in
                            if idx > 0 {
                                HairlineDivider().padding(.leading, 32)
                            }
                            MenuBarAppRowView(app: app) {
                                memoryService.terminateApp(pid: app.id)
                            }
                        }
                    }
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.primary.opacity(0.04))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                    )
                }
            }

            // Optional Brimless App Update Pill
            if let update = updateService.availableUpdate {
                Button {
                    openWindow(id: "updates")
                    NSApp.activate(ignoringOtherApps: true)
                } label: {
                    HStack(spacing: 7) {
                        Circle()
                            .fill(BrimTheme.amber)
                            .frame(width: 6.5, height: 6.5)
                        Text("Brimless v\(update.version) Available")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(BrimTheme.amberText)
                        Spacer()
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(BrimTheme.amberText)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6.5)
                }
                .buttonStyle(BrimTintedPillButtonStyle(tint: BrimTheme.amber, cornerRadius: 8))
            }

            HairlineDivider()

            // Compact Footer Row
            HStack(spacing: 6) {
                Button {
                    openMain(destination: nil)
                } label: {
                    Text("Open Brimless")
                        .font(.system(size: 11.5, weight: .medium))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                }
                .buttonStyle(BrimSubtleButtonStyle(cornerRadius: 7, hoverFillOpacity: 0.09))

                Spacer()

                Button {
                    openMain(destination: .settings)
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 11.5, weight: .medium))
                        .padding(6)
                }
                .buttonStyle(BrimSubtleButtonStyle(cornerRadius: 7, hoverFillOpacity: 0.09))
                .help("Settings")

                Button {
                    openWindow(id: "about")
                    NSApp.activate(ignoringOtherApps: true)
                } label: {
                    Image(systemName: "info.circle")
                        .font(.system(size: 11.5, weight: .medium))
                        .padding(6)
                }
                .buttonStyle(BrimSubtleButtonStyle(cornerRadius: 7, hoverFillOpacity: 0.09))
                .help("About Brimless")

                Button {
                    NSApp.terminate(nil)
                } label: {
                    Image(systemName: "power")
                        .font(.system(size: 11.5, weight: .medium))
                        .padding(6)
                }
                .buttonStyle(BrimSubtleButtonStyle(cornerRadius: 7, hoverFillOpacity: 0.12))
                .help("Quit Brimless")
            }
        }
        .padding(14)
        .frame(width: 288)
        .fixedSize(horizontal: false, vertical: true)
        .background(MenuBarPopoverResizer(layoutKey: popoverLayoutKey))
    }

    private func openMain(destination: SidebarDestination?, autoStartScan: Bool = false) {
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
        if let destination {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                NotificationCenter.default.post(
                    name: .brimlessNavigate,
                    object: nil,
                    userInfo: [
                        "destination": destination.rawValue,
                        "autoStartScan": autoStartScan
                    ]
                )
            }
        }
    }
}

private struct MenuBarAppRowView: View {
    let app: RunningAppMemory
    let onQuit: () -> Void

    @ViewState private var isHovered = false
    @ViewState private var isQuitHovered = false

    var body: some View {
        HStack(spacing: 8) {
            AppIconImage(path: app.bundlePath, size: 18)

            Text(app.name)
                .font(.system(size: 11.5, weight: .medium))
                .lineLimit(1)

            Spacer(minLength: 6)

            ZStack(alignment: .trailing) {
                Text(ByteFormat.memoryString(app.memoryBytes))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .opacity(isHovered ? 0 : 1)
                    .scaleEffect(isHovered ? 0.88 : 1)

                Button(action: onQuit) {
                    Text("Quit")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(isQuitHovered ? Color(red: 1.0, green: 0.42, blue: 0.42) : .red)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2.5)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(Color.red.opacity(isQuitHovered ? 0.24 : 0.14))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .strokeBorder(Color.red.opacity(0.32), lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .opacity(isHovered ? 1 : 0)
                .scaleEffect(isHovered ? 1 : 0.88)
                .allowsHitTesting(isHovered)
                .onHover { isQuitHovered = $0 }
            }
            .frame(width: 62, height: 20, alignment: .trailing)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(isHovered ? BrimTheme.mint.opacity(0.07) : Color.clear)
        .contentShape(Rectangle())
        .animation(BrimTheme.snappySpring, value: isHovered)
        .onHover { hovering in
            isHovered = hovering
            if !hovering { isQuitHovered = false }
        }
    }
}
