import AppKit
import SwiftUI

struct MenuBarContentView: View {
    let memoryService: MemoryService
    @Environment(\.openWindow) private var openWindow

    private var snap: MemorySnapshot { memoryService.snapshot }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Brimless")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                Text("\(snap.usagePercent)% RAM")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            VStack(alignment: .leading, spacing: 6) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.primary.opacity(0.1))
                        Capsule()
                            .fill(snap.pressure == .critical ? Color.red : (snap.pressure == .warning ? Color.orange : Color(red: 0.20, green: 0.68, blue: 0.56)))
                            .frame(width: max(6, geo.size.width * snap.usageFraction))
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
                    .font(.system(size: 11))
                    .foregroundStyle(Color(red: 0.16, green: 0.67, blue: 0.50))
            }

            Button {
                Task { await memoryService.flushMemory() }
            } label: {
                HStack {
                    Spacer()
                    if memoryService.isFlushing {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "wind")
                            .font(.system(size: 11.5, weight: .semibold))
                    }
                    Text(memoryService.isFlushing ? "Flushing…" : "Flush Memory")
                        .font(.system(size: 12.5, weight: .semibold))
                    Spacer()
                }
                .padding(.vertical, 7)
                .foregroundStyle(Color(nsColor: .windowBackgroundColor))
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color.primary)
                )
            }
            .buttonStyle(.plain)
            .disabled(memoryService.isFlushing)

            HairlineDivider()

            VStack(spacing: 4) {
                menuActionRow(title: "Open Brimless", icon: "macwindow") {
                    openWindow(id: "main")
                    NSApp.activate(ignoringOtherApps: true)
                }
                menuActionRow(title: "Quit Brimless", icon: "power") {
                    NSApp.terminate(nil)
                }
            }
        }
        .padding(14)
        .frame(width: 248)
    }

    private func menuActionRow(title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .frame(width: 16)
                Text(title)
                    .font(.system(size: 12.5))
                Spacer()
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
