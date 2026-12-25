import AppKit
import SwiftUI

/// Minimalist trash button that rests in calm neutral grey and smoothly animates to
/// red with a gentle lift & subtle tilt on hover.
private struct AnimatedTrashButton: View {
    let appName: String
    let disabled: Bool
    let action: () -> Void

    @ViewState private var isHovered = false
    @ViewState private var isPressed = false

    var body: some View {
        Button {
            action()
        } label: {
            Image(systemName: isHovered ? "trash.fill" : "trash")
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(isHovered ? Color.red : Color.secondary.opacity(0.68))
                .rotationEffect(.degrees(isHovered ? -8 : 0))
                .scaleEffect(isPressed ? 0.90 : (isHovered ? 1.07 : 1.0))
                .frame(width: 32, height: 32)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(isHovered ? Color.red.opacity(0.14) : Color.primary.opacity(0.055))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(isHovered ? Color.red.opacity(0.30) : Color.primary.opacity(0.08), lineWidth: 1)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.45 : 1)
        .help("Uninstall \(appName)")
        .animation(BrimTheme.snappySpring, value: isHovered)
        .animation(BrimTheme.snappySpring, value: isPressed)
        .onHover { hovering in
            isHovered = hovering
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in isPressed = true }
                .onEnded { _ in isPressed = false }
        )
    }
}

struct SoftwareUpdaterView: View {
    let updater: SoftwareUpdaterService
    let appScanner: AppScannerService
    let actionHUD: ActionHUDService

    @ViewState private var expandedFullLogIDs: Set<String> = []
    @ViewState private var uninstallTarget: AvailableAppUpdate?
    @ViewState private var uninstallBanner: String?

    var body: some View {
        BrimAmbientCanvas {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header

                    if let banner = uninstallBanner ?? updater.statusMessage {
                        StatusBanner(
                            icon: "checkmark.circle.fill",
                            text: banner,
                            tint: BrimTheme.accentText
                        )
                        .transition(.move(edge: .top).combined(with: .opacity))
                    }

                    if let err = updater.errorMessage {
                        StatusBanner(
                            icon: "exclamationmark.triangle.fill",
                            text: err,
                            tint: .orange
                        )
                        .transition(.opacity)
                    }

                    if updater.isChecking {
                        SubtleCard(padding: 40, accentGlow: true) {
                            VStack(spacing: 12) {
                                ProgressView()
                                    .controlSize(.regular)
                                    .tint(BrimTheme.mint)
                                Text("Checking installed apps for updates…")
                                    .font(.system(size: 14, weight: .semibold))
                                Text("Checking Mac App Store, Microsoft Office, Sparkle feeds, and Homebrew casks.")
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.center)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    } else if updater.updates.isEmpty {
                        upToDateCard
                    } else {
                        summaryStrip
                        VStack(spacing: 12) {
                            ForEach(updater.updates) { item in
                                updateCard(item)
                            }
                        }
                    }
                }
                .padding(28)
                .animation(BrimTheme.smoothSpring, value: updater.updates)
                .animation(BrimTheme.smoothSpring, value: updater.isChecking)
                .animation(BrimTheme.smoothSpring, value: updater.statusMessage)
                .animation(BrimTheme.smoothSpring, value: uninstallBanner)
            }
        }
        .onAppear {
            if updater.lastChecked == nil && !updater.isChecking {
                updater.checkForAppUpdates()
            }
        }
        .confirmationDialog(
            "Uninstall \(uninstallTarget?.appName ?? "Application")?",
            isPresented: Binding(
                get: { uninstallTarget != nil },
                set: { if !$0 { uninstallTarget = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let target = uninstallTarget {
                Button("Move \(target.appName) & Leftovers to Trash", role: .destructive) {
                    let appToRemove = target
                    uninstallTarget = nil
                    Task {
                        actionHUD.begin(
                            title: "Uninstalling \(appToRemove.appName)…",
                            subtitle: "Moving app and leftovers safely to Trash",
                            icon: "trash"
                        )
                        if let summary = await appScanner.quickUninstall(
                            appURL: appToRemove.appURL,
                            appName: appToRemove.appName,
                            bundleIdentifier: appToRemove.bundleIdentifier
                        ) {
                            updater.removeAppFromList(bundleIdentifier: appToRemove.bundleIdentifier)
                            uninstallBanner = "Moved \(summary.appName) (\(summary.itemsTrashed) item\(summary.itemsTrashed == 1 ? "" : "s"), \(ByteFormat.string(summary.reclaimedBytes))) to Trash."
                            actionHUD.succeed(
                                title: "Uninstalled \(summary.appName)",
                                detail: "Cleared \(ByteFormat.string(summary.reclaimedBytes)) (\(summary.itemsTrashed) item\(summary.itemsTrashed == 1 ? "" : "s"))"
                            )
                        } else {
                            actionHUD.dismissImmediately()
                        }
                    }
                }
            }
            Button("Cancel", role: .cancel) {
                uninstallTarget = nil
            }
        } message: {
            Text("The application and all its ~/Library support files will be moved safely to your Trash.")
        }
    }

    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
                headerTitle
                Spacer(minLength: 12)
                checkNowButton
            }
            VStack(alignment: .leading, spacing: 10) {
                headerTitle
                checkNowButton
            }
        }
    }

    private var headerTitle: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Software Updater")
                .font(.system(size: 25, weight: .semibold))
                .tracking(-0.45)
            Text("See which installed apps have new versions, review summarized changelogs, or uninstall unused apps.")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
        }
    }

    private var checkNowButton: some View {
        Button {
            uninstallBanner = nil
            updater.checkForAppUpdates()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 11.5, weight: .semibold))
                Text(updater.isChecking ? "Checking…" : "Check Now")
                    .font(.system(size: 12, weight: .semibold))
            }
            .foregroundStyle(BrimTheme.accentText)
            .padding(.horizontal, 12)
            .padding(.vertical, 6.5)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(BrimTheme.mint.opacity(0.13))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(BrimTheme.mint.opacity(0.26), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(updater.isChecking)
    }

    private var upToDateCard: some View {
        SubtleCard(padding: 42, accentGlow: true) {
            VStack(spacing: 11) {
                ZStack {
                    Circle()
                        .fill(BrimTheme.mint.opacity(0.16))
                        .frame(width: 60, height: 60)
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 30))
                        .foregroundStyle(BrimTheme.mintGradient)
                }

                Text("All Checked Apps Are Up to Date")
                    .font(.system(size: 16, weight: .semibold))

                if updater.checkedAppCount > 0 {
                    Text("Scanned \(updater.checkedAppCount) installed app\(updater.checkedAppCount == 1 ? "" : "s") across the Mac App Store, Sparkle feeds, Microsoft Office, and Homebrew.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 420)
                } else {
                    Text("No outdated third-party apps were detected.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var summaryStrip: some View {
        HStack(spacing: 10) {
            Image(systemName: "arrow.down.circle.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(BrimTheme.amber)
            Text("\(updater.updates.count) app update\(updater.updates.count == 1 ? "" : "s") available")
                .font(.system(size: 13, weight: .semibold))
            Text("· Scanned \(updater.checkedAppCount) apps")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(BrimTheme.amber.opacity(0.10))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(BrimTheme.amber.opacity(0.24), lineWidth: 1)
        )
    }

    private func updateCard(_ item: AvailableAppUpdate) -> some View {
        let isShowingFullLog = expandedFullLogIDs.contains(item.id)
        let isUpdating = updater.updatingAppIDs.contains(item.id)
        let allLines = item.changelogLines
        let displayedLines = isShowingFullLog ? allLines : item.summaryLines
        let extraCount = max(0, allLines.count - item.summaryLines.count)

        return SubtleCard(padding: 0, accentGlow: false) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 14) {
                    AppIconImage(path: item.appURL.path, size: 42)

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Text(item.appName)
                                .font(.system(size: 14.5, weight: .semibold))
                                .lineLimit(1)

                            Label(item.source.rawValue, systemImage: item.source.icon)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2.5)
                                .background(Capsule().fill(Color.primary.opacity(0.06)))
                        }

                        HStack(spacing: 8) {
                            Text(item.formattedVersionChange)
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(BrimTheme.amberText)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2.5)
                                .background(Capsule().fill(BrimTheme.amber.opacity(0.16)))
                                .monospacedDigit()

                            if let date = item.releaseDate {
                                Text(date.formatted(date: .abbreviated, time: .omitted))
                                    .font(.system(size: 11))
                                    .foregroundStyle(.tertiary)
                            }
                        }
                    }

                    Spacer(minLength: 10)

                    // Animated grey -> red uninstall trash button
                    AnimatedTrashButton(
                        appName: item.appName,
                        disabled: appScanner.isUninstalling || isUpdating
                    ) {
                        uninstallTarget = item
                    }

                    if item.source == .sparkle, let webURL = item.actionURL {
                        Button {
                            NSWorkspace.shared.open(webURL)
                        } label: {
                            Image(systemName: "globe")
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(.secondary)
                                .frame(width: 32, height: 32)
                                .background(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .fill(Color.primary.opacity(0.055))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                                )
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("Open \(item.appName) website")
                    }

                    Button {
                        Task {
                            if item.source == .homebrew {
                                actionHUD.begin(
                                    title: "Updating \(item.appName)…",
                                    subtitle: "Installing v\(item.latestVersion) directly",
                                    icon: "arrow.down.circle.fill"
                                )
                                let ok = await updater.performUpdate(for: item)
                                if ok {
                                    actionHUD.succeed(
                                        title: "Updated \(item.appName)",
                                        detail: "Now on v\(item.latestVersion)"
                                    )
                                } else {
                                    actionHUD.dismissImmediately()
                                }
                            } else {
                                _ = await updater.performUpdate(for: item)
                            }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            if isUpdating {
                                ProgressView()
                                    .controlSize(.small)
                            } else {
                                Image(systemName: actionIcon(for: item.source))
                                    .font(.system(size: 11.5, weight: .semibold))
                            }
                            Text(isUpdating ? "Updating…" : actionTitle(for: item.source))
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .padding(.horizontal, 13)
                        .padding(.vertical, 7.5)
                        .fixedSize()
                    }
                    .buttonStyle(BrimPrimaryButtonStyle(tint: BrimTheme.amberGradient, glowColor: BrimTheme.amber))
                    .disabled(isUpdating)
                }
                .padding(16)

                HairlineDivider()

                VStack(alignment: .leading, spacing: 8) {
                    Text(isShowingFullLog ? "Full Changelog" : "Summary")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)

                    if displayedLines.isEmpty {
                        Text("No changelog provided by the developer for this release.")
                            .font(.system(size: 12))
                            .foregroundStyle(.tertiary)
                            .italic()
                    } else {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(Array(displayedLines.enumerated()), id: \.offset) { _, line in
                                HStack(alignment: .top, spacing: 7) {
                                    Circle()
                                        .fill(BrimTheme.amber)
                                        .frame(width: 5, height: 5)
                                        .padding(.top, 5.5)
                                    Text(line)
                                        .font(.system(size: 12))
                                        .foregroundStyle(.primary.opacity(0.88))
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }

                        if extraCount > 0 {
                            Button {
                                withAnimation(BrimTheme.smoothSpring) {
                                    if isShowingFullLog {
                                        expandedFullLogIDs.remove(item.id)
                                    } else {
                                        expandedFullLogIDs.insert(item.id)
                                    }
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    Text(isShowingFullLog ? "Hide full changelog" : "Show full changelog (+\(extraCount) more)")
                                        .font(.system(size: 11.5, weight: .semibold))
                                    Image(systemName: isShowingFullLog ? "chevron.up" : "chevron.down")
                                        .font(.system(size: 9.5, weight: .bold))
                                }
                                .foregroundStyle(BrimTheme.amberText)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(
                                    Capsule()
                                        .fill(BrimTheme.amber.opacity(0.14))
                                )
                            }
                            .buttonStyle(.plain)
                            .padding(.top, 3)
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(BrimTheme.amber.opacity(0.04))
            }
        }
    }

    private func actionTitle(for source: AppUpdateSource) -> String {
        switch source {
        case .appStore: return "Open App Store"
        case .sparkle: return "Update in App"
        case .homebrew: return "Update"
        case .microsoft: return "Update Office"
        }
    }

    private func actionIcon(for source: AppUpdateSource) -> String {
        switch source {
        case .appStore: return "arrow.up.right"
        case .sparkle: return "arrow.up.forward.app"
        case .homebrew: return "arrow.down.circle.fill"
        case .microsoft: return "arrow.up.right"
        }
    }
}
