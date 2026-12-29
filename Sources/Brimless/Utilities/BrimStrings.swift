import Foundation

/// Centralized localization helper backed by the English base `Localizable.strings`
/// resource table. Resolves cleanly in both SwiftPM test/dev builds (`Bundle.module`)
/// and packaged `.app` bundles (`Bundle.main`).
enum BrimStrings {
    static var resourceBundle: Bundle {
        if Bundle.main.path(forResource: "Localizable", ofType: "strings") != nil {
            return .main
        }
        return .module
    }

    static func localized(_ key: String, comment: String = "") -> String {
        NSLocalizedString(key, tableName: "Localizable", bundle: resourceBundle, value: key, comment: comment)
    }

    /// Key list used by `LocalizationTests` to guarantee the English base table stays complete.
    static let requiredKeys: [String] = [
        "nav.quick_scan",
        "nav.memory",
        "nav.applications",
        "nav.software_updater",
        "nav.system_junk",
        "nav.big_files",
        "nav.startup_items",
        "nav.history",
        "nav.settings",
        "action.rescan",
        "action.cancel",
        "action.close",
        "action.move_to_trash",
        "action.put_back",
        "action.check_for_updates",
        "action.refresh_caches",
        "memory.subtitle",
        "big_files.title",
        "big_files.scan_more_folders",
        "big_files.coverage_notice",
        "apps.drop_title",
        "history.title",
        "history.restored",
        "history.not_in_trash",
        "junk.title",
        "settings.title",
        "settings.feedback_title",
        "feedback.github_route",
        "feedback.copy_template"
    ]
}
