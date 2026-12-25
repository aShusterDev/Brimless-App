import AppKit
import Foundation
import Observation

struct AppReleaseInfo: Equatable, Sendable {
    let version: String
    let tagName: String
    let title: String
    let notes: String
    let htmlURL: URL
    let zipAssetURL: URL?
    let dmgAssetURL: URL?

    /// Extracts concise, plain-text bullet points for the in-app update dialog
    /// while full detailed changelogs remain on GitHub.
    var conciseBullets: [String] {
        let lines = notes
            .replacingOccurrences(of: "\\n", with: "\n")
            .components(separatedBy: .newlines)

        var bullets: [String] = []
        for rawLine in lines {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") || trimmed.hasPrefix("• ") else {
                continue
            }
            var cleaned = String(trimmed.dropFirst(2))
            cleaned = cleaned
                .replacingOccurrences(of: "**", with: "")
                .replacingOccurrences(of: "__", with: "")
                .replacingOccurrences(of: "`", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleaned.isEmpty {
                bullets.append(cleaned)
            }
            if bullets.count >= 6 { break }
        }

        if bullets.isEmpty {
            let fallback = notes
                .replacingOccurrences(of: "**", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !fallback.isEmpty {
                bullets.append(fallback)
            }
        }
        return bullets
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

    private(set) var status: UpdateStatus = .idle
    private(set) var availableUpdate: AppReleaseInfo?
    var isShowingSheet: Bool = false

    var currentVersion: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "1.2.0"
    }

    var currentBuild: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String) ?? "1"
    }

    func checkOnLaunchSilently() {
        Task {
            try? await Task.sleep(for: .seconds(2.5))
            await checkForUpdates(silent: true)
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
        guard let zipURL = release.zipAssetURL else {
            NSWorkspace.shared.open(release.htmlURL)
            return
        }

        status = .downloading(release)

        do {
            let extractedApp = try await Self.downloadAndExtractApp(from: zipURL)
            status = .installing(release)

            let currentBundle = Bundle.main.bundleURL
            guard currentBundle.pathExtension.lowercased() == "app" else {
                // Not running as a .app bundle (e.g. swift run) — reveal extracted update in Finder.
                NSWorkspace.shared.activateFileViewerSelecting([extractedApp])
                status = .available(release)
                return
            }

            try await Self.replaceAndRelaunch(currentAppURL: currentBundle, newAppURL: extractedApp)
        } catch PrivilegedError.cancelled {
            status = .available(release)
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
        var request = URLRequest(url: url)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Brimless/\(currentVersion)", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 15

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

        let canWriteDirectly = fm.isWritableFile(atPath: parentDir) && fm.isWritableFile(atPath: targetPath)

        if canWriteDirectly {
            let scriptPath = "\(stagingDir)/install.sh"
            let script = """
            #!/bin/bash
            while kill -0 \(pid) 2>/dev/null; do sleep 0.2; done
            /bin/rm -rf \(escapedTarget)
            /bin/mv \(escapedNew) \(escapedTarget)
            /usr/bin/open \(escapedTarget)
            /bin/rm -rf \(escapedStage)
            """
            try script.write(toFile: scriptPath, atomically: true, encoding: .utf8)
            try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptPath)

            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/bin/bash")
            proc.arguments = [scriptPath]
            try proc.run()

            NSApp.terminate(nil)
        } else {
            // Admin swap when installed in a root-owned location
            let cmd = "/bin/rm -rf \(escapedTarget) && /bin/mv \(escapedNew) \(escapedTarget) && /bin/rm -rf \(escapedStage)"
            try await PrivilegedRunner.runShellCommandWithAdminPrivileges(
                cmd,
                prompt: "Brimless needs administrator permission to install the update into Applications."
            )

            let relaunch = Process()
            relaunch.executableURL = URL(fileURLWithPath: "/usr/bin/open")
            relaunch.arguments = ["-n", targetPath]
            try? relaunch.run()

            NSApp.terminate(nil)
        }
    }
}
