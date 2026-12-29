import AppKit
import SwiftUI

struct JunkCleanerView: View {
    let cleaner: JunkCleanerService
    let actionHUD: ActionHUDService
    @ViewState private var expandedGroups: Set<JunkCategoryKind> = [.userCaches]
    @ViewState private var expandedAllItemGroups: Set<JunkCategoryKind> = []
    @ViewState private var showCleanConfirmation = false
    @ViewState private var showEmptyTrashConfirmation = false

    var body: some View {
        BrimAmbientCanvas(includeBackdrop: false) {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        header

                        if let cleaned = cleaner.lastCleanedBytes {
                            StatusBanner(
                                icon: "checkmark.circle.fill",
                                text: "Moved \(cleaner.lastCleanedCount) item\(cleaner.lastCleanedCount == 1 ? "" : "s") (\(ByteFormat.string(cleaned))) safely to Trash.",
                                tint: BrimTheme.accentText
                            )
                            .transition(.move(edge: .top).combined(with: .opacity))
                        }

                        if cleaner.isScanning {
                            SubtleCard(padding: 40, accentGlow: true, glowTint: BrimTheme.cyan) {
                                VStack(spacing: 14) {
                                    BrimActivityLoader(task: .clean, size: 58, lineWidth: 3.6, icon: "sparkles", showHalo: true)
                                    Text(BrimStrings.localized("junk.scanning"))
                                        .font(.system(size: 13.5, weight: .semibold))
                                    Text(BrimStrings.localized("junk.scanning_note"))
                                        .font(.system(size: 12))
                                        .foregroundStyle(.secondary)
                                }
                                .frame(maxWidth: .infinity)
                            }
                        } else if cleaner.groups.isEmpty {
                            SubtleCard(padding: 38, accentGlow: true) {
                                VStack(spacing: 9) {
                                    Image(systemName: "sparkles")
                                        .font(.system(size: 30, weight: .light))
                                        .foregroundStyle(BrimTheme.mintGradient)
                                    Text(BrimStrings.localized("junk.clean_title"))
                                        .font(.system(size: 15.5, weight: .semibold))
                                    Text(BrimStrings.localized("junk.clean_subtitle"))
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

                                if cleaner.canReadTrash && cleaner.trashItemCount > 0 {
                                    trashCard
                                }
                            }
                        }
                    }
                    .padding(28)
                    .animation(BrimTheme.smoothSpring, value: cleaner.lastCleanedBytes)
                }
                .brimScrollIndicatorInset()

                if !cleaner.groups.isEmpty {
                    HairlineDivider()
                    bottomBar
                }
            }
        }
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
            Button("Move \(ByteFormat.string(cleaner.totalSelectedBytes)) to Trash", role: .destructive) {
                Task {
                    actionHUD.begin(
                        title: "Cleaning System Junk…",
                        subtitle: "Moving selected caches and logs to Trash",
                        icon: "sparkles"
                    )
                    if let res = await cleaner.cleanSelected() {
                        actionHUD.succeed(
                            title: "System Junk Cleaned",
                            detail: "Cleared \(ByteFormat.string(res.reclaimedBytes)) (\(res.removedCount) item\(res.removedCount == 1 ? "" : "s"))"
                        )
                    } else {
                        actionHUD.dismissImmediately()
                    }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Selected third-party caches and logs will be moved safely to Trash without touching system files.")
        }
        .confirmationDialog(
            "Empty Trash (\(ByteFormat.string(cleaner.trashBytes)))?",
            isPresented: $showEmptyTrashConfirmation,
            titleVisibility: .visible
        ) {
            Button("Permanently Empty Trash", role: .destructive) {
                Task {
                    actionHUD.begin(
                        title: "Emptying Trash…",
                        subtitle: "Reclaiming disk space from your Trash",
                        icon: "trash",
                        task: .uninstall
                    )
                    if let res = await cleaner.emptyTrash() {
                        actionHUD.succeed(
                            title: "Trash Emptied",
                            detail: "Reclaimed \(ByteFormat.string(res.reclaimedBytes)) (\(res.removedCount) item\(res.removedCount == 1 ? "" : "s"))"
                        )
                    } else {
                        actionHUD.dismissImmediately()
                    }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Permanently removes \(cleaner.trashItemCount) item\(cleaner.trashItemCount == 1 ? "" : "s") currently in Trash — this cannot be undone.")
        }
    }

    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
                junkHeaderTitle
                Spacer(minLength: 12)
                junkHeaderActions
            }
            VStack(alignment: .leading, spacing: 10) {
                junkHeaderTitle
                junkHeaderActions
            }
        }
    }

    private var junkHeaderTitle: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(BrimStrings.localized("junk.title"))
                .font(.system(size: 25, weight: .semibold))
                .tracking(-0.45)
            Text(BrimStrings.localized("junk.subtitle"))
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
        }
    }

    private var junkHeaderActions: some View {
        HStack(spacing: 8) {
            if !cleaner.groups.isEmpty {
                Button {
                    withAnimation(BrimTheme.snappySpring) {
                        cleaner.setAllSelected(!cleaner.allItemsSelected)
                    }
                } label: {
                    Text(cleaner.allItemsSelected ? "Deselect All" : "Select All")
                        .font(.system(size: 12, weight: .medium))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6.5)
                }
                .buttonStyle(BrimSubtleButtonStyle(cornerRadius: 8, hoverFillOpacity: 0.12, restingFillOpacity: 0.06, showHoverBorder: true))
            }
            Button {
                cleaner.scan()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11.5, weight: .semibold))
                    Text(BrimStrings.localized("action.rescan"))
                        .font(.system(size: 12, weight: .semibold))
                }
                .foregroundStyle(BrimTheme.accentText)
                .padding(.horizontal, 12)
                .padding(.vertical, 6.5)
            }
            .buttonStyle(BrimTintedPillButtonStyle(tint: BrimTheme.mint, cornerRadius: 8))
            .disabled(cleaner.isScanning)
        }
    }

    private func categoryCard(_ group: JunkCategoryGroup) -> some View {
        let isExpanded = expandedGroups.contains(group.kind)

        return SubtleCard(padding: 0, accentGlow: isExpanded) {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    MinimalCheckbox(isChecked: group.allSelected, isMixed: group.isPartiallySelected, label: "Select all in \(group.kind.rawValue)") {
                        cleaner.toggleCategory(group.kind)
                    }

                    ZStack {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(BrimTheme.mint.opacity(0.13))
                            .frame(width: 30, height: 30)
                        Image(systemName: group.kind.systemImage)
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(BrimTheme.accentText)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(group.kind.rawValue)
                                .font(.system(size: 13.5, weight: .semibold))
                            if group.kind.isExcludedFromQuickScan {
                                Text(BrimStrings.localized("junk.dev_caches_opt_in"))
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(BrimTheme.amberText)
                                    .padding(.horizontal, 6.5)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(BrimTheme.amber.opacity(0.16)))

                                BrimHelpPopoverButton(
                                    label: "About Developer Caches",
                                    hint: "Explains which developer package caches are included and why they stay opt-in"
                                ) {
                                    Text(BrimStrings.localized("junk.dev_caches_title"))
                                        .font(.system(size: 13, weight: .semibold))
                                    Text("Includes Homebrew, npm, Yarn, pnpm, pip, Gradle, and Cargo caches. Every item moves safely to Trash and is excluded from Quick Scan so active builds are never disrupted unexpectedly.")
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                        Text(group.kind.subtitle)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Text(ByteFormat.string(group.totalBytes))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(BrimTheme.accentText)
                        .monospacedDigit()

                    Button {
                        withAnimation(BrimTheme.smoothSpring) {
                            if isExpanded {
                                expandedGroups.remove(group.kind)
                            } else {
                                expandedGroups.insert(group.kind)
                            }
                        }
                    } label: {
                        Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.tertiary)
                            .flipsForRightToLeftLayoutDirection(!isExpanded)
                            .frame(width: 24, height: 24)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isExpanded ? "Collapse \(group.kind.rawValue)" : "Expand \(group.kind.rawValue)")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)

                if isExpanded {
                    let previewLimit = 40
                    let isShowingAll = expandedAllItemGroups.contains(group.kind)
                    let displayedItems = isShowingAll ? group.items : Array(group.items.prefix(previewLimit))
                    let hiddenCount = max(0, group.items.count - previewLimit)

                    HairlineDivider()
                    VStack(spacing: 0) {
                        ForEach(Array(displayedItems.enumerated()), id: \.element.id) { idx, item in
                            if idx > 0 {
                                HairlineDivider().padding(.leading, 44)
                            }
                            HStack(spacing: 10) {
                                MinimalCheckbox(isChecked: item.isSelected, label: "Select \(item.name)") {
                                    cleaner.toggleItem(category: group.kind, itemID: item.id)
                                }
                                VStack(alignment: .leading, spacing: 1.5) {
                                    Text(item.name)
                                        .font(.system(size: 12))
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                    if group.kind == .developerCaches {
                                        Text(item.displayPath())
                                            .font(.system(size: 10.5))
                                            .foregroundStyle(.tertiary)
                                            .lineLimit(1)
                                            .truncationMode(.middle)
                                    }
                                }
                                Spacer()
                                Button {
                                    NSWorkspace.shared.activateFileViewerSelecting([item.url])
                                } label: {
                                    Image(systemName: "folder")
                                        .font(.system(size: 10.5))
                                        .padding(5)
                                }
                                .buttonStyle(BrimSubtleButtonStyle(cornerRadius: 6, hoverFillOpacity: 0.10))
                                .help("Reveal in Finder")
                                .accessibilityLabel("Reveal \(item.name) in Finder")

                                Text(ByteFormat.string(item.sizeBytes))
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                                    .frame(width: 66, alignment: .trailing)
                            }
                            .padding(.horizontal, 15)
                            .padding(.vertical, 7)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                cleaner.toggleItem(category: group.kind, itemID: item.id)
                            }
                        }

                        if hiddenCount > 0 {
                            HairlineDivider().padding(.leading, 44)
                            HStack {
                                Button {
                                    withAnimation(BrimTheme.smoothSpring) {
                                        if isShowingAll {
                                            expandedAllItemGroups.remove(group.kind)
                                        } else {
                                            expandedAllItemGroups.insert(group.kind)
                                        }
                                    }
                                } label: {
                                    HStack(spacing: 5) {
                                        Text(
                                            isShowingAll
                                                ? "Show fewer items"
                                                : "Show all items (+\(hiddenCount) more)"
                                        )
                                        .font(.system(size: 11.5, weight: .semibold))
                                        Image(systemName: isShowingAll ? "chevron.up" : "chevron.down")
                                            .font(.system(size: 9.5, weight: .bold))
                                    }
                                    .foregroundStyle(BrimTheme.accentText)
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 5.5)
                                }
                                .buttonStyle(BrimTintedPillButtonStyle(tint: BrimTheme.mint, cornerRadius: 999))
                                Spacer()
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                        }
                    }
                    .transition(.opacity)
                }
            }
        }
    }

    private var trashCard: some View {
        SubtleCard(padding: 0, accentGlow: false) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.orange.opacity(0.14))
                        .frame(width: 30, height: 30)
                    Image(systemName: "trash")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(BrimTheme.amberText)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(BrimStrings.localized("junk.trash_title"))
                        .font(.system(size: 13.5, weight: .semibold))
                    Text("\(cleaner.trashItemCount) item\(cleaner.trashItemCount == 1 ? "" : "s") currently waiting in ~/.Trash")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Text(ByteFormat.string(cleaner.trashBytes))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(BrimTheme.amberText)
                    .monospacedDigit()

                Button {
                    showEmptyTrashConfirmation = true
                } label: {
                    Text(cleaner.isEmptyingTrash ? "Emptying…" : "Empty Trash")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(BrimTheme.amberText)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 5.5)
                        .fixedSize()
                }
                .buttonStyle(BrimTintedPillButtonStyle(tint: BrimTheme.amber, cornerRadius: 8))
                .disabled(cleaner.isEmptyingTrash)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
        }
    }

    private var bottomBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(cleaner.totalSelectedCount) item\(cleaner.totalSelectedCount == 1 ? "" : "s") selected")
                    .font(.system(size: 12.5, weight: .semibold))
                Text("Total to move to Trash: \(ByteFormat.string(cleaner.totalSelectedBytes))")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }

            Spacer()

            Button {
                showCleanConfirmation = true
            } label: {
                HStack(spacing: 6) {
                    if cleaner.isCleaning {
                        BrimActivityLoader(task: .clean, size: 14, lineWidth: 2.0)
                    } else {
                        Image(systemName: "sparkles")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    Text(cleaner.isCleaning ? "Cleaning…" : "Clean Selected")
                        .font(.system(size: 13, weight: .semibold))
                }
                .padding(.horizontal, 17)
                .padding(.vertical, 8.5)
                .fixedSize()
            }
            .buttonStyle(BrimPrimaryButtonStyle())
            .disabled(cleaner.totalSelectedCount == 0 || cleaner.isCleaning)
            .opacity((cleaner.totalSelectedCount == 0 || cleaner.isCleaning) ? 0.42 : 1)
            .accessibilityLabel("Clean \(cleaner.totalSelectedCount) selected junk items")
            .accessibilityHint("Moves selected items safely to Trash")
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 14)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.5))
    }
}
