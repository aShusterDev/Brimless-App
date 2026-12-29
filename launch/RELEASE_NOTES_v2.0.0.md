# Brimless v2.0.0 — Free, Open Source, Notarized, and Never Asks for Full Disk Access

Brimless `v2.0.0` is our first **Apple-notarized, universal macOS release** (Apple Silicon & Intel, macOS 14 Sonoma or later), released free forever under the **BSD 3-Clause License**.

---

## Important Note for Existing `1.x` Users (One-Time Manual Update)

`v2.0.0` moves from early ad-hoc signing to an **Apple Developer ID** certificate and replaces the early updater with **Sparkle 2** (EdDSA-verified archives and signed feeds). Because macOS and Sparkle cannot verify a signature jump from an ad-hoc `1.x` build, **existing `1.x` users should download `Brimless.dmg` once and drag `Brimless.app` into `/Applications` to replace the old version**. Every update after `v2.0.0` installs and verifies automatically inside Brimless.

---

## What's New in v2.0.0

### Trust, Signing & Updates
- **Apple Developer ID Signed & Notarized:** Built under Hardened Runtime with zero special entitlements, stapled, and verified for Gatekeeper acceptance (`spctl -a -vv`).
- **Sparkle 2 Signed Updates:** EdDSA verification before archive extraction (`SUVerifyUpdateBeforeExtraction`) and signed update feeds (`SURequireSignedFeed`), checked at most once per day (toggleable in Settings). The public verification key is committed in `scripts/SparklePublicKey.txt`.
- **Removed Admin-Script Fallback:** Deleted the old hand-rolled updater and privileged shell swap code completely.
- **Published Checksums & Privacy Transparency:** Every release ships with `checksums.txt` (SHA-256), `SECURITY.md` (GitHub Private Vulnerability Reporting), and a complete [Privacy & Network Calls](https://ashusterdev.github.io/Brimless-App/privacy.html) page.

### New & Refined Features
- **Review-First Quick Scan:** Sweeps memory pressure, safe caches, app updates, and rarely used apps with **everything unchecked by default** so you review and opt in before anything moves.
- **Redesigned Memory View & Health Telemetry:** Compact pressure-first layout with Active Applications and hover-to-quit leading above the fold, optional secondary **Refresh Caches**, and live **Battery & Thermal Health** (cycle count, maximum capacity, charging wattage like `85% · 35W` when reported by macOS, and Apple Silicon chip temperature with calm amber alerts below 10% unplugged or above 70°C).
- **Seamless Clean App Uninstaller (with Drag & Drop):** Instant app-to-app switching that preserves per-app leftover selections, full-row checkbox toggling, `↑`/`↓` keyboard navigation, and drag-and-drop onto the Brimless window or Dock icon.
- **Big Files (Zero-Prompt Defaults):** Spots large files in `~/Library` caches, logs, and Xcode DerivedData with zero permission prompts; **Downloads**, **Documents**, and **Desktop** sit behind an explicit **Scan More Folders** bar, are never auto-selected, and are excluded from Quick Scan. Mail, Safari, and Photos are never scanned.
- **Cleanup History & One-Click Put Back:** Local-only log (`~/Library/Application Support/Brimless/cleanup-history.json`, `0600` permissions, auto-pruned at 90 days or 500 entries, clearable in Settings) to restore still-in-Trash files and uninstalled `.app` bundles back to their original folder.
- **Opt-In Scoped Developer Caches:** Trash-only cleanup for Homebrew, pip, Yarn, pnpm, `~/.npm/_cacache`, `~/.gradle/caches`, and Cargo registry caches — strictly excluded from Quick Scan and never touching project `node_modules`.
- **Startup Items + Login Items Shortcut:** Pause or trash third-party `~/Library/LaunchAgents` and jump directly to macOS System Settings → Login Items for login apps.
- **Accessibility & Calm Polish:** VoiceOver labels/hints, `Reduce Motion` and `Increase Contrast` support, `⌘1`–`⌘8` keyboard shortcuts, uniform one-sentence copy with `?` help popovers, seasonal snowfall off by default, and adaptive background polling.

---

## Install & Verify

### Direct Download
1. Download **`Brimless.dmg`** below, open it, and drag **Brimless.app** into **Applications**.
2. Or install via Homebrew:
   ```bash
   brew install --cask aShusterDev/tap/brimless
   ```

### Verify Your Download (Optional)
```bash
shasum -a 256 -c checksums.txt
spctl -a -vv --type execute /Applications/Brimless.app
```

---

Brimless is free and open source with zero ads, zero telemetry, and zero accounts. If it helps keep your Mac tidy, optional tips on [Ko-fi](https://ko-fi.com/brimlessapp) help cover the annual Apple Developer Program membership.
