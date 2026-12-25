import AppKit
import SwiftUI

struct UpdateSheetView: View {
    let updateService: UpdateService
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 20) {
            HStack(spacing: 14) {
                BrimlessLogoView(size: 52)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Software Update")
                        .font(.system(size: 17, weight: .semibold))
                        .tracking(-0.2)
                    Text("Installed: v\(updateService.currentVersion)")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                Spacer()
            }

            HairlineDivider()

            statusBody
                .frame(minHeight: 110)

            HairlineDivider()

            footerButtons
        }
        .padding(24)
        .frame(width: 430)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    @ViewBuilder
    private var statusBody: some View {
        switch updateService.status {
        case .idle, .checking:
            VStack(spacing: 12) {
                ProgressView()
                    .controlSize(.regular)
                    .tint(BrimTheme.mint)
                Text("Checking GitHub for the latest Brimless release…")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)

        case .upToDate(let latest):
            VStack(spacing: 10) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 32))
                    .foregroundStyle(BrimTheme.mintGradient)
                Text("Brimless is Up to Date")
                    .font(.system(size: 15, weight: .semibold))
                Text("Version \(updateService.currentVersion) is the latest available release (v\(latest)).")
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)

        case .available(let release):
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Text(release.title)
                        .font(.system(size: 15, weight: .semibold))
                    Text("v\(updateService.currentVersion) → v\(release.version)")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(BrimTheme.accentText)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(BrimTheme.mint.opacity(0.16)))
                        .monospacedDigit()
                }

                if !release.notes.isEmpty {
                    ScrollView {
                        Text(release.notes)
                            .font(.system(size: 12.5))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 110)
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.primary.opacity(0.04))
                    )
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

        case .downloading(let release):
            VStack(spacing: 12) {
                ProgressView()
                    .controlSize(.regular)
                    .tint(BrimTheme.mint)
                Text("Downloading Brimless v\(release.version)…")
                    .font(.system(size: 13.5, weight: .medium))
                Text("Fetching the verified Universal release from GitHub.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)

        case .installing(let release):
            VStack(spacing: 12) {
                ProgressView()
                    .controlSize(.regular)
                    .tint(BrimTheme.mint)
                Text("Installing v\(release.version) & Relaunching…")
                    .font(.system(size: 13.5, weight: .medium))
                Text("Brimless will reopen automatically in a moment.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)

        case .error(let message):
            VStack(spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 28))
                    .foregroundStyle(.orange)
                Text("Couldn't Check for Updates")
                    .font(.system(size: 14.5, weight: .semibold))
                Text(message)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private var footerButtons: some View {
        HStack {
            Button("View on GitHub") {
                NSWorkspace.shared.open(UpdateService.releasesPageURL)
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.secondary)
            .buttonStyle(.plain)

            Spacer()

            switch updateService.status {
            case .available(let release):
                Button("Later") {
                    dismiss()
                }
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .buttonStyle(.plain)

                Button {
                    Task { await updateService.installUpdate(release) }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.down.circle.fill")
                            .font(.system(size: 12.5, weight: .semibold))
                        Text("Install & Relaunch")
                            .font(.system(size: 12.5, weight: .semibold))
                    }
                    .padding(.horizontal, 15)
                    .padding(.vertical, 8)
                }
                .buttonStyle(BrimPrimaryButtonStyle())

            case .downloading, .installing:
                EmptyView()

            case .error:
                Button("Try Again") {
                    Task { await updateService.checkForUpdates(presentSheet: true) }
                }
                .font(.system(size: 12.5, weight: .semibold))
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .buttonStyle(BrimPrimaryButtonStyle())

            default:
                Button("Done") {
                    dismiss()
                }
                .font(.system(size: 12.5, weight: .semibold))
                .padding(.horizontal, 16)
                .padding(.vertical, 7)
                .buttonStyle(BrimPrimaryButtonStyle())
            }
        }
    }
}
