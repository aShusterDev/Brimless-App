import AppKit
import SwiftUI

private struct BigFileRowView: View {
    let item: BigFileItem
    let onToggle: () -> Void

    @ViewState private var isHovered = false

    private var sizeDifferenceTooltip: String {
        let alloc = ByteFormat.string(item.allocatedBytes)
        let logical = ByteFormat.string(item.logicalBytes)
        if item.allocatedBytes != item.logicalBytes && item.logicalBytes > 0 {
            return "Disk footprint: \(alloc) allocated (Finder logical size: \(logical)). Brimless reports allocated blocks on disk."
        }
        return "Disk footprint: \(alloc) allocated on disk."
    }

    private var modifiedLabel: String? {
        guard let date = item.modifiedDate else { return nil }
        return Self.relativeFormatter.localizedString(for: date, relativeTo: Date())
    }

    private static let relativeFormatter: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .abbreviated
        return f
    }()

    var body: some View {
        HStack(spacing: 11) {
            MinimalCheckbox(isChecked: item.isSelected, label: "Select \(item.name)", action: onToggle)

            AppIconImage(path: item.url.path, size: 24)

            VStack(alignment: .leading, spacing: 2.5) {
                HStack(spacing: 6) {
                    Text(item.name)
                        .font(.system(size: 12.5, weight: .semibold))
                        .lineLimit(1)
                        .truncationMode(.middle)

                    Text(item.root.rawValue)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(item.root.isPersonal ? BrimTheme.amberText : BrimTheme.accentText)
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 2)
                        .background(
                            Capsule().fill(
                                item.root.isPersonal
                                    ? BrimTheme.amber.opacity(0.16)
                                    : BrimTheme.mint.opacity(0.14)
                            )
                        )
                }

                HStack(spacing: 6) {
                    Text(item.displayPath())
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    if let modifiedLabel {
                        Text("· \(modifiedLabel)")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.quaternary)
                            .fixedSize()
                    }
                }
            }

            Spacer(minLength: 8)

            Button {
                NSWorkspace.shared.activateFileViewerSelecting([item.url])
            } label: {
                Image(systemName: "folder")
                    .font(.system(size: 11))
                    .padding(5)
            }
            .buttonStyle(BrimSubtleButtonStyle(cornerRadius: 6, hoverFillOpacity: 0.12))
            .opacity(isHovered ? 1 : 0.65)
            .help("Reveal in Finder")
            .accessibilityLabel("Reveal \(item.name) in Finder")

            Text(ByteFormat.string(item.allocatedBytes > 0 ? item.allocatedBytes : item.logicalBytes))
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(item.isSelected ? BrimTheme.accentText : .primary.opacity(0.90))
                .monospacedDigit()
                .frame(minWidth: 66, alignment: .trailing)
                .help(sizeDifferenceTooltip)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(isHovered ? BrimTheme.mint.opacity(0.055) : Color.clear)
        )
        .contentShape(Rectangle())
        .onTapGesture(perform: onToggle)
        .onHover { isHovered = $0 }
    }
}

struct BigFilesView: View {
    @Bindable var service: BigFilesService
    let actionHUD: ActionHUDService

    @ViewState private var showTrashConfirmation = false
    @ViewState private var showCoveragePopover = false

    var body: some View {
        BrimAmbientCanvas(includeBackdrop: false) {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        header
                        scanMoreFoldersCard
                        coverageInfoBar

                        if let result = service.lastTrashResult, result.trashedCount > 0 {
                            StatusBanner(
                                icon: "checkmark.circle.fill",
                                text: "Moved \(result.trashedCount) file\(result.trashedCount == 1 ? "" : "s") (\(ByteFormat.string(result.reclaimedBytes))) safely to Trash.",
                                tint: BrimTheme.accentText
                            )
                            .transition(.move(edge: .top).combined(with: .opacity))
                        }

                        if !service.deniedRoots.isEmpty {
                            permissionDeniedNotice
                        }

                        if service.isScanning {
                            scanningCard
                        } else if service.displayedItems.isEmpty {
                            emptyStateCard
                        } else {
                            resultsCard
                        }
                    }
                    .padding(28)
                    .animation(BrimTheme.smoothSpring, value: service.lastTrashResult)
                    .animation(BrimTheme.smoothSpring, value: service.deniedRoots)
                }
                .brimScrollIndicatorInset()

                if !service.items.isEmpty {
                    HairlineDivider()
                    bottomBar
                }
            }
        }
        .onAppear {
            if !service.hasScanned && !service.isScanning {
                service.scan()
            }
        }
        .confirmationDialog(
            "Move \(service.selectedCount) File\(service.selectedCount == 1 ? "" : "s") to Trash?",
            isPresented: $showTrashConfirmation,
            titleVisibility: .visible
        ) {
            Button("Move \(ByteFormat.string(service.selectedBytes)) to Trash", role: .destructive) {
                let count = service.selectedCount
                Task {
                    actionHUD.begin(
                        title: "Moving Big Files to Trash…",
                        subtitle: "Sending \(count) selected item\(count == 1 ? "" : "s") safely to Trash",
                        icon: "trash",
                        task: .uninstall
                    )
                    if let result = await service.trashSelectedItems(), result.trashedCount > 0 {
                        actionHUD.succeed(
                            title: "Moved to Trash",
                            detail: "\(result.trashedCount) file\(result.trashedCount == 1 ? "" : "s") · \(ByteFormat.string(result.reclaimedBytes))"
                        )
                    } else {
                        actionHUD.dismissImmediately()
                    }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Selected files (\(ByteFormat.string(service.selectedBytes))) will be moved to your Trash. Nothing is permanently deleted — you can restore them from Trash anytime.")
        }
    }

    // MARK: - Header

    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
                headerTitle
                Spacer(minLength: 12)
                headerControls
            }
            VStack(alignment: .leading, spacing: 10) {
                headerTitle
                headerControls
            }
        }
    }

    private var headerTitle: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(BrimStrings.localized("big_files.title"))
                .font(.system(size: 25, weight: .semibold))
                .tracking(-0.45)
            Text(BrimStrings.localized("big_files.subtitle"))
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
        }
    }

    private var headerControls: some View {
        HStack(spacing: 8) {
            if service.isScanning {
                Button {
                    service.cancelScan()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "xmark")
                            .font(.system(size: 11, weight: .semibold))
                        Text("Cancel")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6.5)
                }
                .buttonStyle(BrimSubtleButtonStyle(cornerRadius: 8, hoverFillOpacity: 0.14, restingFillOpacity: 0.08, showHoverBorder: true))
                .accessibilityLabel("Cancel Big Files scan")
            } else {
                Button {
                    service.scan()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11.5, weight: .semibold))
                        Text("Rescan")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundStyle(BrimTheme.accentText)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6.5)
                }
                .buttonStyle(BrimTintedPillButtonStyle(tint: BrimTheme.mint, cornerRadius: 8))
                .accessibilityLabel("Rescan Big Files")
            }
        }
    }

    // MARK: - Explicit Scan More Folders Bar

    private var scanMoreFoldersCard: some View {
        SubtleCard(padding: 14, accentGlow: !service.enabledPersonalRoots.isEmpty) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "folder.badge.plus")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(BrimTheme.accentText)
                    Text(BrimStrings.localized("big_files.scan_more_folders"))
                        .font(.system(size: 13, weight: .semibold))
                    Spacer()
                    Text("Never auto-selected · Trash only")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.tertiary)
                }

                Text("By default, Big Files checks App Caches, App Logs, and Xcode DerivedData with zero permission prompts. Click a personal folder below if you want to inspect it too.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)

                HStack(spacing: 8) {
                    ForEach(BigFilesScanRoot.personalRoots) { root in
                        personalFolderToggleButton(root)
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private func personalFolderToggleButton(_ root: BigFilesScanRoot) -> some View {
        let isEnabled = service.enabledPersonalRoots.contains(root)
        let isDenied = service.deniedRoots.contains(root)

        return Button {
            service.togglePersonalRoot(root)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: isDenied ? "lock.fill" : (isEnabled ? "checkmark.circle.fill" : "plus.circle"))
                    .font(.system(size: 11.5, weight: .semibold))
                Text(root.rawValue)
                    .font(.system(size: 12, weight: .semibold))
            }
            .foregroundStyle(
                isDenied
                    ? BrimTheme.amberText
                    : (isEnabled ? BrimTheme.accentText : .primary.opacity(0.88))
            )
            .padding(.horizontal, 11)
            .padding(.vertical, 6.5)
        }
        .buttonStyle(
            BrimTintedPillButtonStyle(
                tint: isDenied ? BrimTheme.amber : (isEnabled ? BrimTheme.mint : Color.white),
                cornerRadius: 8
            )
        )
        .disabled(service.isScanning)
        .accessibilityLabel("\(root.rawValue) folder")
        .accessibilityValue(isDenied ? "Access denied" : (isEnabled ? "Included" : "Not included"))
        .accessibilityHint("Includes or removes \(root.rawValue) from Big Files scanning")
    }

    // MARK: - Honest Coverage Bar (Single Help Icon -> Popover)

    private var coverageInfoBar: some View {
        HStack(spacing: 8) {
            Text(BrimStrings.localized("big_files.coverage_notice"))
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Button {
                showCoveragePopover.toggle()
            } label: {
                Image(systemName: "questionmark.circle")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(showCoveragePopover ? BrimTheme.accentText : .secondary)
                    .padding(3)
            }
            .buttonStyle(BrimSubtleButtonStyle(cornerRadius: 999, hoverFillOpacity: 0.12))
            .accessibilityLabel("About Big Files coverage and disk sizes")
            .accessibilityHint("Explains which folders are scanned and why Mail, Safari, and Photos are excluded")
            .popover(isPresented: $showCoveragePopover, arrowEdge: .bottom) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("What Big Files Scans")
                        .font(.system(size: 13, weight: .semibold))

                    Text("By default, Brimless scans App Caches, App Logs, and Xcode DerivedData with zero permission prompts. Downloads, Documents, and Desktop are only scanned when you click them above.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    Text("Why Mail, Safari & Photos Are Excluded")
                        .font(.system(size: 12, weight: .semibold))
                        .padding(.top, 2)

                    Text("Brimless never requests macOS Full Disk Access. Keeping Mail, Safari data, and Photos out of reach guarantees Brimless can never read or alter your private messages, browsing history, or photo library.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    HairlineDivider()

                    Text(BrimStrings.localized("big_files.disk_size_tooltip"))
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(16)
                .frame(width: 320)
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

    private var permissionDeniedNotice: some View {
        let names = BigFilesScanRoot.personalRoots
            .filter { service.deniedRoots.contains($0) }
            .map(\.rawValue)
            .joined(separator: ", ")

        return HStack(spacing: 10) {
            Image(systemName: "lock.shield")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(BrimTheme.amberText)

            Text("macOS permission wasn't granted for \(names), so Brimless skipped \(service.deniedRoots.count == 1 ? "it" : "them"). You can allow access anytime in System Settings.")
                .font(.system(size: 12))
                .foregroundStyle(.primary.opacity(0.90))

            Spacer(minLength: 8)

            Button("Privacy Settings") {
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_FilesAndFolders") {
                    NSWorkspace.shared.open(url)
                }
            }
            .buttonStyle(BrimTintedPillButtonStyle(tint: BrimTheme.amber, cornerRadius: 7))
            .font(.system(size: 11.5, weight: .semibold))
            .foregroundStyle(BrimTheme.amberText)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(BrimTheme.amber.opacity(0.11))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(BrimTheme.amber.opacity(0.28), lineWidth: 1)
        )
    }

    // MARK: - Scanning / Empty / Results

    private var scanningCard: some View {
        SubtleCard(padding: 36, accentGlow: true, glowTint: BrimTheme.cyan) {
            VStack(spacing: 12) {
                BrimActivityLoader(task: .scan, size: 54, lineWidth: 3.4, icon: "doc.text.magnifyingglass", showHalo: true)
                Text("Scanning \(service.currentScanningRoot?.rawValue ?? "folders") for files \(service.threshold.label)…")
                    .font(.system(size: 13.5, weight: .semibold))
                Text("\(service.scannedFileCount.formatted()) file\(service.scannedFileCount == 1 ? "" : "s") inspected so far · allocated disk size")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var emptyStateCard: some View {
        SubtleCard(padding: 34, accentGlow: true) {
            VStack(spacing: 11) {
                Image(systemName: "checkmark.seal")
                    .font(.system(size: 30, weight: .light))
                    .foregroundStyle(BrimTheme.mintGradient)
                Text("No Files Over \(service.threshold.label.replacingOccurrences(of: "+", with: ""))")
                    .font(.system(size: 15.5, weight: .semibold))
                Text("Nothing in your currently scanned folders exceeds \(service.threshold.label.replacingOccurrences(of: "+", with: "")).")
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                HStack(spacing: 8) {
                    if service.threshold != .mb50 {
                        Button {
                            service.setThreshold(.mb50)
                        } label: {
                            Text("Check 50 MB+")
                                .font(.system(size: 12, weight: .semibold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6.5)
                        }
                        .buttonStyle(BrimSubtleButtonStyle(cornerRadius: 8, hoverFillOpacity: 0.12, restingFillOpacity: 0.06, showHoverBorder: true))
                    }

                    if !service.enabledPersonalRoots.contains(.downloads) {
                        Button {
                            service.togglePersonalRoot(.downloads)
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "arrow.down.circle")
                                    .font(.system(size: 11.5, weight: .semibold))
                                Text("Scan Downloads")
                                    .font(.system(size: 12, weight: .semibold))
                            }
                            .foregroundStyle(BrimTheme.accentText)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6.5)
                        }
                        .buttonStyle(BrimTintedPillButtonStyle(tint: BrimTheme.mint, cornerRadius: 8))
                    }
                }
                .padding(.top, 4)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var resultsCard: some View {
        let rows = service.displayedItems
        let presentRoots = BigFilesScanRoot.allCases.filter { root in
            service.items.contains { $0.root == root }
        }

        return SubtleCard(padding: 0, accentGlow: false) {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Text("\(rows.count) big file\(rows.count == 1 ? "" : "s") · \(ByteFormat.string(rows.reduce(0) { $0 + $1.allocatedBytes }))")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()

                    Spacer()

                    Picker("Minimum size", selection: Binding(
                        get: { service.threshold },
                        set: { service.setThreshold($0) }
                    )) {
                        ForEach(BigFilesThreshold.allCases) { option in
                            Text(option.label).tag(option)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .controlSize(.small)
                    .frame(width: 92)
                    .help("Minimum file size to display")

                    if presentRoots.count > 1 {
                        Picker("Folder", selection: $service.filterRoot) {
                            Text("All Folders").tag(BigFilesScanRoot?.none)
                            ForEach(presentRoots) { root in
                                Text(root.rawValue).tag(BigFilesScanRoot?.some(root))
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .controlSize(.small)
                        .frame(width: 126)
                    }

                    Picker("Sort", selection: $service.sortOrder) {
                        ForEach(BigFilesSortOrder.allCases) { order in
                            Text(order.rawValue).tag(order)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .controlSize(.small)
                    .frame(width: 96)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)

                HairlineDivider()

                LazyVStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { idx, item in
                        if idx > 0 {
                            HairlineDivider().padding(.leading, 48)
                        }
                        BigFileRowView(item: item) {
                            service.toggleSelection(id: item.id)
                        }
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }

    // MARK: - Bottom Bar

    private var bottomBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(service.selectedCount) file\(service.selectedCount == 1 ? "" : "s") selected")
                    .font(.system(size: 12.5, weight: .semibold))
                Text(
                    service.selectedCount > 0
                        ? "Moves \(ByteFormat.string(service.selectedBytes)) safely to Trash"
                        : "Select any file above to move it to Trash"
                )
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .contentTransition(.numericText())
            }

            Spacer()

            if service.selectedCount > 0 {
                Button {
                    withAnimation(BrimTheme.snappySpring) {
                        service.clearSelection()
                    }
                } label: {
                    Text("Clear")
                        .font(.system(size: 12, weight: .medium))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7.5)
                }
                .buttonStyle(BrimSubtleButtonStyle(cornerRadius: 8, hoverFillOpacity: 0.12, restingFillOpacity: 0.06, showHoverBorder: true))
            }

            Button {
                showTrashConfirmation = true
            } label: {
                HStack(spacing: 6) {
                    if service.isTrashing {
                        BrimActivityLoader(task: .uninstall, size: 14, lineWidth: 2.0)
                    } else {
                        Image(systemName: "trash")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    Text(service.isTrashing ? "Moving…" : "Move to Trash")
                        .font(.system(size: 13, weight: .semibold))
                }
                .padding(.horizontal, 17)
                .padding(.vertical, 8.5)
                .fixedSize()
            }
            .buttonStyle(BrimDestructiveButtonStyle())
            .disabled(service.selectedCount == 0 || service.isTrashing)
            .opacity((service.selectedCount == 0 || service.isTrashing) ? 0.42 : 1)
            .accessibilityLabel("Move \(service.selectedCount) selected big files to Trash")
            .accessibilityHint("Moves selected files safely to Trash; nothing is permanently deleted")
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 14)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.5))
    }
}
