# Changelog

All notable changes to Brimless are documented in this file in plain language.
Starting with `v2.0.0`, Brimless follows [Semantic Versioning](https://semver.org/) (`MAJOR.MINOR.PATCH`) and batches changes into deliberate releases with clear upgrade notes.

---

## [Unreleased] — v2.0.0 (Preparing on `v2` branch)

### Important Note for Existing `1.x` Users (One-Time Manual Update)
Brimless `v2.0.0` switches to an Apple Developer ID signing identity and replaces the early custom updater with **Sparkle 2** (EdDSA-verified archives and signed feeds). Because macOS and Sparkle cannot verify a transition from an older ad-hoc signed build to a newly signed Developer ID build, **existing `1.x` users will need to download and drag `v2.0.0` into Applications manually once**. Every update after `v2.0.0` will be verified and installed automatically by Sparkle.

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
