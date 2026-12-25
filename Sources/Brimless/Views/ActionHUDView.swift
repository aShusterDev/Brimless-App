import Foundation
import Observation
import SwiftUI

enum ActionHUDPhase: Equatable, Sendable {
    case hidden
    case inProgress(title: String, subtitle: String, icon: String)
    case success(title: String, detail: String)
}

@MainActor
@Observable
final class ActionHUDService {
    private(set) var phase: ActionHUDPhase = .hidden
    private var dismissTask: Task<Void, Never>?

    func begin(title: String, subtitle: String, icon: String) {
        dismissTask?.cancel()
        withAnimation(BrimTheme.smoothSpring) {
            phase = .inProgress(title: title, subtitle: subtitle, icon: icon)
        }
    }

    func succeed(title: String, detail: String, displayDuration: Double = 2.2) {
        dismissTask?.cancel()
        withAnimation(BrimTheme.smoothSpring) {
            phase = .success(title: title, detail: detail)
        }
        dismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(displayDuration))
            guard !Task.isCancelled else { return }
            withAnimation(BrimTheme.smoothSpring) {
                self?.phase = .hidden
            }
        }
    }

    func dismissImmediately() {
        dismissTask?.cancel()
        withAnimation(BrimTheme.snappySpring) {
            phase = .hidden
        }
    }
}

struct ActionHUDOverlayView: View {
    let hud: ActionHUDService
    @ViewState private var spinAngle: Double = 0

    var body: some View {
        Group {
            switch hud.phase {
            case .hidden:
                EmptyView()

            case .inProgress(let title, let subtitle, let icon):
                hudCard {
                    VStack(spacing: 14) {
                        ZStack {
                            Circle()
                                .stroke(Color.primary.opacity(0.10), lineWidth: 3.5)
                                .frame(width: 54, height: 54)

                            Circle()
                                .trim(from: 0, to: 0.68)
                                .stroke(
                                    BrimTheme.ringGradient,
                                    style: StrokeStyle(lineWidth: 3.5, lineCap: .round)
                                )
                                .frame(width: 54, height: 54)
                                .rotationEffect(.degrees(spinAngle))
                                .onAppear {
                                    spinAngle = 0
                                    withAnimation(.linear(duration: 0.95).repeatForever(autoreverses: false)) {
                                        spinAngle = 360
                                    }
                                }

                            Image(systemName: icon)
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(BrimTheme.mint)
                        }

                        VStack(spacing: 4) {
                            Text(title)
                                .font(.system(size: 15, weight: .semibold))
                                .tracking(-0.2)
                            Text(subtitle)
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                    }
                }
                .transition(.scale(scale: 0.88).combined(with: .opacity))

            case .success(let title, let detail):
                hudCard {
                    VStack(spacing: 13) {
                        ZStack {
                            Circle()
                                .fill(BrimTheme.mint.opacity(0.20))
                                .frame(width: 56, height: 56)
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 32, weight: .semibold))
                                .foregroundStyle(BrimTheme.mintGradient)
                        }
                        .transition(.scale(scale: 0.6).combined(with: .opacity))

                        VStack(spacing: 4) {
                            Text(title)
                                .font(.system(size: 15.5, weight: .semibold))
                                .tracking(-0.2)
                            Text(detail)
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(BrimTheme.accentText)
                                .multilineTextAlignment(.center)
                                .monospacedDigit()
                        }
                    }
                }
                .transition(.scale(scale: 0.92).combined(with: .opacity))
            }
        }
        .animation(BrimTheme.smoothSpring, value: hud.phase)
    }

    private func hudCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        ZStack {
            Color.black.opacity(0.22)
                .ignoresSafeArea()
                .allowsHitTesting(true)

            content()
                .padding(.horizontal, 30)
                .padding(.vertical, 24)
                .frame(minWidth: 250, maxWidth: 310)
                .background(
                    ZStack {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(.regularMaterial)
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [Color.white.opacity(0.10), BrimTheme.mint.opacity(0.06)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                    }
                    .shadow(color: Color.black.opacity(0.28), radius: 26, y: 10)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [BrimTheme.ice.opacity(0.40), BrimTheme.mint.opacity(0.24), Color.white.opacity(0.08)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1
                        )
                )
        }
    }
}
