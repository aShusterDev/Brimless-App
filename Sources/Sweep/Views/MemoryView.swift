import SwiftUI

struct MemoryView: View {
    let memoryService: MemoryService
    @ViewState private var hoveredPID: pid_t?

    private var snap: MemorySnapshot { memoryService.snapshot }

    private var ringColor: Color {
        switch snap.pressure {
        case .normal:
            return snap.usageFraction > 0.82 ? Color.orange : Color(red: 0.20, green: 0.68, blue: 0.56)
        case .warning:
            return Color.orange
        case .critical:
            return Color.red
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header

                if let result = memoryService.lastFlush {
                    StatusBanner(
                        icon: "checkmark.circle.fill",
                        text: result.headline,
                        tint: Color(red: 0.16, green: 0.67, blue: 0.50)
                    )
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }

                if let error = memoryService.errorMessage {
                    StatusBanner(
                        icon: "exclamationmark.triangle.fill",
                        text: error,
                        tint: .red
                    )
                }

                overviewCard
                topConsumersSection
            }
            .padding(28)
            .animation(.easeInOut(duration: 0.22), value: memoryService.lastFlush)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Memory")
                    .font(.system(size: 24, weight: .semibold, design: .default))
                    .tracking(-0.4)
                Text("Live physical memory usage and one-click cache flush.")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            pressurePill
        }
    }

    private var pressurePill: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(ringColor)
                .frame(width: 7, height: 7)
            Text("\(snap.pressure.rawValue) Pressure")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 5)
        .background(
            Capsule()
                .fill(Color.primary.opacity(0.05))
        )
    }

    private var overviewCard: some View {
        SubtleCard(padding: 24) {
            HStack(spacing: 30) {
                // Circular gauge
                ZStack {
                    Circle()
                        .stroke(Color.primary.opacity(0.07), lineWidth: 11)

                    Circle()
                        .trim(from: 0, to: snap.usageFraction)
                        .stroke(
                            ringColor,
                            style: StrokeStyle(lineWidth: 11, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .animation(.spring(response: 0.55, dampingFraction: 0.85), value: snap.usageFraction)

                    VStack(spacing: 3) {
                        Text("\(snap.usagePercent)%")
                            .font(.system(size: 32, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                        Text("\(ByteFormat.memoryString(snap.usedBytes)) used")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
                .frame(width: 148, height: 148)

                // Breakdown + Flush action
                VStack(alignment: .leading, spacing: 18) {
                    LazyVGrid(
                        columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)],
                        alignment: .leading,
                        spacing: 12
                    ) {
                        metricCell(title: "App Memory", value: ByteFormat.memoryString(snap.appBytes), dot: Color.accentColor)
                        metricCell(title: "Wired", value: ByteFormat.memoryString(snap.wiredBytes), dot: Color.purple.opacity(0.8))
                        metricCell(title: "Compressed", value: ByteFormat.memoryString(snap.compressedBytes), dot: Color.orange.opacity(0.85))
                        metricCell(title: "Cached Files", value: ByteFormat.memoryString(snap.cachedFilesBytes), dot: Color(red: 0.20, green: 0.68, blue: 0.56))
                    }

                    HairlineDivider()

                    HStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Available: \(ByteFormat.memoryString(snap.availableBytes)) of \(ByteFormat.memoryString(snap.totalBytes))")
                                .font(.system(size: 12.5, weight: .medium))
                                .monospacedDigit()
                            if snap.swapUsedBytes > 0 {
                                Text("Swap in use: \(ByteFormat.memoryString(snap.swapUsedBytes))")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            } else {
                                Text("Flushing clears purgeable disk & inactive caches.")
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
                                    Image(systemName: "wind")
                                        .font(.system(size: 12.5, weight: .semibold))
                                }
                                Text(memoryService.isFlushing ? "Flushing…" : "Flush Memory")
                                    .font(.system(size: 13, weight: .semibold))
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 9)
                            .foregroundStyle(Color(nsColor: .windowBackgroundColor))
                            .background(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(Color.primary)
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(memoryService.isFlushing)
                        .opacity(memoryService.isFlushing ? 0.75 : 1)
                    }
                }
            }
        }
    }

    private func metricCell(title: String, value: String, dot: Color) -> some View {
        HStack(spacing: 8) {
            Circle()
                .fill(dot)
                .frame(width: 7, height: 7)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                Text(value)
                    .font(.system(size: 14, weight: .semibold))
                    .monospacedDigit()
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
                                    .padding(.leading, 52)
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
            AppIconImage(path: app.bundlePath, size: 26)

            VStack(alignment: .leading, spacing: 3) {
                Text(app.name)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.primary.opacity(0.06))
                        Capsule()
                            .fill(Color.primary.opacity(0.28))
                            .frame(width: max(4, geo.size.width * ratio))
                    }
                }
                .frame(height: 3)
            }

            Spacer(minLength: 16)

            if isHovered {
                Button("Quit") {
                    memoryService.terminateApp(pid: app.id)
                }
                .font(.system(size: 11.5, weight: .medium))
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.red.opacity(0.12))
                )
                .foregroundStyle(.red)
                .buttonStyle(.plain)
            }

            Text(ByteFormat.memoryString(app.memoryBytes))
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .frame(width: 72, alignment: .trailing)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .background(isHovered ? Color.primary.opacity(0.03) : Color.clear)
        .contentShape(Rectangle())
        .onHover { hovering in
            hoveredPID = hovering ? app.id : (hoveredPID == app.id ? nil : hoveredPID)
        }
    }
}
