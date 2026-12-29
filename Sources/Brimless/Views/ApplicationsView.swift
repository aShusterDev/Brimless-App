import AppKit
import SwiftUI

/// Isolated row view so hovering a single app never invalidates the parent list or re-sorts apps.
private struct AppListRowView: View {
    let app: InstalledApp
    let isSelected: Bool
    let isRunning: Bool
    let onSelect: () -> Void

    @ViewState private var isHovered = false

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 10) {
                AppIconImage(path: app.url.path, size: 28)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(app.name)
                            .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        if isRunning {
                            Circle()
                                .fill(BrimTheme.mint)
                                .frame(width: 6, height: 6)
                                .help("Currently running")
                        }
                    }
                    if let version = app.version {
                        Text("v\(version)")
                            .font(.system(size: 11))
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 8)

                if app.isSizeLoaded {
                    Text(ByteFormat.string(app.sizeBytes))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(isSelected ? BrimTheme.accentText : .secondary)
                        .monospacedDigit()
                } else {
                    Text("—")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.quaternary)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(
                        isSelected
                            ? BrimTheme.mint.opacity(0.14)
                            : (isHovered ? Color.primary.opacity(0.045) : Color.clear)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(isSelected ? BrimTheme.mint.opacity(0.24) : Color.clear, lineWidth: 1)
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(app.name)\(isRunning ? ", running" : "")")
        .accessibilityValue(app.isSizeLoaded ? ByteFormat.string(app.sizeBytes) : "Calculating size")
        .accessibilityHint("Inspects \(app.name) and its associated Library leftovers")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .onHover { hovering in
            isHovered = hovering
        }
    }
}

private struct AssociatedFileRowView: View {
    let item: AssociatedFileItem
    let onToggle: () -> Void

    @ViewState private var isHovered = false

    var body: some View {
        HStack(spacing: 11) {
            MinimalCheckbox(isChecked: item.isSelected, label: "Select \(item.name)", action: onToggle)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(item.name)
                        .font(.system(size: 12.5, weight: item.isMainBundle ? .semibold : .medium))
                        .lineLimit(1)

                    Text(item.category.rawValue)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(item.isMainBundle ? BrimTheme.accentText : .secondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(
                            Capsule().fill(item.isMainBundle ? BrimTheme.mint.opacity(0.14) : Color.primary.opacity(0.06))
                        )

                    if item.requiresAdmin {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 9.5))
                            .foregroundStyle(.tertiary)
                            .help("Requires administrator permission to move to Trash")
                    }
                }

                Text(item.displayPath)
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer(minLength: 8)

            if isHovered {
                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([item.url])
                } label: {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .padding(5)
                }
                .buttonStyle(.plain)
                .help("Reveal in Finder")
                .accessibilityLabel("Reveal \(item.name) in Finder")
            }

            Text(ByteFormat.string(item.sizeBytes))
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .frame(minWidth: 58, alignment: .trailing)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8.5)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(isHovered ? BrimTheme.mint.opacity(0.05) : Color.clear)
        )
        .contentShape(Rectangle())
        .onTapGesture(perform: onToggle)
        .onHover { hovering in
            isHovered = hovering
        }
    }
}

struct ApplicationsView: View {
    @Bindable var scanner: AppScannerService
    let actionHUD: ActionHUDService
    @ViewState private var showUninstallConfirmation = false

    var body: some View {
        BrimAmbientCanvas(includeBackdrop: false) {
            GeometryReader { geo in
                let isCompact = geo.size.width < 460

                if isCompact {
                    ZStack {
                        if scanner.selectedApp != nil {
                            inspectorPane(showBackButton: true)
                                .transition(.move(edge: .trailing).combined(with: .opacity))
                        } else {
                            appListPane
                                .transition(.move(edge: .leading).combined(with: .opacity))
                        }
                    }
                    .animation(BrimTheme.smoothSpring, value: scanner.selectedAppID)
                } else {
                    HStack(spacing: 0) {
                        appListPane
                            .frame(width: min(296, max(206, geo.size.width * 0.37)))

                        Rectangle()
                            .fill(Color.white.opacity(0.08))
                            .frame(width: 1)

                        inspectorPane(showBackButton: false)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            }
        }
        .focusable()
        .focusEffectDisabled()
        .onKeyPress(.upArrow) {
            scanner.stepSelection(by: -1)
            return .handled
        }
        .onKeyPress(.downArrow) {
            scanner.stepSelection(by: 1)
            return .handled
        }
        .onAppear {
            if scanner.apps.isEmpty && !scanner.isScanning {
                scanner.scanInstalledApps()
            }
        }
        .confirmationDialog(
            "Uninstall \(scanner.selectedApp?.name ?? "Application")?",
            isPresented: $showUninstallConfirmation,
            titleVisibility: .visible
        ) {
            Button("Move \(scanner.selectedAssociatedCount) Item\(scanner.selectedAssociatedCount == 1 ? "" : "s") to Trash", role: .destructive) {
                let appName = scanner.selectedApp?.name ?? "Application"
                Task {
                    actionHUD.begin(
                        title: "Uninstalling \(appName)…",
                        subtitle: "Moving app and leftovers safely to Trash",
                        icon: "trash"
                    )
                    if let summary = await scanner.uninstallSelectedItems() {
                        actionHUD.succeed(
                            title: "Uninstalled \(summary.appName)",
                            detail: "Cleared \(ByteFormat.string(summary.reclaimedBytes)) (\(summary.itemsTrashed) item\(summary.itemsTrashed == 1 ? "" : "s"))"
                        )
                    } else {
                        actionHUD.dismissImmediately()
                    }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            let runningNote = (scanner.selectedApp.map { scanner.isAppRunning($0) } == true)
                ? " after quitting the app"
                : ""
            Text("Selected files (\(ByteFormat.string(scanner.selectedAssociatedSize))) will be moved safely to Trash\(runningNote).")
        }
    }

    // MARK: - Left Pane: Installed Apps List

    private var appListPane: some View {
        let displayedApps = scanner.filteredApps

        return VStack(spacing: 0) {
            VStack(spacing: 10) {
                HStack {
                    Text(BrimStrings.localized("apps.title"))
                        .font(.system(size: 19, weight: .semibold))
                        .tracking(-0.3)
                    Spacer()
                    Button {
                        scanner.scanInstalledApps()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 12, weight: .medium))
                            .padding(6)
                    }
                    .buttonStyle(BrimSubtleButtonStyle(cornerRadius: 999, hoverFillOpacity: 0.12, restingFillOpacity: 0.05, showHoverBorder: true))
                    .help("Rescan installed applications")
                    .accessibilityLabel("Rescan installed applications")
                }

                HStack(spacing: 7) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 12))
                        .foregroundStyle(.tertiary)
                    TextField("Search apps…", text: $scanner.searchQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5))
                    if !scanner.searchQuery.isEmpty {
                        Button {
                            withAnimation(BrimTheme.snappySpring) {
                                scanner.searchQuery = ""
                            }
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(.tertiary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7.5)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Color.primary.opacity(0.05))
                )

                HStack {
                    Text("\(displayedApps.count) app\(displayedApps.count == 1 ? "" : "s")")
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                    Spacer()
                    Picker("Sort", selection: $scanner.sortOrder) {
                        ForEach(AppSortOrder.allCases) { order in
                            Text(order.rawValue).tag(order)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .controlSize(.small)
                    .frame(width: 96)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 22)
            .padding(.bottom, 12)

            HairlineDivider()

            if scanner.isScanning {
                Spacer()
                VStack(spacing: 12) {
                    BrimActivityLoader(task: .scan, size: 38, lineWidth: 3.0, icon: "square.grid.2x2")
                    Text(BrimStrings.localized("apps.scanning"))
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                Spacer()
            } else if displayedApps.isEmpty {
                Spacer()
                VStack(spacing: 6) {
                    Image(systemName: "app.dashed")
                        .font(.system(size: 24))
                        .foregroundStyle(.tertiary)
                    Text(scanner.searchQuery.isEmpty ? "No third-party apps found" : "No matching apps")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(displayedApps) { app in
                            AppListRowView(
                                app: app,
                                isSelected: scanner.selectedAppID == app.id,
                                isRunning: scanner.isAppRunning(app)
                            ) {
                                withAnimation(BrimTheme.snappySpring) {
                                    scanner.selectApp(app)
                                }
                            }
                        }
                    }
                    .padding(8)
                }
                .brimScrollIndicatorInset()
            }
        }
    }

    // MARK: - Right Pane: Inspector & Deep Leftover Cleaner

    @ViewBuilder
    private func inspectorPane(showBackButton: Bool) -> some View {
        if let app = scanner.selectedApp {
            VStack(spacing: 0) {
                selectedAppHeader(app, showBackButton: showBackButton)
                HairlineDivider()

                if let dropNotice = scanner.dropFeedbackMessage {
                    dropFeedbackBanner(dropNotice)
                        .padding(.horizontal, 22)
                        .padding(.top, 14)
                }

                if let error = scanner.errorMessage {
                    StatusBanner(icon: "exclamationmark.triangle.fill", text: error, tint: .red)
                        .padding(.horizontal, 22)
                        .padding(.top, 14)
                }

                if scanner.isScanningAssociated {
                    Spacer()
                    VStack(spacing: 12) {
                        BrimActivityLoader(task: .scan, size: 42, lineWidth: 3.0, icon: "magnifyingglass")
                        Text("Finding associated support files & caches…")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                } else {
                    associatedFilesList
                }

                HairlineDivider()
                uninstallActionBar(for: app)
            }
        } else {
            emptyInspectorState
        }
    }

    private func selectedAppHeader(_ app: InstalledApp, showBackButton: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if showBackButton {
                Button {
                    withAnimation(BrimTheme.smoothSpring) {
                        scanner.selectApp(nil)
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 11, weight: .semibold))
                            .flipsForRightToLeftLayoutDirection(true)
                        Text(BrimStrings.localized("apps.title"))
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundStyle(BrimTheme.accentText)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(BrimTheme.mint.opacity(0.13)))
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 14) {
                AppIconImage(path: app.url.path, size: 48)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text(app.name)
                            .font(.system(size: 18, weight: .semibold))
                            .tracking(-0.2)
                            .lineLimit(1)
                        if scanner.isAppRunning(app) {
                            Text(BrimStrings.localized("apps.running"))
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(BrimTheme.accentText)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2.5)
                                .background(Capsule().fill(BrimTheme.mint.opacity(0.15)))
                        }
                    }

                    HStack(spacing: 8) {
                        if let bid = app.bundleIdentifier {
                            Text(bid)
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        if let version = app.version {
                            Text("· v\(version)")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.tertiary)
                        }
                    }
                }

                Spacer(minLength: 8)

                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([app.url])
                } label: {
                    Image(systemName: "folder")
                        .font(.system(size: 12.5))
                        .padding(7)
                }
                .buttonStyle(BrimSubtleButtonStyle(cornerRadius: 8, hoverFillOpacity: 0.12, restingFillOpacity: 0.06, showHoverBorder: true))
                .help("Reveal application in Finder")
                .accessibilityLabel("Reveal \(app.name) in Finder")
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
    }

    private var associatedFilesList: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                let leftoverCount = max(0, scanner.associatedFiles.count - 1)
                Text("App Bundle + \(leftoverCount) Leftover Item\(leftoverCount == 1 ? "" : "s")")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                let allSelected = !scanner.associatedFiles.isEmpty && scanner.associatedFiles.allSatisfy(\.isSelected)
                Button {
                    withAnimation(BrimTheme.snappySpring) {
                        scanner.setAllAssociatedFilesSelected(!allSelected)
                    }
                } label: {
                    Text(allSelected ? "Deselect All" : "Select All")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(BrimTheme.accentText)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                }
                .buttonStyle(BrimSubtleButtonStyle(cornerRadius: 6, hoverFillOpacity: 0.09))
            }
            .padding(.horizontal, 22)
            .padding(.top, 14)
            .padding(.bottom, 10)

            ScrollView {
                LazyVStack(spacing: 4) {
                    ForEach(scanner.associatedFiles) { item in
                        AssociatedFileRowView(item: item) {
                            scanner.toggleAssociatedFile(id: item.id)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
            }
            .brimScrollIndicatorInset()
        }
    }

    private func uninstallActionBar(for app: InstalledApp) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(scanner.selectedAssociatedCount) item\(scanner.selectedAssociatedCount == 1 ? "" : "s") selected")
                    .font(.system(size: 12.5, weight: .semibold))
                Text("Reclaims \(ByteFormat.string(scanner.selectedAssociatedSize)) · Moved safely to Trash")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }

            Spacer()

            Button {
                showUninstallConfirmation = true
            } label: {
                HStack(spacing: 6) {
                    if scanner.isUninstalling {
                        BrimActivityLoader(task: .uninstall, size: 14, lineWidth: 2.0)
                    } else {
                        Image(systemName: "trash")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    Text(scanner.isUninstalling ? "Removing…" : "Uninstall")
                        .font(.system(size: 13, weight: .semibold))
                }
                .padding(.horizontal, 17)
                .padding(.vertical, 8.5)
            }
            .buttonStyle(BrimDestructiveButtonStyle())
            .disabled(scanner.selectedAssociatedCount == 0 || scanner.isUninstalling)
            .opacity((scanner.selectedAssociatedCount == 0 || scanner.isUninstalling) ? 0.45 : 1)
            .accessibilityLabel("Uninstall \(app.name)")
            .accessibilityHint("Moves \(scanner.selectedAssociatedCount) selected items safely to Trash")
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 14)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.5))
    }

    private func dropFeedbackBanner(_ text: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "shield.lefthalf.filled")
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(BrimTheme.amberText)
            Text(text)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(.primary)
            Spacer(minLength: 6)
            Button {
                withAnimation(BrimTheme.snappySpring) {
                    scanner.clearDropFeedback()
                }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(5)
            }
            .buttonStyle(BrimSubtleButtonStyle(cornerRadius: 6, hoverFillOpacity: 0.12))
            .help("Dismiss")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(BrimTheme.amber.opacity(0.12))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(BrimTheme.amber.opacity(0.28), lineWidth: 1)
        )
    }

    private var emptyInspectorState: some View {
        VStack(spacing: 16) {
            if let dropNotice = scanner.dropFeedbackMessage {
                dropFeedbackBanner(dropNotice)
                    .frame(maxWidth: 440)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }

            if let summary = scanner.lastSummary {
                StatusBanner(
                    icon: "checkmark.circle.fill",
                    text: "Moved \(summary.appName) (\(summary.itemsTrashed) item\(summary.itemsTrashed == 1 ? "" : "s"), \(ByteFormat.string(summary.reclaimedBytes))) to Trash.",
                    tint: BrimTheme.accentText
                )
                .frame(maxWidth: 440)
                .transition(.move(edge: .top).combined(with: .opacity))
            }

            VStack(spacing: 9) {
                Image(systemName: "square.stack.3d.up")
                    .font(.system(size: 34, weight: .light))
                    .foregroundStyle(BrimTheme.mintGradient)
                Text(BrimStrings.localized("apps.empty_title"))
                    .font(.system(size: 16.5, weight: .semibold))
                Text(BrimStrings.localized("apps.empty_subtitle"))
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 360)
            }
        }
        .padding(32)
    }
}
