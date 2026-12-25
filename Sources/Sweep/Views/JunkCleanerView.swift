import AppKit
import SwiftUI

struct JunkCleanerView: View {
    let cleaner: JunkCleanerService
    @ViewState private var expandedGroups: Set<JunkCategoryKind> = [.userCaches]
    @ViewState private var showCleanConfirmation = false

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header

                    if let cleaned = cleaner.lastCleanedBytes {
                        StatusBanner(
                            icon: "checkmark.circle.fill",
                            text: "Cleaned \(cleaner.lastCleanedCount) item\(cleaner.lastCleanedCount == 1 ? "" : "s") and reclaimed \(ByteFormat.string(cleaned)).",
                            tint: Color(red: 0.16, green: 0.67, blue: 0.50)
                        )
                    }

                    if cleaner.isScanning {
                        HStack {
                            Spacer()
                            ProgressView("Scanning caches, logs & Trash…")
                                .controlSize(.small)
                                .padding(.vertical, 48)
                            Spacer()
                        }
                    } else if cleaner.groups.isEmpty {
                        SubtleCard(padding: 36) {
                            VStack(spacing: 8) {
                                Image(systemName: "sparkles")
                                    .font(.system(size: 28, weight: .light))
                                    .foregroundStyle(.tertiary)
                                Text("Everything Looks Clean")
                                    .font(.system(size: 15, weight: .semibold))
                                Text("No cleanable caches, logs, or Trash items were found.")
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    } else {
                        VStack(spacing: 12) {
                            ForEach(cleaner.groups) { group in
                                categoryCard(group)
                            }
                        }
                    }
                }
                .padding(28)
            }

            if !cleaner.groups.isEmpty {
                HairlineDivider()
                bottomBar
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear {
            if cleaner.groups.isEmpty && !cleaner.isScanning {
                cleaner.scan()
            }
        }
        .confirmationDialog(
            "Clean Selected Items?",
            isPresented: $showCleanConfirmation,
            titleVisibility: .visible
        ) {
            Button("Clean \(ByteFormat.string(cleaner.totalSelectedBytes))", role: .destructive) {
                Task { await cleaner.cleanSelected() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Caches and logs are moved safely to Trash. Any selected Trash items will be permanently removed.")
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 4) {
                Text("System Junk")
                    .font(.system(size: 24, weight: .semibold))
                    .tracking(-0.4)
                Text("Safely review and clear user app caches, logs, and Trash.")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                cleaner.scan()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11.5, weight: .medium))
                    Text("Rescan")
                        .font(.system(size: 12, weight: .medium))
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color.primary.opacity(0.05))
                )
            }
            .buttonStyle(.plain)
            .disabled(cleaner.isScanning)
        }
    }

    private func categoryCard(_ group: JunkCategoryGroup) -> some View {
        let isExpanded = expandedGroups.contains(group.kind)

        return SubtleCard(padding: 0) {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    MinimalCheckbox(isChecked: group.allSelected) {
                        cleaner.toggleCategory(group.kind)
                    }

                    Image(systemName: group.kind.systemImage)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 24)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(group.kind.rawValue)
                            .font(.system(size: 13.5, weight: .semibold))
                        Text(group.kind.subtitle)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Text(ByteFormat.string(group.totalBytes))
                        .font(.system(size: 13, weight: .semibold))
                        .monospacedDigit()

                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            if isExpanded {
                                expandedGroups.remove(group.kind)
                            } else {
                                expandedGroups.insert(group.kind)
                            }
                        }
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.tertiary)
                            .rotationEffect(.degrees(isExpanded ? 90 : 0))
                            .frame(width: 24, height: 24)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)

                if isExpanded {
                    HairlineDivider()
                    VStack(spacing: 0) {
                        ForEach(Array(group.items.prefix(40).enumerated()), id: \.element.id) { idx, item in
                            if idx > 0 {
                                HairlineDivider().padding(.leading, 44)
                            }
                            HStack(spacing: 10) {
                                MinimalCheckbox(isChecked: item.isSelected) {
                                    cleaner.toggleItem(category: group.kind, itemID: item.id)
                                }
                                Text(item.name)
                                    .font(.system(size: 12))
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                Spacer()
                                Button {
                                    NSWorkspace.shared.activateFileViewerSelecting([item.url])
                                } label: {
                                    Image(systemName: "folder")
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(.tertiary)
                                }
                                .buttonStyle(.plain)
                                .help("Reveal in Finder")

                                Text(ByteFormat.string(item.sizeBytes))
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                                    .frame(width: 66, alignment: .trailing)
                            }
                            .padding(.horizontal, 18)
                            .padding(.vertical, 8)
                        }
                        if group.items.count > 40 {
                            Text("+ \(group.items.count - 40) more smaller items")
                                .font(.system(size: 11))
                                .foregroundStyle(.tertiary)
                                .padding(.vertical, 8)
                        }
                    }
                }
            }
        }
    }

    private var bottomBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(cleaner.totalSelectedCount) item\(cleaner.totalSelectedCount == 1 ? "" : "s") selected")
                    .font(.system(size: 12.5, weight: .medium))
                Text("Total to reclaim: \(ByteFormat.string(cleaner.totalSelectedBytes))")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            Spacer()

            Button {
                showCleanConfirmation = true
            } label: {
                HStack(spacing: 6) {
                    if cleaner.isCleaning {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Image(systemName: "sparkles")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    Text(cleaner.isCleaning ? "Cleaning…" : "Clean Selected")
                        .font(.system(size: 13, weight: .semibold))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .foregroundStyle(Color(nsColor: .windowBackgroundColor))
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary)
                )
            }
            .buttonStyle(.plain)
            .disabled(cleaner.totalSelectedCount == 0 || cleaner.isCleaning)
            .opacity((cleaner.totalSelectedCount == 0 || cleaner.isCleaning) ? 0.4 : 1)
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 14)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.45))
    }
}
