import AppKit
import SwiftUI

struct StartupView: View {
    let startupService: StartupItemsService
    let actionHUD: ActionHUDService

    @ViewState private var trashTarget: StartupAgentItem?

    var body: some View {
        BrimAmbientCanvas(includeBackdrop: false) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    loginItemsSettingsBar

                    if let status = startupService.statusMessage {
                        StatusBanner(
                            icon: "checkmark.circle.fill",
                            text: status,
                            tint: BrimTheme.accentText
                        )
                        .transition(.move(edge: .top).combined(with: .opacity))
                    }

                    if let error = startupService.errorMessage {
                        StatusBanner(
                            icon: "exclamationmark.triangle.fill",
                            text: error,
                            tint: .orange
                        )
                        .transition(.opacity)
                    }

                    if startupService.isScanning {
                        SubtleCard(padding: 40, accentGlow: true, glowTint: BrimTheme.cyan) {
                            VStack(spacing: 14) {
                                BrimActivityLoader(task: .scan, size: 58, lineWidth: 3.6, icon: "bolt.circle", showHalo: true)
                                Text(BrimStrings.localized("startup.scanning"))
                                    .font(.system(size: 13.5, weight: .semibold))
                                Text("Only third-party items in ~/Library/LaunchAgents are shown.")
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    } else if startupService.items.isEmpty {
                        SubtleCard(padding: 40, accentGlow: true) {
                            VStack(spacing: 10) {
                                ZStack {
                                    Circle()
                                        .fill(BrimTheme.mint.opacity(0.16))
                                        .frame(width: 58, height: 58)
                                    Image(systemName: "bolt.shield.fill")
                                        .font(.system(size: 27))
                                        .foregroundStyle(BrimTheme.mintGradient)
                                }
                                Text(BrimStrings.localized("startup.clean_title"))
                                    .font(.system(size: 16, weight: .semibold))
                                Text(BrimStrings.localized("startup.clean_subtitle"))
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.center)
                                    .frame(maxWidth: 420)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    } else {
                        summaryStrip

                        SubtleCard(padding: 0, accentGlow: false) {
                            VStack(spacing: 0) {
                                ForEach(Array(startupService.items.enumerated()), id: \.element.id) { idx, item in
                                    if idx > 0 {
                                        HairlineDivider().padding(.leading, 52)
                                    }
                                    StartupAgentRowView(
                                        item: item,
                                        isBusy: startupService.togglingIDs.contains(item.id),
                                        onToggle: { enabled in
                                            Task {
                                                await startupService.setEnabled(enabled, for: item)
                                            }
                                        },
                                        onTrash: {
                                            trashTarget = item
                                        }
                                    )
                                }
                            }
                        }
                    }
                }
                .padding(28)
                .animation(BrimTheme.smoothSpring, value: startupService.items)
                .animation(BrimTheme.smoothSpring, value: startupService.statusMessage)
                .animation(BrimTheme.smoothSpring, value: startupService.errorMessage)
            }
            .brimScrollIndicatorInset()
        }
        .onAppear {
            if startupService.items.isEmpty && !startupService.isScanning {
                startupService.scan()
            }
        }
        .confirmationDialog(
            "Move \(trashTarget?.displayName ?? "Launch Agent") to Trash?",
            isPresented: Binding(
                get: { trashTarget != nil },
                set: { if !$0 { trashTarget = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let target = trashTarget {
                Button("Move Launch Agent to Trash", role: .destructive) {
                    let chosen = target
                    trashTarget = nil
                    Task {
                        actionHUD.begin(
                            title: "Removing \(chosen.displayName)…",
                            subtitle: "Unloading agent and moving plist to Trash",
                            icon: "trash",
                            task: .uninstall
                        )
                        if await startupService.moveToTrash(chosen) {
                            actionHUD.succeed(title: "Removed Startup Agent", detail: "Moved \(chosen.plistURL.lastPathComponent) to Trash")
                        } else {
                            actionHUD.dismissImmediately()
                        }
                    }
                }
            }
            Button("Cancel", role: .cancel) {
                trashTarget = nil
            }
        } message: {
            Text("Unloads the launch agent and moves its .plist file safely to Trash where you can restore it anytime.")
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(BrimStrings.localized("startup.title"))
                    .font(.system(size: 25, weight: .semibold))
                    .tracking(-0.45)
                Text(BrimStrings.localized("startup.subtitle"))
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            Button {
                startupService.scan()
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
                .fixedSize()
            }
            .buttonStyle(BrimTintedPillButtonStyle(tint: BrimTheme.mint, cornerRadius: 8))
            .disabled(startupService.isScanning)
        }
    }

    private var loginItemsSettingsBar: some View {
        HStack(spacing: 10) {
            Text(BrimStrings.localized("startup.login_items_notice"))
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Button {
                startupService.openSystemLoginItemsSettings()
            } label: {
                HStack(spacing: 5) {
                    Text(BrimStrings.localized("startup.login_items_button"))
                        .font(.system(size: 11.5, weight: .semibold))
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 9.5, weight: .semibold))
                        .flipsForRightToLeftLayoutDirection(true)
                }
                .foregroundStyle(.primary.opacity(0.9))
                .padding(.horizontal, 10)
                .padding(.vertical, 5.5)
                .fixedSize()
            }
            .buttonStyle(BrimSubtleButtonStyle(cornerRadius: 7, hoverFillOpacity: 0.12, restingFillOpacity: 0.06, showHoverBorder: true))
            .help("Open Login Items in macOS System Settings")
            .accessibilityLabel("Open Login Items in System Settings")
            .accessibilityHint("Opens macOS System Settings to adjust open-at-login apps")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
        )
    }

    private var summaryStrip: some View {
        let orphaned = startupService.orphanedCount
        let tint: Color = orphaned > 0 ? BrimTheme.amber : BrimTheme.mint
        return HStack(spacing: 10) {
            Image(systemName: orphaned > 0 ? "exclamationmark.triangle.fill" : "bolt.fill")
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(tint)
            Text("\(startupService.enabledCount) active · \(startupService.items.count) total third-party launch agent\(startupService.items.count == 1 ? "" : "s")")
                .font(.system(size: 12.5, weight: .semibold))
            if orphaned > 0 {
                Text("· \(orphaned) orphaned (app missing)")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(BrimTheme.amberText)
            }
            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(tint.opacity(0.10))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(tint.opacity(0.24), lineWidth: 1)
        )
    }
}

private struct StartupAgentRowView: View {
    let item: StartupAgentItem
    let isBusy: Bool
    let onToggle: (Bool) -> Void
    let onTrash: () -> Void

    @ViewState private var isTrashHovered = false

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill((item.isOrphaned ? BrimTheme.amber : BrimTheme.mint).opacity(0.14))
                    .frame(width: 30, height: 30)
                Image(systemName: item.isOrphaned ? "questionmark.app.dashed" : "bolt.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(item.isOrphaned ? BrimTheme.amberText : BrimTheme.accentText)
            }

            VStack(alignment: .leading, spacing: 2.5) {
                HStack(spacing: 7) {
                    Text(item.displayName)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                    if item.isOrphaned {
                        Text(BrimStrings.localized("startup.orphaned"))
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(BrimTheme.amberText)
                            .padding(.horizontal, 6.5)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(BrimTheme.amber.opacity(0.18)))
                    } else if item.runAtLoad {
                        Text(BrimStrings.localized("startup.runs_at_login"))
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6.5)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(Color.primary.opacity(0.06)))
                    }
                }
                Text(item.label)
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer(minLength: 8)

            Button {
                NSWorkspace.shared.activateFileViewerSelecting([item.plistURL])
            } label: {
                Image(systemName: "folder")
                    .font(.system(size: 11))
                    .padding(6)
            }
            .buttonStyle(BrimSubtleButtonStyle(cornerRadius: 7, hoverFillOpacity: 0.10))
            .help("Reveal plist in Finder")

            Button(action: onTrash) {
                Image(systemName: isTrashHovered ? "trash.fill" : "trash")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(isTrashHovered ? Color.red : Color.secondary.opacity(0.7))
                    .frame(width: 28, height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(isTrashHovered ? Color.red.opacity(0.14) : Color.primary.opacity(0.05))
                    )
            }
            .buttonStyle(.plain)
            .disabled(isBusy)
            .help("Move launch agent to Trash")
            .animation(BrimTheme.snappySpring, value: isTrashHovered)
            .onHover { isTrashHovered = $0 }

            Toggle(
                "",
                isOn: Binding(
                    get: { item.isEnabled },
                    set: { onToggle($0) }
                )
            )
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.small)
            .tint(BrimTheme.mint)
            .disabled(isBusy || item.isOrphaned)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
    }
}
