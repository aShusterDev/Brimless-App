import SwiftUI

struct MemoryView: View {
    let memoryService: MemoryService
    let actionHUD: ActionHUDService

    private var snap: MemorySnapshot { memoryService.snapshot }

    private var statusColor: Color {
        switch snap.pressure {
        case .normal: return BrimTheme.mint
        case .warning: return Color.orange
        case .critical: return Color.red
        }
    }

    private var pressureLabelColor: Color {
        switch snap.pressure {
        case .normal: return BrimTheme.accentText
        case .warning: return Color.orange
        case .critical: return Color.red
        }
    }

    var body: some View {
        BrimAmbientCanvas(includeBackdrop: false) {
            GeometryReader { geo in
                let isCompact = geo.size.width < 520

                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        titleStack

                        if let result = memoryService.lastFlush {
                            StatusBanner(
                                icon: "checkmark.circle.fill",
                                text: result.headline,
                                tint: BrimTheme.accentText
                            )
                            .transition(.asymmetric(
                                insertion: .move(edge: .top).combined(with: .opacity),
                                removal: .opacity
                            ))
                        }

                        if let error = memoryService.errorMessage {
                            StatusBanner(
                                icon: "exclamationmark.triangle.fill",
                                text: error,
                                tint: .red
                            )
                            .transition(.opacity)
                        }

                        overviewCard(isCompact: isCompact)
                        topConsumersSection
                    }
                    .padding(isCompact ? 18 : 26)
                    .animation(BrimTheme.smoothSpring, value: memoryService.lastFlush)
                    .animation(BrimTheme.smoothSpring, value: memoryService.errorMessage)
                }
                .brimScrollIndicatorInset()
            }
        }
    }

    private var titleStack: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(BrimStrings.localized("memory.title"))
                    .font(.system(size: 25, weight: .semibold))
                    .tracking(-0.45)
                Text(BrimStrings.localized("memory.subtitle"))
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            BrimHelpPopoverButton(
                label: "About macOS memory and Refresh Caches",
                hint: "Explains memory pressure, cached files, and what Refresh Caches does"
            ) {
                Text(BrimStrings.localized("memory.help_title"))
                    .font(.system(size: 13, weight: .semibold))
                Text("macOS keeps recently read files in Cached Files so apps reopen faster, and automatically releases them whenever active apps need RAM.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text("What Frees Real Memory")
                    .font(.system(size: 12, weight: .semibold))
                    .padding(.top, 2)
                Text("Quitting heavy apps in Active Applications is the real way to lower Elevated (>80%) or High (>90%) pressure. Refresh Caches only asks macOS to drop purgeable file caches.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func overviewCard(isCompact: Bool) -> some View {
        let tileColumns = isCompact
            ? [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
            : [
                GridItem(.flexible(), spacing: 10),
                GridItem(.flexible(), spacing: 10),
                GridItem(.flexible(), spacing: 10),
                GridItem(.flexible(), spacing: 10)
            ]

        return SubtleCard(padding: isCompact ? 16 : 20, accentGlow: true, glowTint: statusColor) {
            VStack(alignment: .leading, spacing: 14) {
                // Top pressure & usage headline row (no center ring — pressure leads immediately)
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        pressureHeadlineLeft
                        Spacer(minLength: 8)
                        availableHeadlineRight
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        pressureHeadlineLeft
                        availableHeadlineRight
                    }
                }

                // True 0-100% physical used-memory bar (App + Wired + Compressed)
                memoryCompositionBar

                // 4-column breakdown row (adapts to 2x2 on narrow widths)
                LazyVGrid(columns: tileColumns, alignment: .leading, spacing: 10) {
                    metricTile(title: BrimStrings.localized("memory.app_memory"), value: ByteFormat.memoryString(snap.appBytes), tint: BrimTheme.cyan)
                    metricTile(title: BrimStrings.localized("memory.wired"), value: ByteFormat.memoryString(snap.wiredBytes), tint: BrimTheme.violet)
                    metricTile(title: BrimStrings.localized("memory.compressed"), value: ByteFormat.memoryString(snap.compressedBytes), tint: BrimTheme.amber)
                    metricTile(title: BrimStrings.localized("memory.cached_files"), value: ByteFormat.memoryString(snap.cachedFilesBytes), tint: BrimTheme.mint)
                }

                HairlineDivider()

                // Compact secondary footer: calm one-sentence note + demoted Refresh Caches pill
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) {
                        footerNote
                        Spacer(minLength: 8)
                        flushButton
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        footerNote
                        flushButton
                    }
                }
            }
        }
    }

    private var pressureHeadlineLeft: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(snap.usagePercent)%")
                .font(.system(size: 28, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText())
                .animation(BrimTheme.smoothSpring, value: snap.usagePercent)

            HStack(spacing: 5) {
                ZStack {
                    Circle()
                        .fill(statusColor.opacity(0.32))
                        .frame(width: 9, height: 9)
                    Circle()
                        .fill(statusColor)
                        .frame(width: 5, height: 5)
                }
                Text(snap.pressure.rawValue)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(pressureLabelColor)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 3.5)
            .background(Capsule().fill(statusColor.opacity(0.14)))
            .overlay(Capsule().strokeBorder(statusColor.opacity(0.28), lineWidth: 1))
            .help("\(snap.pressure.rawValue) Memory Pressure")
            .animation(BrimTheme.smoothSpring, value: snap.pressure)

            Text("\(ByteFormat.memoryString(snap.usedBytes)) used of \(ByteFormat.memoryString(snap.totalBytes))")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .contentTransition(.numericText())
                .lineLimit(1)
        }
    }

    private var availableHeadlineRight: some View {
        HStack(spacing: 8) {
            Text("Available: \(ByteFormat.memoryString(snap.availableBytes))")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.primary.opacity(0.9))
                .monospacedDigit()
                .contentTransition(.numericText())
            if snap.swapUsedBytes > 0 {
                Text("· Swap \(ByteFormat.memoryString(snap.swapUsedBytes))")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
    }

    private func metricTile(title: String, value: String, tint: Color) -> some View {
        HStack(spacing: 9) {
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(tint)
                .frame(width: 4, height: 22)
                .shadow(color: tint.opacity(0.42), radius: 4)

            VStack(alignment: .leading, spacing: 1.5) {
                Text(title)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Text(value)
                    .font(.system(size: 13.5, weight: .semibold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(tint.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(tint.opacity(0.18), lineWidth: 1)
        )
    }

    /// True 0-100% physical used-memory bar (App + Wired + Compressed).
    /// Excludes purgeable Cached Files so 69% used visibly fills 69% of the track.
    private var memoryCompositionBar: some View {
        let total = max(Double(snap.totalBytes), 1)
        let rawApp = Double(snap.appBytes) / total
        let rawWired = Double(snap.wiredBytes) / total
        let rawComp = Double(snap.compressedBytes) / total
        let rawSum = rawApp + rawWired + rawComp
        let targetUsedFrac = snap.usageFraction
        let scale = rawSum > 0 ? (targetUsedFrac / rawSum) : 0

        let appFrac = rawApp * scale
        let wiredFrac = rawWired * scale
        let compFrac = rawComp * scale

        let segments: [(Color, Double)] = [
            (BrimTheme.cyan, appFrac),
            (BrimTheme.violet, wiredFrac),
            (BrimTheme.amber, compFrac)
        ].filter { $0.1 > 0.004 }

        return GeometryReader { geo in
            let w = geo.size.width
            let gap: CGFloat = 2
            let totalGap = CGFloat(max(0, segments.count - 1)) * gap
            let totalUsedWidth = max(0, w * targetUsedFrac)
            let drawableWidth = max(0, totalUsedWidth - totalGap)
            let sumVisible = max(segments.reduce(0) { $0 + $1.1 }, 0.0001)

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.primary.opacity(0.08))

                HStack(spacing: gap) {
                    ForEach(Array(segments.enumerated()), id: \.offset) { _, seg in
                        Capsule()
                            .fill(seg.0)
                            .frame(width: max(4, drawableWidth * (seg.1 / sumVisible)))
                    }
                }
                .animation(BrimTheme.gentleSpring, value: snap.usedBytes)
            }
        }
        .frame(height: 8)
    }

    private var footerNote: some View {
        Text(
            snap.swapUsedBytes > 0
                ? "Swap is active — quit heavy apps below to relieve memory pressure."
                : BrimStrings.localized("memory.footer_note")
        )
        .font(.system(size: 11.5))
        .foregroundStyle(.secondary)
    }

    private var flushButton: some View {
        Button {
            Task {
                actionHUD.begin(
                    title: "Refreshing Caches…",
                    subtitle: "Asking macOS to release purgeable file caches",
                    icon: "arrow.up.to.line.compact"
                )
                if let result = await memoryService.flushMemory() {
                    actionHUD.succeed(title: "Caches Refreshed", detail: result.shortDetail)
                } else {
                    actionHUD.dismissImmediately()
                }
            }
        } label: {
            HStack(spacing: 6) {
                if memoryService.isFlushing {
                    BrimActivityLoader(task: .flush, size: 13, lineWidth: 1.9)
                } else {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 11, weight: .semibold))
                }
                Text(memoryService.isFlushing ? BrimStrings.localized("action.refreshing") : BrimStrings.localized("action.refresh_caches"))
                    .font(.system(size: 12, weight: .semibold))
            }
            .foregroundStyle(BrimTheme.accentText)
            .padding(.horizontal, 12)
            .padding(.vertical, 6.5)
            .fixedSize()
        }
        .buttonStyle(BrimTintedPillButtonStyle(tint: BrimTheme.mint, cornerRadius: 8))
        .disabled(memoryService.isFlushing)
        .opacity(memoryService.isFlushing ? 0.72 : 1)
        .help("Nudges macOS to drop purgeable file caches.")
        .accessibilityLabel("Refresh Caches")
        .accessibilityHint("Nudges macOS to release purgeable file caches; quitting heavy apps frees active RAM")
    }

    private var topConsumersSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(BrimStrings.localized("memory.active_apps"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("Memory Footprint")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 2)

            SubtleCard(padding: 0) {
                if memoryService.topApps.isEmpty {
                    HStack {
                        Spacer()
                        Text("No active desktop applications found.")
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 24)
                        Spacer()
                    }
                } else {
                    VStack(spacing: 0) {
                        let maxMem = max(memoryService.topApps.first?.memoryBytes ?? 1, 1)
                        ForEach(Array(memoryService.topApps.enumerated()), id: \.element.id) { index, app in
                            if index > 0 {
                                HairlineDivider()
                                    .padding(.leading, 54)
                            }
                            RunningAppRowView(app: app, maxBytes: maxMem) {
                                memoryService.terminateApp(pid: app.id)
                            }
                        }
                    }
                }
            }
        }
    }
}

/// Isolated row view for Active Applications using the Morph Quit transition:
/// the trailing memory slot cross-fades cleanly into a frosted red Quit pill on hover
/// while the memory bar width stays 100% unchanged and the footprint peeks beside the name.
private struct RunningAppRowView: View {
    let app: RunningAppMemory
    let maxBytes: UInt64
    let onQuit: () -> Void

    @ViewState private var isHovered = false
    @ViewState private var isQuitHovered = false
    @ViewState private var isQuitPressed = false

    private var ratio: Double {
        min(1.0, Double(app.memoryBytes) / Double(maxBytes))
    }

    var body: some View {
        let memText = ByteFormat.memoryString(app.memoryBytes)

        HStack(spacing: 12) {
            AppIconImage(path: app.bundlePath, size: 28)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(app.name)
                        .font(.system(size: 13, weight: .medium))
                        .lineLimit(1)

                    Text("· \(memText)")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                        .lineLimit(1)
                        .opacity(isHovered ? 1 : 0)
                        .offset(x: isHovered ? 0 : -4)
                }

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.primary.opacity(0.08))
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [BrimTheme.mint, BrimTheme.cyan.opacity(0.85)],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: max(6, geo.size.width * ratio))
                            .animation(BrimTheme.gentleSpring, value: ratio)
                    }
                }
                .frame(height: 4.5)
            }

            // Fixed-width trailing slot: morphs smoothly between memory footprint and Quit pill
            ZStack(alignment: .trailing) {
                Text(memText)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .opacity(isHovered ? 0 : 1)
                    .scaleEffect(isHovered ? 0.88 : 1)

                Button(action: onQuit) {
                    Text("Quit")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(isQuitHovered ? Color(red: 1.0, green: 0.42, blue: 0.42) : .red)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 4.5)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(Color.red.opacity(isQuitHovered ? 0.24 : 0.14))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .strokeBorder(Color.red.opacity(isQuitHovered ? 0.48 : 0.30), lineWidth: 1)
                        )
                        .scaleEffect(isQuitPressed ? 0.94 : (isQuitHovered ? 1.03 : 1.0))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .opacity(isHovered ? 1 : 0)
                .scaleEffect(isHovered ? 1 : 0.88)
                .allowsHitTesting(isHovered)
                .onHover { isQuitHovered = $0 }
                .simultaneousGesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { _ in isQuitPressed = true }
                        .onEnded { _ in isQuitPressed = false }
                )
            }
            .frame(width: 76, height: 24, alignment: .trailing)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .background(isHovered ? BrimTheme.mint.opacity(0.065) : Color.clear)
        .contentShape(Rectangle())
        .animation(BrimTheme.snappySpring, value: isHovered)
        .animation(BrimTheme.snappySpring, value: isQuitHovered)
        .animation(BrimTheme.snappySpring, value: isQuitPressed)
        .onHover { hovering in
            isHovered = hovering
            if !hovering {
                isQuitHovered = false
                isQuitPressed = false
            }
        }
    }
}
