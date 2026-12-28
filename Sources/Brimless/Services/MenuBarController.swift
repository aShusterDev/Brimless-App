import AppKit
import Observation
import SwiftUI

/// Native AppKit menu bar controller using NSStatusItem + NSPopover.
/// Unlike SwiftUI's MenuBarExtra(.window), NSPopover always stays glued directly beneath
/// the menu bar icon and dynamically shrinks/expands its exact pixel height when sections
/// are toggled on or off in Settings (zero top gap, zero ghost box).
@MainActor
final class MenuBarController: NSObject, NSPopoverDelegate {
    private static let popoverWidth: CGFloat = 304

    private let statusItem: NSStatusItem
    private let popover: NSPopover
    private var hostingController: NSHostingController<MenuBarContentView>?
    private var needsSizeRefresh = true

    private let settings: AppSettingsService
    private let memoryService: MemoryService
    private let systemHealth: SystemHealthService
    private let softwareUpdater: SoftwareUpdaterService
    private let junkCleaner: JunkCleanerService
    private let updateService: UpdateService
    private let onOpenWindow: (String) -> Void

    init(
        settings: AppSettingsService,
        memoryService: MemoryService,
        systemHealth: SystemHealthService,
        softwareUpdater: SoftwareUpdaterService,
        junkCleaner: JunkCleanerService,
        updateService: UpdateService,
        onOpenWindow: @escaping (String) -> Void
    ) {
        self.settings = settings
        self.memoryService = memoryService
        self.systemHealth = systemHealth
        self.softwareUpdater = softwareUpdater
        self.junkCleaner = junkCleaner
        self.updateService = updateService
        self.onOpenWindow = onOpenWindow

        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.popover = NSPopover()
        super.init()

        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self

        if let button = statusItem.button {
            button.imagePosition = .imageLeading
            button.target = self
            button.action = #selector(togglePopover(_:))
            // Fire immediately on mouse-down like native macOS menu bar items (no mouse-up lag)
            button.sendAction(on: [.leftMouseDown, .rightMouseUp])
        }

        let contentView = MenuBarContentView(
            settings: settings,
            memoryService: memoryService,
            systemHealth: systemHealth,
            softwareUpdater: softwareUpdater,
            junkCleaner: junkCleaner,
            updateService: updateService,
            onOpenWindow: { [weak self] windowID in
                self?.closePopover()
                self?.onOpenWindow(windowID)
            },
            onRequestResize: { [weak self] in
                self?.markSizeDirtyAndUpdateIfNeeded()
            }
        )
        let host = NSHostingController(rootView: contentView)
        host.view.wantsLayer = true
        self.hostingController = host
        popover.contentViewController = host

        startStatusObserving()
        startLayoutObserving()
        updateStatusButton()
        // Pre-warm SwiftUI layout once at startup so the very first click opens instantaneously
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
            if needsSizeRefresh {
                updatePopoverSize()
            }
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    func popoverWillShow(_ notification: Notification) {
        statusItem.button?.highlight(true)
        memoryService.setPopoverVisible(true, showTopApps: settings.showTopApps)
        systemHealth.refresh(includeChipTemperature: settings.showBatteryHealth)
    }

    func popoverDidClose(_ notification: Notification) {
        statusItem.button?.highlight(false)
        memoryService.setPopoverVisible(false, showTopApps: false)
    }

    private func markSizeDirtyAndUpdateIfNeeded() {
        needsSizeRefresh = true
        updatePopoverSize()
    }

    func updatePopoverSize() {
        guard let host = hostingController else { return }
        host.view.layoutSubtreeIfNeeded()
        let fitted = host.sizeThatFits(in: NSSize(width: Self.popoverWidth, height: 800))
        let target = NSSize(width: Self.popoverWidth, height: max(120, ceil(fitted.height)))
        if abs(popover.contentSize.height - target.height) > 0.5
            || abs(popover.contentSize.width - target.width) > 0.5 {
            popover.contentSize = target
        }
        needsSizeRefresh = false
    }

    /// Lightweight observation loop for status bar title/icon only (never forces popover relayout).
    private func startStatusObserving() {
        withObservationTracking {
            _ = self.memoryService.snapshot
            _ = self.settings.displayStyle
            _ = self.settings.pressureColorAlert
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.updateStatusButton()
                self.startStatusObserving()
            }
        }
    }

    /// Layout-only observation loop — recalculates popover height strictly when visible rows change.
    private func startLayoutObserving() {
        withObservationTracking {
            _ = self.memoryService.topApps.count
            _ = self.memoryService.lastFlush
            _ = self.settings.showQuickScanButton
            _ = self.settings.showTopApps
            _ = self.settings.showHealthBadges
            _ = self.settings.showBatteryHealth
            _ = self.updateService.availableUpdate
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.needsSizeRefresh = true
                if self.popover.isShown {
                    self.updatePopoverSize()
                }
                self.startLayoutObserving()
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

        let needsLiveStats = settings.displayStyle != .iconOnly
            || settings.pressureColorAlert
            || settings.highRamAlertEnabled
        memoryService.setNeedsLiveMenuBarStats(needsLiveStats)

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

    private static var cachedDotImages: [String: NSImage] = [:]

    /// Composite icon + vivid colored status dot cached by state so status ticks allocate 0 bytes.
    private static func makeIconWithDotImage(iconTint: NSColor?, pressure: MemoryPressureLevel) -> NSImage {
        let isDarkMenuBar = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let cacheKey = "\(pressure.rawValue)-\(iconTint != nil)-\(isDarkMenuBar)"
        if let existing = cachedDotImages[cacheKey] {
            return existing
        }

        let iconImg = BrimlessMenuBarIcon.image(for: iconTint)
        let dotColor: NSColor = {
            switch pressure {
            case .normal: return NSColor(calibratedRed: 0.24, green: 0.86, blue: 0.72, alpha: 1)
            case .warning: return .systemOrange
            case .critical: return .systemRed
            }
        }()
        let drawIconColor = iconTint ?? (isDarkMenuBar ? .white : .black)

        let size = NSSize(width: 28, height: 16)
        let combined = NSImage(size: size, flipped: false) { _ in
            // Draw tinted icon on the left using a clean graphics state (no deprecated lockFocus)
            NSGraphicsContext.saveGraphicsState()
            let iconRect = NSRect(x: 0, y: 0, width: 16, height: 16)
            iconImg.draw(in: iconRect)
            drawIconColor.setFill()
            iconRect.fill(using: .sourceAtop)
            NSGraphicsContext.restoreGraphicsState()

            // Draw vivid pressure dot on the right
            dotColor.setFill()
            NSBezierPath(ovalIn: NSRect(x: 20, y: 4.5, width: 7, height: 7)).fill()
            return true
        }
        combined.isTemplate = false
        cachedDotImages[cacheKey] = combined
        return combined
    }
}
