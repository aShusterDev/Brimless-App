import AppKit
import Foundation
import Observation
import Sparkle
import SwiftUI

struct AppReleaseInfo: Equatable, Sendable {
    let version: String
    let tagName: String
    let title: String
    let notes: String
    let htmlURL: URL

    /// Extracts concise, plain-text bullet points for the in-app update summary.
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
private final class SparkleUpdaterDelegateProxy: NSObject, SPUUpdaterDelegate {
    var onFindValidUpdate: ((SUAppcastItem) -> Void)?
    var onDidNotFindUpdate: ((Error?) -> Void)?
    var onDidAbortWithError: ((Error) -> Void)?

    func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        onFindValidUpdate?(item)
    }

    func updaterDidNotFindUpdate(_ updater: SPUUpdater, error: any Error) {
        onDidNotFindUpdate?(error)
    }

    func updater(_ updater: SPUUpdater, didAbortWithError error: any Error) {
        onDidAbortWithError?(error)
    }
}

/// Thin, auditable wrapper around Sparkle 2 (`SPUStandardUpdaterController`).
/// All archive downloads, EdDSA signature checks (`SUVerifyUpdateBeforeExtraction`),
/// signed feed checks (`SURequireSignedFeed`), and relaunches are handled by Sparkle.
@MainActor
@Observable
final class UpdateService {
    nonisolated static let repoSlug = "aShusterDev/Brimless-App"
    nonisolated static let releasesPageURL = URL(string: "https://github.com/aShusterDev/Brimless-App/releases/latest")!
    nonisolated static let repoPageURL = URL(string: "https://github.com/aShusterDev/Brimless-App")!
    nonisolated static let feedbackURL = URL(string: "https://github.com/aShusterDev/Brimless-App/issues/new")!
    nonisolated static let buyMeACoffeeURL = URL(string: "https://ko-fi.com/brimlessapp")!
    nonisolated static let appcastURL = URL(string: "https://github.com/aShusterDev/Brimless-App/releases/latest/download/appcast.xml")!

    /// Maximum automatic update check cadence: once every 24 hours.
    nonisolated static let dailyCheckIntervalSeconds: TimeInterval = 86_400

    private static let autoUpdateDefaultsKey = "brimless.automaticUpdatesEnabled"
    private static let lastLaunchedVersionKey = "brimless.lastLaunchedVersion"

    private(set) var status: UpdateStatus = .idle
    private(set) var availableUpdate: AppReleaseInfo?
    private(set) var justUpdatedVersion: String?
    private(set) var isSparkleConfigured: Bool = false

    var automaticUpdatesEnabled: Bool {
        didSet {
            UserDefaults.standard.set(automaticUpdatesEnabled, forKey: Self.autoUpdateDefaultsKey)
            if let updater = updaterController?.updater {
                updater.automaticallyChecksForUpdates = automaticUpdatesEnabled
                updater.updateCheckInterval = Self.dailyCheckIntervalSeconds
            }
        }
    }

    @ObservationIgnored
    private var updaterController: SPUStandardUpdaterController?
    @ObservationIgnored
    private let delegateProxy = SparkleUpdaterDelegateProxy()
    @ObservationIgnored
    private var activeCheckContinuation: CheckedContinuation<Void, Never>?

    init() {
        if UserDefaults.standard.object(forKey: Self.autoUpdateDefaultsKey) == nil {
            self.automaticUpdatesEnabled = true
        } else {
            self.automaticUpdatesEnabled = UserDefaults.standard.bool(forKey: Self.autoUpdateDefaultsKey)
        }

        configureSparkleIfAvailable()
    }

    var currentVersion: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "2.0.0"
    }

    private func configureSparkleIfAvailable() {
        // Sparkle requires running from a .app bundle with both SUFeedURL and SUPublicEDKey set.
        // In local ad-hoc dev builds before EdDSA keys are generated, skip starting Sparkle
        // rather than raising Sparkle's misconfiguration alert on launch.
        let isAppBundle = Bundle.main.bundleURL.pathExtension.lowercased() == "app"
        let publicKey = (Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let feedURL = (Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        guard isAppBundle, !publicKey.isEmpty, !feedURL.isEmpty else {
            isSparkleConfigured = false
            return
        }

        delegateProxy.onFindValidUpdate = { [weak self] item in
            guard let self else { return }
            let version = item.displayVersionString.isEmpty ? item.versionString : item.displayVersionString
            let plainNotes = Self.stripHTML(item.itemDescription ?? "")
            let release = AppReleaseInfo(
                version: version,
                tagName: "v\(version)",
                title: item.title ?? "Brimless v\(version)",
                notes: plainNotes,
                htmlURL: item.releaseNotesURL ?? Self.releasesPageURL
            )
            self.availableUpdate = release
            self.status = .available(release)
            self.finishActiveCheck()
        }

        delegateProxy.onDidNotFindUpdate = { [weak self] _ in
            guard let self else { return }
            self.availableUpdate = nil
            self.status = .upToDate(latestVersion: self.currentVersion)
            self.finishActiveCheck()
        }

        delegateProxy.onDidAbortWithError = { [weak self] error in
            guard let self else { return }
            if Self.isNoUpdateError(error) {
                self.availableUpdate = nil
                self.status = .upToDate(latestVersion: self.currentVersion)
            } else {
                self.status = .error(Self.friendlyErrorMessage(for: error))
            }
            self.finishActiveCheck()
        }

        let controller = SPUStandardUpdaterController(
            startingUpdater: false,
            updaterDelegate: delegateProxy,
            userDriverDelegate: nil
        )
        controller.updater.automaticallyChecksForUpdates = automaticUpdatesEnabled
        controller.updater.automaticallyDownloadsUpdates = false
        controller.updater.updateCheckInterval = Self.dailyCheckIntervalSeconds
        controller.startUpdater()

        self.updaterController = controller
        self.isSparkleConfigured = true
    }

    func checkOnLaunchSilently() {
        detectJustUpdated()
        guard automaticUpdatesEnabled, let updater = updaterController?.updater else { return }
        updater.automaticallyChecksForUpdates = true
        updater.updateCheckInterval = Self.dailyCheckIntervalSeconds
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
        guard let controller = updaterController, isSparkleConfigured else {
            if !silent {
                status = .error("Automatic updates are disabled in local development builds without a signing key. Check GitHub Releases directly.")
            }
            return
        }

        status = .checking

        if silent {
            controller.updater.checkForUpdatesInBackground()
            return
        }

        guard controller.updater.canCheckForUpdates else {
            return
        }

        // Use Sparkle's informational probe check so feed verification runs natively via Sparkle
        // without popping up Sparkle's modal error alert ("Cancel Update") when offline or unreachable.
        // Verified installs still hand off to Sparkle's standard driver via `installUpdate(_:)`.
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            finishActiveCheck()
            activeCheckContinuation = continuation
            controller.updater.checkForUpdateInformation()
        }
    }

    nonisolated static func isNoUpdateError(_ error: Error) -> Bool {
        let nsError = error as NSError
        return nsError.domain == SUSparkleErrorDomain && nsError.code == Int(SUError.noUpdateError.rawValue)
    }

    /// Maps raw Sparkle / NSURL errors (including wrapped underlying network errors) into
    /// calm, human-friendly explanations without exposing scary low-level codes.
    nonisolated static func friendlyErrorMessage(for error: Error) -> String {
        let nsError = error as NSError

        if let underlying = nsError.userInfo[NSUnderlyingErrorKey] as? NSError {
            if let networkMsg = friendlyNetworkErrorMessage(for: underlying) {
                return networkMsg
            }
        }
        if let networkMsg = friendlyNetworkErrorMessage(for: nsError) {
            return networkMsg
        }

        if nsError.domain == SUSparkleErrorDomain {
            switch nsError.code {
            case Int(SUError.signatureError.rawValue), Int(SUError.validationError.rawValue):
                return "The update signature could not be verified, so Brimless stopped for your safety. You can check GitHub Releases directly."
            case Int(SUError.runningFromDiskImageError.rawValue), Int(SUError.runningTranslocated.rawValue):
                return "Move Brimless.app into your Applications folder first so macOS can install updates cleanly."
            case Int(SUError.appcastError.rawValue), Int(SUError.appcastParseError.rawValue), Int(SUError.downloadError.rawValue):
                return "Couldn't reach the signed Brimless update feed right now. Try again in a moment, or check GitHub Releases directly."
            default:
                break
            }
        }

        return "Couldn't complete the update check right now. You can try again or check GitHub Releases directly."
    }

    private nonisolated static func friendlyNetworkErrorMessage(for nsError: NSError) -> String? {
        guard nsError.domain == NSURLErrorDomain else { return nil }
        switch nsError.code {
        case NSURLErrorNotConnectedToInternet,
             NSURLErrorNetworkConnectionLost,
             NSURLErrorCannotFindHost,
             NSURLErrorCannotConnectToHost,
             NSURLErrorDNSLookupFailed,
             NSURLErrorDataNotAllowed,
             NSURLErrorInternationalRoamingOff:
            return "You appear to be offline. Connect to the internet and try again, or check GitHub Releases later."
        case NSURLErrorTimedOut:
            return "The update check timed out while contacting GitHub. Please try again in a moment."
        case NSURLErrorServerCertificateUntrusted,
             NSURLErrorSecureConnectionFailed,
             NSURLErrorServerCertificateHasBadDate,
             NSURLErrorServerCertificateHasUnknownRoot:
            return "A secure connection to GitHub couldn't be verified right now. Check your network or try again shortly."
        default:
            return nil
        }
    }

    func installUpdate(_ release: AppReleaseInfo) async {
        if let controller = updaterController, isSparkleConfigured {
            controller.checkForUpdates(nil)
        } else {
            NSWorkspace.shared.open(release.htmlURL)
        }
    }

    private func finishActiveCheck() {
        if let continuation = activeCheckContinuation {
            activeCheckContinuation = nil
            continuation.resume()
        }
    }

    nonisolated static func isVersion(_ candidate: String, newerThan current: String) -> Bool {
        let parsedA = parseSemVer(candidate)
        let parsedB = parseSemVer(current)
        let count = max(parsedA.core.count, parsedB.core.count)
        for i in 0..<count {
            let av = i < parsedA.core.count ? parsedA.core[i] : 0
            let bv = i < parsedB.core.count ? parsedB.core[i] : 0
            if av != bv { return av > bv }
        }
        // When core numbers match, a final release (no pre-release suffix) is newer than a pre-release.
        if parsedA.isPrerelease != parsedB.isPrerelease {
            return !parsedA.isPrerelease
        }
        return false
    }

    private nonisolated static func parseSemVer(_ raw: String) -> (core: [Int], isPrerelease: Bool) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let dashParts = trimmed.split(separator: "-", maxSplits: 1)
        let coreStr = dashParts.first.map(String.init) ?? ""
        let isPrerelease = dashParts.count > 1
        let core = coreStr.split(separator: ".").map { Int($0) ?? 0 }
        return (core, isPrerelease)
    }

    private static func stripHTML(_ html: String) -> String {
        html
            .replacingOccurrences(of: #"<li[^>]*>"#, with: "\n- ", options: .regularExpression)
            .replacingOccurrences(of: #"<br\s*/?>"#, with: "\n", options: .regularExpression)
            .replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
