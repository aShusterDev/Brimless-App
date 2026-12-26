import Foundation
import Observation
import SwiftUI

enum ActionHUDPhase: Equatable, Sendable {
    case hidden
    case inProgress(title: String, subtitle: String, icon: String, task: BrimLoaderTask)
    case success(title: String, detail: String)
}

@MainActor
@Observable
final class ActionHUDService {
    private(set) var phase: ActionHUDPhase = .hidden
    private var dismissTask: Task<Void, Never>?

    func begin(title: String, subtitle: String, icon: String, task: BrimLoaderTask? = nil) {
        let resolvedTask: BrimLoaderTask = task ?? Self.inferTask(from: icon)
        dismissTask?.cancel()
        withAnimation(.spring(response: 0.42, dampingFraction: 0.88)) {
            phase = .inProgress(title: title, subtitle: subtitle, icon: icon, task: resolvedTask)
        }
    }

    private static func inferTask(from icon: String) -> BrimLoaderTask {
        if icon.contains("trash") { return .uninstall }
        if icon.contains("arrow.down") { return .update }
        if icon.contains("arrow.up") { return .flush }
        if icon.contains("sparkles") { return .clean }
        return .scan
    }

    func succeed(title: String, detail: String, displayDuration: Double = 2.4) {
        dismissTask?.cancel()
        withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
            phase = .success(title: title, detail: detail)
        }
        dismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(displayDuration))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.50)) {
                self?.phase = .hidden
            }
        }
    }

    func dismissImmediately() {
        dismissTask?.cancel()
        withAnimation(.easeInOut(duration: 0.35)) {
            phase = .hidden
        }
    }
}

/// Seamless floating Liquid Glass status island (zero dark modal backdrop).
/// Glides gently up from the bottom, morphs cleanly from progress to success,
/// and dissolves effortlessly back into the glass canvas.
struct ActionHUDOverlayView: View {
    let hud: ActionHUDService

    private var isVisible: Bool {
        hud.phase != .hidden
    }

    private var activeTint: Color {
        switch hud.phase {
        case .inProgress(_, _, _, let task): return task.accentColor
        case .success: return BrimTheme.mint
        case .hidden: return BrimTheme.mint
        }
    }

    var body: some View {
        VStack {
            Spacer()

            if isVisible {
                HStack(spacing: 13) {
                    statusGlyph
                        .frame(width: 34, height: 34)

                    statusText
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 13)
                .background(
                    ZStack {
                        Capsule(style: .continuous)
                            .fill(.regularMaterial)
                        Capsule(style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color.white.opacity(0.11),
                                        activeTint.opacity(isSuccess ? 0.14 : 0.08)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                    }
                    .shadow(
                        color: (isSuccess ? BrimTheme.mint : activeTint).opacity(isSuccess ? 0.24 : 0.18),
                        radius: 20,
                        y: 8
                    )
                )
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [
                                    activeTint.opacity(isSuccess ? 0.50 : 0.36),
                                    activeTint.opacity(isSuccess ? 0.34 : 0.18),
                                    Color.white.opacity(0.08)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1
                        )
                )
                .padding(.bottom, 22)
                .transition(
                    .asymmetric(
                        insertion: .opacity.combined(with: .move(edge: .bottom)).combined(with: .scale(scale: 0.94)),
                        removal: .opacity.combined(with: .offset(y: 12)).combined(with: .scale(scale: 0.96))
                    )
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(false)
        .animation(.spring(response: 0.44, dampingFraction: 0.88), value: hud.phase)
    }

    private var isSuccess: Bool {
        if case .success = hud.phase { return true }
        return false
    }

    @ViewBuilder
    private var statusGlyph: some View {
        switch hud.phase {
        case .inProgress(_, _, let icon, let task):
            BrimActivityLoader(task: task, size: 34, lineWidth: 2.6, icon: icon, showHalo: false)
                .transition(.scale(scale: 0.75).combined(with: .opacity))

        case .success:
            ZStack {
                Circle()
                    .fill(BrimTheme.mint.opacity(0.22))
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(BrimTheme.mintGradient)
            }
            .transition(.scale(scale: 0.65).combined(with: .opacity))

        case .hidden:
            EmptyView()
        }
    }

    @ViewBuilder
    private var statusText: some View {
        switch hud.phase {
        case .inProgress(let title, let subtitle, _, _):
            VStack(alignment: .leading, spacing: 1.5) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .tracking(-0.15)
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            .transition(.opacity)

        case .success(let title, let detail):
            VStack(alignment: .leading, spacing: 1.5) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .tracking(-0.15)
                Text(detail)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(BrimTheme.accentText)
                    .monospacedDigit()
            }
            .transition(.opacity)

        case .hidden:
            EmptyView()
        }
    }
}
