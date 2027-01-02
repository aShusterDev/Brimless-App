import AppKit
import SwiftUI

struct SettingsView: View {
    @Bindable var settings: AppSettingsService
    @Bindable var updateService: UpdateService
    let memoryService: MemoryService
    let systemHealth: SystemHealthService
    let historyService: CleanupHistoryService

    @Environment(HolidayController.self) private var holiday
    @Environment(\.openWindow) private var openWindow
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    @ViewState private var showUpToDateIcon = false
    @ViewState private var showErrorIcon = false
    @ViewState private var isCheckingInline = false
    @ViewState private var resetIconTask: Task<Void, Never>?
    @ViewState private var showClearHistoryConfirmation = false
    @ViewState private var showFeedbackSheet = false
    @ViewState private var copiedFeedbackTemplate = false

    private var snap: MemorySnapshot { memoryService.snapshot }

    private var pressureColor: Color {
        switch snap.pressure {
        case .normal: return BrimTheme.mint
        case .warning: return Color.orange
        case .critical: return Color.red
        }
    }

    var body: some View {
        BrimAmbientCanvas(includeBackdrop: false) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    menuBarCard
                    generalCard
                    versionFooter
                }
                .padding(26)
                .animation(BrimTheme.smoothSpring, value: settings.displayStyle)
                .animation(BrimTheme.smoothSpring, value: settings.pressureColorAlert)
                .animation(BrimTheme.smoothSpring, value: settings.launchAtLoginError)
            }
            .brimScrollIndicatorInset()
        }
        .onAppear {
            settings.refreshLaunchAtLoginStatus()
        }
        .confirmationDialog(
            "Clear Cleanup History?",
            isPresented: $showClearHistoryConfirmation,
            titleVisibility: .visible
        ) {
            Button("Clear History Log", role: .destructive) {
                historyService.clearHistory()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Deletes Brimless's local cleanup history file without touching items currently in Trash.")
        }
        .sheet(isPresented: $showFeedbackSheet) {
            feedbackSheet
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(BrimStrings.localized("settings.title"))
                .font(.system(size: 25, weight: .semibold))
                .tracking(-0.45)
            Text(BrimStrings.localized("settings.subtitle"))
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Menu Bar Card

    private var menuBarCard: some View {
        SubtleCard(padding: 20, accentGlow: true, glowTint: BrimTheme.mint) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(BrimTheme.mint.opacity(0.14))
                            .frame(width: 30, height: 30)
                        Image(systemName: "menubar.rectangle")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(BrimTheme.accentText)
                    }
                    VStack(alignment: .leading, spacing: 1.5) {
                        Text(BrimStrings.localized("settings.menu_bar_title"))
                            .font(.system(size: 14.5, weight: .semibold))
                        Text(BrimStrings.localized("settings.menu_bar_subtitle"))
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }

                // Live miniature macOS Menu Bar preview strip
                liveMenuBarPreview

                // 4 Display Mode Tiles
                LazyVGrid(
                    columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)],
                    spacing: 10
                ) {
                    ForEach(MenuBarDisplayStyle.allCases) { style in
                        displayStyleTile(style)
                    }
                }

                HairlineDivider()

                VStack(spacing: 12) {
                    toggleRow(
                        title: "Pressure Color Alert",
                        subtitle: "Tint the menu bar readout orange above 80% or red above 90% RAM",
                        isOn: $settings.pressureColorAlert
                    )

                    HairlineDivider()

                    toggleRow(
                        title: "One-Click Quick Scan",
                        subtitle: "Show a Quick Scan button in the menu bar popover",
                        isOn: $settings.showQuickScanButton
                    )

                    HairlineDivider()

                    toggleRow(
                        title: "Top 3 Memory Apps",
                        subtitle: "Show your top 3 active apps in the menu bar with hover-to-quit",
                        isOn: $settings.showTopApps
                    )

                    HairlineDivider()

                    toggleRow(
                        title: "Junk & Update Badges",
                        subtitle: "Show quick-jump pills for System Junk size and available app updates",
                        isOn: $settings.showHealthBadges
                    )

                    HairlineDivider()

                    toggleRow(
                        title: "Battery & Thermal Health",
                        subtitle: "Show battery charge, wattage, capacity, and chip temperature in the menu bar",
                        isOn: $settings.showBatteryHealth
                    )
                }
            }
        }
    }

    private var liveMenuBarPreview: some View {
        let shouldAlertColor = settings.pressureColorAlert && snap.pressure != .normal
        let labelTint: Color = shouldAlertColor ? pressureColor : .primary

        return HStack(spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "apple.logo")
                    .font(.system(size: 11, weight: .semibold))
                Text("Brimless")
                    .font(.system(size: 11, weight: .semibold))
                Text("File")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                Text("View")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
            }

            Spacer()

            // Highlighted live Brimless status item
            HStack(spacing: 5) {
                BrimlessMenuBarIcon(
                    alertNSColor: shouldAlertColor
                        ? (snap.pressure == .critical ? NSColor.systemRed : NSColor.systemOrange)
                        : nil
                )
                .foregroundStyle(labelTint)

                switch settings.displayStyle {
                case .percent:
                    Text("\(snap.usagePercent)%")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(labelTint)
                        .monospacedDigit()
                case .free:
                    Text(ByteFormat.memoryString(snap.availableBytes))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(labelTint)
                        .monospacedDigit()
                case .dot:
                    MenuBarStatusDot(pressure: snap.pressure)
                case .iconOnly:
                    EmptyView()
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(BrimTheme.mint.opacity(0.14))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(BrimTheme.mint.opacity(0.32), lineWidth: 1)
            )

            Text(Date.now.formatted(date: .omitted, time: .shortened))
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.055))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.white.opacity(0.09), lineWidth: 1)
        )
    }

    private func displayStyleTile(_ style: MenuBarDisplayStyle) -> some View {
        let isSelected = settings.displayStyle == style
        return Button {
            withAnimation(BrimTheme.snappySpring) {
                settings.displayStyle = style
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: style.systemImage)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(isSelected ? BrimTheme.accentText : .secondary)
                    .frame(width: 16)
                Text(style.title)
                    .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? .primary : .secondary)
                Spacer()
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 12.5))
                        .foregroundStyle(BrimTheme.mint)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9.5)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isSelected ? BrimTheme.mint.opacity(0.15) : Color.primary.opacity(0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(
                        isSelected ? BrimTheme.mint.opacity(0.40) : Color.white.opacity(0.08),
                        lineWidth: 1
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - General & Quick Scan Card

    private var generalCard: some View {
        SubtleCard(padding: 20, accentGlow: false) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(BrimTheme.mint.opacity(0.14))
                            .frame(width: 30, height: 30)
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(BrimTheme.accentText)
                    }
                    VStack(alignment: .leading, spacing: 1.5) {
                        Text(BrimStrings.localized("settings.general_title"))
                            .font(.system(size: 14.5, weight: .semibold))
                        Text(BrimStrings.localized("settings.general_subtitle"))
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }

                HairlineDivider()

                VStack(alignment: .leading, spacing: 6) {
                    toggleRow(
                        title: BrimStrings.localized("settings.launch_at_login"),
                        subtitle: BrimStrings.localized("settings.launch_at_login_subtitle"),
                        isOn: Binding(
                            get: { settings.launchAtLogin },
                            set: { settings.setLaunchAtLogin($0) }
                        )
                    )
                    if let err = settings.launchAtLoginError {
                        Text(err)
                            .font(.system(size: 11))
                            .foregroundStyle(.orange)
                    }
                }

                HairlineDivider()

                automaticUpdatesSettingRow

                HairlineDivider()

                VStack(alignment: .leading, spacing: 6) {
                    toggleRow(
                        title: BrimStrings.localized("settings.high_ram_alert"),
                        subtitle: BrimStrings.localized("settings.high_ram_alert_subtitle"),
                        isOn: Binding(
                            get: { settings.highRamAlertEnabled },
                            set: { enabled in
                                settings.highRamAlertEnabled = enabled
                                if enabled {
                                    Task { await systemHealth.requestNotificationPermissionIfNeeded() }
                                }
                            }
                        )
                    )
                    if settings.highRamAlertEnabled && systemHealth.notificationPermissionDenied {
                        Text("Allow notifications for Brimless in System Settings → Notifications to receive alerts.")
                            .font(.system(size: 11))
                            .foregroundStyle(.orange)
                    }
                }

                HairlineDivider()

                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(BrimStrings.localized("settings.unused_threshold"))
                            .font(.system(size: 12.5, weight: .semibold))
                        Text(BrimStrings.localized("settings.unused_threshold_subtitle"))
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    HStack(spacing: 4) {
                        ForEach([30, 60, 90], id: \.self) { days in
                            let active = settings.unusedAppDays == days
                            Button {
                                withAnimation(BrimTheme.snappySpring) {
                                    settings.unusedAppDays = days
                                }
                            } label: {
                                Text("\(days)d")
                                    .font(.system(size: 11.5, weight: active ? .semibold : .medium))
                                    .foregroundStyle(active ? BrimTheme.accentText : .secondary)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(
                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            .fill(active ? BrimTheme.mint.opacity(0.18) : Color.primary.opacity(0.05))
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            .strokeBorder(active ? BrimTheme.mint.opacity(0.40) : Color.clear, lineWidth: 1)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                HairlineDivider()

                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(BrimStrings.localized("settings.temp_unit"))
                            .font(.system(size: 12.5, weight: .semibold))
                        Text(BrimStrings.localized("settings.temp_unit_subtitle"))
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    HStack(spacing: 4) {
                        ForEach(TemperatureUnit.allCases) { unit in
                            let active = settings.temperatureUnit == unit
                            Button {
                                withAnimation(BrimTheme.snappySpring) {
                                    settings.temperatureUnit = unit
                                }
                            } label: {
                                Text(unit.symbol)
                                    .font(.system(size: 11.5, weight: active ? .semibold : .medium))
                                    .foregroundStyle(active ? BrimTheme.accentText : .secondary)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(
                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            .fill(active ? BrimTheme.mint.opacity(0.18) : Color.primary.opacity(0.05))
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            .strokeBorder(active ? BrimTheme.mint.opacity(0.40) : Color.clear, lineWidth: 1)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                HairlineDivider()

                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(BrimStrings.localized("settings.history_title"))
                            .font(.system(size: 12.5, weight: .semibold))
                        Text("Local log of Trash moves (kept up to \(CleanupHistoryService.maxAgeDays) days or \(CleanupHistoryService.maxEntries) items)")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        showClearHistoryConfirmation = true
                    } label: {
                        Text(historyService.entries.isEmpty ? "Empty" : "Clear (\(historyService.entries.count))")
                            .font(.system(size: 11.5, weight: .medium))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5.5)
                            .fixedSize()
                    }
                    .buttonStyle(BrimSubtleButtonStyle(cornerRadius: 8, hoverFillOpacity: 0.12, restingFillOpacity: 0.06, showHoverBorder: true))
                    .disabled(historyService.entries.isEmpty)
                    .opacity(historyService.entries.isEmpty ? 0.5 : 1)
                }

                HairlineDivider()

                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(BrimStrings.localized("settings.feedback_title"))
                            .font(.system(size: 12.5, weight: .semibold))
                        Text(BrimStrings.localized("settings.feedback_subtitle"))
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        copiedFeedbackTemplate = false
                        showFeedbackSheet = true
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "bubble.left.and.text.bubble.right")
                                .font(.system(size: 10.5, weight: .semibold))
                            Text(BrimStrings.localized("settings.send_feedback"))
                                .font(.system(size: 11.5, weight: .medium))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5.5)
                        .fixedSize()
                    }
                    .buttonStyle(BrimSubtleButtonStyle(cornerRadius: 8, hoverFillOpacity: 0.12, restingFillOpacity: 0.06, showHoverBorder: true))
                    .accessibilityLabel("Send Feedback")
                    .accessibilityHint("Opens options to file a GitHub issue or copy a feedback template")
                }

                if holiday.isHolidayActive {
                    HairlineDivider()
                    toggleRow(
                        title: BrimStrings.localized("settings.holiday_snow"),
                        subtitle: BrimStrings.localized("settings.holiday_snow_subtitle"),
                        isOn: Binding(
                            get: { holiday.isSnowEnabled },
                            set: { _ in holiday.toggleSnow() }
                        )
                    )
                }
            }
        }
    }

    private var automaticUpdatesSettingRow: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(BrimStrings.localized("settings.auto_updates"))
                    .font(.system(size: 12.5, weight: .semibold))
                Text(BrimStrings.localized("settings.auto_updates_subtitle"))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            inlineUpdateCheckControl

            Toggle("", isOn: $updateService.automaticUpdatesEnabled)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .tint(BrimTheme.mint)
                .accessibilityLabel("Automatic Updates")
                .accessibilityHint("Automatically checks daily for signed Brimless updates")
        }
        .animation(BrimTheme.snappySpring, value: isCheckingInline)
        .animation(BrimTheme.snappySpring, value: showUpToDateIcon)
        .animation(BrimTheme.snappySpring, value: showErrorIcon)
        .animation(BrimTheme.snappySpring, value: updateService.availableUpdate)
    }

    @ViewBuilder
    private var inlineUpdateCheckControl: some View {
        if let available = updateService.availableUpdate {
            Button {
                openWindow(id: "updates")
                NSApp.activate(ignoringOtherApps: true)
            } label: {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(BrimTheme.amber)
                    .frame(width: 30, height: 26)
            }
            .buttonStyle(BrimTintedPillButtonStyle(tint: BrimTheme.amber, cornerRadius: 8))
            .help("Update available (v\(available.version)) — click to view & install")
            .accessibilityLabel("Update available: version \(available.version)")
            .accessibilityHint("Opens the Software Update window")
            .transition(.scale(scale: 0.85).combined(with: .opacity))
        } else if isCheckingInline {
            BrimActivityLoader(task: .update, size: 15, lineWidth: 2.0)
                .frame(width: 30, height: 26)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(0.055))
                )
                .transition(.scale(scale: 0.85).combined(with: .opacity))
        } else if showUpToDateIcon {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(BrimTheme.mint)
                .frame(width: 30, height: 26)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(BrimTheme.mint.opacity(0.15))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(BrimTheme.mint.opacity(0.32), lineWidth: 1)
                )
                .help("Brimless v\(updateService.currentVersion) is up to date")
                .transition(.scale(scale: 0.85).combined(with: .opacity))
        } else if showErrorIcon {
            Button {
                openWindow(id: "updates")
                NSApp.activate(ignoringOtherApps: true)
            } label: {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.orange)
                    .frame(width: 30, height: 26)
            }
            .buttonStyle(BrimTintedPillButtonStyle(tint: .orange, cornerRadius: 8))
            .help("Couldn't reach the update feed — click for details or to retry")
            .accessibilityLabel("Update check failed")
            .accessibilityHint("Opens the Software Update sheet with details and retry options")
            .transition(.scale(scale: 0.85).combined(with: .opacity))
        } else {
            Button {
                runInlineUpdateCheck()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(BrimStrings.localized("action.check_for_updates"))
                        .font(.system(size: 11.5, weight: .medium))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5.5)
                .fixedSize()
            }
            .buttonStyle(BrimSubtleButtonStyle(cornerRadius: 8, hoverFillOpacity: 0.12, restingFillOpacity: 0.06, showHoverBorder: true))
            .accessibilityLabel("Check for Updates")
            .accessibilityHint("Checks GitHub releases for a newer signed version of Brimless")
            .transition(.scale(scale: 0.92).combined(with: .opacity))
        }
    }

    private func runInlineUpdateCheck() {
        resetIconTask?.cancel()
        showUpToDateIcon = false
        showErrorIcon = false
        isCheckingInline = true

        Task {
            await updateService.checkForUpdates(silent: false)
            isCheckingInline = false

            switch updateService.status {
            case .upToDate:
                showUpToDateIcon = true
                resetIconTask = Task {
                    try? await Task.sleep(for: .seconds(3.0))
                    guard !Task.isCancelled else { return }
                    showUpToDateIcon = false
                }
            case .error:
                showErrorIcon = true
                resetIconTask = Task {
                    try? await Task.sleep(for: .seconds(2.8))
                    guard !Task.isCancelled else { return }
                    showErrorIcon = false
                }
            default:
                break
            }
        }
    }

    private var versionFooter: some View {
        HStack {
            Text("Brimless v\(updateService.currentVersion)")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.tertiary)
                .monospacedDigit()
            Text("·")
                .foregroundStyle(.quaternary)
            Text("BSD 3-Clause License")
                .font(.system(size: 11.5))
                .foregroundStyle(.tertiary)
            Spacer()
            Button {
                openWindow(id: "about")
                NSApp.activate(ignoringOtherApps: true)
            } label: {
                Text(BrimStrings.localized("settings.about_button"))
                    .font(.system(size: 11.5, weight: .medium))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
            }
            .buttonStyle(BrimSubtleButtonStyle(cornerRadius: 6, hoverFillOpacity: 0.10))
        }
        .padding(.horizontal, 4)
    }

    private var feedbackSheet: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(BrimTheme.mint.opacity(0.14))
                        .frame(width: 34, height: 34)
                    Image(systemName: "bubble.left.and.text.bubble.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(BrimTheme.accentText)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(BrimStrings.localized("settings.feedback_title"))
                        .font(.system(size: 16, weight: .semibold))
                    Text("Choose whichever option is easiest for you.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }

            HairlineDivider()

            VStack(spacing: 10) {
                Button {
                    NSWorkspace.shared.open(UpdateService.feedbackURL)
                    showFeedbackSheet = false
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "chevron.left.forwardslash.chevron.right")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(BrimTheme.accentText)
                            .frame(width: 24)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(BrimStrings.localized("feedback.github_route"))
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.primary)
                            Text("Best for bug reports and feature requests if you have a GitHub account.")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.tertiary)
                            .flipsForRightToLeftLayoutDirection(true)
                    }
                    .padding(13)
                    .background(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(Color.primary.opacity(0.05))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Button {
                    copyFeedbackTemplateToClipboard()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: copiedFeedbackTemplate ? "checkmark.circle.fill" : "doc.on.clipboard")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(copiedFeedbackTemplate ? BrimTheme.mint : BrimTheme.accentText)
                            .frame(width: 24)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(copiedFeedbackTemplate ? "Copied to Clipboard" : BrimStrings.localized("feedback.copy_template"))
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.primary)
                            Text("Copies Brimless v\(updateService.currentVersion), \(SystemInfo.macOSVersionString), and a blank feedback template — no account needed.")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    .padding(13)
                    .background(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(copiedFeedbackTemplate ? BrimTheme.mint.opacity(0.14) : Color.primary.opacity(0.05))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .strokeBorder(copiedFeedbackTemplate ? BrimTheme.mint.opacity(0.36) : Color.white.opacity(0.10), lineWidth: 1)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            HStack {
                Spacer()
                Button {
                    showFeedbackSheet = false
                } label: {
                    Text(BrimStrings.localized("action.close"))
                        .font(.system(size: 12.5, weight: .medium))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6.5)
                }
                .buttonStyle(BrimSubtleButtonStyle(cornerRadius: 8, hoverFillOpacity: 0.12, restingFillOpacity: 0.06, showHoverBorder: true))
                .keyboardShortcut(.cancelAction)
            }
        }
        .padding(22)
        .frame(width: 440)
        .preferredColorScheme(.dark)
    }

    private func copyFeedbackTemplateToClipboard() {
        let arch = SystemInfo.isAppleSilicon ? "Apple Silicon" : "Intel"
        let template = """
        Brimless Feedback
        -----------------
        Brimless Version: v\(updateService.currentVersion)
        macOS: \(SystemInfo.macOSVersionString)
        Mac: \(SystemInfo.chipName) (\(arch))

        What happened or what would you like improved?


        Steps to reproduce (if reporting a bug):
        1.
        2.
        """
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(template, forType: .string)
        withAnimation(reduceMotion ? nil : BrimTheme.snappySpring) {
            copiedFeedbackTemplate = true
        }
    }

    private func toggleRow(title: String, subtitle: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .tint(BrimTheme.mint)
                .accessibilityLabel(title)
                .accessibilityHint(subtitle)
        }
    }
}
