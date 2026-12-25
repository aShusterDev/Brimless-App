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
    @Namespace private var sidebarNamespace

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .frame(width: 222)

            Rectangle()
                .fill(Color.primary.opacity(0.08))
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
        .frame(minWidth: 860, minHeight: 560)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Real Brimless open-brim logo + wordmark (spaced below traffic lights)
            HStack(spacing: 10) {
                BrimlessLogoView(size: 30)
                    .shadow(color: BrimTheme.mint.opacity(0.22), radius: 6, y: 2)

                VStack(alignment: .leading, spacing: 1) {
                    Text("Brimless")
                        .font(.system(size: 15.5, weight: .semibold))
                        .tracking(-0.3)
                    Text("v\(updateService.currentVersion)")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(BrimTheme.accentText.opacity(0.85))
                        .monospacedDigit()
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 36)
            .padding(.bottom, 22)

            VStack(spacing: 4) {
                ForEach(SidebarDestination.allCases) { item in
                    sidebarItem(item)
                }
            }
            .padding(.horizontal, 10)

            Spacer()

            // Action pills stack above the hardware info:
            // 1. Dynamic yellow Update pill (when a newer Brimless release exists)
            // 2. Always-visible Submit Feedback & Buy Me a Coffee pills
            VStack(spacing: 6) {
                if let update = updateService.availableUpdate {
                    Button {
                        openWindow(id: "updates")
                        NSApp.activate(ignoringOtherApps: true)
                    } label: {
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
                                .fill(BrimTheme.amber.opacity(0.15))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .strokeBorder(BrimTheme.amber.opacity(0.32), lineWidth: 1)
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                Button {
                    NSWorkspace.shared.open(UpdateService.feedbackURL)
                } label: {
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
                            .fill(Color.primary.opacity(0.045))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Button {
                    NSWorkspace.shared.open(UpdateService.buyMeACoffeeURL)
                } label: {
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
                            .fill(BrimTheme.mint.opacity(0.11))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(BrimTheme.mint.opacity(0.22), lineWidth: 1)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 12)

            HairlineDivider()
                .padding(.horizontal, 14)
                .padding(.bottom, 12)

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
            .padding(.bottom, 16)
        }
        .background(.ultraThinMaterial)
        .animation(BrimTheme.smoothSpring, value: updateService.availableUpdate)
    }

    private func sidebarItem(_ item: SidebarDestination) -> some View {
        let isSelected = selection == item
        let isHovered = hoveredNav == item

        return Button {
            withAnimation(BrimTheme.smoothSpring) {
                selection = item
            }
        } label: {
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
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(BrimTheme.mint.opacity(0.14))
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .strokeBorder(BrimTheme.mint.opacity(0.24), lineWidth: 1)
                        )
                        .matchedGeometryEffect(id: "sidebarSelection", in: sidebarNamespace)
                } else if isHovered {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Color.primary.opacity(0.05))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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
