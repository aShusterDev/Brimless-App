import AppKit
import Foundation
import Observation
import SwiftUI

struct AppReleaseInfo: Equatable, Sendable {
    let version: String
    let tagName: String
    let title: String
    let notes: String
    let htmlURL: URL
    let zipAssetURL: URL?
    let dmgAssetURL: URL?

    /// Extracts concise, plain-text bullet points for the in-app update dialog
    /// (stopping before any "Detailed Changelog" section, which stays on GitHub).
    var conciseBullets: [String] {
        let lines = notes
            .replacingOccurrences(of: "\\n", with: "\n")
            .components(separatedBy: .newlines)

        var bullets: [String] = []
        for rawLine in lines {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)

            let lower = trimmed.lowercased()
            if lower.hasPrefix("#") && (lower.contains("detailed") || lower.contains("technical") || lower.contains("full changelog")) {
                break
            }
            if trimmed.hasPrefix("#") {
                continue
            }

            guard trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") || trimmed.hasPrefix("• ") else {
                continue
            }

            let cleaned = Self.stripMarkdown(String(trimmed.dropFirst(2)))
            if !cleaned.isEmpty {
                bullets.append(cleaned)
            }
            if bullets.count >= 5 { break }
        }

        if bullets.isEmpty {
            let fallbackLines = lines
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty && !$0.hasPrefix("#") }
                .map { Self.stripMarkdown($0) }
                .filter { !$0.isEmpty }
            bullets = Array(fallbackLines.prefix(4))
        }
        return bullets
    }

    private static func stripMarkdown(_ text: String) -> String {
        var result = text
        result = result.replacingOccurrences(
            of: #"\[([^\]]+)\]\([^\)]+\)"#,
            with: "$1",
            options: .regularExpression
        )
        result = result
            .replacingOccurrences(of: "**", with: "")
            .replacingOccurrences(of: "__", with: "")
            .replacingOccurrences(of: "`", with: "")
            .replacingOccurrences(of: #"^#+\s*"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return result
    }
}

enum UpdateStatus: Equatable, Sendable {
    case idle
    case checking
    case upToDate(latestVersion: String)
    case available(AppReleaseInfo)
    case error(String)
}

@MainActor
@Observable
final class UpdateService {
    nonisolated static let repoSlug = "aShusterDev/Brimless-App"
    nonisolated static let releasesPageURL = URL(string: "https://github.com/aShusterDev/Brimless-App/releases/latest")!
    nonisolated static let repoPageURL = URL(string: "https://github.com/aShusterDev/Brimless-App")!
    nonisolated static let feedbackURL = URL(string: "https://github.com/aShusterDev/Brimless-App/issues/new")!
    nonisolated static let buyMeACoffeeURL = URL(string: "https://ko-fi.com/brimlessapp")!

    private static let autoUpdateDefaultsKey = "brimless.automaticUpdatesEnabled"
    private static let lastLaunchedVersionKey = "brimless.lastLaunchedVersion"

    private(set) var status: UpdateStatus = .idle
    private(set) var availableUpdate: AppReleaseInfo?
    private(set) var justUpdatedVersion: String?

    var automaticUpdatesEnabled: Bool {
        didSet {
            UserDefaults.standard.set(automaticUpdatesEnabled, forKey: Self.autoUpdateDefaultsKey)
        }
    }

    init() {
        if UserDefaults.standard.object(forKey: Self.autoUpdateDefaultsKey) == nil {
            self.automaticUpdatesEnabled = true
        } else {
            self.automaticUpdatesEnabled = UserDefaults.standard.bool(forKey: Self.autoUpdateDefaultsKey)
        }
    }

    var currentVersion: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "2.0.0"
    }

    func checkOnLaunchSilently() {
        detectJustUpdated()
    }

    private func detectJustUpdated() {
        let current = currentVersion
        let previous = UserDefaults.standard.string(forKey: Self.lastLaunchedVersionKey)
        UserDefaults.standard.set(current, forKey: Self.lastLaunchedVersionKey)

        if let previous, !previous.isEmpty, Self.isVersion(current, newerThan: previous) {
            justUpdatedVersion = current
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(5.5))
                guard !Task.isCancelled else { return }
                withAnimation(BrimTheme.smoothSpring) {
                    self?.justUpdatedVersion = nil
                }
            }
        }
    }

    func checkForUpdates(silent: Bool = false) async {
        status = .upToDate(latestVersion: currentVersion)
    }

    func installUpdate(_ release: AppReleaseInfo) async {
        NSWorkspace.shared.open(release.htmlURL)
    }

    nonisolated static func isVersion(_ candidate: String, newerThan current: String) -> Bool {
        let a = candidate.split(separator: ".").map { Int($0) ?? 0 }
        let b = current.split(separator: ".").map { Int($0) ?? 0 }
        let count = max(a.count, b.count)
        for i in 0..<count {
            let av = i < a.count ? a[i] : 0
            let bv = i < b.count ? b[i] : 0
            if av != bv { return av > bv }
        }
        return false
    }
}
