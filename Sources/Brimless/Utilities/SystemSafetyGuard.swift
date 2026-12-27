import Foundation

/// Centralized, fail-closed safety guard that guarantees Brimless can never
/// touch macOS system files, Apple built-in apps, or critical user data.
enum SystemSafetyGuard {
    static let defaultHomePath: String = FileManager.default.homeDirectoryForCurrentUser
        .standardizedFileURL
        .resolvingSymlinksInPath()
        .path

    /// Explicit allowlist of user-level Library relative subdirectories whose *direct children*
    /// may be inspected and safely moved to Trash. System-wide `/Library` and `/System`
    /// are intentionally excluded.
    private static let allowedUserRelativeParentDirs: [String] = [
        "Library/Application Support",
        "Library/Caches",
        "Library/Preferences",
        "Library/Preferences/ByHost",
        "Library/Containers",
        "Library/Group Containers",
        "Library/Saved Application State",
        "Library/Logs",
        "Library/HTTPStorages",
        "Library/WebKit",
        "Library/Application Scripts",
        "Library/LaunchAgents",
        "Library/Developer/Xcode/DerivedData"
    ]

    private static func allowedUserParentDirs(for homePath: String) -> [String] {
        allowedUserRelativeParentDirs.map { "\(homePath)/\($0)" }
    }

    private static func normalizedHomePath(_ rawHomePath: String) -> String {
        URL(fileURLWithPath: rawHomePath)
            .standardizedFileURL
            .resolvingSymlinksInPath()
            .path
    }

    /// Protected system / Apple prefixes and sensitive directory names that must never be touched.
    private static let protectedNamePrefixes: [String] = [
        "com.apple.",
        "group.com.apple.",
        "apple.",
        ".globalpreferences",
        "loginwindow",
        "systempreferences",
        "cloudd",
        "cloudkit",
        "geoservices",
        "nsurlsessiond",
        "spotlight",
        "coreduet",
        "passkit",
        "siri",
        "familycircled",
        "homed",
        "storeagent",
        "bird",
        "knowledge-agent"
    ]

    private static let protectedExactNames: Set<String> = [
        "apple",
        "cloudkit",
        "diagnosticreports",
        "keychains",
        "mobilesync",
        "safari",
        "mail",
        "messages",
        "photos",
        "accounts",
        "biome",
        "calendars",
        "contacts",
        "coredata",
        "identityservices",
        "metadata",
        "preferences",
        "caches",
        "logs",
        "application support",
        "containers",
        "group containers",
        "utilities",
        "com.brimless.mac"
    ]

    /// Resolves a URL's real target path, including dangling or permission-restricted
    /// symlinks where `URL.resolvingSymlinksInPath()` silently returns the unresolved path.
    private static func resolvedTargetPath(for stdURL: URL) -> String {
        let stdPath = stdURL.path
        if let rawDest = try? FileManager.default.destinationOfSymbolicLink(atPath: stdPath) {
            let destURL: URL
            if rawDest.hasPrefix("/") {
                destURL = URL(fileURLWithPath: rawDest).standardizedFileURL
            } else {
                destURL = stdURL.deletingLastPathComponent()
                    .appendingPathComponent(rawDest)
                    .standardizedFileURL
            }
            return destURL.resolvingSymlinksInPath().path
        }
        return stdURL.resolvingSymlinksInPath().path
    }

    /// Returns `true` only if `url` is a safe, non-Apple, third-party `.app` bundle
    /// installed in `/Applications` or `~/Applications`.
    static func isSafeThirdPartyAppBundle(
        _ url: URL,
        bundleIdentifier: String? = nil,
        homePath rawHomePath: String = SystemSafetyGuard.defaultHomePath
    ) -> Bool {
        guard url.pathExtension.lowercased() == "app" else { return false }

        if let bid = bundleIdentifier?.lowercased() {
            if bid.hasPrefix("com.apple.") || bid == "com.brimless.mac" {
                return false
            }
        }

        let homePath = normalizedHomePath(rawHomePath)
        let stdURL = url.standardizedFileURL
        let stdPath = stdURL.path
        let resolvedPath = resolvedTargetPath(for: stdURL)

        // Never touch anything under /System, /Library, /usr, /private, or /Applications/Utilities
        if isSystemProtectedPath(stdPath, homePath: homePath) || isSystemProtectedPath(resolvedPath, homePath: homePath) {
            return false
        }
        if stdPath.hasPrefix("/Applications/Utilities/") || resolvedPath.hasPrefix("/Applications/Utilities/") {
            return false
        }

        let userAppsDir = "\(homePath)/Applications/"
        let inApplications = stdPath.hasPrefix("/Applications/") || stdPath.hasPrefix(userAppsDir)
        let resolvedInApplications = resolvedPath.hasPrefix("/Applications/") || resolvedPath.hasPrefix(userAppsDir)
        guard inApplications && resolvedInApplications else { return false }

        // Check Apple Info.plist bundle ID directly from disk as a second barrier
        let plistURL = url.appendingPathComponent("Contents/Info.plist")
        if let data = try? Data(contentsOf: plistURL),
           let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
           let diskBundleID = (dict["CFBundleIdentifier"] as? String)?.lowercased() {
            if diskBundleID.hasPrefix("com.apple.") || diskBundleID == "com.brimless.mac" {
                return false
            }
        }

        return true
    }

    /// Returns `true` only if `url` is safe to move to Trash (either a verified third-party `.app`
    /// or a non-Apple child inside one of the explicit user Library allowlisted directories).
    static func isSafeToTrash(
        _ url: URL,
        homePath rawHomePath: String = SystemSafetyGuard.defaultHomePath
    ) -> Bool {
        let homePath = normalizedHomePath(rawHomePath)
        let allowedParents = allowedUserParentDirs(for: homePath)
        let stdURL = url.standardizedFileURL
        let stdPath = stdURL.path
        let resolvedPath = resolvedTargetPath(for: stdURL)

        // Hard deny any system path or root/home itself
        if isSystemProtectedPath(stdPath, homePath: homePath) || isSystemProtectedPath(resolvedPath, homePath: homePath) {
            return false
        }

        // Allow verified third-party .app bundles in /Applications or ~/Applications
        if stdURL.pathExtension.lowercased() == "app" {
            return isSafeThirdPartyAppBundle(stdURL, homePath: homePath)
        }

        // Otherwise, MUST be a child inside one of our explicit user Library directories
        let parentPath = stdURL.deletingLastPathComponent().path
        let resolvedParentPath = stdURL.deletingLastPathComponent().resolvingSymlinksInPath().path
        guard allowedParents.contains(parentPath) || allowedParents.contains(resolvedParentPath) else {
            return false
        }

        // Prevent deleting any of the allowlisted parent folders themselves
        if allowedParents.contains(stdPath) || allowedParents.contains(resolvedPath) {
            return false
        }

        // If symlink, ensure its target does not point into system directories or outside home
        if resolvedPath != stdPath {
            if !resolvedPath.hasPrefix("\(homePath)/") {
                return false
            }
        }

        // For ~/.Trash children, allow emptying/trashing user-trashed items (never system paths)
        if parentPath == "\(homePath)/.Trash" {
            return !stdURL.lastPathComponent.isEmpty
                && stdURL.lastPathComponent != "."
                && stdURL.lastPathComponent != ".."
        }

        // Block Apple / macOS system identifiers & critical user data names
        let nameLower = stdURL.lastPathComponent.lowercased()
        if isProtectedItemName(nameLower) {
            return false
        }

        return true
    }

    /// Explicit allowlist of personal folders that a user may opt into scanning in Big Files.
    /// These folders are NEVER allowed by `isSafeToTrash` or Quick Scan — only by the narrow
    /// `isSafeUserSelectedPersonalFile` guard after explicit user selection.
    private static let allowedPersonalRelativeDirs: [String] = [
        "Downloads",
        "Documents",
        "Desktop"
    ]

    /// Explicit allowlist of user Library subdirectories scanned by Big Files by default
    /// (zero macOS folder-permission prompts). Nested files inside non-protected third-party
    /// children of these directories may be moved to Trash when explicitly selected.
    private static let allowedBigFileLibraryRelativeDirs: [String] = [
        "Library/Caches",
        "Library/Logs",
        "Library/Developer/Xcode/DerivedData"
    ]

    /// Returns `true` only if `url` is a user-selected file or non-hidden folder strictly inside
    /// `~/Downloads`, `~/Documents`, or `~/Desktop` (never the folder itself, never a hidden
    /// dotfile/dot-folder, never an `.app` bundle, never a symlink escaping outside those 3 roots).
    ///
    /// Note: `isSafeToTrash` intentionally continues to return `false` for all personal folders so
    /// Quick Scan and automated junk cleanups can never touch personal user files.
    static func isSafeUserSelectedPersonalFile(
        _ url: URL,
        homePath rawHomePath: String = SystemSafetyGuard.defaultHomePath
    ) -> Bool {
        let homePath = normalizedHomePath(rawHomePath)
        let allowedRoots = allowedPersonalRelativeDirs.map { "\(homePath)/\($0)" }
        return isSafeNestedUserSelectedItem(
            url,
            homePath: homePath,
            allowedRoots: allowedRoots,
            enforceProtectedTopLevelChild: false
        )
    }

    /// Returns `true` only if `url` is a user-selected file strictly inside one of the default
    /// Big Files Library roots (`~/Library/Caches`, `~/Library/Logs`,
    /// `~/Library/Developer/Xcode/DerivedData`), whose top-level child under that root is not a
    /// protected Apple, macOS, or Brimless directory, and whose resolved path does not escape.
    static func isSafeUserSelectedBigLibraryFile(
        _ url: URL,
        homePath rawHomePath: String = SystemSafetyGuard.defaultHomePath
    ) -> Bool {
        let homePath = normalizedHomePath(rawHomePath)
        let allowedRoots = allowedBigFileLibraryRelativeDirs.map { "\(homePath)/\($0)" }
        return isSafeNestedUserSelectedItem(
            url,
            homePath: homePath,
            allowedRoots: allowedRoots,
            enforceProtectedTopLevelChild: true
        )
    }

    private static func isSafeNestedUserSelectedItem(
        _ url: URL,
        homePath: String,
        allowedRoots: [String],
        enforceProtectedTopLevelChild: Bool
    ) -> Bool {
        let stdURL = url.standardizedFileURL
        let stdPath = stdURL.path
        let resolvedPath = resolvedTargetPath(for: stdURL)
        let resolvedURL = URL(fileURLWithPath: resolvedPath).standardizedFileURL

        // Hard deny any system path, home root, or allowed root folder itself
        if isSystemProtectedPath(stdPath, homePath: homePath) || isSystemProtectedPath(resolvedPath, homePath: homePath) {
            return false
        }
        if allowedRoots.contains(stdPath) || allowedRoots.contains(resolvedPath) {
            return false
        }

        // Applications belong in the dedicated Applications uninstaller, never Big Files
        if stdURL.pathExtension.lowercased() == "app" || resolvedURL.pathExtension.lowercased() == "app" {
            return false
        }

        // Must be strictly inside one of the allowed roots BOTH lexically and after symlink resolution
        guard let matchedStdRoot = allowedRoots.first(where: { stdPath.hasPrefix($0 + "/") }),
              let matchedResolvedRoot = allowedRoots.first(where: { resolvedPath.hasPrefix($0 + "/") }) else {
            return false
        }

        // Verify every intermediate path component from the root down to the target:
        // - block hidden dotfiles / dot-folders (.git, .DS_Store, .env, .Trash, etc.)
        // - block any intermediate symlink whose target escapes outside the allowed roots
        let relativePath = String(stdPath.dropFirst(matchedStdRoot.count + 1))
        let components = relativePath.split(separator: "/").map(String.init)
        guard !components.isEmpty else { return false }

        var walkingPath = matchedStdRoot
        for (index, component) in components.enumerated() {
            if component.isEmpty || component == "." || component == ".." || component.hasPrefix(".") {
                return false
            }
            if index == 0 && enforceProtectedTopLevelChild && isProtectedItemName(component.lowercased()) {
                return false
            }
            walkingPath += "/\(component)"
            let stepURL = URL(fileURLWithPath: walkingPath)
            let stepResolved = resolvedTargetPath(for: stepURL)
            if isSystemProtectedPath(stepResolved, homePath: homePath) {
                return false
            }
            if !allowedRoots.contains(where: { stepResolved.hasPrefix($0 + "/") }) {
                return false
            }
        }

        // Also enforce protected top-level child name on the resolved path (catches symlinks
        // inside an allowed root pointing at an Apple-owned sibling cache directory).
        if enforceProtectedTopLevelChild {
            let resolvedRel = String(resolvedPath.dropFirst(matchedResolvedRoot.count + 1))
            let resolvedComponents = resolvedRel.split(separator: "/").map(String.init)
            guard let firstResolved = resolvedComponents.first,
                  !firstResolved.hasPrefix("."),
                  !isProtectedItemName(firstResolved.lowercased()) else {
                return false
            }
        }

        return true
    }

    /// Returns `true` only for direct children inside `~/.Trash` (the ONLY location where
    /// Brimless ever calls permanent removal instead of moving to Trash).
    static func isSafeToPermanentlyEmptyFromTrash(
        _ url: URL,
        homePath rawHomePath: String = SystemSafetyGuard.defaultHomePath
    ) -> Bool {
        let homePath = normalizedHomePath(rawHomePath)
        let stdURL = url.standardizedFileURL
        let parentPath = stdURL.deletingLastPathComponent().path
        let resolvedParentPath = stdURL.deletingLastPathComponent().resolvingSymlinksInPath().path
        let trashPath = "\(homePath)/.Trash"
        guard parentPath == trashPath || resolvedParentPath == trashPath else { return false }
        let name = stdURL.lastPathComponent
        guard !name.isEmpty, name != ".", name != ".." else { return false }
        let resolved = resolvedTargetPath(for: stdURL)
        return !isSystemProtectedPath(resolved, homePath: homePath)
    }

    /// Explicit allowlist of scoped developer cache directories whose *direct children*
    /// may be moved to Trash when explicitly opted into by the user.
    /// Intentionally excludes `~/.npm` root, `~/.cargo/bin`, `~/.gradle` root, project
    /// `node_modules`, and Docker (which cannot use Trash).
    private static let allowedDevCacheRelativeParentDirs: [String] = [
        "Library/Caches/Homebrew",
        "Library/Caches/pip",
        "Library/Caches/Yarn",
        "Library/Caches/pnpm",
        ".npm/_cacache",
        ".gradle/caches",
        ".cargo/registry/cache",
        ".cargo/registry/src"
    ]

    /// Returns `true` only if `url` is a direct child inside one of the 8 explicitly allowlisted
    /// developer package cache directories (never the parent directory itself, never `~/.npm`,
    /// `~/.cargo/bin`, `~/.gradle` root, or any project `node_modules`).
    ///
    /// Core `isSafeToTrash` intentionally remains `false` for dot-folder dev caches.
    static func isSafeDevCacheItem(
        _ url: URL,
        homePath rawHomePath: String = SystemSafetyGuard.defaultHomePath
    ) -> Bool {
        let homePath = normalizedHomePath(rawHomePath)
        let allowedParents = allowedDevCacheRelativeParentDirs.map { "\(homePath)/\($0)" }
        let stdURL = url.standardizedFileURL
        let stdPath = stdURL.path
        let resolvedPath = resolvedTargetPath(for: stdURL)
        let resolvedURL = URL(fileURLWithPath: resolvedPath).standardizedFileURL

        if isSystemProtectedPath(stdPath, homePath: homePath) || isSystemProtectedPath(resolvedPath, homePath: homePath) {
            return false
        }
        if allowedParents.contains(stdPath) || allowedParents.contains(resolvedPath) {
            return false
        }
        if stdURL.pathExtension.lowercased() == "app" || resolvedURL.pathExtension.lowercased() == "app" {
            return false
        }

        let name = stdURL.lastPathComponent
        guard !name.isEmpty, name != ".", name != ".." else { return false }

        let parentPath = stdURL.deletingLastPathComponent().path
        let resolvedParentPath = stdURL.deletingLastPathComponent().resolvingSymlinksInPath().path
        guard allowedParents.contains(parentPath), allowedParents.contains(resolvedParentPath) else {
            return false
        }

        // If symlink, its resolved target must remain strictly inside one of the allowed dev cache parents
        if resolvedPath != stdPath {
            guard allowedParents.contains(where: { resolvedPath.hasPrefix($0 + "/") }) else {
                return false
            }
        }

        return true
    }

    /// Returns `true` only if `url` is a valid destination for restoring a previously-trashed
    /// Brimless item via Put Back (must pass one of Brimless's explicit safe-trash scopes and
    /// never point into system or protected directories).
    static func isSafeRestoreDestination(
        _ url: URL,
        homePath rawHomePath: String = SystemSafetyGuard.defaultHomePath
    ) -> Bool {
        if isSafeToTrash(url, homePath: rawHomePath) {
            return true
        }
        if isSafeUserSelectedPersonalFile(url, homePath: rawHomePath) {
            return true
        }
        if isSafeUserSelectedBigLibraryFile(url, homePath: rawHomePath) {
            return true
        }
        if isSafeDevCacheItem(url, homePath: rawHomePath) {
            return true
        }
        return false
    }

    /// Returns `true` only if a missing parent folder of a restored item may be safely recreated
    /// during Put Back. Strictly confined to allowlisted user Library roots, user Applications,
    /// or non-hidden subdirectories inside Downloads / Documents / Desktop / Big Files Library roots.
    static func isSafeRestoreParentDirectory(
        _ parentURL: URL,
        homePath rawHomePath: String = SystemSafetyGuard.defaultHomePath
    ) -> Bool {
        let homePath = normalizedHomePath(rawHomePath)
        let stdURL = parentURL.standardizedFileURL
        let stdPath = stdURL.path
        let resolvedPath = resolvedTargetPath(for: stdURL)

        if isSystemProtectedPath(stdPath, homePath: homePath) || isSystemProtectedPath(resolvedPath, homePath: homePath) {
            return false
        }

        // Exact allowlisted parent directories (e.g. ~/Library/Caches, ~/Library/LaunchAgents)
        let allowedDirectParents = allowedUserParentDirs(for: homePath)
        if allowedDirectParents.contains(stdPath) && allowedDirectParents.contains(resolvedPath) {
            return true
        }

        // Exact allowlisted developer cache parent directories
        let devCacheParents = allowedDevCacheRelativeParentDirs.map { "\(homePath)/\($0)" }
        if devCacheParents.contains(stdPath) && devCacheParents.contains(resolvedPath) {
            return true
        }

        // Exact personal folder roots (~/Downloads, ~/Documents, ~/Desktop)
        let personalRoots = allowedPersonalRelativeDirs.map { "\(homePath)/\($0)" }
        if personalRoots.contains(stdPath) && personalRoots.contains(resolvedPath) {
            return true
        }

        // Nested non-hidden subdirectories inside personal roots or Big Files Library roots
        if isSafeUserSelectedPersonalFile(stdURL, homePath: homePath) {
            return true
        }
        if isSafeUserSelectedBigLibraryFile(stdURL, homePath: homePath) {
            return true
        }

        return false
    }

    static func isProtectedItemName(_ lowercasedName: String) -> Bool {
        if lowercasedName.isEmpty || lowercasedName == "." || lowercasedName == ".." {
            return true
        }
        if protectedExactNames.contains(lowercasedName) {
            return true
        }
        for prefix in protectedNamePrefixes where lowercasedName.hasPrefix(prefix) {
            return true
        }
        return false
    }

    private static func isSystemProtectedPath(_ path: String, homePath: String) -> Bool {
        if path.isEmpty || path == "/" || path == homePath || path == "/Applications" || path == "\(homePath)/Applications" || path == "\(homePath)/Library" {
            return true
        }

        // In unit tests that inject an isolated fake home inside macOS's temp directory
        // (/private/var/folders/... or /private/tmp/...), allow paths strictly inside that
        // injected fake home while keeping production homePath (and all real /private, /var paths)
        // unconditionally blocked.
        let isInsideInjectedTempHome = homePath != defaultHomePath
            && (homePath.hasPrefix("/private/") || homePath.hasPrefix("/var/"))
            && path.hasPrefix("\(homePath)/")

        let forbiddenPrefixes = [
            "/System",
            "/Library",
            "/usr",
            "/bin",
            "/sbin",
            "/private",
            "/etc",
            "/var",
            "/dev",
            "/cores",
            "/opt",
            "/Network",
            "/Volumes"
        ]

        for prefix in forbiddenPrefixes {
            if isInsideInjectedTempHome && (prefix == "/private" || prefix == "/var") {
                continue
            }
            if path == prefix || path.hasPrefix(prefix + "/") {
                return true
            }
        }

        return false
    }
}
