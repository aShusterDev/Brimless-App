# Changelog

All notable changes to Brimless are documented in this file in plain language.
Starting with `v2.0.0`, Brimless follows [Semantic Versioning](https://semver.org/) (`MAJOR.MINOR.PATCH`) and batches changes into deliberate releases with clear upgrade notes.

---

## [2.0.3] - 2027-01-01

- Discovered software updates now persist across app relaunches until installed or skipped.
- Fixed HTML entity decoding so quotes and apostrophes in "What's New" bullets render cleanly.
- Aligned the Settings General & Quick Scan section icon to the dark teal mint palette.
- Refined Quick Scan and empty-state headlines with calmer, conclusion-first copy.
- Made the Brimless landing page mobile-responsive across phone viewports while keeping desktop unchanged.

## [2.0.2] — 2026-12-29

- Software Update now displays clear "What's New" bullet points directly inside the update sheet.
- Low-battery amber alerts now trigger below 20% unplugged so you get an earlier heads-up.
- Refreshed the app icon and DMG installer window to match the clean Brimless design everywhere.
- Updated the website feature showcase and high-resolution preview gallery.

## [2.0.1] — 2026-12-29

- One-click in-app updates: download, verify, install, and relaunch directly inside Brimless with no extra dialogs.
- Added support for multiple languages, following your macOS per-app language preference with full right-to-left layout support.
- Simplified the website, comparison table, and install instructions.

## [2.0.0] — 2026-12-28

### Important Note for Existing `1.x` Users (One-Time Manual Update)
Brimless `v2.0.0` switches to an Apple Developer ID signing identity and replaces the early custom updater with **Sparkle 2** (EdDSA-verified archives and signed feeds). Because macOS and Sparkle cannot verify a transition from an older ad-hoc signed build to a newly signed Developer ID build, **existing `1.x` users will need to download and drag `v2.0.0` into Applications manually once**. Every update after `v2.0.0` will be verified and installed automatically by Sparkle.

### Product Features & Polish (`v2.0.0`)
- **Review-First Quick Scan & System Junk:** Everything starts unchecked by default across Quick Scan and System Junk, with sidebar badges showing found bytes rather than a false clean state.
- **Redesigned Memory View & Health Telemetry:** Compact ring-free Memory layout leading with memory pressure and Active Applications (hover-to-quit), renamed "Flush Memory" to a secondary **Refresh Caches** action, and added live battery charging wattage (`85% · 35W`, falling back to `Charging` without a guessed number) plus calm amber alerts when battery is unplugged below 10% or CPU temperature exceeds 70°C.
- **Seamless Applications Uninstaller & Drag-and-Drop:** Instant app-to-app switching that preserves per-app leftover selections, full-row checkbox toggling, keyboard navigation, and drag-and-drop onto the Brimless window or Dock icon (protected Apple apps, Brimless itself, non-`.app` files, and symlink escapes are calmly rejected).
- **Big Files view:** Inspect large files by allocated disk size (with APFS hardlink deduplication and live mid-scan cancellation). Scans App Caches, App Logs, and Xcode DerivedData by default with zero permission prompts; Downloads, Documents, and Desktop are strictly opt-in behind "Scan More Folders", never auto-selected, and excluded from Quick Scan. Mail, Safari, and Photos are never scanned.
- **Cleanup History & One-Click Put Back:** Local-only JSON log (`~/Library/Application Support/Brimless/cleanup-history.json`, `0600`, auto-pruned at 90 days or 500 entries, clearable in Settings) supporting one-click restore for files, recreated parent folders, and uninstalled `.app` bundles.
- **Opt-In Scoped Developer Caches:** Added opt-in Trash-only cleanup for Homebrew, pip, Yarn, pnpm, `~/.npm/_cacache`, `~/.gradle/caches`, `~/.cargo/registry/cache`, and `~/.cargo/registry/src` (strictly excluded from Quick Scan; never touches `~/.npm` root, `~/.cargo/bin`, `~/.gradle` root, project `node_modules`, or Docker).
- **Startup Items Login Items Shortcut:** Direct button to open macOS System Settings → Login Items alongside `~/Library/LaunchAgents` management.
- **Measured Idle Performance (<1% CPU):** Adaptive polling intervals (`MemoryService` 3s/6s/12s/30s; `SystemHealthService` 30s/120s with cached IOKit HID symbols), deferred launch scans, and seasonal snow defaulted to off with 24 fps GPU sprite `CALayer` rendering (`0.23%` avg idle CPU window open, `0.38%` menu-bar-only, `0.89%` with snow on, `44–48 MB` physical footprint over 30s `/usr/bin/top -l 16 -s 2` windows on Apple M3).
- **Accessibility, Localization & UI Polish:** VoiceOver labels/hints, `Reduce Motion` and `Increase Contrast` support, `⌘1`–`⌘8` shortcuts, English base `Localizable.strings`, uniform one-sentence copy with `?` help popovers, dot-only collapsed sidebar badges, inset scrollbars, two-route Feedback sheet (GitHub Issue or Copy Feedback Template), and friendly Sparkle offline/unreachable update messages.
- **Automated Test Suite & CI:** Added 49 Swift Testing unit tests across 15 suites (`SystemSafetyGuard`, leftover matching, version comparison, junk scanner, Big Files, drag-and-drop, Cleanup History, dev caches, performance defaults, localization, update error mapping, Applications selection flow, Quick Scan & Junk defaults, battery & thermal thresholds, and Startup Items) running on macOS CI.

### Security & Trust Improvements
- **Sparkle 2 signed updates:** Replaced the hand-rolled ZIP downloader and shell swap script with pinned Sparkle `2.11.1`, enforcing EdDSA signature verification before extraction (`SUVerifyUpdateBeforeExtraction`) and signed update feeds (`SURequireSignedFeed`).
- **Removed admin-script fallback:** Deleted `PrivilegedRunner` and all `xattr -cr` / `osascript with administrator privileges` update code.
- **Daily update cadence:** Automatic update checks now run at most once per day (instead of every 15 minutes) and can be toggled anytime in Settings.
- **Release signing & notarization pipeline:** Added inside-out Developer ID + Hardened Runtime signing with zero entitlements, Apple notarization + stapling verification, date-based monotonic build numbers (`YYYYMMDD.N`), and published SHA-256 `checksums.txt`.
- **Transparency & documentation:** Added `SECURITY.md` (with GitHub Private Vulnerability Reporting), a full [Privacy & Network Calls](https://ashusterdev.github.io/Brimless-App/privacy.html) page, and tightened all product claims to match the shipped code literally.

---

## [1.9.7.5] — 2026-12-26

### Highlights
- Fixed Battery Maximum Capacity % reporting on Apple Silicon (reading nested `BatteryData` and matching macOS System Settings).
- Added live Apple Silicon chip temperature (`°C` / `°F`) on hover via zero-permission IOKit HID thermal sensors, respecting macOS System Settings by default with a manual `System` / `°C` / `°F` toggle in Settings.
- Moved Battery charge & Thermal status into unified hover-morph micro-pills inside the bottom-left system info block (`Chip · X cycles` and whole-GB memory).

## [1.9.7] — 2026-12-26

### Highlights
- Added zero–Full-Disk-Access hardware and cleanup additions: Battery Health & Thermal state, Startup Items (`~/Library/LaunchAgents` pause/remove with orphaned agent flagging), Ghost Files (orphaned leftovers from already-deleted apps), optional Trash inspection, and opt-in High RAM Pressure notifications.
- Switched license to **BSD 3-Clause** across the repository and app.
- Launched the Brimless website and personal Homebrew tap (`brew install --cask aShusterDev/tap/brimless`).

## [1.9.6] — 2026-12-26

### Highlights
- Major CPU and RAM optimization pass: GPU `CAEmitterLayer` snow overlay with occlusion auto-pause, downsampled Retina app icon cache, adaptive idle polling, and removal of stacked backdrop blur passes.

## [1.6.1] — 2026-12-25

### Highlights
- Established the core native SwiftUI macOS utility: Quick Scan, Unified Memory telemetry with hover-to-quit active apps, conservative Clean App Uninstaller, Software Updater (Mac App Store, Sparkle, Microsoft Office, Homebrew), Safe System Junk cleanup, and menu bar widget.
