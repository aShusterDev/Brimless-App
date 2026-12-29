import AppKit
import SwiftUI
import UniformTypeIdentifiers

enum SidebarDestination: String, CaseIterable, Identifiable {
    case quickScan = "Quick Scan"
    case memory = "Memory"
    case applications = "Applications"
    case softwareUpdater = "Software Updater"
    case junk = "System Junk"
    case bigFiles = "Big Files"
    case startup = "Startup Items"
    case history = "History"
    case settings = "Settings"

    static var mainNavItems: [SidebarDestination] {
        [.quickScan, .memory, .applications, .softwareUpdater, .junk, .bigFiles, .startup, .history]
    }

    var id: String { rawValue }

    var localizedTitle: String {
        switch self {
        case .quickScan: return BrimStrings.localized("nav.quick_scan")
        case .memory: return BrimStrings.localized("nav.memory")
        case .applications: return BrimStrings.localized("nav.applications")
        case .softwareUpdater: return BrimStrings.localized("nav.software_updater")
        case .junk: return BrimStrings.localized("nav.system_junk")
        case .bigFiles: return BrimStrings.localized("nav.big_files")
        case .startup: return BrimStrings.localized("nav.startup_items")
        case .history: return BrimStrings.localized("nav.history")
        case .settings: return BrimStrings.localized("nav.settings")
        }
    }

    var icon: String {
        switch self {
        case .quickScan: return "sparkle.magnifyingglass"
        case .memory: return "memorychip"
        case .applications: return "square.grid.2x2"
        case .softwareUpdater: return "arrow.down.app"
        case .junk: return "sparkles"
        case .bigFiles: return "doc.text.magnifyingglass"
        case .startup: return "bolt.circle"
        case .history: return "clock.arrow.circlepath"
        case .settings: return "gearshape.fill"
        }
    }
}

/// Interactive hover-animated sidebar action pill (matches the tactile feel of the snowflake toggle).
private struct AnimatedSidebarActionPill: View {
    enum Accent {
        case neutral
        case mint
        case amber
    }

    let title: String
    let icon: String
    let trailingIcon: String
    let accent: Accent
    let isCollapsed: Bool
    let showDot: Bool
    var isSelected: Bool = false
    let helpText: String
    let action: () -> Void

    @ViewState private var isHovered = false
    @ViewState private var isPressed = false

    private var iconColor: Color {
        if isSelected { return BrimTheme.accentText }
        switch accent {
        case .neutral: return isHovered ? .primary : .secondary
        case .mint: return isHovered ? BrimTheme.ice : BrimTheme.accentText
        case .amber: return isHovered ? BrimTheme.amber : BrimTheme.amberText
        }
    }

    private var textColor: Color {
        if isSelected { return .primary }
        switch accent {
        case .neutral: return isHovered ? .primary : .secondary
        case .mint: return isHovered ? BrimTheme.mint : BrimTheme.accentText
        case .amber: return BrimTheme.amberText
        }
    }

    private var fillColor: Color {
        if isSelected { return BrimTheme.mint.opacity(0.18) }
        switch accent {
        case .neutral: return Color.primary.opacity(isHovered ? 0.10 : 0.055)
        case .mint: return BrimTheme.mint.opacity(isHovered ? 0.22 : 0.13)
        case .amber: return BrimTheme.amber.opacity(isHovered ? 0.24 : 0.16)
        }
    }

    private var borderColor: Color {
        if isSelected { return BrimTheme.mint.opacity(0.38) }
        switch accent {
        case .neutral: return Color.white.opacity(isHovered ? 0.22 : 0.10)
        case .mint: return BrimTheme.mint.opacity(isHovered ? 0.45 : 0.26)
        case .amber: return BrimTheme.amber.opacity(isHovered ? 0.50 : 0.32)
        }
    }

    private var glowColor: Color {
        switch accent {
        case .neutral: return Color.white
        case .mint: return BrimTheme.mint
        case .amber: return BrimTheme.amber
        }
    }

    private var trailingColor: Color {
        switch accent {
        case .mint: return BrimTheme.mint
        case .amber: return BrimTheme.amberText
        case .neutral: return isHovered ? .secondary : Color.secondary.opacity(0.6)
        }
    }

    private var iconRotation: Double {
        if isHovered && accent == .mint { return -10 }
        if isHovered && icon == "gearshape.fill" { return 30 }
        return 0
    }

    private var collapsedContent: some View {
        ZStack(alignment: .topTrailing) {
            Image(systemName: icon)
                .font(.system(size: 13.5, weight: accent == .neutral ? .medium : .semibold))
                .foregroundStyle(iconColor)
                .rotationEffect(.degrees(iconRotation))
                .scaleEffect(isHovered ? 1.10 : 1.0)
                .frame(width: 44, height: 32)

            if showDot {
                Circle()
                    .fill(BrimTheme.amber)
                    .frame(width: 6, height: 6)
                    .padding(.top, 5)
                    .padding(.trailing, 6)
            }
        }
    }

    private var expandedContent: some View {
        let isArrow = trailingIcon == "arrow.up.right"
        let isHeart = trailingIcon == "heart.fill"
        return HStack(spacing: 7) {
            if showDot {
                Circle()
                    .fill(BrimTheme.amber)
                    .frame(width: 7, height: 7)
                    .scaleEffect(isHovered ? 1.18 : 1.0)
            } else {
                Image(systemName: icon)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(iconColor)
                    .rotationEffect(.degrees(iconRotation))
                    .scaleEffect(isHovered ? 1.10 : 1.0)
            }

            Text(title)
                .font(.system(size: 11.5, weight: accent == .neutral ? .medium : .semibold))
                .foregroundStyle(textColor)

            Spacer()

            Image(systemName: trailingIcon)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(trailingColor)
                .flipsForRightToLeftLayoutDirection(isArrow)
                .scaleEffect(isHovered && isHeart ? 1.22 : 1.0)
                .offset(x: isHovered && isArrow ? 1.5 : 0, y: isHovered && isArrow ? -1.5 : 0)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 7)
    }

    var body: some View {
        let glowOpacity: Double = isHovered ? (accent == .neutral ? 0.08 : 0.22) : 0
        Button(action: action) {
            Group {
                if isCollapsed {
                    collapsedContent
                } else {
                    expandedContent
                }
            }
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(fillColor)
                    .shadow(color: glowColor.opacity(glowOpacity), radius: isHovered ? 8 : 0, y: 2)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(borderColor, lineWidth: 1)
            )
            .scaleEffect(isPressed ? 0.96 : (isHovered ? 1.02 : 1.0))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(helpText)
        .accessibilityLabel(title)
        .accessibilityHint(helpText)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .animation(BrimTheme.snappySpring, value: isHovered)
        .animation(BrimTheme.snappySpring, value: isPressed)
        .onHover { isHovered = $0 }
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in isPressed = true }
                .onEnded { _ in isPressed = false }
        )
    }
}

/// Compact hover-morph hardware telemetry pill (Battery Charge/Maximum Capacity & System Temperature)
/// tucked directly into the bottom-left system info block.
private struct HardwareTelemetryMorphPill: View {
    let restIcon: String
    let hoverIcon: String
    let restLabel: String
    let hoverLabel: String
    let restAlert: Bool
    let hoverAlert: Bool
    let helpText: String

    @ViewState private var isHovered = false

    private var activeAlert: Bool {
        isHovered ? hoverAlert : restAlert
    }

    private var accentColor: Color {
        activeAlert ? Color.orange : BrimTheme.accentText
    }

    private var glowColor: Color {
        activeAlert ? Color.orange : BrimTheme.mint
    }

    var body: some View {
        HStack(spacing: 4.5) {
            ZStack {
                Image(systemName: restIcon)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(restAlert ? Color.orange : BrimTheme.accentText)
                    .opacity(isHovered ? 0 : 1)
                    .scaleEffect(isHovered ? 0.85 : 1.0)

                Image(systemName: hoverIcon)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(hoverAlert ? Color.orange : BrimTheme.mint)
                    .opacity(isHovered ? 1 : 0)
                    .scaleEffect(isHovered ? 1.08 : 0.85)
            }

            ZStack(alignment: .center) {
                Text(restLabel)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(restAlert ? Color.orange : .primary.opacity(0.90))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                    .opacity(isHovered ? 0 : 1)
                    .offset(y: isHovered ? -4 : 0)
                    .scaleEffect(isHovered ? 0.94 : 1.0)

                Text(hoverLabel)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(hoverAlert ? Color.orange : BrimTheme.mint)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .opacity(isHovered ? 1 : 0)
                    .offset(y: isHovered ? 0 : 4)
                    .scaleEffect(isHovered ? 1.0 : 0.94)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 7)
        .padding(.vertical, 5)
        .background(
            Capsule(style: .continuous)
                .fill(
                    activeAlert
                        ? Color.orange.opacity(isHovered ? 0.22 : 0.12)
                        : (isHovered ? glowColor.opacity(0.15) : Color.primary.opacity(0.055))
                )
                .shadow(
                    color: activeAlert
                        ? Color.orange.opacity(isHovered ? 0.28 : 0.16)
                        : glowColor.opacity(isHovered ? 0.18 : 0),
                    radius: activeAlert ? (isHovered ? 7 : 5) : (isHovered ? 6 : 0),
                    y: 1.5
                )
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(
                    activeAlert
                        ? Color.orange.opacity(isHovered ? 0.52 : 0.36)
                        : (isHovered ? glowColor.opacity(0.42) : Color.white.opacity(0.095)),
                    lineWidth: 1
                )
        )
        .offset(y: isHovered ? -0.5 : 0)
        .contentShape(Capsule())
        .help(helpText)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(helpText)
        .animation(BrimTheme.snappySpring, value: isHovered)
        .onHover { isHovered = $0 }
    }
}

/// Compact hoverable icon badge for the collapsed sidebar footer.
private struct CollapsedHardwareIconBadge: View {
    let icon: String
    let isAlert: Bool
    let width: CGFloat
    let helpText: String

    @ViewState private var isHovered = false

    private var glowColor: Color {
        isAlert ? Color.orange : BrimTheme.mint
    }

    var body: some View {
        Image(systemName: icon)
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(isAlert ? Color.orange : (isHovered ? BrimTheme.mint : BrimTheme.accentText))
            .scaleEffect(isHovered ? 1.10 : 1.0)
            .frame(width: width, height: 22)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(
                        isAlert
                            ? Color.orange.opacity(isHovered ? 0.24 : 0.13)
                            : (isHovered ? glowColor.opacity(0.18) : Color.primary.opacity(0.055))
                    )
                    .shadow(
                        color: isAlert ? Color.orange.opacity(isHovered ? 0.28 : 0.16) : .clear,
                        radius: isAlert ? 5 : 0,
                        y: 1
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(
                        isAlert
                            ? Color.orange.opacity(isHovered ? 0.55 : 0.38)
                            : (isHovered ? glowColor.opacity(0.45) : Color.white.opacity(0.10)),
                        lineWidth: 1
                    )
            )
            .contentShape(Rectangle())
            .help(helpText)
            .animation(BrimTheme.snappySpring, value: isHovered)
            .onHover { isHovered = $0 }
    }
}

struct ContentView: View {
    let appSettings: AppSettingsService
    let quickScanService: QuickScanService
    let memoryService: MemoryService
    let systemHealth: SystemHealthService
    let startupService: StartupItemsService
    let appScanner: AppScannerService
    let softwareUpdater: SoftwareUpdaterService
    let junkCleaner: JunkCleanerService
    let bigFilesService: BigFilesService
    let historyService: CleanupHistoryService
    @Bindable var updateService: UpdateService
    let actionHUD: ActionHUDService

    @Environment(\.openWindow) private var openWindow
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ViewState private var selection: SidebarDestination = .quickScan
    @ViewState private var previousSelection: SidebarDestination = .quickScan
    @ViewState private var hoveredNav: SidebarDestination?
    @ViewState private var userCollapsedSidebar: Bool = false
    @ViewState private var isWindowTooNarrow: Bool = false
    @ViewState private var isDropTargeted: Bool = false
    @Namespace private var sidebarNamespace

    private let minWidthForExpandedSidebar: CGFloat = 680

    private var isCollapsed: Bool {
        isWindowTooNarrow || userCollapsedSidebar
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                // Single continuous behind-window frosted glass layer across the whole window.
                // Using .hudWindow avoids aggressive light/dark desktop-tinting flicker when
                // dragging Brimless over bright white or dark windows.
                VisualEffectBackdrop(material: .hudWindow, blendingMode: .behindWindow)
                    .ignoresSafeArea()

                HStack(spacing: 0) {
                    sidebar
                        .frame(width: isCollapsed ? 74 : 234)
                        .overlay(alignment: .trailing) {
                            Rectangle()
                                .fill(Color.white.opacity(0.09))
                                .frame(width: 1)
                                .ignoresSafeArea()
                        }

                    ZStack {
                        detailView
                            .id(selection)
                            .transition(.asymmetric(
                                insertion: .opacity.combined(with: .offset(y: 6)),
                                removal: .opacity
                            ))
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .animation(reduceMotion ? nil : BrimTheme.smoothSpring, value: selection)
                }

                ActionHUDOverlayView(hud: actionHUD)

                if isDropTargeted {
                    appDropOverlay
                        .transition(.opacity.combined(with: .scale(scale: 0.98)))
                }
            }
            .animation(BrimTheme.snappySpring, value: isDropTargeted)
            .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
                handleDroppedFileProviders(providers)
            }
            .background(MainWindowGlassConfigurator())
            .onChange(of: geo.size.width) { _, newWidth in
                let narrow = newWidth < minWidthForExpandedSidebar
                if narrow != isWindowTooNarrow {
                    withAnimation(BrimTheme.sidebarSpring) {
                        isWindowTooNarrow = narrow
                        if narrow {
                            // Stay in minimized mode when widened again until the user toggles it open
                            userCollapsedSidebar = true
                        }
                    }
                }
            }
            .onAppear {
                let narrow = geo.size.width < minWidthForExpandedSidebar
                isWindowTooNarrow = narrow
                if narrow {
                    userCollapsedSidebar = true
                }
                memoryService.setMemoryTabVisible(selection == .memory)
                if let pendingURL = AppDelegate.pendingDroppedAppURL {
                    AppDelegate.pendingDroppedAppURL = nil
                    inspectDroppedAppURL(pendingURL)
                }
            }
            .onChange(of: selection) { oldValue, newSelection in
                if oldValue != .settings && newSelection == .settings {
                    previousSelection = oldValue
                } else if newSelection != .settings {
                    previousSelection = newSelection
                }
                memoryService.setMemoryTabVisible(newSelection == .memory)
            }
        }
        .frame(minWidth: 500, minHeight: 440)
        .onReceive(NotificationCenter.default.publisher(for: .toggleBrimlessSidebar)) { _ in
            guard !isWindowTooNarrow else { return }
            withAnimation(BrimTheme.sidebarSpring) {
                userCollapsedSidebar.toggle()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .brimlessNavigate)) { note in
            guard let raw = note.userInfo?["destination"] as? String,
                  let dest = SidebarDestination(rawValue: raw) else { return }
            withAnimation(BrimTheme.smoothSpring) {
                selection = dest
            }
            if dest == .quickScan, (note.userInfo?["autoStartScan"] as? Bool) == true {
                Task {
                    await quickScanService.runScan(
                        memoryService: memoryService,
                        appScanner: appScanner,
                        softwareUpdater: softwareUpdater,
                        junkCleaner: junkCleaner
                    )
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .brimlessInspectDroppedApp)) { note in
            guard let url = note.userInfo?["url"] as? URL else { return }
            AppDelegate.pendingDroppedAppURL = nil
            inspectDroppedAppURL(url)
        }
    }

    private var appDropOverlay: some View {
        ZStack {
            Color.black.opacity(0.45)
                .ignoresSafeArea()

            VStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(BrimTheme.mint.opacity(0.18))
                        .frame(width: 58, height: 58)
                    Image(systemName: "square.and.arrow.down.on.square")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(BrimTheme.mintGradient)
                }

                Text(BrimStrings.localized("apps.drop_title"))
                    .font(.system(size: 16.5, weight: .semibold))
                    .tracking(-0.2)

                Text(BrimStrings.localized("apps.drop_subtitle"))
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 300)
            }
            .padding(.horizontal, 34)
            .padding(.vertical, 28)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(.regularMaterial)
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .strokeBorder(
                                BrimTheme.mint.opacity(0.65),
                                style: StrokeStyle(lineWidth: 1.5, dash: [7, 5])
                            )
                    )
                    .shadow(color: BrimTheme.mint.opacity(0.22), radius: 24, y: 8)
            )
        }
        .allowsHitTesting(false)
    }

    private func handleDroppedFileProviders(_ providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }) else {
            return false
        }
        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
            let resolvedURL: URL?
            if let data = item as? Data {
                resolvedURL = URL(dataRepresentation: data, relativeTo: nil)
            } else if let url = item as? URL {
                resolvedURL = url
            } else if let nsurl = item as? NSURL {
                resolvedURL = nsurl as URL
            } else {
                resolvedURL = nil
            }
            guard let fileURL = resolvedURL, fileURL.isFileURL else { return }
            Task { @MainActor in
                inspectDroppedAppURL(fileURL)
            }
        }
        return true
    }

    private func toggleSettingsView() {
        withAnimation(reduceMotion ? nil : BrimTheme.smoothSpring) {
            if selection == .settings {
                selection = previousSelection == .settings ? .quickScan : previousSelection
            } else {
                previousSelection = selection
                selection = .settings
            }
        }
    }

    private func inspectDroppedAppURL(_ url: URL) {
        withAnimation(BrimTheme.smoothSpring) {
            selection = .applications
        }
        appScanner.inspectDroppedApp(at: url)
    }

    private var sidebar: some View {
        VStack(alignment: isCollapsed ? .center : .leading, spacing: 0) {
            // Top Brand Header + Collapse Toggle (spaced cleanly below traffic lights; version lives in Settings)
            if isCollapsed {
                VStack(spacing: 12) {
                    BrimlessLogoView(size: 30, showHolidayHat: true)
                        .shadow(color: BrimTheme.mint.opacity(0.28), radius: 8, y: 2)

                    sidebarToggleButton
                }
                .id("sidebar-header-collapsed")
                .transition(.opacity)
                .padding(.top, 38)
                .padding(.bottom, 16)
            } else {
                HStack(spacing: 10) {
                    BrimlessLogoView(size: 30, showHolidayHat: true)
                        .shadow(color: BrimTheme.mint.opacity(0.28), radius: 8, y: 2)

                    Text("Brimless")
                        .font(.system(size: 16, weight: .semibold))
                        .tracking(-0.3)

                    Spacer(minLength: 4)

                    sidebarToggleButton
                }
                .id("sidebar-header-expanded")
                .transition(.opacity)
                .padding(.horizontal, 15)
                .padding(.top, 38)
                .padding(.bottom, 18)
            }

            // Navigation items
            VStack(spacing: 4) {
                ForEach(SidebarDestination.mainNavItems) { item in
                    sidebarItem(item)
                }
            }
            .padding(.horizontal, isCollapsed ? 8 : 10)

            Spacer(minLength: 10)

            // Bottom Action Pills Stack (Update + Submit Feedback + Buy Me a Coffee + Settings)
            VStack(spacing: 5.5) {
                if let update = updateService.availableUpdate {
                    AnimatedSidebarActionPill(
                        title: "Update v\(update.version)",
                        icon: "arrow.down.circle.fill",
                        trailingIcon: "arrow.up.right",
                        accent: .amber,
                        isCollapsed: isCollapsed,
                        showDot: true,
                        helpText: "Update Brimless to v\(update.version)"
                    ) {
                        openWindow(id: "updates")
                        NSApp.activate(ignoringOtherApps: true)
                    }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                } else if let updatedVer = updateService.justUpdatedVersion {
                    Group {
                        if isCollapsed {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.system(size: 14.5, weight: .semibold))
                                .foregroundStyle(BrimTheme.mint)
                                .frame(width: 44, height: 34)
                        } else {
                            HStack(spacing: 7) {
                                Image(systemName: "checkmark.seal.fill")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(BrimTheme.mint)
                                Text("Up to date · v\(updatedVer)")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(BrimTheme.accentText)
                                Spacer()
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7.5)
                        }
                    }
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(BrimTheme.mint.opacity(0.15))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(BrimTheme.mint.opacity(0.32), lineWidth: 1)
                    )
                    .help("Brimless v\(updatedVer) is up to date")
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                AnimatedSidebarActionPill(
                    title: BrimStrings.localized("sidebar.buy_coffee"),
                    icon: "cup.and.saucer.fill",
                    trailingIcon: "heart.fill",
                    accent: .mint,
                    isCollapsed: isCollapsed,
                    showDot: false,
                    helpText: BrimStrings.localized("sidebar.buy_coffee")
                ) {
                    NSWorkspace.shared.open(UpdateService.buyMeACoffeeURL)
                }
            }
            .padding(.horizontal, isCollapsed ? 8 : 12)
            .padding(.bottom, 12)

            if !isCollapsed {
                HairlineDivider()
                    .padding(.horizontal, 14)
                    .padding(.bottom, 11)

                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .center, spacing: 8) {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(BrimTheme.mint)
                                    .frame(width: 6, height: 6)
                                Text(chipAndCyclesText)
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.82)
                            }
                            Text(formattedTotalMemoryLine)
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(.tertiary)
                                .monospacedDigit()
                            Text(SystemInfo.macOSVersionString)
                                .font(.system(size: 10))
                                .foregroundStyle(.quaternary)
                                .monospacedDigit()
                        }

                        Spacer(minLength: 4)

                        AnimatedSettingsIconButton(isActive: selection == .settings) {
                            toggleSettingsView()
                        }
                    }

                    sidebarHardwareTelemetryRow
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 14)
                .transition(.opacity)
            } else {
                VStack(spacing: 6) {
                    collapsedHardwareTelemetryRow

                    AnimatedSettingsIconButton(isActive: selection == .settings, compactWidth: 44) {
                        toggleSettingsView()
                    }
                }
                .padding(.bottom, 12)
            }
        }
        .background(
            ZStack {
                Color(nsColor: .windowBackgroundColor)
                    .opacity(0.28)
                    .ignoresSafeArea()
                LinearGradient(
                    colors: [BrimTheme.mint.opacity(0.055), Color.clear, BrimTheme.cyan.opacity(0.045)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()
                .allowsHitTesting(false)
            }
        )
        .animation(BrimTheme.smoothSpring, value: updateService.availableUpdate)
        .animation(BrimTheme.smoothSpring, value: updateService.justUpdatedVersion)
        .animation(BrimTheme.sidebarSpring, value: isCollapsed)
    }

    private var chipAndCyclesText: String {
        let hw = systemHealth.snapshot
        if hw.hasBattery, let cycles = hw.cycleCount {
            return "\(SystemInfo.chipName) · \(cycles) cycles"
        }
        return SystemInfo.chipName
    }

    private var formattedTotalMemoryLine: String {
        let total = memoryService.snapshot.totalBytes
        let gbDouble = Double(total) / 1_073_741_824.0
        let amount: String
        if gbDouble >= 1.0 {
            let rounded = gbDouble.rounded()
            if abs(gbDouble - rounded) < 0.05 {
                amount = "\(Int(rounded)) GB"
            } else {
                amount = String(format: "%.1f GB", gbDouble)
            }
        } else {
            amount = ByteFormat.memoryString(total)
        }
        return "\(amount) \(SystemInfo.isAppleSilicon ? "Unified Memory" : "Memory")"
    }

    private var batteryHoverLabel: String {
        let hw = systemHealth.snapshot
        if let health = hw.healthPercent {
            return "\(health)% Max"
        }
        return hw.conditionLabel
    }

    private var batteryHelpText: String {
        let hw = systemHealth.snapshot
        var parts: [String] = ["Battery: \(hw.batteryReadoutLabel)"]
        if let health = hw.healthPercent {
            parts.append("Maximum Capacity: \(health)% (\(hw.conditionLabel))")
        }
        if let watts = hw.adapterWatts, watts > 0, hw.isPluggedIn && !hw.isCharging {
            parts.append("\(watts)W adapter")
        }
        return parts.joined(separator: " · ")
    }

    private var thermalHoverLabel: String {
        let hw = systemHealth.snapshot
        if let temp = hw.temperatureC {
            return appSettings.temperatureUnit.formatted(celsius: temp)
        }
        return hw.thermal.rawValue
    }

    private var thermalHelpText: String {
        let hw = systemHealth.snapshot
        if let temp = hw.temperatureC {
            let formatted = appSettings.temperatureUnit.formatted(celsius: temp)
            return "\(SystemInfo.chipName) Temperature: \(formatted) · Thermal State: \(hw.thermal.rawValue)"
        }
        return "Thermal State: \(hw.thermal.rawValue)"
    }

    private var sidebarHardwareTelemetryRow: some View {
        let hw = systemHealth.snapshot
        let thermalIcon = hw.isThermalAlert ? "flame.fill" : "thermometer.medium"
        return HStack(spacing: 5) {
            if hw.hasBattery {
                HardwareTelemetryMorphPill(
                    restIcon: hw.batteryIconName,
                    hoverIcon: hw.batteryHealthIconName,
                    restLabel: hw.batteryReadoutLabel,
                    hoverLabel: batteryHoverLabel,
                    restAlert: hw.isBatteryLow,
                    hoverAlert: !hw.isCharging && !hw.isPluggedIn && hw.isBatteryDegraded,
                    helpText: batteryHelpText
                )
            }

            HardwareTelemetryMorphPill(
                restIcon: thermalIcon,
                hoverIcon: thermalIcon,
                restLabel: hw.thermal.rawValue,
                hoverLabel: thermalHoverLabel,
                restAlert: hw.isThermalAlert,
                hoverAlert: hw.isThermalAlert,
                helpText: thermalHelpText
            )
        }
    }

    private var collapsedHardwareTelemetryRow: some View {
        let hw = systemHealth.snapshot
        return HStack(spacing: 4) {
            if hw.hasBattery {
                CollapsedHardwareIconBadge(
                    icon: hw.batteryIconName,
                    isAlert: hw.isBatteryLow,
                    width: 20,
                    helpText: batteryHelpText
                )
            }

            CollapsedHardwareIconBadge(
                icon: hw.isThermalAlert ? "flame.fill" : "thermometer.medium",
                isAlert: hw.isThermalAlert,
                width: hw.hasBattery ? 20 : 44,
                helpText: thermalHelpText
            )
        }
    }

    private var sidebarToggleButton: some View {
        Button {
            guard !isWindowTooNarrow else { return }
            withAnimation(BrimTheme.sidebarSpring) {
                userCollapsedSidebar.toggle()
            }
        } label: {
            Image(systemName: isCollapsed ? "sidebar.squares.right" : "sidebar.left")
                .font(.system(size: 12.5, weight: .medium))
                .flipsForRightToLeftLayoutDirection(true)
                .frame(width: 26, height: 26)
        }
        .buttonStyle(BrimSubtleButtonStyle(cornerRadius: 7, hoverFillOpacity: 0.12, restingFillOpacity: 0.06, showHoverBorder: true))
        .disabled(isWindowTooNarrow)
        .opacity(isWindowTooNarrow ? 0.38 : 1.0)
        .help(
            isWindowTooNarrow
                ? "Widen window to expand sidebar"
                : (isCollapsed ? "\(BrimStrings.localized("sidebar.expand")) (⌥⌘S)" : "\(BrimStrings.localized("sidebar.collapse")) (⌥⌘S)")
        )
        .accessibilityLabel(isCollapsed ? BrimStrings.localized("sidebar.expand") : BrimStrings.localized("sidebar.collapse"))
        .accessibilityHint("Shows or hides sidebar navigation labels")
    }

    private func sidebarItem(_ item: SidebarDestination) -> some View {
        let isSelected = selection == item
        let isHovered = hoveredNav == item

        return Button {
            withAnimation(BrimTheme.smoothSpring) {
                selection = item
            }
        } label: {
            Group {
                if isCollapsed {
                    ZStack(alignment: .topTrailing) {
                        Image(systemName: item.icon)
                            .font(.system(size: 15.5, weight: isSelected ? .semibold : .regular))
                            .foregroundStyle(isSelected ? BrimTheme.accentText : .secondary)
                            .frame(width: 54, height: 40)

                        collapsedBadge(for: item, isSelected: isSelected)
                            .padding(.top, 6)
                            .padding(.trailing, 9)
                    }
                    .clipped()
                } else {
                    HStack(spacing: 10) {
                        Image(systemName: item.icon)
                            .font(.system(size: 13.5, weight: isSelected ? .semibold : .regular))
                            .foregroundStyle(isSelected ? BrimTheme.accentText : .secondary)
                            .frame(width: 18)

                        Text(item.localizedTitle)
                            .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? .primary : .secondary)
                            .lineLimit(1)

                        Spacer(minLength: 4)

                        badge(for: item, isSelected: isSelected)
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 8.5)
                }
            }
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [BrimTheme.mint.opacity(0.20), BrimTheme.teal.opacity(0.11)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(BrimTheme.mint.opacity(0.32), lineWidth: 1)
                        )
                        .matchedGeometryEffect(id: "sidebarSelection", in: sidebarNamespace)
                } else if isHovered {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.primary.opacity(0.06))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(item.rawValue)
        .accessibilityLabel(item.rawValue)
        .accessibilityHint("Opens the \(item.rawValue) section")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .onHover { hovering in
            withAnimation(BrimTheme.snappySpring) {
                hoveredNav = hovering ? item : (hoveredNav == item ? nil : hoveredNav)
            }
        }
    }

    @ViewBuilder
    private func collapsedBadge(for item: SidebarDestination, isSelected: Bool) -> some View {
        switch item {
        case .quickScan:
            if quickScanService.hasScanned {
                let attention = memoryService.snapshot.pressure != .normal
                    || junkCleaner.quickScanTotalBytes >= QuickScanService.elevatedCacheBytes
                    || !softwareUpdater.updates.isEmpty
                collapsedStatusDot(
                    color: memoryService.snapshot.pressure == .critical
                        ? Color.red
                        : (attention ? BrimTheme.amber : BrimTheme.mint)
                )
            }
        case .memory:
            let color: Color = {
                switch memoryService.snapshot.pressure {
                case .normal: return BrimTheme.mint
                case .warning: return BrimTheme.amber
                case .critical: return Color.red
                }
            }()
            collapsedStatusDot(color: color)
        case .applications:
            if appScanner.dropFeedbackMessage != nil {
                collapsedStatusDot(color: BrimTheme.amber)
            }
        case .softwareUpdater:
            if !softwareUpdater.updates.isEmpty {
                collapsedStatusDot(color: BrimTheme.amber, glow: true)
            } else if softwareUpdater.lastChecked != nil {
                collapsedStatusDot(color: BrimTheme.mint)
            }
        case .junk:
            if junkCleaner.totalFoundBytes > 0 {
                let elevated = junkCleaner.totalFoundBytes >= QuickScanService.elevatedCacheBytes
                collapsedStatusDot(color: elevated ? BrimTheme.amber : BrimTheme.mint)
            }
        case .bigFiles:
            if bigFilesService.totalFoundBytes > 0 {
                collapsedStatusDot(color: BrimTheme.mint)
            }
        case .startup:
            if startupService.orphanedCount > 0 {
                collapsedStatusDot(color: BrimTheme.amber)
            } else if startupService.enabledCount > 0 {
                collapsedStatusDot(color: BrimTheme.mint.opacity(0.75))
            }
        case .history:
            if !historyService.entries.isEmpty {
                collapsedStatusDot(color: BrimTheme.mint.opacity(0.75))
            }
        case .settings:
            EmptyView()
        }
    }

    private func collapsedStatusDot(color: Color, glow: Bool = false) -> some View {
        Circle()
            .fill(color)
            .frame(width: 6, height: 6)
            .shadow(color: glow ? color.opacity(0.55) : .clear, radius: glow ? 3 : 0)
    }

    @ViewBuilder
    private func badge(for item: SidebarDestination, isSelected: Bool) -> some View {
        switch item {
        case .quickScan:
            if quickScanService.isScanning {
                BrimActivityLoader(task: .scan, size: 12, lineWidth: 1.8)
            } else if quickScanService.hasScanned {
                let attention = memoryService.snapshot.pressure != .normal
                    || junkCleaner.quickScanTotalBytes >= QuickScanService.elevatedCacheBytes
                    || !softwareUpdater.updates.isEmpty
                Circle()
                    .fill(memoryService.snapshot.pressure == .critical ? Color.red : (attention ? BrimTheme.amber : BrimTheme.mint))
                    .frame(width: 7, height: 7)
            }
        case .memory:
            Text("\(memoryService.snapshot.usagePercent)%")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(isSelected ? BrimTheme.accentText : .secondary)
                .monospacedDigit()
                .contentTransition(.numericText())
        case .applications:
            if !appScanner.apps.isEmpty {
                Text("\(appScanner.apps.count)")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(isSelected ? BrimTheme.accentText : .secondary)
                    .monospacedDigit()
            }
        case .softwareUpdater:
            if !softwareUpdater.updates.isEmpty {
                Text("\(softwareUpdater.updates.count)")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(BrimTheme.amberText)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(BrimTheme.amber.opacity(0.22)))
                    .monospacedDigit()
            } else if softwareUpdater.lastChecked != nil {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(BrimTheme.mint)
            }
        case .junk:
            if junkCleaner.totalFoundBytes > 0 {
                Text(ByteFormat.string(junkCleaner.totalFoundBytes))
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(isSelected ? BrimTheme.accentText : .secondary)
                    .monospacedDigit()
            }
        case .bigFiles:
            if bigFilesService.totalFoundBytes > 0 {
                Text(ByteFormat.string(bigFilesService.totalFoundBytes))
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(isSelected ? BrimTheme.accentText : .secondary)
                    .monospacedDigit()
            }
        case .startup:
            if startupService.orphanedCount > 0 {
                Text("\(startupService.enabledCount)")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(BrimTheme.amberText)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(BrimTheme.amber.opacity(0.22)))
                    .monospacedDigit()
            } else if startupService.enabledCount > 0 {
                Text("\(startupService.enabledCount)")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(isSelected ? BrimTheme.accentText : .secondary)
                    .monospacedDigit()
            }
        case .history:
            if !historyService.entries.isEmpty {
                Text("\(historyService.entries.count)")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(isSelected ? BrimTheme.accentText : .secondary)
                    .monospacedDigit()
            }
        case .settings:
            EmptyView()
        }
    }

    @ViewBuilder
    private var detailView: some View {
        switch selection {
        case .quickScan:
            QuickScanView(
                appSettings: appSettings,
                quickScan: quickScanService,
                memoryService: memoryService,
                systemHealth: systemHealth,
                appScanner: appScanner,
                softwareUpdater: softwareUpdater,
                junkCleaner: junkCleaner,
                actionHUD: actionHUD
            ) { destination, appToInspect in
                withAnimation(BrimTheme.smoothSpring) {
                    selection = destination
                    if let appToInspect {
                        appScanner.selectApp(appToInspect)
                    }
                }
            }
        case .memory:
            MemoryView(memoryService: memoryService, actionHUD: actionHUD)
        case .applications:
            ApplicationsView(scanner: appScanner, actionHUD: actionHUD)
        case .softwareUpdater:
            SoftwareUpdaterView(updater: softwareUpdater, appScanner: appScanner, actionHUD: actionHUD)
        case .junk:
            JunkCleanerView(cleaner: junkCleaner, actionHUD: actionHUD)
        case .bigFiles:
            BigFilesView(service: bigFilesService, actionHUD: actionHUD)
        case .startup:
            StartupView(startupService: startupService, actionHUD: actionHUD)
        case .history:
            CleanupHistoryView(history: historyService, actionHUD: actionHUD)
        case .settings:
            SettingsView(
                settings: appSettings,
                updateService: updateService,
                memoryService: memoryService,
                systemHealth: systemHealth,
                historyService: historyService
            )
        }
    }
}

extension Notification.Name {
    static let toggleBrimlessSidebar = Notification.Name("com.brimless.toggleSidebar")
    static let brimlessNavigate = Notification.Name("com.brimless.navigate")
    static let brimlessInspectDroppedApp = Notification.Name("com.brimless.inspectDroppedApp")
}
