import AppKit
import SwiftUI

struct QuickScanView: View {
    let appSettings: AppSettingsService
    let quickScan: QuickScanService
    let memoryService: MemoryService
    let systemHealth: SystemHealthService
    let appScanner: AppScannerService
    let softwareUpdater: SoftwareUpdaterService
    let junkCleaner: JunkCleanerService
    let actionHUD: ActionHUDService
    let onNavigate: (SidebarDestination, InstalledApp?) -> Void

    @ViewState private var showCleanupConfirmation = false
    @ViewState private var showAllJunkPreview = false

    private var snap: MemorySnapshot { memoryService.snapshot }
    private var unusedApps: [InstalledApp] { appScanner.unusedApps(olderThanDays: appSettings.unusedAppDays) }

    private var memoryTint: Color {
        switch snap.pressure {
        case .normal: return BrimTheme.mint
        case .warning: return Color.orange
        case .critical: return Color.red
        }
    }

    private var memoryLabelColor: Color {
        switch snap.pressure {
        case .normal: return BrimTheme.accentText
        case .warning: return Color.orange
        case .critical: return Color.red
        }
    }

    /// Cache hue turns warm orange when above normal (>= 2 GB), never red.
    private var junkIsElevated: Bool {
        junkCleaner.quickScanTotalBytes >= QuickScanService.elevatedCacheBytes
    }

    private var junkTint: Color {
        junkIsElevated ? Color.orange : BrimTheme.mint
    }

    private var junkLabelColor: Color {
        junkIsElevated ? BrimTheme.amberText : BrimTheme.accentText
    }

    private var updatesTint: Color {
        softwareUpdater.updates.isEmpty ? BrimTheme.mint : BrimTheme.amber
    }

    private var updatesLabelColor: Color {
        softwareUpdater.updates.isEmpty ? BrimTheme.accentText : BrimTheme.amberText
    }

    private var unusedTint: Color {
        unusedApps.isEmpty ? BrimTheme.mint : BrimTheme.cyan
    }

    private var overallGlowTint: Color {
        if snap.pressure == .critical { return Color.red }
        if snap.pressure == .warning || junkIsElevated || !softwareUpdater.updates.isEmpty {
            return Color.orange
        }
        return BrimTheme.mint
    }

    private var selectedUnusedApps: [InstalledApp] {
        unusedApps.filter { quickScan.selectedUnusedAppIDs.contains($0.id) }
    }

    private var selectedUnusedBytes: UInt64 {
        selectedUnusedApps.reduce(0) { $0 + $1.sizeBytes }
    }

    private var hasAnythingToClean: Bool {
        quickScan.includeMemoryFlush || junkCleaner.quickScanSelectedCount > 0 || !selectedUnusedApps.isEmpty
    }

    var body: some View {
        BrimAmbientCanvas(includeBackdrop: false) {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        header

                        if let banner = quickScan.lastCleanupBanner {
                            StatusBanner(
                                icon: "checkmark.circle.fill",
                                text: banner,
                                tint: BrimTheme.accentText
                            )
                            .transition(.move(edge: .top).combined(with: .opacity))
                        }

                        if quickScan.isScanning {
                            scanningCard
                        } else if !quickScan.hasScanned {
                            readyHeroCard
                        } else {
                            resultsSummaryCard
                            breakdownCards
                        }
                    }
                    .padding(26)
                    .animation(BrimTheme.smoothSpring, value: quickScan.isScanning)
                    .animation(BrimTheme.smoothSpring, value: quickScan.hasScanned)
                    .animation(BrimTheme.smoothSpring, value: quickScan.lastCleanupBanner)
                }
                .brimScrollIndicatorInset()

                if quickScan.hasScanned && !quickScan.isScanning {
                    HairlineDivider()
                    bottomActionBar
                }
            }
        }
        .confirmationDialog(
            BrimStrings.localized("quick_scan.confirm_title"),
            isPresented: $showCleanupConfirmation,
            titleVisibility: .visible
        ) {
            Button(cleanupButtonLabel, role: selectedUnusedApps.isEmpty ? nil : .destructive) {
                Task {
                    await quickScan.runCleanup(
                        memoryService: memoryService,
                        appScanner: appScanner,
                        junkCleaner: junkCleaner,
                        actionHUD: actionHUD,
                        unusedAppDays: appSettings.unusedAppDays
                    )
                }
            }
            Button(BrimStrings.localized("action.cancel"), role: .cancel) {}
        } message: {
            Text(cleanupConfirmationMessage)
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 4) {
                Text(BrimStrings.localized("quick_scan.title"))
                    .font(.system(size: 25, weight: .semibold))
                    .tracking(-0.45)
                Text(BrimStrings.localized("quick_scan.subtitle"))
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 12)

            if quickScan.hasScanned && !quickScan.isScanning {
                Button {
                    triggerScan()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11.5, weight: .semibold))
                        Text(BrimStrings.localized("action.scan_again"))
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundStyle(BrimTheme.accentText)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6.5)
                }
                .buttonStyle(BrimTintedPillButtonStyle(tint: BrimTheme.mint, cornerRadius: 8))
                .disabled(quickScan.isCleaning)
                .accessibilityLabel("Scan Again")
                .accessibilityHint("Re-runs Quick Scan across memory, safe caches, app updates, and unused apps")
            }
        }
    }

    // MARK: - Ready Hero State

    private var readyHeroCard: some View {
        SubtleCard(padding: 36, accentGlow: true, glowTint: BrimTheme.mint) {
            VStack(spacing: 20) {
                ZStack {
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [BrimTheme.mint.opacity(0.24), BrimTheme.cyan.opacity(0.06), Color.clear],
                                center: .center,
                                startRadius: 12,
                                endRadius: 74
                            )
                        )
                        .frame(width: 132, height: 132)

                    Circle()
                        .stroke(
                            Color.white.opacity(0.14),
                            style: StrokeStyle(lineWidth: 1.2, dash: [3, 6])
                        )
                        .frame(width: 114, height: 114)

                    Circle()
                        .fill(.ultraThinMaterial)
                        .frame(width: 88, height: 88)
                        .overlay(
                            Circle()
                                .strokeBorder(BrimTheme.mint.opacity(0.32), lineWidth: 1)
                        )

                    Image(systemName: "sparkle.magnifyingglass")
                        .font(.system(size: 32, weight: .medium))
                        .foregroundStyle(BrimTheme.luminousGradient)
                        .shadow(color: BrimTheme.mint.opacity(0.35), radius: 8)
                }

                VStack(spacing: 6) {
                    HStack(spacing: 6) {
                        Text(BrimStrings.localized("quick_scan.ready_title"))
                            .font(.system(size: 18, weight: .semibold))
                            .tracking(-0.2)
                        BrimHelpPopoverButton(
                            label: "About Quick Scan coverage and safety",
                            hint: "Explains what Quick Scan checks and what stays untouched"
                        ) {
                            Text("What Quick Scan Checks")
                                .font(.system(size: 13, weight: .semibold))
                            Text("Quick Scan reviews memory pressure, third-party app caches and logs, available app updates, and rarely used apps.")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                            Text("Safe & Opt-In by Default")
                                .font(.system(size: 12, weight: .semibold))
                                .padding(.top, 2)
                            Text("Everything starts unchecked so you review before cleaning. Personal folders, browser history, logins, and macOS system files are never touched.")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    Text("Reviews memory pressure, safe caches, outdated apps, and apps unused for \(appSettings.unusedAppDays)+ days.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 440)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(spacing: 8) {
                    previewChip(icon: "memorychip", label: "Memory", tint: BrimTheme.mint)
                    previewChip(icon: "sparkles", label: "Safe Caches", tint: BrimTheme.cyan)
                    previewChip(icon: "arrow.down.app", label: "App Updates", tint: BrimTheme.amber)
                    previewChip(icon: "clock.arrow.circlepath", label: "Unused Apps", tint: BrimTheme.violet)
                }

                Button {
                    triggerScan()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "sparkle.magnifyingglass")
                            .font(.system(size: 13, weight: .bold))
                        Text("Quick Scan")
                            .font(.system(size: 14, weight: .semibold))
                    }
                    .padding(.horizontal, 26)
                    .padding(.vertical, 11)
                    .fixedSize()
                }
                .buttonStyle(BrimPrimaryButtonStyle())
                .padding(.top, 4)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func previewChip(icon: String, label: String, tint: Color) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(tint)
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Capsule().fill(Color.primary.opacity(0.05)))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
    }

    // MARK: - Scanning State

    private var scanningCard: some View {
        SubtleCard(padding: 34, accentGlow: true, glowTint: BrimTheme.mint) {
            VStack(spacing: 20) {
                BrimActivityLoader(
                    task: .scan,
                    size: 86,
                    lineWidth: 4.5,
                    icon: quickScan.activeStep?.systemImage ?? "sparkle.magnifyingglass",
                    showHalo: true
                )
                .padding(.vertical, 6)

                VStack(spacing: 4) {
                    Text("Scanning Your Mac…")
                        .font(.system(size: 16.5, weight: .semibold))
                    Text("Checking all four areas without modifying any files.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }

                VStack(alignment: .leading, spacing: 9) {
                    ForEach(QuickScanStep.allCases) { step in
                        let done = quickScan.completedSteps.contains(step)
                        let isActive = quickScan.activeStep == step && !done
                        HStack(spacing: 10) {
                            ZStack {
                                if done {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 13.5, weight: .semibold))
                                        .foregroundStyle(BrimTheme.mint)
                                        .transition(.scale.combined(with: .opacity))
                                } else if isActive {
                                    BrimActivityLoader(task: .scan, size: 14, lineWidth: 2.0)
                                } else {
                                    Circle()
                                        .strokeBorder(Color.secondary.opacity(0.32), lineWidth: 1.25)
                                        .frame(width: 11, height: 11)
                                }
                            }
                            .frame(width: 16, height: 16)

                            Text(step.scanningLabel)
                                .font(.system(size: 12.5, weight: (done || isActive) ? .medium : .regular))
                                .foregroundStyle((done || isActive) ? .primary : .tertiary)

                            Spacer()
                        }
                        .animation(BrimTheme.snappySpring, value: done)
                        .animation(BrimTheme.snappySpring, value: isActive)
                    }
                }
                .padding(14)
                .frame(maxWidth: 360)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.primary.opacity(0.04))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
                )
            }
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - Results Summary Card

    private var resultsSummaryCard: some View {
        let updateCount = softwareUpdater.updates.count

        return SubtleCard(padding: 18, accentGlow: true, glowTint: overallGlowTint) {
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(overallGlowTint.opacity(0.18))
                        .frame(width: 46, height: 46)
                    Image(systemName: hasAnythingToClean || junkCleaner.quickScanTotalBytes > 0 || updateCount > 0 ? "sparkle.magnifyingglass" : "checkmark.seal.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(overallGlowTint)
                }

                Text(summaryHeadline)
                    .font(.system(size: 16, weight: .semibold))
                    .tracking(-0.2)

                Spacer(minLength: 10)

                if let date = quickScan.lastScanDate {
                    Text("Scanned \(date.formatted(date: .omitted, time: .shortened))")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.tertiary)
                        .monospacedDigit()
                }
            }
        }
    }

    private var summaryHeadline: String {
        if snap.pressure == .critical {
            return "High Memory Pressure Detected"
        }
        if snap.pressure == .warning || junkIsElevated {
            return "Cleanup Recommended"
        }
        if hasAnythingToClean || junkCleaner.quickScanTotalBytes > 0 || !softwareUpdater.updates.isEmpty || !unusedApps.isEmpty {
            return "Quick Scan Complete"
        }
        return "Your Mac Looks Fresh & Clean"
    }

    // MARK: - 4 Coherent Color-Coded Expandable Category Cards

    private var breakdownCards: some View {
        VStack(spacing: 12) {
            memoryCategoryCard
            systemJunkCategoryCard
            softwareUpdatesCategoryCard
            unusedAppsCategoryCard
        }
    }

    // 1. Memory Card (Mint = Normal, Orange = Elevated >80%, Red = High >90%)
    private var memoryCategoryCard: some View {
        let isExpanded = quickScan.expandedSections.contains(.memory)

        return SubtleCard(padding: 0, accentGlow: snap.pressure != .normal || isExpanded, glowTint: memoryTint) {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    MinimalCheckbox(isChecked: quickScan.includeMemoryFlush) {
                        withAnimation(BrimTheme.snappySpring) {
                            quickScan.includeMemoryFlush.toggle()
                        }
                    }

                    categoryIconTile(systemImage: "memorychip", tint: memoryTint, iconColor: memoryLabelColor)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 7) {
                            Text("Memory")
                                .font(.system(size: 13.5, weight: .semibold))
                            Text(snap.pressure.rawValue)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(memoryLabelColor)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(memoryTint.opacity(0.16)))
                        }
                        Text("\(ByteFormat.memoryString(snap.usedBytes)) used · \(ByteFormat.memoryString(snap.cachedFilesBytes)) purgeable cache")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }

                    Spacer()

                    Text("\(snap.usagePercent)%")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(memoryLabelColor)
                        .monospacedDigit()

                    chevronButton(for: .memory, isExpanded: isExpanded)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .contentShape(Rectangle())
                .onTapGesture {
                    withAnimation(BrimTheme.smoothSpring) {
                        quickScan.toggleSection(.memory)
                    }
                }

                if isExpanded {
                    HairlineDivider()
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 10) {
                            miniMetric("App", ByteFormat.memoryString(snap.appBytes), tint: BrimTheme.cyan)
                            miniMetric("Wired", ByteFormat.memoryString(snap.wiredBytes), tint: BrimTheme.violet)
                            miniMetric("Compressed", ByteFormat.memoryString(snap.compressedBytes), tint: BrimTheme.amber)
                            miniMetric("Cached", ByteFormat.memoryString(snap.cachedFilesBytes), tint: BrimTheme.mint)
                        }

                        HStack {
                            Text(quickScan.includeMemoryFlush
                                ? "Asks macOS to drop purgeable file caches — quit heavy apps in Memory to free active RAM."
                                : "macOS drops cached files on demand; check Memory only to refresh purgeable caches.")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button {
                                onNavigate(.memory, nil)
                            } label: {
                                Text("Open Memory")
                                    .font(.system(size: 11.5, weight: .medium))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                            }
                            .buttonStyle(BrimSubtleButtonStyle(cornerRadius: 7, hoverFillOpacity: 0.10, restingFillOpacity: 0.05, showHoverBorder: true))
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .background(memoryTint.opacity(0.035))
                    .transition(.opacity)
                }
            }
        }
    }

    // 2. System Junk & Caches Card (Mint normally, Orange when >= 2 GB — NEVER red!)
    private var systemJunkCategoryCard: some View {
        let isExpanded = quickScan.expandedSections.contains(.junk)
        let allJunkItems = junkCleaner.quickScanGroups.flatMap(\.items).sorted { $0.sizeBytes > $1.sizeBytes }
        let previewLimit = 10
        let displayed = showAllJunkPreview ? allJunkItems : Array(allJunkItems.prefix(previewLimit))
        let hiddenCount = max(0, allJunkItems.count - previewLimit)

        return SubtleCard(padding: 0, accentGlow: junkIsElevated || isExpanded, glowTint: junkTint) {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    MinimalCheckbox(
                        isChecked: junkCleaner.allQuickScanItemsSelected,
                        isMixed: !junkCleaner.allQuickScanItemsSelected && junkCleaner.quickScanSelectedCount > 0
                    ) {
                        withAnimation(BrimTheme.snappySpring) {
                            junkCleaner.setAllSelected(!junkCleaner.allQuickScanItemsSelected, excludingCategories: [.developerCaches])
                        }
                    }

                    categoryIconTile(systemImage: "sparkles", tint: junkTint, iconColor: junkLabelColor)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 7) {
                            Text("System Junk & Caches")
                                .font(.system(size: 13.5, weight: .semibold))
                            if junkIsElevated {
                                Text("Large Cache")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(BrimTheme.amberText)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(Color.orange.opacity(0.16)))
                            }
                        }
                        Text("Safe temporary caches and logs; personal data stays untouched.")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    Spacer()

                    if junkCleaner.quickScanTotalBytes == 0 {
                        Text("Clean")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(BrimTheme.accentText)
                    } else {
                        VStack(alignment: .trailing, spacing: 1) {
                            Text(ByteFormat.string(junkCleaner.quickScanTotalBytes))
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(junkLabelColor)
                                .monospacedDigit()
                            if junkCleaner.quickScanSelectedBytes > 0 {
                                Text("\(ByteFormat.string(junkCleaner.quickScanSelectedBytes)) selected")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                        }
                    }

                    chevronButton(for: .junk, isExpanded: isExpanded)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .contentShape(Rectangle())
                .onTapGesture {
                    withAnimation(BrimTheme.smoothSpring) {
                        quickScan.toggleSection(.junk)
                    }
                }

                if isExpanded {
                    HairlineDivider()
                    VStack(spacing: 0) {
                        if allJunkItems.isEmpty {
                            Text("No cleanable third-party caches or logs found.")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                        } else {
                            ForEach(Array(displayed.enumerated()), id: \.element.id) { idx, item in
                                if idx > 0 {
                                    HairlineDivider().padding(.leading, 44)
                                }
                                HStack(spacing: 10) {
                                    MinimalCheckbox(isChecked: item.isSelected) {
                                        junkCleaner.toggleItem(category: item.category, itemID: item.id)
                                    }
                                    Text(item.name)
                                        .font(.system(size: 12))
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                    Text(item.category.rawValue)
                                        .font(.system(size: 10, weight: .medium))
                                        .foregroundStyle(.tertiary)
                                    Spacer()
                                    Text(ByteFormat.string(item.sizeBytes))
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundStyle(.secondary)
                                        .monospacedDigit()
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 7)
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    junkCleaner.toggleItem(category: item.category, itemID: item.id)
                                }
                            }

                            HairlineDivider().padding(.leading, 44)
                            HStack {
                                if hiddenCount > 0 {
                                    Button {
                                        withAnimation(BrimTheme.smoothSpring) {
                                            showAllJunkPreview.toggle()
                                        }
                                    } label: {
                                        HStack(spacing: 5) {
                                            Text(showAllJunkPreview ? "Show fewer items" : "Show all items (+\(hiddenCount) more)")
                                                .font(.system(size: 11.5, weight: .semibold))
                                            Image(systemName: showAllJunkPreview ? "chevron.up" : "chevron.down")
                                                .font(.system(size: 9.5, weight: .bold))
                                        }
                                        .foregroundStyle(junkLabelColor)
                                        .padding(.horizontal, 11)
                                        .padding(.vertical, 5)
                                    }
                                    .buttonStyle(BrimTintedPillButtonStyle(tint: junkTint, cornerRadius: 999))
                                }
                                Spacer()
                                Button {
                                    onNavigate(.junk, nil)
                                } label: {
                                    Text("Open System Junk")
                                        .font(.system(size: 11.5, weight: .medium))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                }
                                .buttonStyle(BrimSubtleButtonStyle(cornerRadius: 7, hoverFillOpacity: 0.10, restingFillOpacity: 0.05, showHoverBorder: true))
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .background(allJunkItems.isEmpty ? Color.clear : junkTint.opacity(0.03))
                    .transition(.opacity)
                }
            }
        }
    }

    // 3. Software Updates Card (Warm Orange/Amber when updates needed, Mint when all up to date)
    private var softwareUpdatesCategoryCard: some View {
        let isExpanded = quickScan.expandedSections.contains(.updates)
        let count = softwareUpdater.updates.count

        return SubtleCard(padding: 0, accentGlow: count > 0 || isExpanded, glowTint: updatesTint) {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(updatesTint.opacity(0.18))
                            .frame(width: 22, height: 22)
                        Image(systemName: count > 0 ? "arrow.down" : "checkmark")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(updatesLabelColor)
                    }

                    categoryIconTile(systemImage: "arrow.down.app", tint: updatesTint, iconColor: updatesLabelColor)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Software Updates")
                            .font(.system(size: 13.5, weight: .semibold))
                        Text(count > 0
                            ? "\(count) installed app\(count == 1 ? "" : "s") have newer versions ready"
                            : "All checked third-party apps are up to date")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Text(count > 0 ? "\(count) available" : "Up to date")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(updatesLabelColor)
                        .monospacedDigit()

                    chevronButton(for: .updates, isExpanded: isExpanded)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .contentShape(Rectangle())
                .onTapGesture {
                    withAnimation(BrimTheme.smoothSpring) {
                        quickScan.toggleSection(.updates)
                    }
                }

                if isExpanded {
                    HairlineDivider()
                    VStack(spacing: 0) {
                        if softwareUpdater.updates.isEmpty {
                            Text("Scanned \(softwareUpdater.checkedAppCount) installed apps across your Mac — everything is up to date.")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                        } else {
                            ForEach(Array(softwareUpdater.updates.enumerated()), id: \.element.id) { idx, item in
                                if idx > 0 {
                                    HairlineDivider().padding(.leading, 52)
                                }
                                HStack(spacing: 11) {
                                    AppIconImage(path: item.appURL.path, size: 26)
                                    VStack(alignment: .leading, spacing: 1.5) {
                                        Text(item.appName)
                                            .font(.system(size: 12.5, weight: .medium))
                                            .lineLimit(1)
                                        Text(item.formattedVersionChange)
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundStyle(BrimTheme.amberText)
                                            .monospacedDigit()
                                    }
                                    Spacer()
                                    Button {
                                        Task {
                                            if item.source == .homebrew {
                                                actionHUD.begin(
                                                    title: "Updating \(item.appName)…",
                                                    subtitle: "Installing v\(item.latestVersion) directly",
                                                    icon: "arrow.down.circle.fill"
                                                )
                                                let ok = await softwareUpdater.performUpdate(for: item)
                                                if ok {
                                                    actionHUD.succeed(title: "Updated \(item.appName)", detail: "Now on v\(item.latestVersion)")
                                                } else {
                                                    actionHUD.dismissImmediately()
                                                }
                                            } else {
                                                _ = await softwareUpdater.performUpdate(for: item)
                                            }
                                        }
                                    } label: {
                                        Text(item.source == .appStore ? "App Store" : (item.source == .sparkle ? "Update in App" : "Update"))
                                            .font(.system(size: 11.5, weight: .semibold))
                                            .foregroundStyle(BrimTheme.amberText)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 5)
                                    }
                                    .buttonStyle(BrimTintedPillButtonStyle(tint: BrimTheme.amber, cornerRadius: 7))
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 8.5)
                            }

                            HairlineDivider().padding(.leading, 52)
                            HStack {
                                Spacer()
                                Button {
                                    onNavigate(.softwareUpdater, nil)
                                } label: {
                                    Text("Open Software Updater")
                                        .font(.system(size: 11.5, weight: .medium))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                }
                                .buttonStyle(BrimSubtleButtonStyle(cornerRadius: 7, hoverFillOpacity: 0.10, restingFillOpacity: 0.05, showHoverBorder: true))
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 9)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .background(softwareUpdater.updates.isEmpty ? Color.clear : updatesTint.opacity(0.035))
                    .transition(.opacity)
                }
            }
        }
    }

    // 4. Unused Applications Card (Calm Cyan suggestions — always opt-in unchecked by default)
    private var unusedAppsCategoryCard: some View {
        let isExpanded = quickScan.expandedSections.contains(.unusedApps)
        let stale = unusedApps
        let allSelected = !stale.isEmpty && stale.allSatisfy { quickScan.selectedUnusedAppIDs.contains($0.id) }
        let partiallySelected = !allSelected && !selectedUnusedApps.isEmpty
        let totalUnusedSize = stale.reduce(0) { $0 + $1.sizeBytes }

        return SubtleCard(padding: 0, accentGlow: isExpanded, glowTint: unusedTint) {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    if !stale.isEmpty {
                        MinimalCheckbox(isChecked: allSelected, isMixed: partiallySelected) {
                            withAnimation(BrimTheme.snappySpring) {
                                quickScan.setAllUnusedApps(stale, selected: !allSelected)
                            }
                        }
                    } else {
                        ZStack {
                            Circle()
                                .fill(BrimTheme.mint.opacity(0.18))
                                .frame(width: 22, height: 22)
                            Image(systemName: "checkmark")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(BrimTheme.accentText)
                        }
                    }

                    categoryIconTile(
                        systemImage: "clock.arrow.circlepath",
                        tint: unusedTint,
                        iconColor: stale.isEmpty ? BrimTheme.accentText : BrimTheme.cyan
                    )

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Unused Applications")
                            .font(.system(size: 13.5, weight: .semibold))
                        Text(stale.isEmpty
                            ? "All installed third-party apps have been opened recently."
                            : "Not opened in \(appSettings.unusedAppDays)+ days — opt in below to move to Trash.")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    if stale.isEmpty {
                        Text("None")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(BrimTheme.accentText)
                    } else {
                        VStack(alignment: .trailing, spacing: 1) {
                            Text("\(stale.count) app\(stale.count == 1 ? "" : "s")")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(BrimTheme.cyan)
                            if totalUnusedSize > 0 {
                                Text(ByteFormat.string(totalUnusedSize))
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                        }
                    }

                    chevronButton(for: .unusedApps, isExpanded: isExpanded)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .contentShape(Rectangle())
                .onTapGesture {
                    withAnimation(BrimTheme.smoothSpring) {
                        quickScan.toggleSection(.unusedApps)
                    }
                }

                if isExpanded {
                    HairlineDivider()
                    VStack(spacing: 0) {
                        if stale.isEmpty {
                            Text("No unused third-party apps older than \(appSettings.unusedAppDays) days were detected.")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                        } else {
                            ForEach(Array(stale.prefix(12).enumerated()), id: \.element.id) { idx, app in
                                if idx > 0 {
                                    HairlineDivider().padding(.leading, 52)
                                }
                                let checked = quickScan.selectedUnusedAppIDs.contains(app.id)
                                HStack(spacing: 10) {
                                    MinimalCheckbox(isChecked: checked) {
                                        withAnimation(BrimTheme.snappySpring) {
                                            quickScan.toggleUnusedApp(id: app.id)
                                        }
                                    }
                                    AppIconImage(path: app.url.path, size: 26)
                                    VStack(alignment: .leading, spacing: 1.5) {
                                        Text(app.name)
                                            .font(.system(size: 12.5, weight: .medium))
                                            .lineLimit(1)
                                        Text(lastUsedLabel(for: app.lastUsedDate))
                                            .font(.system(size: 11))
                                            .foregroundStyle(.tertiary)
                                    }
                                    Spacer()
                                    if app.isSizeLoaded {
                                        Text(ByteFormat.string(app.sizeBytes))
                                            .font(.system(size: 11.5, weight: .medium))
                                            .foregroundStyle(.secondary)
                                            .monospacedDigit()
                                    }
                                    Button {
                                        onNavigate(.applications, app)
                                    } label: {
                                        Text("Inspect")
                                            .font(.system(size: 11, weight: .medium))
                                            .padding(.horizontal, 9)
                                            .padding(.vertical, 4.5)
                                    }
                                    .buttonStyle(BrimSubtleButtonStyle(cornerRadius: 6, hoverFillOpacity: 0.11, restingFillOpacity: 0.05, showHoverBorder: true))
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 8)
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    withAnimation(BrimTheme.snappySpring) {
                                        quickScan.toggleUnusedApp(id: app.id)
                                    }
                                }
                            }

                            HairlineDivider().padding(.leading, 52)
                            HStack {
                                Spacer()
                                Button {
                                    onNavigate(.applications, nil)
                                } label: {
                                    Text("Open Applications")
                                        .font(.system(size: 11.5, weight: .medium))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                }
                                .buttonStyle(BrimSubtleButtonStyle(cornerRadius: 7, hoverFillOpacity: 0.10, restingFillOpacity: 0.05, showHoverBorder: true))
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 9)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .background(stale.isEmpty ? Color.clear : unusedTint.opacity(0.03))
                    .transition(.opacity)
                }
            }
        }
    }

    // MARK: - Bottom Action Bar

    private var bottomActionBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(hasAnythingToClean ? "Ready for Cleanup" : "Nothing Selected for Cleanup")
                    .font(.system(size: 12.5, weight: .semibold))
                Text(bottomSummarySubtitle)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            Spacer()

            Button {
                if junkCleaner.quickScanSelectedCount > 0 || !selectedUnusedApps.isEmpty {
                    showCleanupConfirmation = true
                } else {
                    Task {
                        await quickScan.runCleanup(
                            memoryService: memoryService,
                            appScanner: appScanner,
                            junkCleaner: junkCleaner,
                            actionHUD: actionHUD
                        )
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    if quickScan.isCleaning {
                        BrimActivityLoader(task: .clean, size: 14, lineWidth: 2.0)
                    } else {
                        Image(systemName: "wand.and.stars")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    Text(quickScan.isCleaning ? "Cleaning…" : cleanupButtonLabel)
                        .font(.system(size: 13, weight: .semibold))
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 8.5)
                .fixedSize()
            }
            .buttonStyle(BrimPrimaryButtonStyle())
            .disabled(!hasAnythingToClean || quickScan.isCleaning)
            .opacity((!hasAnythingToClean || quickScan.isCleaning) ? 0.42 : 1)
            .accessibilityLabel(cleanupButtonLabel)
            .accessibilityHint("Runs the selected Quick Scan cleanup actions safely")
        }
        .padding(.horizontal, 26)
        .padding(.vertical, 14)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.5))
    }

    // MARK: - Small UI Helpers

    private func categoryIconTile(systemImage: String, tint: Color, iconColor: Color) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(tint.opacity(0.14))
                .frame(width: 30, height: 30)
            Image(systemName: systemImage)
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(iconColor)
        }
    }

    private func chevronButton(for step: QuickScanStep, isExpanded: Bool) -> some View {
        Button {
            withAnimation(BrimTheme.smoothSpring) {
                quickScan.toggleSection(step)
            }
        } label: {
            Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.tertiary)
                .flipsForRightToLeftLayoutDirection(!isExpanded)
                .frame(width: 24, height: 24)
        }
        .buttonStyle(.plain)
    }

    private func miniMetric(_ title: String, _ value: String, tint: Color) -> some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(tint)
                .frame(width: 3, height: 18)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                Text(value)
                    .font(.system(size: 12, weight: .semibold))
                    .monospacedDigit()
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6.5)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(tint.opacity(0.08)))
    }

    private func triggerScan() {
        showAllJunkPreview = false
        Task {
            await quickScan.runScan(
                memoryService: memoryService,
                appScanner: appScanner,
                softwareUpdater: softwareUpdater,
                junkCleaner: junkCleaner
            )
        }
    }

    private func lastUsedLabel(for date: Date?) -> String {
        guard let date else { return "Not recently opened" }
        let days = max(1, Calendar.current.dateComponents([.day], from: date, to: Date()).day ?? 30)
        if days >= 365 {
            let yrs = days / 365
            return "Last used \(yrs) year\(yrs == 1 ? "" : "s") ago"
        }
        if days >= 60 {
            let months = days / 30
            return "Last used \(months) months ago"
        }
        return "Last used \(days) days ago"
    }

    private var cleanupButtonLabel: String {
        if quickScan.includeMemoryFlush && selectedUnusedApps.isEmpty && junkCleaner.quickScanSelectedCount == 0 {
            return BrimStrings.localized("action.refresh_caches")
        }
        return "Clean Up"
    }

    private var bottomSummarySubtitle: String {
        var items: [String] = []
        if quickScan.includeMemoryFlush {
            items.append("Refresh caches")
        }
        if junkCleaner.quickScanSelectedCount > 0 {
            items.append("Move \(ByteFormat.string(junkCleaner.quickScanSelectedBytes)) junk to Trash")
        }
        if !selectedUnusedApps.isEmpty {
            items.append("Uninstall \(selectedUnusedApps.count) app\(selectedUnusedApps.count == 1 ? "" : "s")")
        }
        return items.isEmpty ? "Select Memory, System Junk, or Unused Apps above." : items.joined(separator: " · ")
    }

    private var cleanupConfirmationMessage: String {
        var lines: [String] = []
        if quickScan.includeMemoryFlush {
            lines.append("• Ask macOS to release purgeable file caches")
        }
        if junkCleaner.quickScanSelectedCount > 0 {
            lines.append("• Move \(junkCleaner.quickScanSelectedCount) safe cache/log items (\(ByteFormat.string(junkCleaner.quickScanSelectedBytes))) to Trash")
        }
        if !selectedUnusedApps.isEmpty {
            let names = selectedUnusedApps.prefix(3).map(\.name).joined(separator: ", ")
            let more = selectedUnusedApps.count > 3 ? " and \(selectedUnusedApps.count - 3) more" : ""
            lines.append("• Move \(names)\(more) and leftovers safely to Trash")
        }
        lines.append("\nBrowsing history, logins, and macOS system files are never touched.")
        return lines.joined(separator: "\n")
    }
}
