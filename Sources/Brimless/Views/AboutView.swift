import AppKit
import SwiftUI

struct AboutView: View {
    let updateService: UpdateService
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(spacing: 18) {
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [BrimTheme.mint.opacity(0.28), Color.clear],
                            center: .center,
                            startRadius: 8,
                            endRadius: 68
                        )
                    )
                    .frame(width: 126, height: 126)

                BrimlessLogoView(size: 84)
                    .shadow(color: BrimTheme.mint.opacity(0.22), radius: 14, y: 5)
            }

            VStack(spacing: 5) {
                Text("Brimless")
                    .font(.system(size: 22, weight: .semibold))
                    .tracking(-0.4)

                Text("Version \(updateService.currentVersion) (Build \(updateService.currentBuild))")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(BrimTheme.accentText)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(BrimTheme.mint.opacity(0.14)))
                    .monospacedDigit()
            }

            Text("A clean, modern, minimalist macOS utility to flush memory, uninstall apps cleanly, and keep your Mac free of bloat.")
                .font(.system(size: 12.5))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 290)

            HStack(spacing: 10) {
                Label(SystemInfo.chipName, systemImage: "cpu")
                Text("·")
                Text(SystemInfo.isAppleSilicon ? "Apple Silicon" : "Intel")
            }
            .font(.system(size: 11))
            .foregroundStyle(.tertiary)

            HairlineDivider()
                .padding(.horizontal, 8)

            HStack(spacing: 10) {
                Button {
                    openWindow(id: "updates")
                    NSApp.activate(ignoringOtherApps: true)
                    Task { await updateService.checkForUpdates(silent: false) }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 11.5, weight: .semibold))
                        Text("Check for Updates…")
                            .font(.system(size: 12.5, weight: .semibold))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7.5)
                    .fixedSize()
                }
                .buttonStyle(BrimPrimaryButtonStyle())

                Button("GitHub") {
                    NSWorkspace.shared.open(UpdateService.repoPageURL)
                }
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(0.06))
                )
                .buttonStyle(.plain)
            }

            Text("MIT License · Open Source")
                .font(.system(size: 10.5))
                .foregroundStyle(.quaternary)
        }
        .padding(26)
        .frame(width: 360)
        .background(
            BrimAmbientCanvas { Color.clear }
        )
    }
}
