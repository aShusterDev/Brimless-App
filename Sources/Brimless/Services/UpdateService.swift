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

            // Stop before detailed GitHub-only changelog sections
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
        // Convert markdown links [label](url) -> label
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
    case downloading(AppReleaseInfo)
    case installing(AppReleaseInfo)
    case error(String)
}

@MainActor
@Observable
final class UpdateService {
    nonisolated static let repoSlug = "aShusterDev/Brimless-App"
    nonisolated static let releasesPageURL = URL(string: "https://github.com/aShusterDev/Brimless-App/releases/latest")!
    nonisolated static let repoPageURL = URL(string: "https://github.com/aShusterDev/Brimless-App")!
    nonisolated static let feedbackURL = URL(string: "https://github.com/aShusterDev/Brimless-App/issues/new")!
    nonisolated static let buyMeACoffeeURL = URL(string: "https://buymeacoffee.com/ashusterdev")!

    private static let autoUpdateDefaultsKey = "brimless.automaticUpdatesEnabled"
    private static let lastLaunchedVersionKey = "brimless.lastLaunchedVersion"

    private(set) var status: UpdateStatus = .idle
    private(set) var availableUpdate: AppReleaseInfo?
    private(set) var justUpdatedVersion: String?
    var isShowingSheet: Bool = false

    var automaticUpdatesEnabled: Bool {
        didSet {
            UserDefaults.standard.set(automaticUpdatesEnabled, forKey: Self.autoUpdateDefaultsKey)
            if automaticUpdatesEnabled {
                schedulePeriodicChecks()
            } else {
                backgroundTask?.cancel()
                backgroundTask = nil
            }
        }
    }

    @ObservationIgnored
    private var backgroundTask: Task<Void, Never>?

    init() {
        if UserDefaults.standard.object(forKey: Self.autoUpdateDefaultsKey) == nil {
            self.automaticUpdatesEnabled = true
        } else {
            self.automaticUpdatesEnabled = UserDefaults.standard.bool(forKey: Self.autoUpdateDefaultsKey)
        }
    }

    var currentVersion: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "1.2.3"
    }

    var currentBuild: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String) ?? "1"
    }

    func checkOnLaunchSilently() {
        detectJustUpdated()
        guard automaticUpdatesEnabled else { return }
        schedulePeriodicChecks()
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

    private func schedulePeriodicChecks() {
        backgroundTask?.cancel()
        backgroundTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.5))
            while !Task.isCancelled {
                guard let self, self.automaticUpdatesEnabled else { break }
                await self.checkForUpdates(silent: true)
                try? await Task.sleep(for: .seconds(6 * 60 * 60))
            }
        }
    }

    func checkForUpdates(silent: Bool = false) async {
        status = .checking

        do {
            let release = try await Self.fetchLatestRelease(currentVersion: currentVersion)
            if Self.isVersion(release.version, newerThan: currentVersion) {
                availableUpdate = release
                status = .available(release)
            } else {
                availableUpdate = nil
                status = .upToDate(latestVersion: release.version)
            }
        } catch {
            if silent {
                status = .idle
            } else {
                status = .error(error.localizedDescription)
            }
        }
    }

    func installUpdate(_ release: AppReleaseInfo) async {
        var resolvedRelease = release
        var zipURL = release.zipAssetURL

        // If the initial check caught GitHub mid-upload (before assets finished attaching),
        // re-fetch the release ignoring cache and fall back to the canonical release ZIP URL.
        if zipURL == nil {
            status = .downloading(release)
            if let refreshed = try? await Self.fetchLatestRelease(currentVersion: currentVersion),
               refreshed.tagName == release.tagName,
               let freshZip = refreshed.zipAssetURL {
                resolvedRelease = refreshed
                availableUpdate = refreshed
                zipURL = freshZip
            } else {
                zipURL = URL(string: "https://github.com/\(Self.repoSlug)/releases/download/\(release.tagName)/Brimless-macOS.zip")
            }
        }

        guard let finalZipURL = zipURL else {
            NSWorkspace.shared.open(resolvedRelease.htmlURL)
            status = .available(resolvedRelease)
            return
        }

        status = .downloading(resolvedRelease)

        do {
            let extractedApp = try await Self.downloadAndExtractApp(from: finalZipURL)
            status = .installing(resolvedRelease)

            let currentBundle = Bundle.main.bundleURL
            guard currentBundle.pathExtension.lowercased() == "app" else {
                // Not running as a .app bundle (e.g. swift run) — reveal extracted update in Finder.
                NSWorkspace.shared.activateFileViewerSelecting([extractedApp])
                status = .available(resolvedRelease)
                return
            }

            try await Self.replaceAndRelaunch(currentAppURL: currentBundle, newAppURL: extractedApp)
        } catch PrivilegedError.cancelled {
            status = .available(resolvedRelease)
        } catch {
            status = .error("Update failed: \(error.localizedDescription)")
        }
    }

    // MARK: - Networking & Version Comparison

    private struct GitHubReleaseDTO: Decodable {
        struct Asset: Decodable {
            let name: String
            let browser_download_url: String
        }
        let tag_name: String
        let name: String?
        let body: String?
        let html_url: String
        let assets: [Asset]
    }

    private nonisolated static func fetchLatestRelease(currentVersion: String) async throws -> AppReleaseInfo {
        guard let url = URL(string: "https://api.github.com/repos/\(repoSlug)/releases/latest") else {
            throw URLError(.badURL)
        }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Brimless/\(currentVersion)", forHTTPHeaderField: "User-Agent")
        request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        guard (200...299).contains(http.statusCode) else {
            throw NSError(
                domain: "BrimlessUpdater",
                code: http.statusCode,
                userInfo: [NSLocalizedDescriptionKey: "GitHub returned status \(http.statusCode). Please try again later."]
            )
        }

        let dto = try JSONDecoder().decode(GitHubReleaseDTO.self, from: data)
        let cleanVersion = dto.tag_name.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "^v", with: "", options: .regularExpression)

        let zipAsset = dto.assets.first { $0.name.lowercased().hasSuffix(".zip") }
            .flatMap { URL(string: $0.browser_download_url) }
        let dmgAsset = dto.assets.first { $0.name.lowercased().hasSuffix(".dmg") }
            .flatMap { URL(string: $0.browser_download_url) }

        return AppReleaseInfo(
            version: cleanVersion,
            tagName: dto.tag_name,
            title: (dto.name?.isEmpty == false ? dto.name! : "Brimless \(dto.tag_name)"),
            notes: (dto.body ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            htmlURL: URL(string: dto.html_url) ?? releasesPageURL,
            zipAssetURL: zipAsset,
            dmgAssetURL: dmgAsset
        )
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

    private nonisolated static func downloadAndExtractApp(from zipURL: URL) async throws -> URL {
        let (tempZipURL, response) = try await URLSession.shared.download(from: zipURL)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw NSError(
                domain: "BrimlessUpdater",
                code: http.statusCode,
                userInfo: [NSLocalizedDescriptionKey: "Download failed with HTTP \(http.statusCode)."]
            )
        }

        let workDir = URL(fileURLWithPath: "/tmp")
            .appendingPathComponent("brimless-update-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: workDir, withIntermediateDirectories: true)

        let localZip = workDir.appendingPathComponent("Brimless-macOS.zip")
        try FileManager.default.moveItem(at: tempZipURL, to: localZip)

        let extractDir = workDir.appendingPathComponent("extracted", isDirectory: true)
        try FileManager.default.createDirectory(at: extractDir, withIntermediateDirectories: true)

        try runTool("/usr/bin/ditto", args: ["-x", "-k", localZip.path, extractDir.path])

        let appURL = extractDir.appendingPathComponent("Brimless.app")
        let execURL = appURL.appendingPathComponent("Contents/MacOS/Brimless")
        guard FileManager.default.fileExists(atPath: execURL.path) else {
            throw NSError(
                domain: "BrimlessUpdater",
                code: 10,
                userInfo: [NSLocalizedDescriptionKey: "Downloaded archive did not contain a valid Brimless.app."]
            )
        }

        // Remove any quarantine attributes inside /tmp before swapping into place
        _ = try? runTool("/usr/bin/xattr", args: ["-cr", appURL.path])

        return appURL
    }

    private nonisolated static func runTool(_ path: String, args: [String]) throws {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: path)
        proc.arguments = args
        try proc.run()
        proc.waitUntilExit()
        guard proc.terminationStatus == 0 else {
            throw NSError(
                domain: "BrimlessUpdater",
                code: Int(proc.terminationStatus),
                userInfo: [NSLocalizedDescriptionKey: "\(path) failed with exit code \(proc.terminationStatus)."]
            )
        }
    }

    private static func replaceAndRelaunch(currentAppURL: URL, newAppURL: URL) async throws {
        let fm = FileManager.default
        let targetPath = currentAppURL.standardizedFileURL.path
        let parentDir = currentAppURL.deletingLastPathComponent().path
        let newPath = newAppURL.standardizedFileURL.path
        let stagingDir = newAppURL.deletingLastPathComponent().deletingLastPathComponent().path
        let pid = ProcessInfo.processInfo.processIdentifier

        let escapedTarget = ShellEscape.singleQuoted(targetPath)
        let escapedNew = ShellEscape.singleQuoted(newPath)
        let escapedStage = ShellEscape.singleQuoted(stagingDir)

        // Probe whether we can actually write/replace inside the parent directory without
        // hitting macOS App Management or root ownership restrictions.
        let probePath = "\(parentDir)/.brimless-update-probe-\(UUID().uuidString)"
        let canWriteDirectly = fm.createFile(atPath: probePath, contents: Data())
        if canWriteDirectly {
            try? fm.removeItem(atPath: probePath)
        }

        if canWriteDirectly {
            let adminShellCmd = "/bin/rm -rf \(escapedTarget) && /bin/mv \(escapedNew) \(escapedTarget) && /usr/bin/xattr -cr \(escapedTarget) 2>/dev/null || true"
            let appleScriptLine = "do shell script \(ShellEscape.appleScriptQuoted(adminShellCmd)) with prompt \"Brimless needs administrator permission to finish installing the update.\" with administrator privileges"

            let scriptPath = "\(stagingDir)/install.sh"
            let script = """
            #!/bin/bash
            for _ in $(seq 1 50); do
              kill -0 \(pid) 2>/dev/null || break
              sleep 0.1
            done
            if /bin/rm -rf \(escapedTarget) && /bin/mv \(escapedNew) \(escapedTarget); then
              /usr/bin/xattr -cr \(escapedTarget) 2>/dev/null || true
              /usr/bin/open \(escapedTarget)
              /bin/rm -rf \(escapedStage)
            else
              /usr/bin/osascript <<'BRIMLESS_UPDATE_AS'
            \(appleScriptLine)
            BRIMLESS_UPDATE_AS
              if [ $? -eq 0 ]; then
                /usr/bin/open \(escapedTarget)
              fi
              /bin/rm -rf \(escapedStage)
            fi
            """
            try script.write(toFile: scriptPath, atomically: true, encoding: .utf8)
            try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptPath)

            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/nohup")
            proc.arguments = ["/bin/bash", scriptPath]
            proc.standardInput = FileHandle.nullDevice
            proc.standardOutput = FileHandle.nullDevice
            proc.standardError = FileHandle.nullDevice
            try proc.run()

            terminateCleanlyForRelaunch()
        } else {
            // Admin swap when installed in a protected/root-owned location
            let cmd = "/bin/rm -rf \(escapedTarget) && /bin/mv \(escapedNew) \(escapedTarget) && /usr/bin/xattr -cr \(escapedTarget) 2>/dev/null || true && /bin/rm -rf \(escapedStage)"
            try await PrivilegedRunner.runShellCommandWithAdminPrivileges(
                cmd,
                prompt: "Brimless needs administrator permission to install the update into Applications."
            )

            let relaunch = Process()
            relaunch.executableURL = URL(fileURLWithPath: "/usr/bin/open")
            relaunch.arguments = ["-n", targetPath]
            try? relaunch.run()

            terminateCleanlyForRelaunch()
        }
    }

    private static func terminateCleanlyForRelaunch() {
        // Close any open windows/sheets first so AppKit never blocks termination with a modal beep.
        for window in NSApp.windows {
            if let sheetParent = window.sheetParent {
                sheetParent.endSheet(window)
            }
            window.orderOut(nil)
        }
        NSApp.terminate(nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            exit(0)
        }
    }
}
