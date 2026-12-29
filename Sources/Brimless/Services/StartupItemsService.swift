import AppKit
import Darwin
import Foundation
import Observation

struct StartupAgentItem: Identifiable, Sendable, Equatable {
    let id: String
    let plistURL: URL
    let label: String
    let displayName: String
    let programPath: String?
    let runAtLoad: Bool
    var isEnabled: Bool
    let isOrphaned: Bool
    let sizeBytes: UInt64
}

/// Manages user-level background login/launch agents in `~/Library/LaunchAgents`.
/// Strictly zero Full Disk Access, zero Apple system daemons, and Trash-first removal.
@MainActor
@Observable
final class StartupItemsService {
    /// Public macOS System Settings deep link for Login Items & Extensions (zero private APIs, zero Full Disk Access).
    nonisolated static let loginItemsSettingsURL = URL(
        string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension"
    )!

    private(set) var items: [StartupAgentItem] = []
    private(set) var isScanning: Bool = false
    private(set) var togglingIDs: Set<String> = []
    private(set) var statusMessage: String?
    private(set) var errorMessage: String?
    weak var historyService: CleanupHistoryService?

    func openSystemLoginItemsSettings() {
        NSWorkspace.shared.open(Self.loginItemsSettingsURL)
    }

    var orphanedCount: Int {
        items.filter(\.isOrphaned).count
    }

    var enabledCount: Int {
        items.filter(\.isEnabled).count
    }

    func scan() {
        Task {
            await scanAndWait()
        }
    }

    func scanAndWait() async {
        guard !isScanning else { return }
        isScanning = true
        errorMessage = nil

        let discovered = await Task.detached(priority: .userInitiated) {
            Self.discoverUserLaunchAgents()
        }.value

        self.items = discovered
        self.isScanning = false
    }

    func setEnabled(_ enabled: Bool, for item: StartupAgentItem) async {
        guard !togglingIDs.contains(item.id) else { return }
        togglingIDs.insert(item.id)
        errorMessage = nil
        statusMessage = nil

        let url = item.plistURL
        let label = item.label
        let success = await Task.detached(priority: .userInitiated) {
            Self.applyLaunchAgentState(plistURL: url, label: label, enabled: enabled)
        }.value

        togglingIDs.remove(item.id)
        if success {
            if let idx = items.firstIndex(where: { $0.id == item.id }) {
                items[idx].isEnabled = enabled
            }
            statusMessage = "\(enabled ? "Enabled" : "Paused") \(item.displayName)."
        } else {
            errorMessage = "Couldn't update \(item.displayName). It may be locked by macOS."
        }
    }

    func moveToTrash(_ item: StartupAgentItem) async -> Bool {
        guard SystemSafetyGuard.isSafeToTrash(item.plistURL) else { return false }
        guard !togglingIDs.contains(item.id) else { return false }
        togglingIDs.insert(item.id)
        errorMessage = nil
        statusMessage = nil

        let url = item.plistURL
        let label = item.label
        let outcome = await Task.detached(priority: .userInitiated) { () -> (Bool, String?) in
            Self.bootoutAgent(plistURL: url, label: label)
            do {
                var outURL: NSURL?
                try FileManager.default.trashItem(at: url, resultingItemURL: &outURL)
                return (true, outURL?.path)
            } catch {
                return (false, nil)
            }
        }.value

        togglingIDs.remove(item.id)
        if outcome.0 {
            historyService?.record(
                source: .startup,
                itemName: item.plistURL.lastPathComponent,
                originalURL: item.plistURL,
                trashedURL: outcome.1.map { URL(fileURLWithPath: $0) },
                sizeBytes: item.sizeBytes
            )
            items.removeAll { $0.id == item.id }
            statusMessage = "Moved \(item.displayName) launch agent safely to Trash."
            return true
        } else {
            errorMessage = "Couldn't move \(item.plistURL.lastPathComponent) to Trash."
            return false
        }
    }

    // MARK: - Discovery & Safe launchctl Operations

    private nonisolated static func discoverUserLaunchAgents() -> [StartupAgentItem] {
        let fm = FileManager.default
        let agentsDir = fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents", isDirectory: true)
        guard fm.fileExists(atPath: agentsDir.path),
              let entries = try? fm.contentsOfDirectory(
                  at: agentsDir,
                  includingPropertiesForKeys: [.fileSizeKey],
                  options: [.skipsHiddenFiles]
              ) else {
            return []
        }

        let disabledOverrides = readDisabledOverrides()
        var results: [StartupAgentItem] = []

        for url in entries where url.pathExtension.lowercased() == "plist" {
            guard SystemSafetyGuard.isSafeToTrash(url) else { continue }
            guard let data = try? Data(contentsOf: url),
                  let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
                continue
            }

            let label = (dict["Label"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                ?? url.deletingPathExtension().lastPathComponent
            let lowerLabel = label.lowercased()
            if lowerLabel.hasPrefix("com.apple.") || lowerLabel == "com.brimless.mac" {
                continue
            }

            var programPath = dict["Program"] as? String
            if programPath == nil, let args = dict["ProgramArguments"] as? [String], let first = args.first {
                programPath = first
            }

            let isOrphaned: Bool = {
                guard let path = programPath, path.hasPrefix("/") else { return false }
                // Skip shell interpreters whose target is in later arguments
                if path == "/bin/sh" || path == "/bin/bash" || path == "/bin/zsh" || path == "/usr/bin/open" {
                    return false
                }
                return !fm.fileExists(atPath: path)
            }()

            let plistDisabled = (dict["Disabled"] as? Bool) ?? false
            let overrideDisabled = disabledOverrides[label] ?? false
            let isEnabled = !(plistDisabled || overrideDisabled)
            let runAtLoad = (dict["RunAtLoad"] as? Bool) ?? false
            let sizeBytes = UInt64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)

            results.append(
                StartupAgentItem(
                    id: url.standardizedFileURL.path,
                    plistURL: url,
                    label: label,
                    displayName: friendlyName(label: label, programPath: programPath),
                    programPath: programPath,
                    runAtLoad: runAtLoad,
                    isEnabled: isEnabled,
                    isOrphaned: isOrphaned,
                    sizeBytes: sizeBytes
                )
            )
        }

        return results.sorted { lhs, rhs in
            if lhs.isOrphaned != rhs.isOrphaned { return lhs.isOrphaned && !rhs.isOrphaned }
            if lhs.isEnabled != rhs.isEnabled { return lhs.isEnabled && !rhs.isEnabled }
            return lhs.displayName.localizedCaseInsensitiveCompare(rhs.displayName) == .orderedAscending
        }
    }

    private nonisolated static func friendlyName(label: String, programPath: String?) -> String {
        if let path = programPath, let appRange = path.range(of: ".app", options: .caseInsensitive) {
            let appBundlePath = String(path[..<appRange.upperBound])
            let appName = URL(fileURLWithPath: appBundlePath).deletingPathExtension().lastPathComponent
            if !appName.isEmpty {
                return appName
            }
        }
        let parts = label.split(separator: ".").map(String.init)
        if parts.count >= 3, ["com", "org", "net", "io", "app", "dev", "me", "co"].contains(parts[0].lowercased()) {
            return parts.dropFirst().joined(separator: " ").capitalized
        }
        return label
    }

    private nonisolated static func readDisabledOverrides() -> [String: Bool] {
        let uid = getuid()
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        proc.arguments = ["print-disabled", "gui/\(uid)"]
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = FileHandle.nullDevice
        do {
            try proc.run()
            proc.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let text = String(data: data, encoding: .utf8) ?? ""
            var map: [String: Bool] = [:]
            for line in text.components(separatedBy: .newlines) {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                guard trimmed.hasPrefix("\""), let sepRange = trimmed.range(of: "\" => ") else { continue }
                let key = String(trimmed[trimmed.index(after: trimmed.startIndex)..<sepRange.lowerBound])
                let val = trimmed[sepRange.upperBound...].lowercased()
                if val.contains("disabled") || val.contains("true") {
                    map[key] = true
                } else if val.contains("enabled") || val.contains("false") {
                    map[key] = false
                }
            }
            return map
        } catch {
            return [:]
        }
    }

    private nonisolated static func bootoutAgent(plistURL: URL, label: String) {
        let uid = getuid()
        runLaunchctl(["bootout", "gui/\(uid)", plistURL.path])
        runLaunchctl(["disable", "gui/\(uid)/\(label)"])
    }

    private nonisolated static func applyLaunchAgentState(plistURL: URL, label: String, enabled: Bool) -> Bool {
        let uid = getuid()
        if enabled {
            runLaunchctl(["enable", "gui/\(uid)/\(label)"])
            updatePlistDisabledFlag(plistURL, disabled: false)
            runLaunchctl(["bootstrap", "gui/\(uid)", plistURL.path])
        } else {
            runLaunchctl(["bootout", "gui/\(uid)", plistURL.path])
            runLaunchctl(["disable", "gui/\(uid)/\(label)"])
            updatePlistDisabledFlag(plistURL, disabled: true)
        }
        return true
    }

    private nonisolated static func updatePlistDisabledFlag(_ url: URL, disabled: Bool) {
        guard let data = try? Data(contentsOf: url),
              var dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            return
        }
        dict["Disabled"] = disabled
        if let out = try? PropertyListSerialization.data(fromPropertyList: dict, format: .xml, options: 0) {
            try? out.write(to: url, options: .atomic)
        }
    }

    @discardableResult
    private nonisolated static func runLaunchctl(_ args: [String]) -> Int32 {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        proc.arguments = args
        proc.standardOutput = FileHandle.nullDevice
        proc.standardError = FileHandle.nullDevice
        do {
            try proc.run()
            proc.waitUntilExit()
            return proc.terminationStatus
        } catch {
            return -1
        }
    }
}
