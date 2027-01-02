import AppKit
import Foundation
import Observation
import Sparkle
import SwiftUI

struct AppReleaseInfo: Equatable, Sendable, Codable {
    let version: String
    let tagName: String
    let title: String
    let notes: String
    let htmlURL: URL
    let isInformationOnly: Bool

    init(
        version: String,
        tagName: String,
        title: String,
        notes: String,
        htmlURL: URL,
        isInformationOnly: Bool = false
    ) {
        self.version = version
        self.tagName = tagName
        self.title = title
        self.notes = notes
        self.htmlURL = htmlURL
        self.isInformationOnly = isInformationOnly
    }

    /// Extracts concise, plain-text bullet points for the in-app update summary (max 6).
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
            if trimmed.hasPrefix("#") || Self.isRedundantHeading(lower) {
                continue
            }
            guard trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") || trimmed.hasPrefix("• ") else {
                continue
            }
            let cleaned = Self.stripMarkdown(String(trimmed.dropFirst(2)))
            if !cleaned.isEmpty {
                bullets.append(cleaned)
            }
            if bullets.count >= 6 { break }
        }

        if bullets.isEmpty {
            let fallbackLines = lines
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty && !$0.hasPrefix("#") && !Self.isRedundantHeading($0.lowercased()) }
                .map { Self.stripMarkdown($0) }
                .filter { !$0.isEmpty }
            bullets = Array(fallbackLines.prefix(4))
        }
        return bullets
    }

    private static func isRedundantHeading(_ lower: String) -> Bool {
        lower.hasPrefix("what's new") || lower.hasPrefix("whats new") || lower.hasPrefix("release notes")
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
    case downloading(receivedBytes: Int64, expectedBytes: Int64)
    case extracting(progress: Double)
    case installing
    case error(String)

    var isBusy: Bool {
        switch self {
        case .checking, .downloading, .extracting, .installing:
            return true
        case .idle, .upToDate, .available, .error:
            return false
        }
    }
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

/// Custom Sparkle `SPUUserDriver` that keeps the entire update flow inside Brimless's own
/// SwiftUI sheet with zero native Sparkle dialogs and one-click Update & Relaunch.
/// Sparkle's signed-feed (`SURequireSignedFeed`) and EdDSA archive checks
/// (`SUVerifyUpdateBeforeExtraction`) remain completely enforced by `SPUUpdater`.
@MainActor
final class BrimlessSparkleUserDriver: NSObject, SPUUserDriver {
    weak var service: UpdateService?

    private(set) var pendingInstallReply: ((SPUUserUpdateChoice) -> Void)?
    private(set) var pendingCheckCancellation: (() -> Void)?
    private(set) var pendingDownloadCancellation: (() -> Void)?
    private(set) var pendingRetryTermination: (() -> Void)?

    private var receivedBytes: Int64 = 0
    private var expectedBytes: Int64 = 0
    var autoInstallOnUpdateFound: Bool = false

    var hasPendingInstallReply: Bool { pendingInstallReply != nil }
    var canCancelActiveStep: Bool { pendingDownloadCancellation != nil || pendingCheckCancellation != nil }
    var canRetryTermination: Bool { pendingRetryTermination != nil }

    // MARK: - Actions Triggered by UpdateService / UpdateSheetView

    /// Responds to Sparkle's pending update prompt with `.install` (single-shot safe).
    /// Returns `true` if a live Sparkle reply was consumed; `false` if a fresh `checkForUpdates()` is needed.
    @discardableResult
    func confirmInstall() -> Bool {
        autoInstallOnUpdateFound = true
        if let reply = popInstallReply() {
            reply(.install)
            return true
        }
        return false
    }

    /// Cleanly dismisses a pending Sparkle update prompt without skipping the version.
    func dismissPendingPrompt() {
        autoInstallOnUpdateFound = false
        if let reply = popInstallReply() {
            reply(.dismiss)
        }
    }

    /// Skips the pending Sparkle update prompt so Sparkle and Brimless both suppress that version.
    func skipPendingPrompt() {
        autoInstallOnUpdateFound = false
        if let reply = popInstallReply() {
            reply(.skip)
        }
    }

    /// Cancels an active update check or archive download.
    func cancelActiveOperation() {
        autoInstallOnUpdateFound = false
        if let cancel = pendingDownloadCancellation {
            pendingDownloadCancellation = nil
            cancel()
        } else if let cancel = pendingCheckCancellation {
            pendingCheckCancellation = nil
            cancel()
        }
    }

    /// Retries asking macOS to terminate the running app if termination was delayed.
    func retryApplicationTermination() {
        pendingRetryTermination?()
    }

    private func popInstallReply() -> ((SPUUserUpdateChoice) -> Void)? {
        let reply = pendingInstallReply
        pendingInstallReply = nil
        return reply
    }

    private func resetTransientHandlers() {
        pendingInstallReply = nil
        pendingCheckCancellation = nil
        pendingDownloadCancellation = nil
        pendingRetryTermination = nil
        receivedBytes = 0
        expectedBytes = 0
    }

    // MARK: - SPUUserDriver Conformance

    func show(_ request: SPUUpdatePermissionRequest, reply: @escaping (SUUpdatePermissionResponse) -> Void) {
        let automatic = service?.automaticUpdatesEnabled ?? true
        // Never send system profiling data (matches Privacy & Network Calls page).
        reply(SUUpdatePermissionResponse(automaticUpdateChecks: automatic, sendSystemProfile: false))
    }

    func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) {
        pendingCheckCancellation = cancellation
        service?.driverDidStartChecking()
    }

    func showUpdateFound(with appcastItem: SUAppcastItem, state: SPUUserUpdateState, reply: @escaping (SPUUserUpdateChoice) -> Void) {
        pendingCheckCancellation = nil
        let release = UpdateService.releaseInfo(from: appcastItem)
        handleUpdateFound(release: release, reply: reply)
    }

    /// Internal testable entry point mirroring `showUpdateFound(with:state:reply:)`.
    func handleUpdateFound(release: AppReleaseInfo, reply: @escaping (SPUUserUpdateChoice) -> Void) {
        pendingCheckCancellation = nil
        service?.driverDidFindUpdate(release)

        // Never instruct Sparkle to install an information-only update.
        if release.isInformationOnly {
            autoInstallOnUpdateFound = false
            reply(.dismiss)
            return
        }

        if autoInstallOnUpdateFound {
            // User already clicked "Update & Relaunch" — proceed straight into download/verify/install.
            reply(.install)
        } else {
            pendingInstallReply = reply
        }
    }

    func showUpdateReleaseNotes(with downloadData: SPUDownloadData) {
        if let raw = String(data: downloadData.data, encoding: .utf8) {
            service?.driverDidReceiveReleaseNotes(raw)
        }
    }

    func showUpdateReleaseNotesFailedToDownloadWithError(_ error: any Error) {
        // Non-fatal: the appcast description or GitHub Releases link remains available.
    }

    func showUpdateNotFoundWithError(_ error: any Error, acknowledgement: @escaping () -> Void) {
        resetTransientHandlers()
        autoInstallOnUpdateFound = false
        service?.driverDidNotFindUpdate()
        acknowledgement()
    }

    func showUpdaterError(_ error: any Error, acknowledgement: @escaping () -> Void) {
        resetTransientHandlers()
        autoInstallOnUpdateFound = false
        service?.driverDidEncounterError(error)
        acknowledgement()
    }

    func showDownloadInitiated(cancellation: @escaping () -> Void) {
        pendingCheckCancellation = nil
        pendingDownloadCancellation = cancellation
        receivedBytes = 0
        expectedBytes = 0
        service?.driverDidUpdateDownload(receivedBytes: 0, expectedBytes: 0)
    }

    func showDownloadDidReceiveExpectedContentLength(_ expectedContentLength: UInt64) {
        expectedBytes = Int64(min(expectedContentLength, UInt64(Int64.max)))
        service?.driverDidUpdateDownload(receivedBytes: receivedBytes, expectedBytes: expectedBytes)
    }

    func showDownloadDidReceiveData(ofLength length: UInt64) {
        let delta = Int64(min(length, UInt64(Int64.max)))
        receivedBytes = receivedBytes.addingReportingOverflow(delta).partialValue
        service?.driverDidUpdateDownload(receivedBytes: receivedBytes, expectedBytes: expectedBytes)
    }

    func showDownloadDidStartExtractingUpdate() {
        pendingDownloadCancellation = nil
        service?.driverDidUpdateExtraction(progress: 0)
    }

    func showExtractionReceivedProgress(_ progress: Double) {
        let clamped = min(max(progress, 0.0), 1.0)
        service?.driverDidUpdateExtraction(progress: clamped)
    }

    func showReady(toInstallAndRelaunch reply: @escaping (SPUUserUpdateChoice) -> Void) {
        pendingDownloadCancellation = nil
        // One-click "Update & Relaunch": proceed immediately without a second confirmation dialog.
        service?.driverDidBeginInstalling(canRetryTermination: false)
        reply(.install)
    }

    func showInstallingUpdate(
        withApplicationTerminated applicationTerminated: Bool,
        retryTerminatingApplication: @escaping () -> Void
    ) {
        pendingDownloadCancellation = nil
        pendingRetryTermination = applicationTerminated ? nil : retryTerminatingApplication
        service?.driverDidBeginInstalling(canRetryTermination: !applicationTerminated)
    }

    func showUpdateInstalledAndRelaunched(_ relaunched: Bool, acknowledgement: @escaping () -> Void) {
        resetTransientHandlers()
        autoInstallOnUpdateFound = false
        acknowledgement()
    }

    func dismissUpdateInstallation() {
        resetTransientHandlers()
        autoInstallOnUpdateFound = false
        service?.driverDidDismissSession()
    }

    func showUpdateInFocus() {
        service?.driverDidRequestFocus()
    }
}

/// Auditable Sparkle 2 updater wrapper powered by `BrimlessSparkleUserDriver`.
/// All archive downloads, EdDSA signature checks (`SUVerifyUpdateBeforeExtraction`),
/// signed feed checks (`SURequireSignedFeed`), and relaunches are performed by Sparkle 2
/// while the entire user experience stays inside Brimless's own SwiftUI sheet.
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
    private static let cachedAvailableUpdateKey = "brimless.cachedAvailableUpdate"
    private static let skippedUpdateVersionKey = "brimless.skippedUpdateVersion"

    private(set) var status: UpdateStatus = .idle
    private(set) var availableUpdate: AppReleaseInfo?
    private(set) var justUpdatedVersion: String?
    private(set) var isSparkleConfigured: Bool = false
    private(set) var canCancelCurrentOperation: Bool = false
    private(set) var canRetryTermination: Bool = false

    /// Optional callback used to focus the Software Update window when Sparkle requests focus.
    @ObservationIgnored
    var onRequestUpdateWindowFocus: (() -> Void)?

    var automaticUpdatesEnabled: Bool {
        didSet {
            defaults.set(automaticUpdatesEnabled, forKey: Self.autoUpdateDefaultsKey)
            if let updater {
                updater.automaticallyChecksForUpdates = automaticUpdatesEnabled
                updater.updateCheckInterval = Self.dailyCheckIntervalSeconds
            }
        }
    }

    @ObservationIgnored
    private let defaults: UserDefaults
    @ObservationIgnored
    private let currentVersionOverride: String?
    @ObservationIgnored
    private var isUserInitiatedCheck = false
    @ObservationIgnored
    private var updater: SPUUpdater?
    @ObservationIgnored
    private let delegateProxy = SparkleUpdaterDelegateProxy()
    @ObservationIgnored
    let userDriver: BrimlessSparkleUserDriver
    @ObservationIgnored
    private var activeCheckContinuation: CheckedContinuation<Void, Never>?

    init(
        configureSparkle: Bool = true,
        defaults: UserDefaults = .standard,
        currentVersionOverride: String? = nil
    ) {
        self.defaults = defaults
        self.currentVersionOverride = currentVersionOverride
        self.userDriver = BrimlessSparkleUserDriver()
        if defaults.object(forKey: Self.autoUpdateDefaultsKey) == nil {
            self.automaticUpdatesEnabled = true
        } else {
            self.automaticUpdatesEnabled = defaults.bool(forKey: Self.autoUpdateDefaultsKey)
        }
        self.userDriver.service = self
        restorePersistedUpdateIfValid()

        if configureSparkle {
            configureSparkleIfAvailable()
        }
    }

    var currentVersion: String {
        if let override = currentVersionOverride { return override }
        return (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "2.0.0"
    }

    var skippedVersion: String? {
        defaults.string(forKey: Self.skippedUpdateVersionKey)
    }

    private func restorePersistedUpdateIfValid() {
        let current = currentVersion
        if let skipped = skippedVersion, !Self.isVersion(skipped, newerThan: current) {
            defaults.removeObject(forKey: Self.skippedUpdateVersionKey)
        }

        guard let data = defaults.data(forKey: Self.cachedAvailableUpdateKey),
              let cached = try? JSONDecoder().decode(AppReleaseInfo.self, from: data) else {
            return
        }

        // Clear stale cache once the user has installed that version (or newer),
        // or if the user explicitly skipped that version.
        guard Self.isVersion(cached.version, newerThan: current),
              skippedVersion != cached.version else {
            defaults.removeObject(forKey: Self.cachedAvailableUpdateKey)
            return
        }

        availableUpdate = cached
        status = .available(cached)
    }

    private func persistAvailableUpdate(_ release: AppReleaseInfo?) {
        if let release, let data = try? JSONEncoder().encode(release) {
            defaults.set(data, forKey: Self.cachedAvailableUpdateKey)
        } else {
            defaults.removeObject(forKey: Self.cachedAvailableUpdateKey)
        }
    }

    private func configureSparkleIfAvailable() {
        // Sparkle requires running from a .app bundle with both SUFeedURL and SUPublicEDKey set.
        // In local ad-hoc dev builds before EdDSA keys are embedded, skip starting Sparkle
        // rather than raising a misconfiguration error on launch.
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
            let release = Self.releaseInfo(from: item)
            self.recordDiscoveredUpdate(release)
        }

        delegateProxy.onDidNotFindUpdate = { [weak self] _ in
            guard let self else { return }
            if !self.userDriver.hasPendingInstallReply {
                self.availableUpdate = nil
                self.persistAvailableUpdate(nil)
                self.status = .upToDate(latestVersion: self.currentVersion)
                self.finishActiveCheck()
            }
        }

        delegateProxy.onDidAbortWithError = { [weak self] error in
            guard let self else { return }
            if Self.isNoUpdateError(error) {
                self.availableUpdate = nil
                self.persistAvailableUpdate(nil)
                self.status = .upToDate(latestVersion: self.currentVersion)
            } else {
                self.status = .error(Self.friendlyErrorMessage(for: error))
            }
            self.canCancelCurrentOperation = false
            self.canRetryTermination = false
            self.finishActiveCheck()
        }

        let spuUpdater = SPUUpdater(
            hostBundle: Bundle.main,
            applicationBundle: Bundle.main,
            userDriver: userDriver,
            delegate: delegateProxy
        )
        spuUpdater.automaticallyChecksForUpdates = automaticUpdatesEnabled
        spuUpdater.automaticallyDownloadsUpdates = false
        spuUpdater.sendsSystemProfile = false
        spuUpdater.updateCheckInterval = Self.dailyCheckIntervalSeconds

        do {
            try spuUpdater.start()
            self.updater = spuUpdater
            self.isSparkleConfigured = true
        } catch {
            self.updater = nil
            self.isSparkleConfigured = false
        }
    }

    func checkOnLaunchSilently() {
        detectJustUpdated()
        guard automaticUpdatesEnabled, let updater else { return }
        updater.automaticallyChecksForUpdates = true
        updater.updateCheckInterval = Self.dailyCheckIntervalSeconds

        // If an update badge was restored from a previous session, quietly re-verify in the
        // background after launch settles so the badge stays accurate without blocking startup.
        if availableUpdate != nil {
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(2.5))
                guard !Task.isCancelled, let self, self.automaticUpdatesEnabled, let updater = self.updater else {
                    return
                }
                if !self.status.isBusy, updater.canCheckForUpdates {
                    updater.checkForUpdatesInBackground()
                }
            }
        }
    }

    private func detectJustUpdated() {
        let current = currentVersion
        let previous = defaults.string(forKey: Self.lastLaunchedVersionKey)
        defaults.set(current, forKey: Self.lastLaunchedVersionKey)

        // Ensure any cached update that is no longer newer than the running version is cleared.
        if let cached = availableUpdate, !Self.isVersion(cached.version, newerThan: current) {
            availableUpdate = nil
            persistAvailableUpdate(nil)
            if case .available = status {
                status = .idle
            }
        }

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
        // Never interrupt an active download, extraction, or installation.
        if case .downloading = status { return }
        if case .extracting = status { return }
        if case .installing = status { return }

        guard let updater, isSparkleConfigured else {
            if !silent {
                status = .error("Automatic updates are disabled in local development builds without a signing key. Check GitHub Releases directly.")
            }
            return
        }

        if silent {
            updater.checkForUpdatesInBackground()
            return
        }

        // If Sparkle already found an update in this session and is awaiting user choice, show it immediately.
        if userDriver.hasPendingInstallReply, let availableUpdate {
            status = .available(availableUpdate)
            return
        }

        guard updater.canCheckForUpdates else {
            return
        }

        userDriver.autoInstallOnUpdateFound = false
        isUserInitiatedCheck = true
        status = .checking

        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            finishActiveCheck()
            activeCheckContinuation = continuation
            updater.checkForUpdates()
        }
    }

    /// One-click Update & Relaunch driven entirely inside Brimless's sheet.
    func installUpdate(_ release: AppReleaseInfo) async {
        if release.isInformationOnly {
            NSWorkspace.shared.open(release.htmlURL)
            userDriver.dismissPendingPrompt()
            return
        }

        guard let updater, isSparkleConfigured else {
            NSWorkspace.shared.open(release.htmlURL)
            return
        }

        // If Sparkle is already holding an open update prompt, reply `.install` immediately.
        if userDriver.confirmInstall() {
            return
        }

        // Otherwise (e.g. after dismissing earlier or after a background discovery), kick off
        // a fresh Sparkle check with `autoInstallOnUpdateFound = true` so it proceeds straight
        // into download -> EdDSA verify -> extract -> install & relaunch with zero extra clicks.
        guard updater.canCheckForUpdates else { return }
        status = .checking
        updater.checkForUpdates()
    }

    /// Dismisses a pending Sparkle update prompt when the user chooses "Later" or closes the sheet,
    /// freeing Sparkle's session cleanly while preserving the persisted `availableUpdate` badge.
    func dismissUpdatePromptIfNeeded() {
        guard userDriver.hasPendingInstallReply else { return }
        userDriver.dismissPendingPrompt()
    }

    /// Skips the currently available update version across relaunches until a newer version ships.
    func skipAvailableUpdate() {
        guard let version = availableUpdate?.version else { return }
        defaults.set(version, forKey: Self.skippedUpdateVersionKey)
        availableUpdate = nil
        persistAvailableUpdate(nil)
        userDriver.skipPendingPrompt()
        status = .idle
    }

    func cancelActiveUpdate() {
        userDriver.cancelActiveOperation()
    }

    func retryApplicationTermination() {
        userDriver.retryApplicationTermination()
    }

    // MARK: - Internal Driver State Callbacks

    func driverDidStartChecking() {
        status = .checking
        canCancelCurrentOperation = userDriver.canCancelActiveStep
        canRetryTermination = false
    }

    private func recordDiscoveredUpdate(_ release: AppReleaseInfo) {
        guard Self.isVersion(release.version, newerThan: currentVersion) else {
            availableUpdate = nil
            persistAvailableUpdate(nil)
            return
        }

        if let skipped = skippedVersion {
            if release.version == skipped && !isUserInitiatedCheck {
                return
            }
            if Self.isVersion(release.version, newerThan: skipped) || isUserInitiatedCheck {
                defaults.removeObject(forKey: Self.skippedUpdateVersionKey)
            }
        }

        availableUpdate = release
        persistAvailableUpdate(release)
        switch status {
        case .downloading, .extracting, .installing:
            break
        default:
            status = .available(release)
        }
    }

    func driverDidFindUpdate(_ release: AppReleaseInfo) {
        recordDiscoveredUpdate(release)
        isUserInitiatedCheck = false
        canCancelCurrentOperation = false
        canRetryTermination = false
        finishActiveCheck()
    }

    func driverDidReceiveReleaseNotes(_ rawHTMLOrText: String) {
        guard let existing = availableUpdate else { return }
        let cleaned = Self.stripHTML(rawHTMLOrText)
        guard !cleaned.isEmpty else { return }
        let updated = AppReleaseInfo(
            version: existing.version,
            tagName: existing.tagName,
            title: existing.title,
            notes: cleaned,
            htmlURL: existing.htmlURL,
            isInformationOnly: existing.isInformationOnly
        )
        availableUpdate = updated
        persistAvailableUpdate(updated)
        if case .available = status {
            status = .available(updated)
        }
    }

    func driverDidNotFindUpdate() {
        isUserInitiatedCheck = false
        availableUpdate = nil
        persistAvailableUpdate(nil)
        status = .upToDate(latestVersion: currentVersion)
        canCancelCurrentOperation = false
        canRetryTermination = false
        finishActiveCheck()
    }

    func driverDidEncounterError(_ error: Error) {
        isUserInitiatedCheck = false
        if Self.isNoUpdateError(error) {
            availableUpdate = nil
            persistAvailableUpdate(nil)
            status = .upToDate(latestVersion: currentVersion)
        } else {
            status = .error(Self.friendlyErrorMessage(for: error))
        }
        canCancelCurrentOperation = false
        canRetryTermination = false
        finishActiveCheck()
    }

    func driverDidUpdateDownload(receivedBytes: Int64, expectedBytes: Int64) {
        status = .downloading(receivedBytes: receivedBytes, expectedBytes: expectedBytes)
        canCancelCurrentOperation = userDriver.canCancelActiveStep
        canRetryTermination = false
    }

    func driverDidUpdateExtraction(progress: Double) {
        status = .extracting(progress: progress)
        canCancelCurrentOperation = false
        canRetryTermination = false
    }

    func driverDidBeginInstalling(canRetryTermination: Bool) {
        status = .installing
        canCancelCurrentOperation = false
        self.canRetryTermination = canRetryTermination
    }

    func driverDidDismissSession() {
        canCancelCurrentOperation = false
        canRetryTermination = false
        if status.isBusy {
            if let availableUpdate {
                status = .available(availableUpdate)
            } else {
                status = .idle
            }
        }
        finishActiveCheck()
    }

    func driverDidRequestFocus() {
        onRequestUpdateWindowFocus?()
    }

    private func finishActiveCheck() {
        if let continuation = activeCheckContinuation {
            activeCheckContinuation = nil
            continuation.resume()
        }
    }

    // MARK: - Helpers & Error Mapping

    static func releaseInfo(from item: SUAppcastItem) -> AppReleaseInfo {
        let version = item.displayVersionString.isEmpty ? item.versionString : item.displayVersionString
        let plainNotes = stripHTML(item.itemDescription ?? "")
        let targetURL: URL
        if item.isInformationOnlyUpdate, let infoURL = item.infoURL {
            targetURL = infoURL
        } else {
            targetURL = item.releaseNotesURL ?? releasesPageURL
        }
        return AppReleaseInfo(
            version: version,
            tagName: "v\(version)",
            title: item.title ?? "Brimless v\(version)",
            notes: plainNotes,
            htmlURL: targetURL,
            isInformationOnly: item.isInformationOnlyUpdate
        )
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

    nonisolated static func stripHTML(_ html: String) -> String {
        let withBreaks = html
            .replacingOccurrences(of: #"<li[^>]*>"#, with: "\n- ", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: #"</li>"#, with: "\n", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: #"</h[1-6]>"#, with: "\n", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: #"</p>"#, with: "\n", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: #"<br\s*/?>"#, with: "\n", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression)

        return decodeHTMLEntities(withBreaks)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private nonisolated static func decodeHTMLEntities(_ text: String) -> String {
        let namedEntities: [(String, String)] = [
            ("&quot;", "\""),
            ("&apos;", "'"),
            ("&lt;", "<"),
            ("&gt;", ">"),
            ("&nbsp;", " "),
            ("&middot;", "·"),
            ("&bull;", "•"),
            ("&mdash;", "—"),
            ("&ndash;", "–"),
            ("&rarr;", "→"),
            ("&hellip;", "…")
        ]

        var current = text
        // Loop up to 3 passes so double-encoded feeds (e.g. `&amp;quot;What&amp;#x27;s New&amp;quot;`)
        // decode cleanly without risking infinite expansion.
        for _ in 0..<3 {
            var next = current
            next = decodeNumericHTMLEntities(next)
            for (entity, replacement) in namedEntities {
                next = next.replacingOccurrences(of: entity, with: replacement)
            }
            next = next.replacingOccurrences(of: "&amp;", with: "&")
            if next == current { break }
            current = next
        }
        return current
    }

    private nonisolated static func decodeNumericHTMLEntities(_ text: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: #"&#(?:x([0-9A-Fa-f]+)|(\d+));"#) else {
            return text
        }
        let nsText = text as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: nsText.length))
        guard !matches.isEmpty else { return text }

        let mutable = NSMutableString(string: text)
        for match in matches.reversed() {
            let scalarValue: UInt32?
            if match.range(at: 1).location != NSNotFound {
                scalarValue = UInt32(nsText.substring(with: match.range(at: 1)), radix: 16)
            } else if match.range(at: 2).location != NSNotFound {
                scalarValue = UInt32(nsText.substring(with: match.range(at: 2)), radix: 10)
            } else {
                scalarValue = nil
            }
            if let value = scalarValue, let scalar = UnicodeScalar(value) {
                mutable.replaceCharacters(in: match.range, with: String(scalar))
            }
        }
        return mutable as String
    }
}
