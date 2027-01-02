import Foundation
import Sparkle
import Testing
@testable import BrimlessCore

@Suite("Sparkle Update Error Handling & Custom SPUUserDriver")
struct UpdateErrorTests {
    @Test("Treats Sparkle SUNoUpdateError (1001) as up-to-date rather than an error")
    func recognizesNoUpdateError() {
        let noUpdate = NSError(domain: SUSparkleErrorDomain, code: Int(SUError.noUpdateError.rawValue))
        #expect(UpdateService.isNoUpdateError(noUpdate))

        let realError = NSError(domain: SUSparkleErrorDomain, code: Int(SUError.appcastError.rawValue))
        #expect(!UpdateService.isNoUpdateError(realError))
    }

    @Test("Maps offline, timeout, feed-unreachable, and signature errors to friendly user copy")
    func mapsErrorsToFriendlyCopy() {
        let offline = NSError(domain: NSURLErrorDomain, code: NSURLErrorNotConnectedToInternet)
        let offlineMsg = UpdateService.friendlyErrorMessage(for: offline)
        #expect(offlineMsg.localizedCaseInsensitiveContains("offline"))
        #expect(!offlineMsg.contains("NSURLError"))

        let wrappedOffline = NSError(
            domain: SUSparkleErrorDomain,
            code: Int(SUError.appcastError.rawValue),
            userInfo: [NSUnderlyingErrorKey: offline]
        )
        #expect(UpdateService.friendlyErrorMessage(for: wrappedOffline).localizedCaseInsensitiveContains("offline"))

        let timeout = NSError(domain: NSURLErrorDomain, code: NSURLErrorTimedOut)
        #expect(UpdateService.friendlyErrorMessage(for: timeout).localizedCaseInsensitiveContains("timed out"))

        let feedError = NSError(domain: SUSparkleErrorDomain, code: Int(SUError.appcastError.rawValue))
        let feedMsg = UpdateService.friendlyErrorMessage(for: feedError)
        #expect(feedMsg.localizedCaseInsensitiveContains("update feed"))
        #expect(feedMsg.localizedCaseInsensitiveContains("GitHub Releases"))

        let sigError = NSError(domain: SUSparkleErrorDomain, code: Int(SUError.signatureError.rawValue))
        let sigMsg = UpdateService.friendlyErrorMessage(for: sigError)
        #expect(sigMsg.localizedCaseInsensitiveContains("signature"))
    }

    @Test("Custom SPUUserDriver drives full one-click Update & Relaunch lifecycle without native dialogs")
    @MainActor
    func customUserDriverOneClickLifecycle() {
        let suiteName = "com.brimless.test.update.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let service = UpdateService(configureSparkle: false, defaults: defaults, currentVersionOverride: "2.0.0")
        let driver = service.userDriver

        let sampleRelease = AppReleaseInfo(
            version: "2.0.1",
            tagName: "v2.0.1",
            title: "Brimless v2.0.1",
            notes: "- In-app Sparkle update flow",
            htmlURL: UpdateService.releasesPageURL
        )

        // 1. Check initiated
        driver.showUserInitiatedUpdateCheck(cancellation: {})
        #expect(service.status == .checking)
        #expect(service.canCancelCurrentOperation)

        // 2. Update found -> held cleanly awaiting one-click confirmation
        var installChoices: [SPUUserUpdateChoice] = []
        driver.handleUpdateFound(release: sampleRelease) { choice in
            installChoices.append(choice)
        }
        #expect(service.status == .available(sampleRelease))
        #expect(service.availableUpdate == sampleRelease)
        #expect(driver.hasPendingInstallReply)
        #expect(installChoices.isEmpty)

        // 3. Single click on Update & Relaunch triggers `.install` exactly once
        #expect(driver.confirmInstall())
        #expect(installChoices == [.install])
        #expect(!driver.hasPendingInstallReply)
        #expect(!driver.confirmInstall(), "Reply closure must never fire twice")

        // 4. Download progress updates inside sheet and supports cancellation
        driver.showDownloadInitiated(cancellation: {})
        #expect(service.status == .downloading(receivedBytes: 0, expectedBytes: 0))
        #expect(service.canCancelCurrentOperation)

        driver.showDownloadDidReceiveExpectedContentLength(1_000)
        driver.showDownloadDidReceiveData(ofLength: 400)
        driver.showDownloadDidReceiveData(ofLength: 600)
        #expect(service.status == .downloading(receivedBytes: 1_000, expectedBytes: 1_000))

        // 5. Extraction progress (cancellation disabled once extraction begins)
        driver.showDownloadDidStartExtractingUpdate()
        #expect(service.status == .extracting(progress: 0))
        #expect(!service.canCancelCurrentOperation)

        driver.showExtractionReceivedProgress(0.65)
        #expect(service.status == .extracting(progress: 0.65))

        // 6. Ready to install -> automatically replies `.install` (zero second confirmation)
        var relaunchChoices: [SPUUserUpdateChoice] = []
        driver.showReady(toInstallAndRelaunch: { choice in
            relaunchChoices.append(choice)
        })
        #expect(service.status == .installing)
        #expect(relaunchChoices == [.install])

        // 7. Installing with retry support if termination delays
        var retryCount = 0
        driver.showInstallingUpdate(withApplicationTerminated: false) {
            retryCount += 1
        }
        #expect(service.canRetryTermination)
        service.retryApplicationTermination()
        #expect(retryCount == 1)

        // 8. Installed acknowledgement
        var ackCalled = false
        driver.showUpdateInstalledAndRelaunched(true) {
            ackCalled = true
        }
        #expect(ackCalled)
    }

    @Test("Custom SPUUserDriver handles Later dismissal, download cancellation, and error acknowledgement cleanly")
    @MainActor
    func customUserDriverDismissCancelAndError() {
        let suiteName = "com.brimless.test.update.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let service = UpdateService(configureSparkle: false, defaults: defaults, currentVersionOverride: "2.0.0")
        let driver = service.userDriver

        let sampleRelease = AppReleaseInfo(
            version: "2.0.1",
            tagName: "v2.0.1",
            title: "Brimless v2.0.1",
            notes: "- In-app updates",
            htmlURL: UpdateService.releasesPageURL
        )

        // Later dismisses Sparkle session cleanly without skipping version
        var choices: [SPUUserUpdateChoice] = []
        driver.handleUpdateFound(release: sampleRelease) { choices.append($0) }
        service.dismissUpdatePromptIfNeeded()
        #expect(choices == [.dismiss])
        #expect(!driver.hasPendingInstallReply)
        #expect(service.availableUpdate == sampleRelease)

        // Cancel during active download invokes Sparkle's cancellation block and resets state on dismiss
        var cancelled = false
        driver.showDownloadInitiated { cancelled = true }
        service.cancelActiveUpdate()
        #expect(cancelled)
        driver.dismissUpdateInstallation()
        #expect(service.status == .available(sampleRelease))
        #expect(!service.canCancelCurrentOperation)

        // Updater error maps to friendly copy and invokes Sparkle acknowledgement immediately
        var errorAck = false
        let offline = NSError(domain: NSURLErrorDomain, code: NSURLErrorNotConnectedToInternet)
        driver.showUpdaterError(offline) { errorAck = true }
        #expect(errorAck)
        if case .error(let message) = service.status {
            #expect(message.localizedCaseInsensitiveContains("offline"))
        } else {
            Issue.record("Expected error status after showUpdaterError, got \(service.status)")
        }

        // Update not found transitions cleanly to upToDate and invokes acknowledgement
        var notFoundAck = false
        let noUpdate = NSError(domain: SUSparkleErrorDomain, code: Int(SUError.noUpdateError.rawValue))
        driver.showUpdateNotFoundWithError(noUpdate) { notFoundAck = true }
        #expect(notFoundAck)
        #expect(service.status == .upToDate(latestVersion: service.currentVersion))
        #expect(service.availableUpdate == nil)
    }

    @Test("Parses HTML appcast What's New lists and decodes entities into clean bullet points")
    func parsesHTMLAppcastBullets() {
        let html = """
        <h3>What&#39;s New in Brimless 2.0.2</h3>
        <ul>
          <li>Software Update now shows &quot;What&#39;s New&quot; bullets right in the sheet.</li>
          <li>Low-battery amber alerts trigger below 20% unplugged &mdash; earlier heads-up.</li>
          <li>Clean icon &amp; unified DMG installer window.</li>
        </ul>
        """
        let plain = UpdateService.stripHTML(html)
        let release = AppReleaseInfo(
            version: "2.0.2",
            tagName: "v2.0.2",
            title: "Brimless 2.0.2",
            notes: plain,
            htmlURL: UpdateService.releasesPageURL
        )

        #expect(release.conciseBullets == [
            "Software Update now shows \"What's New\" bullets right in the sheet.",
            "Low-battery amber alerts trigger below 20% unplugged — earlier heads-up.",
            "Clean icon & unified DMG installer window."
        ])
    }

    @Test("Markdown release notes strip formatting, cap at 6 bullets, and stop before technical sections")
    func parsesMarkdownBulletsWithCapAndSectionStop() {
        let md = """
        ## What's New
        - **First:** Cleaner `Quick Scan` summary
        - Second item with [docs](https://example.com)
        - Third item
        - Fourth item
        - Fifth item
        - Sixth item
        - Seventh item should be capped
        ### Technical Details
        - Internal refactor must not appear
        """
        let release = AppReleaseInfo(
            version: "2.0.2",
            tagName: "v2.0.2",
            title: "Brimless 2.0.2",
            notes: md,
            htmlURL: UpdateService.releasesPageURL
        )

        #expect(release.conciseBullets.count == 6)
        #expect(release.conciseBullets[0] == "First: Cleaner Quick Scan summary")
        #expect(release.conciseBullets[1] == "Second item with docs")
        #expect(!release.conciseBullets.contains { $0.contains("Seventh") || $0.contains("Internal") })
    }

    @Test("Decodes single- and double-encoded quoted apostrophe entities in What's New bullets")
    func decodesDoubleEncodedWhatsNewEntities() {
        let singleEncoded = """
        <h3>What's New in Brimless 2.0.2</h3><ul><li>Software Update now displays clear &quot;What&#x27;s New&quot; bullet points directly inside the update sheet.</li></ul>
        """
        let doubleEncoded = """
        <h3>What&amp;#x27;s New in Brimless 2.0.2</h3><ul><li>Software Update now displays clear &amp;quot;What&amp;#x27;s New&amp;quot; bullet points directly inside the update sheet.</li><li>Battery &amp;amp; thermal alerts &amp;#8212; crisp numeric entities.</li></ul>
        """

        let singleRelease = AppReleaseInfo(
            version: "2.0.2",
            tagName: "v2.0.2",
            title: "Brimless 2.0.2",
            notes: UpdateService.stripHTML(singleEncoded),
            htmlURL: UpdateService.releasesPageURL
        )
        #expect(singleRelease.conciseBullets == [
            "Software Update now displays clear \"What's New\" bullet points directly inside the update sheet."
        ])

        let doubleRelease = AppReleaseInfo(
            version: "2.0.2",
            tagName: "v2.0.2",
            title: "Brimless 2.0.2",
            notes: UpdateService.stripHTML(doubleEncoded),
            htmlURL: UpdateService.releasesPageURL
        )
        #expect(doubleRelease.conciseBullets == [
            "Software Update now displays clear \"What's New\" bullet points directly inside the update sheet.",
            "Battery & thermal alerts — crisp numeric entities."
        ])
    }

    @Test("Persists discovered update across relaunches and clears on install, skip, or up-to-date check")
    @MainActor
    func persistsAvailableUpdateAcrossRelaunch() {
        let suiteName = "com.brimless.test.update.persist.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let release203 = AppReleaseInfo(
            version: "2.0.3",
            tagName: "v2.0.3",
            title: "Brimless v2.0.3",
            notes: "- Persisted update badge across relaunches",
            htmlURL: UpdateService.releasesPageURL
        )

        // Session 1: Update found while running v2.0.2, user clicks Later and quits app.
        let session1 = UpdateService(configureSparkle: false, defaults: defaults, currentVersionOverride: "2.0.2")
        session1.userDriver.handleUpdateFound(release: release203) { _ in }
        session1.dismissUpdatePromptIfNeeded()
        #expect(session1.availableUpdate == release203)

        // Session 2: Relaunched still on v2.0.2 -> update badge & release notes restore immediately.
        let session2 = UpdateService(configureSparkle: false, defaults: defaults, currentVersionOverride: "2.0.2")
        #expect(session2.availableUpdate == release203)
        #expect(session2.status == .available(release203))

        // Session 3: Relaunched after installing v2.0.3 -> stale cached update auto-clears.
        let session3 = UpdateService(configureSparkle: false, defaults: defaults, currentVersionOverride: "2.0.3")
        #expect(session3.availableUpdate == nil)
        #expect(session3.status == .idle)

        // Session 4: Rediscover v2.0.4 on v2.0.3, skip it -> stays suppressed on relaunch,
        // while a strictly newer v2.0.5 still surfaces cleanly.
        let release204 = AppReleaseInfo(
            version: "2.0.4",
            tagName: "v2.0.4",
            title: "Brimless v2.0.4",
            notes: "- Skipped test version",
            htmlURL: UpdateService.releasesPageURL
        )
        let release205 = AppReleaseInfo(
            version: "2.0.5",
            tagName: "v2.0.5",
            title: "Brimless v2.0.5",
            notes: "- Newer version supersedes skip",
            htmlURL: UpdateService.releasesPageURL
        )

        let session4 = UpdateService(configureSparkle: false, defaults: defaults, currentVersionOverride: "2.0.3")
        session4.userDriver.handleUpdateFound(release: release204) { _ in }
        session4.skipAvailableUpdate()
        #expect(session4.availableUpdate == nil)
        #expect(session4.skippedVersion == "2.0.4")

        let session5 = UpdateService(configureSparkle: false, defaults: defaults, currentVersionOverride: "2.0.3")
        #expect(session5.availableUpdate == nil)
        session5.userDriver.handleUpdateFound(release: release204) { _ in }
        #expect(session5.availableUpdate == nil, "Skipped version should remain suppressed during background checks")

        session5.userDriver.handleUpdateFound(release: release205) { _ in }
        #expect(session5.availableUpdate == release205)
        #expect(session5.skippedVersion == nil)

        // Background check reporting up-to-date clears persisted cache.
        session5.userDriver.showUpdateNotFoundWithError(
            NSError(domain: SUSparkleErrorDomain, code: Int(SUError.noUpdateError.rawValue))
        ) {}
        let session6 = UpdateService(configureSparkle: false, defaults: defaults, currentVersionOverride: "2.0.3")
        #expect(session6.availableUpdate == nil)
    }

    @Test("Appcast generator extracts v2.0.3 bullets from CHANGELOG.md and renders cleanly in update sheet")
    func extractsChangelogBulletsFor203AndRejectsMissingVersion() throws {
        // Locate repository root from this test source file.
        let repoRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // BrimlessTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // repo root
        let scriptURL = repoRoot.appendingPathComponent("scripts/generate-appcast.sh")
        let changelogURL = repoRoot.appendingPathComponent("CHANGELOG.md")
        try #require(FileManager.default.fileExists(atPath: scriptURL.path))
        try #require(FileManager.default.fileExists(atPath: changelogURL.path))

        func runExtract(version: String, requireBullets: Bool) throws -> (status: Int32, stdout: String, stderr: String) {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/bin/bash")
            var args = [scriptURL.path, "--extract-only", "--version", version, "--changelog", changelogURL.path]
            if requireBullets { args.append("--require-bullets") }
            proc.arguments = args
            let outPipe = Pipe()
            let errPipe = Pipe()
            proc.standardOutput = outPipe
            proc.standardError = errPipe
            try proc.run()
            proc.waitUntilExit()
            let outStr = String(data: outPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            let errStr = String(data: errPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            return (proc.terminationStatus, outStr.trimmingCharacters(in: .whitespacesAndNewlines), errStr.trimmingCharacters(in: .whitespacesAndNewlines))
        }

        // 1. Live CHANGELOG.md v2.0.3 entry extracts real <ul><li> bullets and parses cleanly for UpdateSheetView.
        let ok = try runExtract(version: "2.0.3", requireBullets: true)
        #expect(ok.status == 0, "Expected v2.0.3 extraction to succeed, stderr: \(ok.stderr)")
        #expect(ok.stdout.contains("<h3>What's New in Brimless 2.0.3</h3><ul><li>"))
        #expect(!ok.stdout.contains("&quot;") && !ok.stdout.contains("&#x27;"))

        let release = AppReleaseInfo(
            version: "2.0.3",
            tagName: "v2.0.3",
            title: "Brimless 2.0.3",
            notes: UpdateService.stripHTML(ok.stdout),
            htmlURL: UpdateService.releasesPageURL
        )
        #expect(release.conciseBullets.count == 5)
        #expect(release.conciseBullets.contains { $0.contains("persist across app relaunches") })
        #expect(release.conciseBullets.contains { $0.contains("\"What's New\"") })

        // 2. Missing version fails loudly when --require-bullets is enforced (no silent generic fallback).
        let missing = try runExtract(version: "9.9.9", requireBullets: true)
        #expect(missing.status != 0)
        #expect(missing.stderr.contains("No What's New bullets found for version 9.9.9"))
    }
}
