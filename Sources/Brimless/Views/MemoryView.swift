import SwiftUI

struct MemoryView: View {
    let memoryService: MemoryService
    @ViewState private var hoveredPID: pid_t?
    @ViewState private var flushPulse = false

    private var snap: MemorySnapshot { memoryService.snapshot }

    private var statusColor: Color {
        switch snap.pressure {
        case .normal:
            return snap.usageFraction > 0.85 ? Color.orange : BrimTheme.mint
        case .warning:
            return Color.orange
        case .critical:
            return Color.red
        }
    }

    var body: some View {
        BrimAmbientCanvas {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    header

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

                    overviewCard
                    topConsumersSection
                }
                .padding(28)
                .animation(BrimTheme.smoothSpring, value: memoryService.lastFlush)
                .animation(BrimTheme.smoothSpring, value: memoryService.errorMessage)
            }
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Memory")
                    .font(.system(size: 25, weight: .semibold))
                    .tracking(-0.45)
                Text("Live physical memory usage and one-click cache flush.")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            pressurePill
        }
    }

    private var pressurePill: some View {
        HStack(spacing: 7) {
            ZStack {
                Circle()
                    .fill(statusColor.opacity(0.32))
                    .frame(width: 13, height: 13)
                Circle()
                    .fill(statusColor)
                    .frame(width: 7, height: 7)
            }
            Text("\(snap.pressure.rawValue) Pressure")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(snap.pressure == .normal ? BrimTheme.accentText : statusColor)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(
            Capsule()
                .fill(statusColor.opacity(0.11))
        )
        .overlay(
            Capsule()
                .strokeBorder(statusColor.opacity(0.22), lineWidth: 1)
        )
        .animation(BrimTheme.smoothSpring, value: snap.pressure)
    }

    private var overviewCard: some View {
        SubtleCard(padding: 24, accentGlow: true) {
            HStack(spacing: 30) {
                // Luminous circular gauge with ambient mint halo
                ZStack {
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [
                                    statusColor.opacity(memoryService.isFlushing ? 0.24 : 0.14),
                                    Color.clear
                                ],
                                center: .center,
                                startRadius: 24,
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

                    Circle()
                        .stroke(Color.primary.opacity(0.075), lineWidth: 12)

                    Circle()
                        .trim(from: 0, to: snap.usageFraction)
                        .stroke(
                            snap.pressure == .normal
                                ? AnyShapeStyle(BrimTheme.mintGradient)
                                : AnyShapeStyle(snap.pressure == .warning ? BrimTheme.warningGradient : BrimTheme.dangerGradient),
                            style: StrokeStyle(lineWidth: 12, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .shadow(color: statusColor.opacity(0.35), radius: 8, y: 2)
                        .animation(BrimTheme.gentleSpring, value: snap.usageFraction)

                    VStack(spacing: 3) {
                        Text("\(snap.usagePercent)%")
                            .font(.system(size: 33, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                            .animation(BrimTheme.smoothSpring, value: snap.usagePercent)

                        Text("\(ByteFormat.memoryString(snap.usedBytes)) used")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                            .contentTransition(.numericText())
                    }
                }
                .frame(width: 152, height: 152)
                .onChange(of: memoryService.isFlushing) { _, flushing in
                    flushPulse = flushing
                }

                // Breakdown + Flush action
                VStack(alignment: .leading, spacing: 18) {
                    LazyVGrid(
                        columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)],
                        alignment: .leading,
                        spacing: 13
                    ) {
                        metricCell(title: "App Memory", value: ByteFormat.memoryString(snap.appBytes), dot: BrimTheme.teal)
                        metricCell(title: "Wired", value: ByteFormat.memoryString(snap.wiredBytes), dot: Color(red: 0.56, green: 0.45, blue: 0.96))
                        metricCell(title: "Compressed", value: ByteFormat.memoryString(snap.compressedBytes), dot: Color(red: 0.98, green: 0.64, blue: 0.24))
                        metricCell(title: "Cached Files", value: ByteFormat.memoryString(snap.cachedFilesBytes), dot: BrimTheme.mint)
                    }

                    HairlineDivider()

                    HStack(spacing: 14) {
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

                        Spacer()

                        Button {
                            Task { await memoryService.flushMemory() }
                        } label: {
                            HStack(spacing: 7) {
                                if memoryService.isFlushing {
                                    ProgressView()
                                        .controlSize(.small)
                                } else {
                                    Image(systemName: "arrow.up.to.line.compact")
                                        .font(.system(size: 12.5, weight: .bold))
                                }
                                Text(memoryService.isFlushing ? "Flushing…" : "Flush Memory")
                                    .font(.system(size: 13, weight: .semibold))
                            }
                            .padding(.horizontal, 17)
                            .padding(.vertical, 9.5)
                        }
                        .buttonStyle(BrimPrimaryButtonStyle())
                        .disabled(memoryService.isFlushing)
                        .opacity(memoryService.isFlushing ? 0.78 : 1)
                    }
                }
            }
        }
    }

    private func metricCell(title: String, value: String, dot: Color) -> some View {
        HStack(spacing: 9) {
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(dot)
                .frame(width: 7, height: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                Text(value)
                    .font(.system(size: 14.5, weight: .semibold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
        }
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
                            runningAppRow(app: app, maxBytes: maxMem)
                        }
                    }
                }
            }
        }
    }

    private func runningAppRow(app: RunningAppMemory, maxBytes: UInt64) -> some View {
        let isHovered = hoveredPID == app.id
        let ratio = min(1.0, Double(app.memoryBytes) / Double(maxBytes))

        return HStack(spacing: 12) {
            AppIconImage(path: app.bundlePath, size: 28)

            VStack(alignment: .leading, spacing: 4) {
                Text(app.name)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.primary.opacity(0.065))
                        Capsule()
                            .fill(BrimTheme.mintGradient)
                            .frame(width: max(6, geo.size.width * ratio))
                            .animation(BrimTheme.gentleSpring, value: ratio)
                    }
                }
                .frame(height: 4)
            }

            Spacer(minLength: 16)

            if isHovered {
                Button("Quit") {
                    memoryService.terminateApp(pid: app.id)
                }
                .font(.system(size: 11.5, weight: .semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.red.opacity(0.13))
                )
                .foregroundStyle(.red)
                .buttonStyle(.plain)
                .transition(.scale(scale: 0.9).combined(with: .opacity))
            }

            Text(ByteFormat.memoryString(app.memoryBytes))
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .contentTransition(.numericText())
                .frame(width: 74, alignment: .trailing)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .background(isHovered ? BrimTheme.mint.opacity(0.055) : Color.clear)
        .contentShape(Rectangle())
        .onHover { hovering in
            withAnimation(BrimTheme.snappySpring) {
                hoveredPID = hovering ? app.id : (hoveredPID == app.id ? nil : hoveredPID)
            }
        }
    }
}
