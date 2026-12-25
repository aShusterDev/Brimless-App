import AppKit
import SwiftUI

enum SidebarDestination: String, CaseIterable, Identifiable {
    case memory = "Memory"
    case applications = "Applications"
    case softwareUpdater = "Software Updater"
    case junk = "System Junk"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .memory: return "memorychip"
        case .applications: return "square.grid.2x2"
        case .softwareUpdater: return "arrow.down.app"
        case .junk: return "sparkles"
        }
    }
}

struct ContentView: View {
    let memoryService: MemoryService
    let appScanner: AppScannerService
    let softwareUpdater: SoftwareUpdaterService
    let junkCleaner: JunkCleanerService
    @Bindable var updateService: UpdateService

    @Environment(\.openWindow) private var openWindow

    @ViewState private var selection: SidebarDestination = .memory
    @ViewState private var hoveredNav: SidebarDestination?
    @ViewState private var userCollapsedSidebar: Bool = false
    @ViewState private var isAutoCompact: Bool = false
    @Namespace private var sidebarNamespace

    private var isCollapsed: Bool {
        userCollapsedSidebar || isAutoCompact
    }

    var body: some View {
        GeometryReader { geo in
            HStack(spacing: 0) {
                sidebar
                    .frame(width: isCollapsed ? 68 : 234)

                Rectangle()
                    .fill(Color.white.opacity(0.09))
                    .frame(width: 1)

                ZStack {
                    detailView
                        .id(selection)
                        .transition(.asymmetric(
                            insertion: .opacity.combined(with: .offset(y: 6)),
                            removal: .opacity
                        ))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .animation(BrimTheme.smoothSpring, value: selection)
            }
            .background(MainWindowGlassConfigurator())
            .onChange(of: geo.size.width) { _, newWidth in
                let shouldCompact = newWidth < 650
                if shouldCompact != isAutoCompact {
                    withAnimation(BrimTheme.smoothSpring) {
                        isAutoCompact = shouldCompact
                    }
                }
            }
            .onAppear {
                isAutoCompact = geo.size.width < 650
            }
        }
        .frame(minWidth: 500, minHeight: 440)
        .onReceive(NotificationCenter.default.publisher(for: .toggleBrimlessSidebar)) { _ in
            withAnimation(BrimTheme.smoothSpring) {
                if isAutoCompact {
                    isAutoCompact = false
                    userCollapsedSidebar = false
                } else {
                    userCollapsedSidebar.toggle()
                }
            }
        }
    }

    private var sidebar: some View {
        VStack(alignment: isCollapsed ? .center : .leading, spacing: 0) {
            // Top Brand Header + Collapse Toggle (spaced cleanly below traffic lights)
            if isCollapsed {
                VStack(spacing: 10) {
                    BrimlessLogoView(size: 30)
                        .shadow(color: BrimTheme.mint.opacity(0.28), radius: 8, y: 2)

                    sidebarToggleButton
                }
                .padding(.top, 36)
                .padding(.bottom, 18)
            } else {
                HStack(spacing: 10) {
                    BrimlessLogoView(size: 30)
                        .shadow(color: BrimTheme.mint.opacity(0.28), radius: 8, y: 2)

                    VStack(alignment: .leading, spacing: 1) {
                        Text("Brimless")
                            .font(.system(size: 15.5, weight: .semibold))
                            .tracking(-0.3)
                        Text("v\(updateService.currentVersion)")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(BrimTheme.accentText.opacity(0.9))
                            .monospacedDigit()
                    }

                    Spacer(minLength: 4)

                    sidebarToggleButton
                }
                .padding(.horizontal, 15)
                .padding(.top, 36)
                .padding(.bottom, 20)
            }

            // Navigation items
            VStack(spacing: 5) {
                ForEach(SidebarDestination.allCases) { item in
                    sidebarItem(item)
                }
            }
            .padding(.horizontal, isCollapsed ? 10 : 10)

            Spacer(minLength: 12)

            // Bottom Action Pills Stack (Update + Submit Feedback + Buy Me a Coffee)
            VStack(spacing: 6) {
                if let update = updateService.availableUpdate {
                    Button {
                        openWindow(id: "updates")
                        NSApp.activate(ignoringOtherApps: true)
                    } label: {
                        if isCollapsed {
                            ZStack(alignment: .topTrailing) {
                                Image(systemName: "arrow.down.circle.fill")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(BrimTheme.amber)
                                    .frame(width: 38, height: 32)
                                Circle()
                                    .fill(BrimTheme.amber)
                                    .frame(width: 6, height: 6)
                                    .offset(x: -5, y: 5)
                            }
                            .background(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(BrimTheme.amber.opacity(0.16))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .strokeBorder(BrimTheme.amber.opacity(0.32), lineWidth: 1)
                            )
                        } else {
                            HStack(spacing: 7) {
                                Circle()
                                    .fill(BrimTheme.amber)
                                    .frame(width: 7, height: 7)
                                Text("Update v\(update.version)")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(BrimTheme.amberText)
                                Spacer()
                                Image(systemName: "arrow.up.right")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(BrimTheme.amberText)
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7.5)
                            .background(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(BrimTheme.amber.opacity(0.16))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .strokeBorder(BrimTheme.amber.opacity(0.32), lineWidth: 1)
                            )
                        }
                    }
                    .buttonStyle(.plain)
                    .help("Update Brimless to v\(update.version)")
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                // Submit Feedback pill
                Button {
                    NSWorkspace.shared.open(UpdateService.feedbackURL)
                } label: {
                    if isCollapsed {
                        Image(systemName: "bubble.left.and.text.bubble.right")
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(.secondary)
                            .frame(width: 38, height: 32)
                            .background(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(Color.primary.opacity(0.055))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
                            )
                    } else {
                        HStack(spacing: 7) {
                            Image(systemName: "bubble.left.and.text.bubble.right")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.secondary)
                            Text("Submit Feedback")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(Color.primary.opacity(0.055))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
                        )
                    }
                }
                .buttonStyle(.plain)
                .help("Submit Feedback")

                // Buy Me a Coffee pill
                Button {
                    NSWorkspace.shared.open(UpdateService.buyMeACoffeeURL)
                } label: {
                    if isCollapsed {
                        Image(systemName: "cup.and.saucer.fill")
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(BrimTheme.accentText)
                            .frame(width: 38, height: 32)
                            .background(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(BrimTheme.mint.opacity(0.13))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .strokeBorder(BrimTheme.mint.opacity(0.26), lineWidth: 1)
                            )
                    } else {
                        HStack(spacing: 7) {
                            Image(systemName: "cup.and.saucer.fill")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(BrimTheme.accentText)
                            Text("Buy Me a Coffee")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(BrimTheme.accentText)
                            Spacer()
                            Image(systemName: "heart.fill")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(BrimTheme.mint)
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(BrimTheme.mint.opacity(0.13))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .strokeBorder(BrimTheme.mint.opacity(0.26), lineWidth: 1)
                        )
                    }
                }
                .buttonStyle(.plain)
                .help("Buy Me a Coffee")
            }
            .padding(.horizontal, isCollapsed ? 10 : 12)
            .padding(.bottom, 12)

            if !isCollapsed {
                HairlineDivider()
                    .padding(.horizontal, 14)
                    .padding(.bottom, 11)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(BrimTheme.mint)
                            .frame(width: 6, height: 6)
                        Text(SystemInfo.chipName)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Text("\(ByteFormat.memoryString(memoryService.snapshot.totalBytes)) \(SystemInfo.isAppleSilicon ? "Unified Memory" : "Memory")")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.tertiary)
                        .monospacedDigit()
                    Text(SystemInfo.macOSVersionString)
                        .font(.system(size: 10))
                        .foregroundStyle(.quaternary)
                        .monospacedDigit()
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 15)
                .transition(.opacity)
            } else {
                Spacer().frame(height: 6)
            }
        }
        .background(
            ZStack {
                VisualEffectBackdrop(material: .sidebar, blendingMode: .behindWindow)
                    .ignoresSafeArea()
                LinearGradient(
                    colors: [BrimTheme.mint.opacity(0.05), Color.clear, BrimTheme.cyan.opacity(0.04)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .allowsHitTesting(false)
            }
        )
        .animation(BrimTheme.smoothSpring, value: updateService.availableUpdate)
        .animation(BrimTheme.smoothSpring, value: isCollapsed)
    }

    private var sidebarToggleButton: some View {
        Button {
            withAnimation(BrimTheme.smoothSpring) {
                if isAutoCompact && !userCollapsedSidebar {
                    isAutoCompact = false
                } else {
                    userCollapsedSidebar.toggle()
                }
            }
        } label: {
            Image(systemName: isCollapsed ? "sidebar.squares.right" : "sidebar.left")
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 26, height: 26)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color.primary.opacity(0.06))
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(isCollapsed ? "Expand Sidebar (⌥⌘S)" : "Collapse Sidebar (⌥⌘S)")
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
                            .frame(width: 44, height: 38)

                        if item == .softwareUpdater && !softwareUpdater.updates.isEmpty {
                            Circle()
                                .fill(BrimTheme.amber)
                                .frame(width: 7, height: 7)
                                .offset(x: -7, y: 7)
                        }
                    }
                } else {
                    HStack(spacing: 10) {
                        Image(systemName: item.icon)
                            .font(.system(size: 13.5, weight: isSelected ? .semibold : .regular))
                            .foregroundStyle(isSelected ? BrimTheme.accentText : .secondary)
                            .frame(width: 18)

                        Text(item.rawValue)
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
        .onHover { hovering in
            withAnimation(BrimTheme.snappySpring) {
                hoveredNav = hovering ? item : (hoveredNav == item ? nil : hoveredNav)
            }
        }
    }

    @ViewBuilder
    private func badge(for item: SidebarDestination, isSelected: Bool) -> some View {
        switch item {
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
            }
        case .junk:
            if junkCleaner.totalSelectedBytes > 0 {
                Text(ByteFormat.string(junkCleaner.totalSelectedBytes))
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(isSelected ? BrimTheme.accentText : .secondary)
                    .monospacedDigit()
            }
        }
    }

    @ViewBuilder
    private var detailView: some View {
        switch selection {
        case .memory:
            MemoryView(memoryService: memoryService)
        case .applications:
            ApplicationsView(scanner: appScanner)
        case .softwareUpdater:
            SoftwareUpdaterView(updater: softwareUpdater, appScanner: appScanner)
        case .junk:
            JunkCleanerView(cleaner: junkCleaner)
        }
    }
}

extension Notification.Name {
    static let toggleBrimlessSidebar = Notification.Name("com.brimless.toggleSidebar")
}
