import AppKit
import SwiftUI

private struct CleanupHistoryRowView: View {
    let entry: CleanupHistoryEntry
    let canPutBack: Bool
    let onPutBack: () -> Void

    @ViewState private var isHovered = false

    private static let relativeFormatter: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .abbreviated
        return f
    }()

    private var revealURL: URL? {
        if entry.restoredAt != nil {
            let orig = URL(fileURLWithPath: entry.originalPath)
            return FileManager.default.fileExists(atPath: orig.path) ? orig : nil
        }
        if let trashed = entry.trashedPath, FileManager.default.fileExists(atPath: trashed) {
            return URL(fileURLWithPath: trashed)
        }
        return nil
    }

    var body: some View {
        HStack(spacing: 11) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(BrimTheme.mint.opacity(0.12))
                    .frame(width: 28, height: 28)
                Image(systemName: entry.source.systemImage)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(BrimTheme.accentText)
            }

            VStack(alignment: .leading, spacing: 2.5) {
                HStack(spacing: 6) {
                    Text(entry.itemName)
                        .font(.system(size: 12.5, weight: .semibold))
                        .lineLimit(1)
                        .truncationMode(.middle)

                    Text(entry.source.rawValue)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.primary.opacity(0.06)))
                }

                HStack(spacing: 6) {
                    Text(BrimStrings.ltrIsolate(entry.displayOriginalPath()))
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .environment(\.layoutDirection, .leftToRight)

                    Text("· \(Self.relativeFormatter.localizedString(for: entry.timestamp, relativeTo: Date()))")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.quaternary)
                        .fixedSize()
                }
            }

            Spacer(minLength: 8)

            if let url = revealURL {
                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([url])
                } label: {
                    Image(systemName: "folder")
                        .font(.system(size: 11))
                        .padding(5)
                }
                .buttonStyle(BrimSubtleButtonStyle(cornerRadius: 6, hoverFillOpacity: 0.12))
                .opacity(isHovered ? 1 : 0.65)
                .help("Reveal in Finder")
                .accessibilityLabel("Reveal \(entry.itemName) in Finder")
            }

            Text(ByteFormat.string(entry.sizeBytes))
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .frame(minWidth: 56, alignment: .trailing)

            if entry.restoredAt != nil {
                HStack(spacing: 4) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 10.5))
                    Text(BrimStrings.localized("history.restored"))
                        .font(.system(size: 11, weight: .semibold))
                }
                .foregroundStyle(BrimTheme.accentText)
                .padding(.horizontal, 9)
                .padding(.vertical, 4.5)
                .background(Capsule().fill(BrimTheme.mint.opacity(0.14)))
                .fixedSize()
            } else if canPutBack {
                Button(action: onPutBack) {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.uturn.backward")
                            .font(.system(size: 10, weight: .semibold))
                        Text(BrimStrings.localized("action.put_back"))
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(BrimTheme.accentText)
                    .padding(.horizontal, 9.5)
                    .padding(.vertical, 5)
                    .fixedSize()
                }
                .buttonStyle(BrimTintedPillButtonStyle(tint: BrimTheme.mint, cornerRadius: 7))
                .help("Move this item from Trash back to its original folder")
                .accessibilityLabel("Put back \(entry.itemName)")
                .accessibilityHint("Restores \(entry.itemName) from Trash to \(entry.displayOriginalPath())")
            } else {
                Text(BrimStrings.localized("history.not_in_trash"))
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.tertiary)
                    .padding(.horizontal, 8.5)
                    .padding(.vertical, 4.5)
                    .background(Capsule().fill(Color.primary.opacity(0.05)))
                    .help("This item is no longer in Trash (Trash may have been emptied)")
                    .fixedSize()
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(isHovered ? BrimTheme.mint.opacity(0.045) : Color.clear)
        )
        .onHover { isHovered = $0 }
    }
}

struct CleanupHistoryView: View {
    @Bindable var history: CleanupHistoryService
    let actionHUD: ActionHUDService

    @ViewState private var showClearConfirmation = false

    var body: some View {
        BrimAmbientCanvas(includeBackdrop: false) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header

                    if let status = history.statusBanner {
                        StatusBanner(icon: "checkmark.circle.fill", text: status, tint: BrimTheme.accentText)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                    if let error = history.errorBanner {
                        StatusBanner(icon: "info.circle.fill", text: error, tint: BrimTheme.amberText)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }

                    retentionInfoBar

                    if history.entries.isEmpty {
                        emptyStateCard
                    } else {
                        historyListCard
                    }
                }
                .padding(28)
                .animation(BrimTheme.smoothSpring, value: history.statusBanner)
                .animation(BrimTheme.smoothSpring, value: history.errorBanner)
            }
            .brimScrollIndicatorInset()
        }
        .onAppear {
            history.clearBanners()
        }
        .confirmationDialog(
            BrimStrings.localized("history.clear_confirm_title"),
            isPresented: $showClearConfirmation,
            titleVisibility: .visible
        ) {
            Button("Clear History Log", role: .destructive) {
                history.clearHistory()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Clears Brimless's local cleanup log without touching items already in Trash.")
        }
    }

    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
                headerTitle
                Spacer(minLength: 12)
                headerActions
            }
            VStack(alignment: .leading, spacing: 10) {
                headerTitle
                headerActions
            }
        }
    }

    private var headerTitle: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(BrimStrings.localized("history.title"))
                .font(.system(size: 25, weight: .semibold))
                .tracking(-0.45)
            Text(BrimStrings.localized("history.subtitle"))
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
        }
    }

    private var headerActions: some View {
        HStack(spacing: 8) {
            if !history.entries.isEmpty {
                Button {
                    showClearConfirmation = true
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "trash")
                            .font(.system(size: 11, weight: .semibold))
                        Text("Clear History")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6.5)
                }
                .buttonStyle(BrimSubtleButtonStyle(cornerRadius: 8, hoverFillOpacity: 0.12, restingFillOpacity: 0.06, showHoverBorder: true))
            }
        }
    }

    private var retentionInfoBar: some View {
        HStack(spacing: 8) {
            Text("Stored only on this Mac and auto-pruned after \(CleanupHistoryService.maxAgeDays) days or \(CleanupHistoryService.maxEntries) items.")
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
            Spacer(minLength: 8)
            if history.totalReclaimedBytes > 0 {
                Text("\(ByteFormat.string(history.totalReclaimedBytes)) moved to Trash")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(BrimTheme.accentText)
                    .monospacedDigit()
            }
            BrimHelpPopoverButton(
                label: "About Cleanup History storage and Put Back",
                hint: "Explains how the local history log works and how Put Back restores files"
            ) {
                Text("Local Cleanup Log & Put Back")
                    .font(.system(size: 13, weight: .semibold))
                Text("Brimless records each Trash move locally in ~/Library/Application Support/Brimless with private permissions (0600). Nothing is ever uploaded, and any item still in Trash can be restored to its original folder in one click.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8.5)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
        )
    }

    private var emptyStateCard: some View {
        SubtleCard(padding: 36, accentGlow: true) {
            VStack(spacing: 10) {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.system(size: 30, weight: .light))
                    .foregroundStyle(BrimTheme.mintGradient)
                Text("No Cleanup History Yet")
                    .font(.system(size: 15.5, weight: .semibold))
                Text("Whenever you move caches, apps, startup agents, or big files to Trash with Brimless, they will appear here so you can put them back if needed.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 400)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var historyListCard: some View {
        let rows = history.displayedEntries

        return SubtleCard(padding: 0, accentGlow: false) {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Text("\(rows.count) item\(rows.count == 1 ? "" : "s") recorded")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()

                    Spacer()

                    Picker("Source", selection: $history.filterSource) {
                        Text("All Sources").tag(CleanupSource?.none)
                        ForEach(CleanupSource.allCases) { source in
                            Text(source.rawValue).tag(CleanupSource?.some(source))
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .controlSize(.small)
                    .frame(width: 132)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)

                HairlineDivider()

                if rows.isEmpty {
                    Text("No items recorded for this filter.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                        .padding(24)
                        .frame(maxWidth: .infinity)
                } else {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(rows.enumerated()), id: \.element.id) { idx, entry in
                            if idx > 0 {
                                HairlineDivider().padding(.leading, 52)
                            }
                            CleanupHistoryRowView(
                                entry: entry,
                                canPutBack: history.canPutBack(entry)
                            ) {
                                let outcome = history.putBack(entry)
                                if case .restored = outcome {
                                    actionHUD.succeed(
                                        title: "Item Restored",
                                        detail: "Put \(entry.itemName) back in its original folder"
                                    )
                                }
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        }
    }
}
