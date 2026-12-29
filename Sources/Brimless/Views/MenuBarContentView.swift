import AppKit
import SwiftUI

struct MenuBarContentView: View {
    let settings: AppSettingsService
    let memoryService: MemoryService
    let systemHealth: SystemHealthService
    let softwareUpdater: SoftwareUpdaterService
    let junkCleaner: JunkCleanerService
    let updateService: UpdateService
    let onOpenWindow: (String) -> Void
    let onRequestResize: () -> Void

    private var snap: MemorySnapshot { memoryService.snapshot }
    private var hw: BatteryThermalSnapshot { systemHealth.snapshot }

    private var pressureColor: Color {
        switch snap.pressure {
        case .normal: return BrimTheme.mint
        case .warning: return Color.orange
        case .critical: return Color.red
        }
    }

    private var popoverLayoutKey: String {
        "\(settings.showQuickScanButton)-\(settings.showHealthBadges)-\(settings.showBatteryHealth)-\(hw.hasBattery)-\(settings.showTopApps)-\(min(3, memoryService.topApps.count))-\(memoryService.lastFlush != nil)-\(updateService.availableUpdate?.version ?? "")"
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

            // Actions: Quick Scan (primary when enabled) + secondary Refresh Caches
            HStack(spacing: 8) {
                if settings.showQuickScanButton {
                    Button {
                        openMain(destination: .quickScan, autoStartScan: true)
                    } label: {
                        HStack(spacing: 5) {
                            Spacer(minLength: 0)
                            Image(systemName: "sparkle.magnifyingglass")
                                .font(.system(size: 11, weight: .semibold))
                            Text(BrimStrings.localized("quick_scan.start"))
                                .font(.system(size: 12, weight: .semibold))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 7.5)
                    }
                    .buttonStyle(BrimPrimaryButtonStyle())
                }

                Button {
                    Task { await memoryService.flushMemory() }
                } label: {
                    HStack(spacing: 5) {
                        Spacer(minLength: 0)
                        if memoryService.isFlushing {
                            BrimActivityLoader(task: .flush, size: 13, lineWidth: 1.9)
                        } else {
                            Image(systemName: "arrow.triangle.2.circlepath")
                                .font(.system(size: 10.5, weight: .semibold))
                        }
                        Text(memoryService.isFlushing ? BrimStrings.localized("action.refreshing") : BrimStrings.localized("action.refresh_caches"))
                            .font(.system(size: 12, weight: .semibold))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(BrimTheme.accentText)
                    .padding(.vertical, 7.5)
                }
                .buttonStyle(BrimTintedPillButtonStyle(tint: BrimTheme.mint, cornerRadius: 9))
                .disabled(memoryService.isFlushing)
                .help("Nudges macOS to release purgeable file caches")
            }

            // Optional Junk & Update Quick-Jump Badges
            if settings.showHealthBadges {
                HStack(spacing: 8) {
                    let junkBytes = junkCleaner.totalFoundBytes
                    let junkElevated = junkBytes >= QuickScanService.elevatedCacheBytes
                    Button {
                        openMain(destination: .junk)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "sparkles")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(junkElevated ? BrimTheme.amberText : BrimTheme.accentText)
                            Text(BrimStrings.localized("menu_bar.junk"))
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                            Spacer(minLength: 4)
                            Text(junkBytes > 0 ? ByteFormat.compactShort(junkBytes) : BrimStrings.localized("menu_bar.clean"))
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(junkElevated ? BrimTheme.amberText : BrimTheme.accentText)
                                .monospacedDigit()
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6.5)
                    }
                    .buttonStyle(BrimSubtleButtonStyle(cornerRadius: 8, hoverFillOpacity: 0.10, restingFillOpacity: 0.05, showHoverBorder: true))

                    let updateCount = softwareUpdater.updates.count
                    Button {
                        openMain(destination: .softwareUpdater)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.down.app")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(updateCount > 0 ? BrimTheme.amberText : BrimTheme.accentText)
                            Text(BrimStrings.localized("menu_bar.updates"))
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                            Spacer(minLength: 4)
                            Text(updateCount > 0 ? "\(updateCount)" : BrimStrings.localized("menu_bar.none"))
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(updateCount > 0 ? BrimTheme.amberText : BrimTheme.accentText)
                                .monospacedDigit()
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6.5)
                    }
                    .buttonStyle(BrimSubtleButtonStyle(cornerRadius: 8, hoverFillOpacity: 0.10, restingFillOpacity: 0.05, showHoverBorder: true))
                }
            }

            // Optional Battery & Thermal Health Micro-Strip (zero permissions via IOKit)
            if settings.showBatteryHealth {
                let batteryAmber = hw.isBatteryLow
                let thermalAmber = hw.isThermalAlert
                let anyAmber = batteryAmber || thermalAmber

                HStack(spacing: 8) {
                    if hw.hasBattery {
                        HStack(spacing: 5) {
                            Image(systemName: hw.batteryIconName)
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(batteryAmber ? Color.orange : BrimTheme.accentText)
                            Text(hw.batteryReadoutLabel)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(batteryAmber ? Color.orange : .primary.opacity(0.90))
                                .monospacedDigit()
                                .lineLimit(1)
                            if !hw.isCharging, let health = hw.healthPercent {
                                Text("· \(health)% max")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(.tertiary)
                                    .monospacedDigit()
                                    .lineLimit(1)
                            }
                        }
                    } else {
                        HStack(spacing: 5) {
                            Image(systemName: "cpu")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(BrimTheme.accentText)
                            Text(BrimStrings.localized("menu_bar.system_thermal"))
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }

                    Spacer(minLength: 4)

                    HStack(spacing: 4) {
                        Image(systemName: thermalAmber ? "flame.fill" : "thermometer.medium")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(thermalAmber ? Color.orange : BrimTheme.accentText)
                        if let tempC = hw.temperatureC {
                            Text(settings.temperatureUnit.formatted(celsius: tempC))
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(thermalAmber ? Color.orange : BrimTheme.accentText)
                                .monospacedDigit()
                                .lineLimit(1)
                        } else {
                            Text(hw.thermal.rawValue)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(thermalAmber ? Color.orange : BrimTheme.accentText)
                                .lineLimit(1)
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6.5)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(anyAmber ? Color.orange.opacity(0.11) : Color.primary.opacity(0.045))
                        .shadow(color: anyAmber ? Color.orange.opacity(0.16) : .clear, radius: anyAmber ? 5 : 0, y: 1)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(anyAmber ? Color.orange.opacity(0.36) : Color.primary.opacity(0.07), lineWidth: 1)
                )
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
                    onOpenWindow("updates")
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
                            .flipsForRightToLeftLayoutDirection(true)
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
                    onOpenWindow("about")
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
        .frame(width: 304)
        .fixedSize(horizontal: false, vertical: true)
        .onChange(of: popoverLayoutKey) { _, _ in
            DispatchQueue.main.async {
                onRequestResize()
            }
        }
    }

    private func openMain(destination: SidebarDestination?, autoStartScan: Bool = false) {
        onOpenWindow("main")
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
