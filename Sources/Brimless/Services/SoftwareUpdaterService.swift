import AppKit
import Foundation
import Observation

enum AppUpdateSource: String, Sendable, Equatable {
    case appStore = "App Store"
    case sparkle = "Direct"
    case homebrew = "Homebrew"
    case microsoft = "Microsoft"

    var icon: String {
        switch self {
        case .appStore: return "bag.fill"
        case .sparkle: return "sparkles"
        case .homebrew: return "shippingbox.fill"
        case .microsoft: return "square.grid.2x2.fill"
        }
    }
}

struct AvailableAppUpdate: Identifiable, Sendable, Equatable {
    let id: String
    let appName: String
    let bundleIdentifier: String
    let appURL: URL
    let currentVersion: String
    let latestVersion: String
    let releaseNotes: String?
    let releaseDate: Date?
    let source: AppUpdateSource
    let actionURL: URL?
    let homebrewToken: String?

    var formattedVersionChange: String {
        "v\(currentVersion) → v\(latestVersion)"
    }

    /// Clean, human-readable changelog lines with zero CSS, HTML comments, or punctuation-only noise.
    var changelogLines: [String] {
        guard let raw = releaseNotes?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return []
        }

        var cleaned: [String] = []
        var seen = Set<String>()

        for rawLine in raw.components(separatedBy: .newlines) {
            var s = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)

            // Strip common bullet prefixes and leftover comment/tag markers
            for prefix in ["- ", "* ", "• ", "· ", "— ", "– "] {
                if s.hasPrefix(prefix) {
                    s = String(s.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
                }
            }
            s = s.replacingOccurrences(of: #"^#+\s*"#, with: "", options: .regularExpression)
                .replacingOccurrences(of: "**", with: "")
                .replacingOccurrences(of: "__", with: "")
                .replacingOccurrences(of: "`", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)

            // Must contain real wording (at least 4 characters and actual letters, no CSS rules or stray symbols)
            guard Self.isMeaningfulLine(s) else { continue }

            let key = s.lowercased()
            if !seen.contains(key) {
                seen.insert(key)
                cleaned.append(s)
            }
        }
        return cleaned
    }

    /// Concise top summary bullets (max 3 short highlights) shown before expanding the full changelog.
    var summaryLines: [String] {
        let all = changelogLines
        guard !all.isEmpty else { return [] }

        // Prefer lines that describe real changes/fixes over generic "write a review" or bare version headers
        let substantive = all.filter { !Self.isLowSignalHeaderOrPromo($0, appName: appName) }
        let source = substantive.isEmpty ? all : substantive

        return Array(source.prefix(3)).map { line in
            if line.count > 135 {
                let idx = line.index(line.startIndex, offsetBy: 132)
                return String(line[..<idx]).trimmingCharacters(in: .whitespaces) + "…"
            }
            return line
        }
    }

    var hasMoreChangelog: Bool {
        changelogLines.count > summaryLines.count
    }

    private static func isMeaningfulLine(_ line: String) -> Bool {
        guard line.count >= 4 else { return false }

        // Reject stray HTML/comment fragments or CSS rules
        let lower = line.lowercased()
        if lower == "-->" || lower == "<!--" || lower.hasPrefix("-->") || lower.hasPrefix("<!--") {
            return false
        }
        if line.contains("{") && line.contains("}") {
            return false
        }
        if lower.hasPrefix("html ") || lower.hasPrefix("body ") || lower.hasPrefix("@media") || lower.hasPrefix("font-") {
            return false
        }

        // Require at least 2 actual letters (rejects "---", "1.0", "-->", pure emoji/punctuation)
        let letterCount = line.unicodeScalars.filter { CharacterSet.letters.contains($0) }.count
        return letterCount >= 2
    }

    private static func isLowSignalHeaderOrPromo(_ line: String, appName: String) -> Bool {
        let lower = line.lowercased()
        if lower == appName.lowercased() || lower.hasPrefix("\(appName.lowercased()) ") && line.count <= appName.count + 14 {
            return true
        }
        if lower.contains("write a review") || lower.contains("product hunt") || lower.contains("email ") && lower.contains("ideas") {
            return true
        }
        return false
    }
}

enum VersionComparator {
    /// Returns true if `latest` is strictly newer than `current` using numeric segment comparison.
    static func isNewer(_ latest: String, than current: String) -> Bool {
        let cleanLatest = normalize(latest)
        let cleanCurrent = normalize(current)
        guard !cleanLatest.isEmpty, !cleanCurrent.isEmpty, cleanLatest != cleanCurrent else {
            return false
        }

        let a = numericSegments(cleanLatest)
        let b = numericSegments(cleanCurrent)
        guard !a.isEmpty, !b.isEmpty else {
            return cleanLatest.compare(cleanCurrent, options: .numeric) == .orderedDescending
        }

        let count = max(a.count, b.count)
        for i in 0..<count {
            let av = i < a.count ? a[i] : 0
            let bv = i < b.count ? b[i] : 0
            if av != bv {
                return av > bv
            }
        }
        return false
    }

    private static func normalize(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.lowercased().hasPrefix("v") {
            s = String(s.dropFirst())
        }
        // Strip build metadata after whitespace or '(' e.g. "16.95 (25030928)" -> "16.95"
        if let parenIdx = s.firstIndex(of: "(") {
            s = String(s[..<parenIdx]).trimmingCharacters(in: .whitespaces)
        }
        if let spaceIdx = s.firstIndex(of: " ") {
            s = String(s[..<spaceIdx]).trimmingCharacters(in: .whitespaces)
        }
        return s
    }

    private static func numericSegments(_ version: String) -> [Int] {
        version
            .split(whereSeparator: { $0 == "." || $0 == "-" || $0 == "_" })
            .compactMap { part in
                let digits = part.prefix(while: \.isNumber)
                return digits.isEmpty ? nil : Int(digits)
            }
    }
}

@MainActor
@Observable
final class SoftwareUpdaterService {
    private(set) var updates: [AvailableAppUpdate] = []
    private(set) var isChecking: Bool = false
    private(set) var checkedAppCount: Int = 0
    private(set) var lastChecked: Date?
    private(set) var updatingAppIDs: Set<String> = []
    private(set) var statusMessage: String?
    private(set) var errorMessage: String?

    private var scanTask: Task<Void, Never>?

    func checkForAppUpdates() {
        scanTask?.cancel()
        isChecking = true
        statusMessage = nil
        errorMessage = nil

        scanTask = Task {
            let result = await Task.detached(priority: .userInitiated) {
                await Self.performFullCheck()
            }.value

            guard !Task.isCancelled else { return }
            self.updates = result.updates
            self.checkedAppCount = result.checkedCount
            self.lastChecked = Date()
            self.isChecking = false
        }
    }

    func removeAppFromList(bundleIdentifier: String) {
        updates.removeAll { $0.bundleIdentifier.caseInsensitiveCompare(bundleIdentifier) == .orderedSame }
    }

    func performUpdate(for item: AvailableAppUpdate) async {
        switch item.source {
        case .appStore:
            if let url = item.actionURL {
                NSWorkspace.shared.open(url)
            } else if let fallback = URL(string: "macappstore://showUpdatesPage") {
                NSWorkspace.shared.open(fallback)
            }

        case .microsoft:
            let mauPath = "/Library/Application Support/Microsoft/MAU2.0/Microsoft AutoUpdate.app"
            if FileManager.default.fileExists(atPath: mauPath) {
                NSWorkspace.shared.open(URL(fileURLWithPath: mauPath))
            } else if let url = item.actionURL {
                NSWorkspace.shared.open(url)
            }

        case .sparkle:
            if let url = item.actionURL {
                NSWorkspace.shared.open(url)
            }

        case .homebrew:
            guard let token = item.homebrewToken, !updatingAppIDs.contains(item.id) else { return }
            updatingAppIDs.insert(item.id)
            errorMessage = nil
            statusMessage = nil

            let success = await Task.detached(priority: .userInitiated) {
                Self.runBrewUpgrade(caskToken: token)
            }.value

            updatingAppIDs.remove(item.id)
            if success {
                updates.removeAll { $0.id == item.id }
                statusMessage = "Updated \(item.appName) to v\(item.latestVersion)."
            } else {
                errorMessage = "Could not upgrade \(item.appName) automatically via Homebrew."
            }
        }
    }

    // MARK: - Discovery & Multi-Source Update Check

    private struct LocalAppMetadata: Sendable {
        let name: String
        let bundleID: String
        let version: String
        let buildVersion: String?
        let url: URL
        let isAppStore: Bool
        let sparkleFeedURL: URL?
        let isMicrosoftOffice: Bool
    }

    private struct CheckResult: Sendable {
        let updates: [AvailableAppUpdate]
        let checkedCount: Int
    }

    private nonisolated static func performFullCheck() async -> CheckResult {
        let localApps = discoverLocalApps()
        guard !localApps.isEmpty else {
            return CheckResult(updates: [], checkedCount: 0)
        }

        // Run App Store/Microsoft lookup, Sparkle appcasts, and Homebrew cask checks in parallel
        async let masUpdates = checkAppStoreAndMicrosoft(apps: localApps)
        async let sparkleUpdates = checkSparkleFeeds(apps: localApps)
        async let brewUpdates = checkHomebrewCasks(apps: localApps)

        let combined = await (masUpdates + sparkleUpdates + brewUpdates)

        // Deduplicate by bundleIdentifier (prefer App Store > Sparkle > Homebrew > Microsoft)
        var byBundleID: [String: AvailableAppUpdate] = [:]
        for item in combined {
            let key = item.bundleIdentifier.lowercased()
            if let existing = byBundleID[key] {
                if priority(of: item.source) > priority(of: existing.source) {
                    byBundleID[key] = item
                } else if existing.releaseNotes == nil, item.releaseNotes != nil {
                    byBundleID[key] = item
                }
            } else {
                byBundleID[key] = item
            }
        }

        let sorted = byBundleID.values.sorted {
            $0.appName.localizedCaseInsensitiveCompare($1.appName) == .orderedAscending
        }
        return CheckResult(updates: sorted, checkedCount: localApps.count)
    }

    private nonisolated static func priority(of source: AppUpdateSource) -> Int {
        switch source {
        case .appStore: return 4
        case .sparkle: return 3
        case .homebrew: return 2
        case .microsoft: return 1
        }
    }

    private nonisolated static func discoverLocalApps() -> [LocalAppMetadata] {
        let fm = FileManager.default
        let roots = [
            URL(fileURLWithPath: "/Applications", isDirectory: true),
            fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications", isDirectory: true)
        ]

        let microsoftBundleIDs: Set<String> = [
            "com.microsoft.word",
            "com.microsoft.excel",
            "com.microsoft.powerpoint",
            "com.microsoft.outlook",
            "com.microsoft.onenote.mac",
            "com.microsoft.onedrive"
        ]

        var seen = Set<String>()
        var results: [LocalAppMetadata] = []

        for root in roots {
            guard fm.fileExists(atPath: root.path),
                  let entries = try? fm.contentsOfDirectory(
                      at: root,
                      includingPropertiesForKeys: [.isDirectoryKey],
                      options: [.skipsHiddenFiles]
                  ) else { continue }

            for entry in entries where entry.pathExtension.lowercased() == "app" {
                let stdPath = entry.standardizedFileURL.path
                guard !seen.contains(stdPath) else { continue }
                let resolved = entry.resolvingSymlinksInPath().path
                if resolved.hasPrefix("/System/") { continue }

                let plistURL = entry.appendingPathComponent("Contents/Info.plist")
                guard let data = try? Data(contentsOf: plistURL),
                      let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
                      let bundleID = dict["CFBundleIdentifier"] as? String,
                      !bundleID.isEmpty,
                      !bundleID.lowercased().hasPrefix("com.apple."),
                      bundleID != "com.brimless.mac" else {
                    continue
                }

                let shortVer = (dict["CFBundleShortVersionString"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                let buildVer = (dict["CFBundleVersion"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                guard let version = (shortVer?.isEmpty == false ? shortVer : buildVer), !version.isEmpty else {
                    continue
                }

                let name = (dict["CFBundleDisplayName"] as? String).flatMap { $0.isEmpty ? nil : $0 }
                    ?? (dict["CFBundleName"] as? String).flatMap { $0.isEmpty ? nil : $0 }
                    ?? entry.deletingPathExtension().lastPathComponent

                let receiptPath = entry.appendingPathComponent("Contents/_MASReceipt/receipt").path
                let isMAS = fm.fileExists(atPath: receiptPath)
                let sparkleFeed = (dict["SUFeedURL"] as? String).flatMap { URL(string: $0) }
                let isMS = microsoftBundleIDs.contains(bundleID.lowercased())

                seen.insert(stdPath)
                results.append(
                    LocalAppMetadata(
                        name: name,
                        bundleID: bundleID,
                        version: version,
                        buildVersion: buildVer,
                        url: entry,
                        isAppStore: isMAS,
                        sparkleFeedURL: sparkleFeed,
                        isMicrosoftOffice: isMS
                    )
                )
            }
        }

        return results
    }

    // MARK: - 1. Mac App Store & Microsoft Office (iTunes Lookup API)

    private struct ITunesLookupResponse: Decodable {
        struct Entry: Decodable {
            let bundleId: String?
            let version: String?
            let releaseNotes: String?
            let trackId: Int?
            let trackViewUrl: String?
            let currentVersionReleaseDate: String?
        }
        let results: [Entry]
    }

    private nonisolated static func checkAppStoreAndMicrosoft(apps: [LocalAppMetadata]) async -> [AvailableAppUpdate] {
        // Query all App Store apps + Microsoft Office apps in batches of 25
        let candidates = apps.filter { $0.isAppStore || $0.isMicrosoftOffice }
        guard !candidates.isEmpty else { return [] }

        var byID: [String: LocalAppMetadata] = [:]
        for app in candidates {
            byID[app.bundleID.lowercased()] = app
        }

        let allIDs = Array(byID.keys)
        var updates: [AvailableAppUpdate] = []
        let isoFormatter = ISO8601DateFormatter()

        let batchSize = 25
        for start in stride(from: 0, to: allIDs.count, by: batchSize) {
            let batch = Array(allIDs[start..<min(start + batchSize, allIDs.count)])
            let joined = batch.joined(separator: ",")
            guard var comps = URLComponents(string: "https://itunes.apple.com/lookup") else { continue }
            comps.queryItems = [
                URLQueryItem(name: "bundleId", value: joined),
                URLQueryItem(name: "entity", value: "macSoftware"),
                URLQueryItem(name: "country", value: Locale.current.region?.identifier.lowercased() ?? "us")
            ]
            guard let url = comps.url else { continue }

            var req = URLRequest(url: url)
            req.timeoutInterval = 12

            guard let (data, response) = try? await URLSession.shared.data(for: req),
                  let http = response as? HTTPURLResponse,
                  (200...299).contains(http.statusCode),
                  let decoded = try? JSONDecoder().decode(ITunesLookupResponse.self, from: data) else {
                continue
            }

            for entry in decoded.results {
                guard let bid = entry.bundleId?.lowercased(),
                      let local = byID[bid],
                      let latest = entry.version,
                      VersionComparator.isNewer(latest, than: local.version) else {
                    continue
                }

                let source: AppUpdateSource = local.isAppStore ? .appStore : .microsoft
                let storeURL: URL? = {
                    if local.isAppStore, let tid = entry.trackId {
                        return URL(string: "macappstore://apps.apple.com/app/id\(tid)")
                    }
                    return entry.trackViewUrl.flatMap { URL(string: $0) }
                }()

                let releaseDate = entry.currentVersionReleaseDate.flatMap { isoFormatter.date(from: $0) }

                updates.append(
                    AvailableAppUpdate(
                        id: "mas-\(local.bundleID)",
                        appName: local.name,
                        bundleIdentifier: local.bundleID,
                        appURL: local.url,
                        currentVersion: local.version,
                        latestVersion: latest,
                        releaseNotes: entry.releaseNotes,
                        releaseDate: releaseDate,
                        source: source,
                        actionURL: storeURL,
                        homebrewToken: nil
                    )
                )
            }
        }

        return updates
    }

    // MARK: - 2. Sparkle Appcast Feeds (SUFeedURL)

    private nonisolated static func checkSparkleFeeds(apps: [LocalAppMetadata]) async -> [AvailableAppUpdate] {
        let sparkleApps = apps.filter { $0.sparkleFeedURL != nil && !$0.isAppStore }
        guard !sparkleApps.isEmpty else { return [] }

        return await withTaskGroup(of: AvailableAppUpdate?.self, returning: [AvailableAppUpdate].self) { group in
            for app in sparkleApps {
                guard let feedURL = app.sparkleFeedURL else { continue }
                group.addTask {
                    await fetchSparkleUpdate(for: app, feedURL: feedURL)
                }
            }

            var found: [AvailableAppUpdate] = []
            for await maybeUpdate in group {
                if let update = maybeUpdate {
                    found.append(update)
                }
            }
            return found
        }
    }

    private nonisolated static func fetchSparkleUpdate(
        for app: LocalAppMetadata,
        feedURL: URL
    ) async -> AvailableAppUpdate? {
        var req = URLRequest(url: feedURL)
        req.timeoutInterval = 8
        req.setValue("Brimless/1.3", forHTTPHeaderField: "User-Agent")

        guard let (data, response) = try? await URLSession.shared.data(for: req),
              let http = response as? HTTPURLResponse,
              (200...299).contains(http.statusCode) else {
            return nil
        }

        let parser = SparkleAppcastParser(data: data)
        guard let latest = parser.parseLatestItem() else { return nil }

        let candidateVersion = latest.shortVersion ?? latest.version
        guard let latestVer = candidateVersion, !latestVer.isEmpty else { return nil }

        // Avoid false positives if build matches or short version isn't strictly newer
        if let build = app.buildVersion, let feedBuild = latest.version, build == feedBuild {
            return nil
        }
        guard VersionComparator.isNewer(latestVer, than: app.version) else {
            return nil
        }

        let cleanedNotes = latest.descriptionHTML.flatMap { stripHTML($0) }
        let actionURL = latest.downloadURL ?? latest.releaseNotesURL ?? feedURL

        return AvailableAppUpdate(
            id: "sparkle-\(app.bundleID)",
            appName: app.name,
            bundleIdentifier: app.bundleID,
            appURL: app.url,
            currentVersion: app.version,
            latestVersion: latestVer,
            releaseNotes: cleanedNotes,
            releaseDate: nil,
            source: .sparkle,
            actionURL: actionURL,
            homebrewToken: nil
        )
    }

    private nonisolated static func stripHTML(_ html: String) -> String? {
        var text = html
            // 1. Remove <style>, <script>, <head> blocks completely (prevents CSS like "html { font-size: 11px }")
            .replacingOccurrences(of: #"(?is)<style\b[^>]*>.*?</style>"#, with: "\n", options: .regularExpression)
            .replacingOccurrences(of: #"(?is)<script\b[^>]*>.*?</script>"#, with: "\n", options: .regularExpression)
            .replacingOccurrences(of: #"(?is)<head\b[^>]*>.*?</head>"#, with: "\n", options: .regularExpression)
            // 2. Remove HTML comments completely (prevents stray "-->")
            .replacingOccurrences(of: #"(?s)<!--.*?-->"#, with: "\n", options: .regularExpression)
            // 3. Preserve structural line breaks before removing remaining tags
            .replacingOccurrences(of: #"(?i)<br\s*/?>"#, with: "\n", options: .regularExpression)
            .replacingOccurrences(of: #"(?i)</(p|li|div|h[1-6]|tr)>"#, with: "\n", options: .regularExpression)
            .replacingOccurrences(of: #"(?i)<li[^>]*>"#, with: "- ", options: .regularExpression)
            .replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression)
            // 4. Clean stray comment terminators and decode HTML entities
            .replacingOccurrences(of: "-->", with: "")
            .replacingOccurrences(of: "<!--", with: "")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&apos;", with: "'")
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&mdash;", with: "—")
            .replacingOccurrences(of: "&ndash;", with: "–")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        // Collapse excessive blank lines
        text = text.replacingOccurrences(of: #"\n{3,}"#, with: "\n\n", options: .regularExpression)
        return text.isEmpty ? nil : text
    }

    // MARK: - 3. Homebrew Casks (if installed)

    private struct BrewOutdatedJSON: Decodable {
        struct Cask: Decodable {
            let name: String
            let installed_versions: [String]
            let current_version: String
        }
        let casks: [Cask]
    }

    private nonisolated static func brewBinaryPath() -> String? {
        for candidate in ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"] {
            if FileManager.default.isExecutableFile(atPath: candidate) {
                return candidate
            }
        }
        return nil
    }

    private nonisolated static func checkHomebrewCasks(apps: [LocalAppMetadata]) async -> [AvailableAppUpdate] {
        guard let brewPath = brewBinaryPath() else { return [] }

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: brewPath)
        proc.arguments = ["outdated", "--cask", "--json=v2"]
        let outPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = FileHandle.nullDevice

        do {
            try proc.run()
            proc.waitUntilExit()
        } catch {
            return []
        }

        guard proc.terminationStatus == 0 else { return [] }
        let data = outPipe.fileHandleForReading.readDataToEndOfFile()
        guard let decoded = try? JSONDecoder().decode(BrewOutdatedJSON.self, from: data) else {
            return []
        }

        var results: [AvailableAppUpdate] = []
        for cask in decoded.casks {
            let tokenLower = cask.name.lowercased()
            let normalizedToken = tokenLower.replacingOccurrences(of: "-", with: " ")

            // Match cask token to a discovered local .app bundle
            let matchedApp = apps.first { app in
                let appLower = app.name.lowercased()
                let fileLower = app.url.deletingPathExtension().lastPathComponent.lowercased()
                return appLower == normalizedToken
                    || fileLower == normalizedToken
                    || appLower.replacingOccurrences(of: " ", with: "-") == tokenLower
                    || fileLower.replacingOccurrences(of: " ", with: "-") == tokenLower
            }

            guard let app = matchedApp else { continue }
            let installed = cask.installed_versions.first ?? app.version
            let latest = cask.current_version.components(separatedBy: ",").first ?? cask.current_version
            guard VersionComparator.isNewer(latest, than: installed) else { continue }

            results.append(
                AvailableAppUpdate(
                    id: "brew-\(cask.name)",
                    appName: app.name,
                    bundleIdentifier: app.bundleID,
                    appURL: app.url,
                    currentVersion: installed,
                    latestVersion: latest,
                    releaseNotes: "Managed by Homebrew Cask (\(cask.name)). Click Update to upgrade directly.",
                    releaseDate: nil,
                    source: .homebrew,
                    actionURL: nil,
                    homebrewToken: cask.name
                )
            )
        }

        return results
    }

    private nonisolated static func runBrewUpgrade(caskToken: String) -> Bool {
        guard let brewPath = brewBinaryPath() else { return false }
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: brewPath)
        proc.arguments = ["upgrade", "--cask", caskToken]
        proc.standardOutput = FileHandle.nullDevice
        proc.standardError = FileHandle.nullDevice
        do {
            try proc.run()
            proc.waitUntilExit()
            return proc.terminationStatus == 0
        } catch {
            return false
        }
    }
}

// MARK: - Lightweight Sparkle XML Appcast Parser

private final class SparkleAppcastParser: NSObject, XMLParserDelegate {
    struct FeedItem {
        var shortVersion: String?
        var version: String?
        var descriptionHTML: String?
        var downloadURL: URL?
        var releaseNotesURL: URL?
    }

    private let data: Data
    private var items: [FeedItem] = []
    private var currentItem: FeedItem?
    private var currentElement = ""
    private var buffer = ""

    init(data: Data) {
        self.data = data
    }

    func parseLatestItem() -> FeedItem? {
        let parser = XMLParser(data: data)
        parser.delegate = self
        parser.parse()

        // Pick highest version item in the feed
        return items.max { lhs, rhs in
            let lv = lhs.shortVersion ?? lhs.version ?? ""
            let rv = rhs.shortVersion ?? rhs.version ?? ""
            return VersionComparator.isNewer(rv, than: lv)
        }
    }

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        let name = elementName.lowercased()
        currentElement = name
        buffer = ""

        if name == "item" {
            currentItem = FeedItem()
        } else if name == "enclosure", currentItem != nil {
            if let sv = attributeDict["sparkle:shortVersionString"], !sv.isEmpty {
                currentItem?.shortVersion = sv
            }
            if let v = attributeDict["sparkle:version"], !v.isEmpty {
                currentItem?.version = v
            }
            if let urlStr = attributeDict["url"], let u = URL(string: urlStr) {
                currentItem?.downloadURL = u
            }
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if currentItem != nil {
            buffer += string
        }
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        let name = elementName.lowercased()
        guard currentItem != nil else { return }

        let trimmed = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
        switch name {
        case "sparkle:shortversionstring", "shortversionstring":
            if !trimmed.isEmpty { currentItem?.shortVersion = trimmed }
        case "sparkle:version":
            if !trimmed.isEmpty { currentItem?.version = trimmed }
        case "description":
            if !trimmed.isEmpty { currentItem?.descriptionHTML = trimmed }
        case "sparkle:releasenoteslink", "link":
            if currentItem?.releaseNotesURL == nil, let u = URL(string: trimmed) {
                currentItem?.releaseNotesURL = u
            }
        case "item":
            if let done = currentItem {
                items.append(done)
            }
            currentItem = nil
        default:
            break
        }
        buffer = ""
    }
}
