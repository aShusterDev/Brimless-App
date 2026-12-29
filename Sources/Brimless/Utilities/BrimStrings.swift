import Foundation

/// Centralized localization helper backed by `*.lproj/Localizable.strings`.
/// Follows macOS's native per-app language preference (System Settings -> Language & Region)
/// and resolves cleanly in both SwiftPM builds (`Bundle.module`) and packaged `.app` bundles (`Bundle.main`).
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

    static func format(_ key: String, _ args: CVarArg...) -> String {
        String(format: localized(key), locale: Locale.current, arguments: args)
    }

    /// Resolves the `.lproj` directory URL for a specific locale code across both
    /// SwiftPM's `swiftbuild` engine (which preserves `pt-BR.lproj`) and SwiftPM's
    /// `native` engine (which lowercases `.lproj` directories to `pt-br.lproj`),
    /// without ever falling back to a different locale.
    static func lprojURL(for localeCode: String, in bundle: Bundle = resourceBundle) -> URL? {
        if let exact = bundle.url(forResource: localeCode, withExtension: "lproj") {
            return exact
        }
        let lowercased = localeCode.lowercased()
        if lowercased != localeCode,
           let lowerURL = bundle.url(forResource: lowercased, withExtension: "lproj") {
            return lowerURL
        }
        let targetCanonical = Locale.canonicalLanguageIdentifier(from: localeCode)
        for localization in bundle.localizations where localization != "Base" {
            if Locale.canonicalLanguageIdentifier(from: localization) == targetCanonical,
               let url = bundle.url(forResource: localization, withExtension: "lproj") {
                return url
            }
        }
        return nil
    }

    /// Resolves a key explicitly from a specific `.lproj` bundle (used by multi-locale unit tests).
    static func localized(_ key: String, localeCode: String, in bundle: Bundle = resourceBundle) -> String? {
        guard let lprojURL = lprojURL(for: localeCode, in: bundle),
              let lprojBundle = Bundle(url: lprojURL) else {
            return nil
        }
        let missingSentinel = "__BRIM_MISSING_KEY__"
        let resolved = lprojBundle.localizedString(forKey: key, value: missingSentinel, table: "Localizable")
        return resolved == missingSentinel ? nil : resolved
    }

    /// Wraps filesystem paths (`~/Library/...`) and version transitions (`v2.0.0 -> v2.0.1`)
    /// in Unicode Left-to-Right Isolate markers so RTL locales (e.g. Hebrew) never scramble them.
    static func ltrIsolate(_ text: String) -> String {
        "\u{2066}\(text)\u{2069}"
    }

    /// Complete required key list verified across every bundled locale by `LocalizationTests`.
    static let requiredKeys: [String] = [
        // Sidebar Navigation
        "nav.quick_scan",
        "nav.memory",
        "nav.applications",
        "nav.software_updater",
        "nav.system_junk",
        "nav.big_files",
        "nav.startup_items",
        "nav.history",
        "nav.settings",
        "sidebar.buy_coffee",
        "sidebar.collapse",
        "sidebar.expand",

        // Common Actions
        "action.rescan",
        "action.scan_again",
        "action.cancel",
        "action.close",
        "action.done",
        "action.clear",
        "action.hide",
        "action.later",
        "action.try_again",
        "action.select_all",
        "action.deselect_all",
        "action.move_to_trash",
        "action.uninstall",
        "action.put_back",
        "action.reveal_in_finder",
        "action.check_for_updates",
        "action.refresh_caches",
        "action.refreshing",
        "action.clean_selected",
        "action.open_brimless",

        // Quick Scan
        "quick_scan.title",
        "quick_scan.subtitle",
        "quick_scan.ready_title",
        "quick_scan.start",
        "quick_scan.confirm_title",

        // Memory
        "memory.title",
        "memory.subtitle",
        "memory.app_memory",
        "memory.wired",
        "memory.compressed",
        "memory.cached_files",
        "memory.active_apps",
        "memory.memory_footprint",
        "memory.footer_note",
        "memory.help_title",

        // Applications
        "apps.title",
        "apps.search_placeholder",
        "apps.scanning",
        "apps.running",
        "apps.drop_title",
        "apps.drop_subtitle",
        "apps.empty_title",
        "apps.empty_subtitle",

        // Software Updater
        "updater.title",
        "updater.subtitle",
        "updater.check_now",
        "updater.checking",
        "updater.all_up_to_date",
        "updater.none_detected",
        "updater.no_changelog",

        // System Junk & Scoped Developer Caches
        "junk.title",
        "junk.subtitle",
        "junk.scanning",
        "junk.scanning_note",
        "junk.clean_title",
        "junk.clean_subtitle",
        "junk.dev_caches_title",
        "junk.dev_caches_opt_in",
        "junk.trash_title",

        // Big Files
        "big_files.title",
        "big_files.subtitle",
        "big_files.scan_more_folders",
        "big_files.never_auto_selected",
        "big_files.click_folder_hint",
        "big_files.coverage_notice",
        "big_files.disk_size_tooltip",
        "big_files.all_folders",
        "big_files.scan_downloads",

        // Startup Items
        "startup.title",
        "startup.subtitle",
        "startup.login_items_notice",
        "startup.login_items_button",
        "startup.scanning",
        "startup.clean_title",
        "startup.clean_subtitle",
        "startup.orphaned",
        "startup.runs_at_login",

        // Cleanup History
        "history.title",
        "history.subtitle",
        "history.empty_title",
        "history.restored",
        "history.not_in_trash",
        "history.clear_button",
        "history.clear_confirm_title",

        // Settings & Feedback
        "settings.title",
        "settings.subtitle",
        "settings.menu_bar_title",
        "settings.menu_bar_subtitle",
        "settings.general_title",
        "settings.general_subtitle",
        "settings.launch_at_login",
        "settings.launch_at_login_subtitle",
        "settings.auto_updates",
        "settings.auto_updates_subtitle",
        "settings.high_ram_alert",
        "settings.high_ram_alert_subtitle",
        "settings.unused_threshold",
        "settings.unused_threshold_subtitle",
        "settings.temp_unit",
        "settings.temp_unit_subtitle",
        "settings.history_title",
        "settings.feedback_title",
        "settings.feedback_subtitle",
        "settings.send_feedback",
        "settings.holiday_snow",
        "settings.holiday_snow_subtitle",
        "settings.about_button",
        "feedback.github_route",
        "feedback.copy_template",

        // Update Sheet (Custom SPUUserDriver)
        "update_sheet.title",
        "update_sheet.installed_format",
        "update_sheet.checking",
        "update_sheet.up_to_date_title",
        "update_sheet.available_title",
        "update_sheet.whats_new",
        "update_sheet.update_and_relaunch",
        "update_sheet.view_release",
        "update_sheet.downloading_generic",
        "update_sheet.verifying_title",
        "update_sheet.verifying_subtitle",
        "update_sheet.installing_title",
        "update_sheet.installing_subtitle",
        "update_sheet.keep_open",
        "update_sheet.relaunching_shortly",
        "update_sheet.retry_relaunch",
        "update_sheet.error_title",
        "update_sheet.full_notes",
        "update_sheet.open_releases",

        // Menu Bar & About
        "menu_bar.junk",
        "menu_bar.clean",
        "menu_bar.updates",
        "menu_bar.none",
        "menu_bar.system_thermal",
        "about.version_format",
        "about.description",
        "about.license"
    ]

    /// Single-sentence keys enforced across every locale by `LocalizationTests`.
    static let singleSentenceKeys: [String] = [
        "quick_scan.subtitle",
        "memory.subtitle",
        "apps.drop_subtitle",
        "apps.empty_subtitle",
        "updater.subtitle",
        "junk.subtitle",
        "big_files.subtitle",
        "big_files.coverage_notice",
        "startup.subtitle",
        "startup.login_items_notice",
        "history.subtitle",
        "settings.subtitle",
        "about.description"
    ]
}
