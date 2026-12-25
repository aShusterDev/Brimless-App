import Foundation

/// Centralized, fail-closed safety guard that guarantees Sweep can never
/// touch macOS system files, Apple built-in apps, or critical user data.
enum SystemSafetyGuard {
    private static let homePath: String = FileManager.default.homeDirectoryForCurrentUser
        .standardizedFileURL
        .resolvingSymlinksInPath()
        .path

    /// Explicit allowlist of user-level Library subdirectories whose *direct children*
    /// may be inspected and safely moved to Trash. System-wide `/Library` and `/System`
    /// are intentionally excluded.
    private static let allowedUserParentDirs: [String] = [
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
        "Library/Cookies",
        "Library/Application Scripts",
        "Library/LaunchAgents",
        "Library/Developer/Xcode/DerivedData",
        ".Trash"
    ].map { "\(homePath)/\($0)" }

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
        "com.sweep.maccleaner"
    ]

    /// Returns `true` only if `url` is a safe, non-Apple, third-party `.app` bundle
    /// installed in `/Applications` or `~/Applications`.
    static func isSafeThirdPartyAppBundle(_ url: URL, bundleIdentifier: String? = nil) -> Bool {
        guard url.pathExtension.lowercased() == "app" else { return false }

        if let bid = bundleIdentifier?.lowercased() {
            if bid.hasPrefix("com.apple.") || bid == "com.sweep.maccleaner" {
                return false
            }
        }

        let stdPath = url.standardizedFileURL.path
        let resolvedPath = url.standardizedFileURL.resolvingSymlinksInPath().path

        // Never touch anything under /System, /Library, /usr, /private, or /Applications/Utilities
        if isSystemProtectedPath(stdPath) || isSystemProtectedPath(resolvedPath) {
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
            if diskBundleID.hasPrefix("com.apple.") || diskBundleID == "com.sweep.maccleaner" {
                return false
            }
        }

        return true
    }

    /// Returns `true` only if `url` is safe to move to Trash (either a verified third-party `.app`
    /// or a non-Apple child inside one of the explicit user Library / Trash allowlisted directories).
    static func isSafeToTrash(_ url: URL) -> Bool {
        let stdURL = url.standardizedFileURL
        let stdPath = stdURL.path
        let resolvedPath = stdURL.resolvingSymlinksInPath().path

        // Hard deny any system path or root/home itself
        if isSystemProtectedPath(stdPath) || isSystemProtectedPath(resolvedPath) {
            return false
        }

        // Allow verified third-party .app bundles in /Applications or ~/Applications
        if stdURL.pathExtension.lowercased() == "app" {
            return isSafeThirdPartyAppBundle(stdURL)
        }

        // Otherwise, MUST be a child inside one of our explicit user Library / Trash directories
        let parentPath = stdURL.deletingLastPathComponent().path
        guard allowedUserParentDirs.contains(parentPath) else {
            return false
        }

        // Prevent deleting any of the allowlisted parent folders themselves
        if allowedUserParentDirs.contains(stdPath) || allowedUserParentDirs.contains(resolvedPath) {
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

    /// Returns `true` only for direct children inside `~/.Trash` (the ONLY location where
    /// Sweep ever calls permanent removal instead of moving to Trash).
    static func isSafeToPermanentlyEmptyFromTrash(_ url: URL) -> Bool {
        let stdURL = url.standardizedFileURL
        let parentPath = stdURL.deletingLastPathComponent().path
        let trashPath = "\(homePath)/.Trash"
        guard parentPath == trashPath else { return false }
        let name = stdURL.lastPathComponent
        guard !name.isEmpty, name != ".", name != ".." else { return false }
        let resolved = stdURL.resolvingSymlinksInPath().path
        return !isSystemProtectedPath(resolved)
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

    private static func isSystemProtectedPath(_ path: String) -> Bool {
        if path.isEmpty || path == "/" || path == homePath || path == "/Applications" || path == "\(homePath)/Applications" || path == "\(homePath)/Library" {
            return true
        }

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
            if path == prefix || path.hasPrefix(prefix + "/") {
                return true
            }
        }

        return false
    }
}
