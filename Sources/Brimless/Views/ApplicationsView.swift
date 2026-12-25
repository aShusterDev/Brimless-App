import AppKit
import SwiftUI

struct ApplicationsView: View {
    @Bindable var scanner: AppScannerService
    @ViewState private var showUninstallConfirmation = false
    @ViewState private var quickUninstallTarget: InstalledApp?
    @ViewState private var hoveredFileID: String?
    @ViewState private var hoveredAppID: String?

    var body: some View {
        BrimAmbientCanvas {
            HStack(spacing: 0) {
                appListPane
                    .frame(width: 312)

                Rectangle()
                    .fill(Color.primary.opacity(0.08))
                    .frame(width: 1)

                inspectorPane
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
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
                Task { await scanner.uninstallSelectedItems() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            let runningNote = (scanner.selectedApp?.isRunning == true)
                ? " It is currently running and will be quit first."
                : ""
            Text("Selected files (\(ByteFormat.string(scanner.selectedAssociatedSize))) will be moved safely to your Trash.\(runningNote)")
        }
        .confirmationDialog(
            "Uninstall \(quickUninstallTarget?.name ?? "Application")?",
            isPresented: Binding(
                get: { quickUninstallTarget != nil },
                set: { if !$0 { quickUninstallTarget = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let target = quickUninstallTarget {
                Button("Move \(target.name) & Leftovers to Trash", role: .destructive) {
                    let appToRemove = target
                    quickUninstallTarget = nil
                    Task {
                        _ = await scanner.quickUninstall(
                            appURL: appToRemove.url,
                            appName: appToRemove.name,
                            bundleIdentifier: appToRemove.bundleIdentifier
                        )
                    }
                }
            }
            Button("Cancel", role: .cancel) {
                quickUninstallTarget = nil
            }
        } message: {
            let runningNote = (quickUninstallTarget?.isRunning == true)
                ? " It is currently running and will be quit first."
                : ""
            Text("The application and its ~/Library leftovers will be moved safely to Trash.\(runningNote)")
        }
    }

    // MARK: - Left Pane: Installed Apps List

    private var appListPane: some View {
        VStack(spacing: 0) {
            VStack(spacing: 10) {
                HStack {
                    Text("Applications")
                        .font(.system(size: 19, weight: .semibold))
                        .tracking(-0.3)
                    Spacer()
                    Button {
                        scanner.scanInstalledApps()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)
                            .padding(6)
                            .background(Circle().fill(Color.primary.opacity(0.05)))
                    }
                    .buttonStyle(.plain)
                    .help("Rescan installed applications")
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
                    Text("\(scanner.filteredApps.count) app\(scanner.filteredApps.count == 1 ? "" : "s")")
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
                ProgressView("Scanning Applications…")
                    .controlSize(.small)
                    .tint(BrimTheme.mint)
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                Spacer()
            } else if scanner.filteredApps.isEmpty {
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
                        ForEach(scanner.filteredApps) { app in
                            appRow(app)
                        }
                    }
                    .padding(8)
                }
            }
        }
    }

    private func appRow(_ app: InstalledApp) -> some View {
        let isSelected = scanner.selectedAppID == app.id
        let isHovered = hoveredAppID == app.id

        return Button {
            withAnimation(BrimTheme.smoothSpring) {
                scanner.selectApp(app)
            }
        } label: {
            HStack(spacing: 10) {
                AppIconImage(path: app.url.path, size: 28)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(app.name)
                            .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        if app.isRunning {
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

                Spacer(minLength: 6)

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

                Button {
                    quickUninstallTarget = app
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(isHovered || isSelected ? Color.red.opacity(0.85) : Color.secondary.opacity(0.5))
                        .frame(width: 24, height: 24)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(isHovered ? Color.red.opacity(0.11) : Color.clear)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Uninstall \(app.name)")
                .disabled(scanner.isUninstalling)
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
        .onHover { hovering in
            withAnimation(BrimTheme.snappySpring) {
                hoveredAppID = hovering ? app.id : (hoveredAppID == app.id ? nil : hoveredAppID)
            }
        }
    }

    // MARK: - Right Pane: Inspector & Deep Leftover Cleaner

    @ViewBuilder
    private var inspectorPane: some View {
        if let app = scanner.selectedApp {
            VStack(spacing: 0) {
                selectedAppHeader(app)
                HairlineDivider()

                if let error = scanner.errorMessage {
                    StatusBanner(icon: "exclamationmark.triangle.fill", text: error, tint: .red)
                        .padding(.horizontal, 22)
                        .padding(.top, 14)
                }

                if scanner.isScanningAssociated {
                    Spacer()
                    ProgressView("Finding associated support files & caches…")
                        .controlSize(.small)
                        .tint(BrimTheme.mint)
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                    Spacer()
                } else {
                    associatedFilesList
                }

                HairlineDivider()
                uninstallActionBar(for: app)
            }
            .transition(.opacity.combined(with: .offset(y: 4)))
        } else {
            emptyInspectorState
        }
    }

    private func selectedAppHeader(_ app: InstalledApp) -> some View {
        HStack(spacing: 14) {
            AppIconImage(path: app.url.path, size: 50)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(app.name)
                        .font(.system(size: 18.5, weight: .semibold))
                        .tracking(-0.2)
                    if app.isRunning {
                        Text("Running")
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

            Spacer()

            Button {
                NSWorkspace.shared.activateFileViewerSelecting([app.url])
            } label: {
                Image(systemName: "folder")
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                    .padding(7)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.primary.opacity(0.055))
                    )
            }
            .buttonStyle(.plain)
            .help("Reveal application in Finder")
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 18)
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
                Button(allSelected ? "Deselect All" : "Select All") {
                    withAnimation(BrimTheme.snappySpring) {
                        scanner.setAllAssociatedFilesSelected(!allSelected)
                    }
                }
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(BrimTheme.accentText)
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 22)
            .padding(.top, 14)
            .padding(.bottom, 10)

            ScrollView {
                LazyVStack(spacing: 4) {
                    ForEach(scanner.associatedFiles) { item in
                        associatedFileRow(item)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
            }
        }
    }

    private func associatedFileRow(_ item: AssociatedFileItem) -> some View {
        let isHovered = hoveredFileID == item.id

        return HStack(spacing: 11) {
            MinimalCheckbox(isChecked: item.isSelected) {
                scanner.toggleAssociatedFile(id: item.id)
            }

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
                .transition(.opacity)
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
        .onHover { hovering in
            withAnimation(BrimTheme.snappySpring) {
                hoveredFileID = hovering ? item.id : (hoveredFileID == item.id ? nil : hoveredFileID)
            }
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
                        ProgressView()
                            .controlSize(.small)
                            .tint(.white)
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
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 14)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.5))
    }

    private var emptyInspectorState: some View {
        VStack(spacing: 16) {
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
                Text("Select an Application")
                    .font(.system(size: 16.5, weight: .semibold))
                Text("Inspect any third-party app's caches, preferences, and support files before moving everything safely to Trash.")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 350)
            }
        }
        .padding(32)
    }
}
