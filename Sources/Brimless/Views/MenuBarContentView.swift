import AppKit
import SwiftUI

struct MenuBarContentView: View {
    let memoryService: MemoryService
    let updateService: UpdateService
    @Environment(\.openWindow) private var openWindow

    private var snap: MemorySnapshot { memoryService.snapshot }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                BrimlessLogoView(size: 22)
                Text("Brimless")
                    .font(.system(size: 13.5, weight: .semibold))
                Spacer()
                Text("\(snap.usagePercent)% RAM")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(BrimTheme.accentText)
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }

            VStack(alignment: .leading, spacing: 6) {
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
                .frame(height: 6.5)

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
            }

            Button {
                Task { await memoryService.flushMemory() }
            } label: {
                HStack(spacing: 6) {
                    Spacer()
                    if memoryService.isFlushing {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "arrow.up.to.line.compact")
                            .font(.system(size: 11.5, weight: .bold))
                    }
                    Text(memoryService.isFlushing ? "Flushing…" : "Flush Memory")
                        .font(.system(size: 12.5, weight: .semibold))
                    Spacer()
                }
                .padding(.vertical, 7.5)
            }
            .buttonStyle(BrimPrimaryButtonStyle())
            .disabled(memoryService.isFlushing)

            HairlineDivider()

            VStack(spacing: 3) {
                menuActionRow(title: "Open Brimless", icon: "macwindow") {
                    openWindow(id: "main")
                    NSApp.activate(ignoringOtherApps: true)
                }

                menuActionRow(
                    title: updateService.availableUpdate != nil
                        ? "Update Available (v\(updateService.availableUpdate!.version))"
                        : "Check for Updates…",
                    icon: "arrow.triangle.2.circlepath",
                    highlightColor: updateService.availableUpdate != nil ? BrimTheme.amberText : nil
                ) {
                    openWindow(id: "updates")
                    NSApp.activate(ignoringOtherApps: true)
                    Task { await updateService.checkForUpdates(silent: false) }
                }

                menuActionRow(title: "About Brimless", icon: "info.circle") {
                    openWindow(id: "about")
                    NSApp.activate(ignoringOtherApps: true)
                }

                menuActionRow(title: "Quit Brimless", icon: "power") {
                    NSApp.terminate(nil)
                }
            }
        }
        .padding(15)
        .frame(width: 262)
    }

    private func menuActionRow(
        title: String,
        icon: String,
        highlightColor: Color? = nil,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 11.5, weight: highlightColor != nil ? .semibold : .regular))
                    .foregroundStyle(highlightColor ?? .secondary)
                    .frame(width: 16)
                Text(title)
                    .font(.system(size: 12.5, weight: highlightColor != nil ? .semibold : .regular))
                    .foregroundStyle(highlightColor ?? .primary)
                Spacer()
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5.5)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(highlightColor != nil ? BrimTheme.amber.opacity(0.14) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
