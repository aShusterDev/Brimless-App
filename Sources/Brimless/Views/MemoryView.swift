import SwiftUI

struct MemoryView: View {
    let memoryService: MemoryService
    let systemHealth: SystemHealthService
    let actionHUD: ActionHUDService
    @ViewState private var flushPulse = false

    private var snap: MemorySnapshot { memoryService.snapshot }
    private var hw: BatteryThermalSnapshot { systemHealth.snapshot }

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
                let isCompact = geo.size.width < 560

                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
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
            }
        }
    }

    private var titleStack: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Memory")
                    .font(.system(size: 25, weight: .semibold))
                    .tracking(-0.45)
                Text("Live physical memory usage and one-click cache flush.")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 10)

            hardwareHealthPill
        }
    }

    private var hardwareHealthPill: some View {
        HStack(spacing: 10) {
            if hw.hasBattery {
                HStack(spacing: 5) {
                    Image(systemName: hw.isCharging ? "battery.100.bolt" : "battery.100")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(hw.isBatteryDegraded ? BrimTheme.amberText : BrimTheme.accentText)
                    if let health = hw.healthPercent {
                        Text("\(health)% Health")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.primary.opacity(0.9))
                            .monospacedDigit()
                    }
                    if let cycles = hw.cycleCount {
                        Text("· \(cycles) cycles")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    if let watts = hw.adapterWatts, hw.isPluggedIn {
                        Text("· \(watts)W")
                            .font(.system(size: 11))
                            .foregroundStyle(.tertiary)
                            .monospacedDigit()
                    }
                }

                Rectangle()
                    .fill(Color.primary.opacity(0.12))
                    .frame(width: 1, height: 13)
            }

            HStack(spacing: 4.5) {
                Image(systemName: hw.thermal.isElevated ? "flame.fill" : "thermometer.medium")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(hw.thermal.isElevated ? Color.orange : BrimTheme.accentText)
                Text(hw.thermal.rawValue)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(hw.thermal.isElevated ? Color.orange : BrimTheme.accentText)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(
            Capsule(style: .continuous)
                .fill(Color.primary.opacity(0.05))
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(Color.white.opacity(0.09), lineWidth: 1)
        )
        .help(hw.hasBattery ? "Battery maximum capacity, cycle count, and system thermal state" : "System thermal state")
    }

    private func overviewCard(isCompact: Bool) -> some View {
        SubtleCard(padding: isCompact ? 18 : 24, accentGlow: true, glowTint: statusColor) {
            if isCompact {
                VStack(spacing: 20) {
                    gaugeRing
                    breakdownAndAction(isCompact: true)
                }
            } else {
                HStack(spacing: 28) {
                    gaugeRing
                    breakdownAndAction(isCompact: false)
                }
            }
        }
    }

    private var gaugeRing: some View {
        ZStack {
            // Soft radial halo behind ring (matches active pressure color)
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            statusColor.opacity(memoryService.isFlushing ? 0.32 : 0.20),
                            statusColor.opacity(0.06),
                            Color.clear
                        ],
                        center: .center,
                        startRadius: 20,
                        endRadius: 88
                    )
                )
                .scaleEffect(memoryService.isFlushing && flushPulse ? 1.09 : 1.0)
                .animation(
                    memoryService.isFlushing
                        ? .easeInOut(duration: 0.9).repeatForever(autoreverses: true)
                        : BrimTheme.smoothSpring,
                    value: flushPulse
                )

            // Precision dashed outer brim ring (static, 0% CPU)
            Circle()
                .stroke(
                    Color.white.opacity(0.11),
                    style: StrokeStyle(lineWidth: 1.2, dash: [3, 6])
                )
                .frame(width: 158, height: 158)

            // Inner glass disc (lightweight translucent fill — avoids nested backdrop blur pass)
            Circle()
                .fill(Color(nsColor: .controlBackgroundColor).opacity(0.45))
                .frame(width: 120, height: 120)
                .overlay(
                    Circle()
                        .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
                )

            // Track
            Circle()
                .stroke(Color.primary.opacity(0.09), lineWidth: 12)
                .frame(width: 138, height: 138)

            // Luminous multi-stop gradient ring
            Circle()
                .trim(from: 0, to: snap.usageFraction)
                .stroke(
                    snap.pressure == .normal
                        ? AnyShapeStyle(BrimTheme.ringGradient)
                        : AnyShapeStyle(snap.pressure == .critical ? BrimTheme.dangerGradient : BrimTheme.warningGradient),
                    style: StrokeStyle(lineWidth: 12, lineCap: .round)
                )
                .frame(width: 138, height: 138)
                .rotationEffect(.degrees(-90))
                .shadow(color: statusColor.opacity(0.45), radius: 10, y: 2)
                .animation(BrimTheme.gentleSpring, value: snap.usageFraction)
                .animation(BrimTheme.smoothSpring, value: statusColor)

            VStack(spacing: 2.5) {
                Text("\(snap.usagePercent)%")
                    .font(.system(size: 30, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .animation(BrimTheme.smoothSpring, value: snap.usagePercent)

                Text("\(ByteFormat.memoryString(snap.usedBytes)) used")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .contentTransition(.numericText())

                HStack(spacing: 4.5) {
                    ZStack {
                        Circle()
                            .fill(statusColor.opacity(0.32))
                            .frame(width: 9, height: 9)
                        Circle()
                            .fill(statusColor)
                            .frame(width: 5, height: 5)
                    }
                    Text(snap.pressure.rawValue)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(pressureLabelColor)
                }
                .padding(.top, 2)
                .help("\(snap.pressure.rawValue) Memory Pressure")
                .animation(BrimTheme.smoothSpring, value: snap.pressure)
            }
        }
        .frame(width: 162, height: 162)
        .onChange(of: memoryService.isFlushing) { _, flushing in
            flushPulse = flushing
        }
    }

    private func breakdownAndAction(isCompact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            LazyVGrid(
                columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)],
                alignment: .leading,
                spacing: 10
            ) {
                metricTile(title: "App Memory", value: ByteFormat.memoryString(snap.appBytes), tint: BrimTheme.cyan)
                metricTile(title: "Wired", value: ByteFormat.memoryString(snap.wiredBytes), tint: BrimTheme.violet)
                metricTile(title: "Compressed", value: ByteFormat.memoryString(snap.compressedBytes), tint: BrimTheme.amber)
                metricTile(title: "Cached Files", value: ByteFormat.memoryString(snap.cachedFilesBytes), tint: BrimTheme.mint)
            }

            // Segmented Memory Composition Bar
            memoryCompositionBar

            HairlineDivider()

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    availableInfo
                    Spacer(minLength: 8)
                    flushButton
                }
                VStack(alignment: .leading, spacing: 12) {
                    availableInfo
                    flushButton
                }
            }
        }
    }

    private func metricTile(title: String, value: String, tint: Color) -> some View {
        HStack(spacing: 9) {
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(tint)
                .frame(width: 4.5, height: 24)
                .shadow(color: tint.opacity(0.45), radius: 4)

            VStack(alignment: .leading, spacing: 1.5) {
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Text(value)
                    .font(.system(size: 14, weight: .semibold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8.5)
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
        .frame(height: 6)
    }

    private var availableInfo: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Available: \(ByteFormat.memoryString(snap.availableBytes)) of \(ByteFormat.memoryString(snap.totalBytes))")
                .font(.system(size: 12.5, weight: .semibold))
                .monospacedDigit()
                .contentTransition(.numericText())
            if snap.swapUsedBytes > 0 {
                Text("Swap in use: \(ByteFormat.memoryString(snap.swapUsedBytes))")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            } else {
                Text("Flushing releases purgeable disk & inactive caches.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var flushButton: some View {
        Button {
            Task {
                actionHUD.begin(
                    title: "Flushing Memory…",
                    subtitle: "Releasing inactive & purgeable caches",
                    icon: "arrow.up.to.line.compact"
                )
                if let result = await memoryService.flushMemory() {
                    actionHUD.succeed(title: "Memory Flushed", detail: result.shortDetail)
                } else {
                    actionHUD.dismissImmediately()
                }
            }
        } label: {
            HStack(spacing: 7) {
                if memoryService.isFlushing {
                    BrimActivityLoader(task: .flush, size: 14, lineWidth: 2.0)
                } else {
                    Image(systemName: "arrow.up.to.line.compact")
                        .font(.system(size: 12.5, weight: .bold))
                }
                Text(memoryService.isFlushing ? "Flushing…" : "Flush Memory")
                    .font(.system(size: 13, weight: .semibold))
            }
            .padding(.horizontal, 17)
            .padding(.vertical, 9.5)
            .fixedSize()
        }
        .buttonStyle(BrimPrimaryButtonStyle())
        .disabled(memoryService.isFlushing)
        .opacity(memoryService.isFlushing ? 0.78 : 1)
    }

    private var topConsumersSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Active Applications")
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
