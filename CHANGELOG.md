# Changelog

All notable changes to Brimless are documented in this file in plain language.
Starting with `v2.0.0`, Brimless follows [Semantic Versioning](https://semver.org/) (`MAJOR.MINOR.PATCH`) and batches changes into deliberate releases with clear upgrade notes.

---

## [Unreleased] — v2.0.0 (Preparing on `v2` branch)

### Important Note for Existing `1.x` Users (One-Time Manual Update)
Brimless `v2.0.0` switches to an Apple Developer ID signing identity and replaces the early custom updater with **Sparkle 2** (EdDSA-verified archives and signed feeds). Because macOS and Sparkle cannot verify a transition from an older ad-hoc signed build to a newly signed Developer ID build, **existing `1.x` users will need to download and drag `v2.0.0` into Applications manually once**. Every update after `v2.0.0` will be verified and installed automatically by Sparkle.

### Product Features & Polish (`v2.0.0`)
- **Big Files view:** Inspect large files by allocated disk size (with APFS hardlink deduplication and live mid-scan cancellation). Scans App Caches, App Logs, and Xcode DerivedData by default with zero permission prompts; Downloads, Documents, and Desktop are strictly opt-in behind "Scan More Folders", never auto-selected, and excluded from Quick Scan. Mail, Safari, and Photos are never scanned.
- **Drag-and-Drop & Dock Uninstall:** Drag any third-party `.app` onto the Brimless window or Dock icon to inspect its leftovers before moving anything to Trash; protected Apple apps, Brimless itself, non-`.app` files, and symlink escapes are calmly rejected.
- **Cleanup History & One-Click Put Back:** Local-only JSON log (`~/Library/Application Support/Brimless/cleanup-history.json`, `0600`, auto-pruned at 90 days or 500 entries, clearable in Settings) supporting one-click restore for files, recreated parent folders, and uninstalled `.app` bundles.
- **Opt-In Scoped Developer Caches:** Added opt-in Trash-only cleanup for Homebrew, pip, Yarn, pnpm, `~/.npm/_cacache`, `~/.gradle/caches`, `~/.cargo/registry/cache`, and `~/.cargo/registry/src` (strictly excluded from Quick Scan; never touches `~/.npm` root, `~/.cargo/bin`, `~/.gradle` root, project `node_modules`, or Docker).
- **Honest Memory Reframe:** Renamed "Flush Memory" to **Refresh Caches**, demoted the button to a secondary action, and framed Memory around memory pressure and quitting heavy apps.
- **Measured Idle Performance (<1% CPU):** Adaptive polling intervals (`MemoryService` 3s/6s/12s/30s; `SystemHealthService` 30s/120s with cached IOKit HID symbols), deferred launch scans, and seasonal snow defaulted to off with 24 fps GPU sprite `CALayer` rendering (`0.23%` avg idle CPU window open, `0.38%` menu-bar-only, `0.89%` with snow on, `44–48 MB` physical footprint over 30s `/usr/bin/top -l 16 -s 2` windows on Apple M3).
- **Accessibility, Localization & UI Polish:** VoiceOver labels/hints, `Reduce Motion` and `Increase Contrast` support, `⌘1`–`⌘8` shortcuts, English base `Localizable.strings`, dot-only collapsed sidebar badges, inset scrollbars, two-route Feedback sheet (GitHub Issue or Copy Feedback Template), and friendly Sparkle offline/unreachable update messages.
- **Automated Test Suite & CI:** Added 43 Swift Testing unit tests across 11 suites (`SystemSafetyGuard`, leftover matching, version comparison, junk scanner, Big Files, drag-and-drop, Cleanup History, dev caches, performance defaults, localization, and update error mapping) running on macOS CI.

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
