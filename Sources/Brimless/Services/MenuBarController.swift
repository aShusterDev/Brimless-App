import AppKit
import Observation
import SwiftUI

/// Native AppKit menu bar controller using NSStatusItem + NSPopover.
/// Unlike SwiftUI's MenuBarExtra(.window), NSPopover always stays glued directly beneath
/// the menu bar icon and dynamically shrinks/expands its exact pixel height when sections
/// are toggled on or off in Settings (zero top gap, zero ghost box).
@MainActor
final class MenuBarController: NSObject {
    private let statusItem: NSStatusItem
    private let popover: NSPopover
    private var hostingController: NSHostingController<MenuBarContentView>?

    private let settings: AppSettingsService
    private let memoryService: MemoryService
    private let softwareUpdater: SoftwareUpdaterService
    private let junkCleaner: JunkCleanerService
    private let updateService: UpdateService
    private let onOpenWindow: (String) -> Void

    init(
        settings: AppSettingsService,
        memoryService: MemoryService,
        softwareUpdater: SoftwareUpdaterService,
        junkCleaner: JunkCleanerService,
        updateService: UpdateService,
        onOpenWindow: @escaping (String) -> Void
    ) {
        self.settings = settings
        self.memoryService = memoryService
        self.softwareUpdater = softwareUpdater
        self.junkCleaner = junkCleaner
        self.updateService = updateService
        self.onOpenWindow = onOpenWindow

        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.popover = NSPopover()
        super.init()

        popover.behavior = .transient
        popover.animates = true

        if let button = statusItem.button {
            button.imagePosition = .imageLeading
            button.target = self
            button.action = #selector(togglePopover(_:))
        }

        let contentView = MenuBarContentView(
            settings: settings,
            memoryService: memoryService,
            softwareUpdater: softwareUpdater,
            junkCleaner: junkCleaner,
            updateService: updateService,
            onOpenWindow: { [weak self] windowID in
                self?.closePopover()
                self?.onOpenWindow(windowID)
            },
            onRequestResize: { [weak self] in
                self?.updatePopoverSize()
            }
        )
        let host = NSHostingController(rootView: contentView)
        self.hostingController = host
        popover.contentViewController = host

        startObserving()
        updateStatusButton()
        updatePopoverSize()
    }

    func closePopover() {
        if popover.isShown {
            popover.performClose(nil)
        }
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            updatePopoverSize()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            // Re-measure right after presentation so SwiftUI finishes any first-frame layout
            DispatchQueue.main.async { [weak self] in
                self?.updatePopoverSize()
            }
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    func updatePopoverSize() {
        guard let host = hostingController else { return }
        host.view.layoutSubtreeIfNeeded()
        let fitted = host.sizeThatFits(in: NSSize(width: 288, height: 800))
        let target = NSSize(width: 288, height: max(120, ceil(fitted.height)))
        if abs(popover.contentSize.height - target.height) > 0.5
            || abs(popover.contentSize.width - target.width) > 0.5 {
            popover.contentSize = target
        }
    }

    private func startObserving() {
        withObservationTracking {
            _ = self.memoryService.snapshot
            _ = self.memoryService.topApps
            _ = self.memoryService.lastFlush
            _ = self.settings.displayStyle
            _ = self.settings.pressureColorAlert
            _ = self.settings.showQuickScanButton
            _ = self.settings.showTopApps
            _ = self.settings.showHealthBadges
            _ = self.updateService.availableUpdate
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.updateStatusButton()
                self.updatePopoverSize()
                self.startObserving()
            }
        }
    }

    private func updateStatusButton() {
        guard let button = statusItem.button else { return }
        let snap = memoryService.snapshot
        let shouldTint = settings.pressureColorAlert && snap.pressure != .normal
        let alertNSColor: NSColor? = shouldTint
            ? (snap.pressure == .critical ? .systemRed : .systemOrange)
            : nil

        switch settings.displayStyle {
        case .percent:
            button.image = BrimlessMenuBarIcon.image(for: alertNSColor)
            button.imagePosition = .imageLeading
            button.attributedTitle = makeMenuBarTitle(" \(snap.usagePercent)%", color: alertNSColor)

        case .free:
            button.image = BrimlessMenuBarIcon.image(for: alertNSColor)
            button.imagePosition = .imageLeading
            button.attributedTitle = makeMenuBarTitle(" \(ByteFormat.memoryString(snap.availableBytes))", color: alertNSColor)

        case .dot:
            button.image = Self.makeIconWithDotImage(iconTint: alertNSColor, pressure: snap.pressure)
            button.imagePosition = .imageOnly
            button.attributedTitle = NSAttributedString(string: "")

        case .iconOnly:
            button.image = BrimlessMenuBarIcon.image(for: alertNSColor)
            button.imagePosition = .imageOnly
            button.attributedTitle = NSAttributedString(string: "")
        }
    }

    private func makeMenuBarTitle(_ text: String, color: NSColor?) -> NSAttributedString {
        var attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12.5, weight: .medium)
        ]
        if let color {
            attrs[.foregroundColor] = color
        }
        return NSAttributedString(string: text, attributes: attrs)
    }

    /// Composite icon + vivid colored status dot into a single crisp Retina image for `.dot` mode.
    private static func makeIconWithDotImage(iconTint: NSColor?, pressure: MemoryPressureLevel) -> NSImage {
        let iconImg = BrimlessMenuBarIcon.image(for: iconTint)
        let dotColor: NSColor = {
            switch pressure {
            case .normal: return NSColor(calibratedRed: 0.24, green: 0.86, blue: 0.72, alpha: 1)
            case .warning: return .systemOrange
            case .critical: return .systemRed
            }
        }()
        let isDarkMenuBar = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let drawIconColor = iconTint ?? (isDarkMenuBar ? .white : .black)

        let size = NSSize(width: 28, height: 16)
        let combined = NSImage(size: size, flipped: false) { _ in
            // Draw tinted icon on the left
            if let tinted = iconImg.copy() as? NSImage {
                tinted.lockFocus()
                drawIconColor.set()
                NSRect(origin: .zero, size: tinted.size).fill(using: .sourceAtop)
                tinted.unlockFocus()
                tinted.draw(in: NSRect(x: 0, y: 0, width: 16, height: 16))
            }
            // Draw vivid pressure dot on the right
            dotColor.setFill()
            NSBezierPath(ovalIn: NSRect(x: 20, y: 4.5, width: 7, height: 7)).fill()
            return true
        }
        combined.isTemplate = false
        return combined
    }
}
