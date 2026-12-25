import AppKit
import SwiftUI

enum SidebarDestination: String, CaseIterable, Identifiable {
    case memory = "Memory"
    case applications = "Applications"
    case junk = "System Junk"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .memory: return "memorychip"
        case .applications: return "square.grid.2x2"
        case .junk: return "sparkles"
        }
    }
}

struct ContentView: View {
    let memoryService: MemoryService
    let appScanner: AppScannerService
    let junkCleaner: JunkCleanerService

    @ViewState private var selection: SidebarDestination = .memory

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .frame(width: 208)

            Rectangle()
                .fill(Color.primary.opacity(0.08))
                .frame(width: 1)

            detailView
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 820, minHeight: 540)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            // App wordmark (spaced below macOS traffic lights)
            HStack(spacing: 9) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color.primary)
                        .frame(width: 24, height: 24)
                    Image(systemName: "square.2.layers.3d.top.filled")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color(nsColor: .windowBackgroundColor))
                }
                Text("Brimless")
                    .font(.system(size: 15, weight: .semibold))
                    .tracking(-0.3)
            }
            .padding(.horizontal, 18)
            .padding(.top, 36)
            .padding(.bottom, 22)

            VStack(spacing: 4) {
                ForEach(SidebarDestination.allCases) { item in
                    sidebarItem(item)
                }
            }
            .padding(.horizontal, 10)

            Spacer()

            VStack(alignment: .leading, spacing: 3) {
                Text(SystemInfo.chipName)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Text("\(ByteFormat.memoryString(memoryService.snapshot.totalBytes)) \(SystemInfo.isAppleSilicon ? "Unified Memory" : "Memory")")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.tertiary)
                    .monospacedDigit()
                Text("macOS \(ProcessInfo.processInfo.operatingSystemVersion.majorVersion).\(ProcessInfo.processInfo.operatingSystemVersion.minorVersion)")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.quaternary)
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 16)
        }
        .background(.ultraThinMaterial)
    }

    private func sidebarItem(_ item: SidebarDestination) -> some View {
        let isSelected = selection == item

        return Button {
            selection = item
        } label: {
            HStack(spacing: 9) {
                Image(systemName: item.icon)
                    .font(.system(size: 13.5, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? .primary : .secondary)
                    .frame(width: 18)

                Text(item.rawValue)
                    .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? .primary : .secondary)

                Spacer()

                badge(for: item)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isSelected ? Color.primary.opacity(0.09) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func badge(for item: SidebarDestination) -> some View {
        switch item {
        case .memory:
            Text("\(memoryService.snapshot.usagePercent)%")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.tertiary)
                .monospacedDigit()
        case .applications:
            if !appScanner.apps.isEmpty {
                Text("\(appScanner.apps.count)")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.tertiary)
                    .monospacedDigit()
            }
        case .junk:
            if junkCleaner.totalSelectedBytes > 0 {
                Text(ByteFormat.string(junkCleaner.totalSelectedBytes))
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.tertiary)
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
        case .junk:
            JunkCleanerView(cleaner: junkCleaner)
        }
    }
}
