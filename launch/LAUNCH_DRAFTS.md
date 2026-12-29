# Brimless v2.0.0 — Launch Drafts (Do Not Post Until v2.0.0 Publishes)

> **Status:** Drafts only — nothing has been posted.
> Every claim below is verified against the `v2.0.0` codebase. Hold all public posts until `v2.0.0` is merged to `main`, notarized and published as Latest on GitHub Releases, `appcast.xml` is verified live, and the Homebrew tap cask points at `2.0.0`.
>
> **Suggested staggered rollout:**
> 1. Day 1: `r/macapps` (listen, answer every question calmly, fix any real edge cases)
> 2. Day 3–4: `Show HN` (technical audience — focus on architecture, `SystemSafetyGuard`, and signing/update integrity)
> 3. Day 5+: AlternativeTo listing & `awesome-mac` PR (long-tail discovery)

---

## 1. r/macapps Draft

### Title Options
- **Recommended:** `Brimless v2.0 – Free, open-source, Apple-notarized Mac cleaner & system monitor that never asks for Full Disk Access`
- **Alternative:** `I built Brimless v2.0: a native SwiftUI Mac utility (uninstaller, updater, safe caches, big files, RAM/battery/thermals) — free, BSD 3-Clause, notarized, zero Full Disk Access`

### Body
Hey r/macapps,

I built **Brimless**, a free, open-source (BSD 3-Clause), native SwiftUI utility for macOS 14 Sonoma and later (Universal binary — Apple Silicon & Intel). `v2.0.0` is the first Apple Developer ID–signed and notarized release.

**Website:** https://ashusterdev.github.io/Brimless-App/  
**GitHub:** https://github.com/aShusterDev/Brimless-App  
**Privacy & exact network calls:** https://ashusterdev.github.io/Brimless-App/privacy.html  
**Homebrew:** `brew install --cask aShusterDev/tap/brimless`

#### Why I built it
Most Mac cleaners either charge a subscription, push upsells, ask for Full Disk Access right away, or permanently delete files behind opaque scripts. I wanted a calm, native tool built around two hard rules:

1. **Never asks for Full Disk Access.** Brimless scans only standard user-accessible `~/Library` caches, logs, and developer cache paths. It never touches Mail, Safari, Photos, Keychains, or system files — and personal folders (Downloads, Documents, Desktop) stay untouched unless you explicitly opt in per folder inside Big Files.
2. **Trash-first with one-click Put Back.** Everything Brimless removes goes to the macOS Trash via `FileManager.trashItem` (or Finder recycle for `/Applications` bundles), logged locally (`0600` JSON, auto-pruned at 90 days or 500 entries) so you can put files or uninstalled apps back with one click. Nothing is permanently deleted except if you explicitly choose to empty the Trash and confirm.

#### What's inside
- **Review-First Quick Scan:** Sweeps memory pressure, safe app caches, available software updates, and rarely used apps with everything unchecked by default so you opt in to every item.
- **Memory & Health Telemetry:** Live memory pressure and active apps (with hover-to-quit and a secondary Refresh Caches action), plus battery cycle count, maximum capacity, live charging wattage (when reported by macOS), and Apple Silicon chip temperature — in the sidebar footer and customizable menu bar widget.
- **Clean App Uninstaller (with Drag & Drop):** Select or drag any third-party `.app` onto the window or Dock icon to inspect exact-matched `~/Library` leftovers before moving them to Trash.
- **Software Updater:** Tracks updates across the Mac App Store, Sparkle feeds, Microsoft Office, and Homebrew casks.
- **System Junk & Opt-In Developer Caches:** Third-party app caches, logs, orphaned leftovers from removed apps, and opt-in Trash-only cleanup for Homebrew, pip, Yarn, pnpm, `~/.npm/_cacache`, `~/.gradle/caches`, and Cargo registry caches (strictly excluded from Quick Scan; never touches project `node_modules`).
- **Big Files:** Spots large files in `~/Library` caches, logs, and Xcode DerivedData with zero permission prompts; Downloads, Documents, and Desktop sit behind an explicit **Scan More Folders** bar and are never auto-selected.
- **Startup Items:** Pause or move third-party `~/Library/LaunchAgents` to Trash, plus a direct shortcut to System Settings → Login Items for login apps.

#### Honest trade-offs
Because Brimless refuses to request Full Disk Access, it will not clean Mail attachments, Safari caches, Photos libraries, or protected system logs. Its app uninstaller also uses exact bundle-ID and app-name matching instead of fuzzy heuristics, so it may miss unusually named leftover folders rather than risk flagging another app's data.

#### Security & Privacy
- Signed with Apple Developer ID, Apple notarized, Hardened Runtime, zero entitlements.
- Signed updates via Sparkle 2 (EdDSA archive verification before extraction + signed update feed), checked at most once per day and toggleable in Settings.
- Published SHA-256 `checksums.txt` on every release.
- Zero telemetry, zero analytics, zero accounts. Every outbound network request (Sparkle appcast, iTunes Lookup API, installed apps' own Sparkle feeds, and local `brew` if installed) is documented on the privacy page.

Happy to answer any questions or take honest critique — especially on safety edge cases or anything that feels rough.

---

## 2. Show HN Draft

### Title
`Show HN: Brimless – Open-source, notarized macOS cleaner with zero Full Disk Access`

### URL
`https://github.com/aShusterDev/Brimless-App`

### Maker Comment (Post Immediately After Submitting)
Hi HN,

I built Brimless (`v2.0.0`, BSD 3-Clause, native Swift & SwiftUI, Universal `arm64`/`x86_64`, macOS 14+) as a calm, transparent macOS maintenance utility for people who don't want to grant Full Disk Access or run opaque shell scripts that `rm -rf` user directories.

Website: https://ashusterdev.github.io/Brimless-App/  
Privacy & exact network calls: https://ashusterdev.github.io/Brimless-App/privacy.html  
Security policy: https://github.com/aShusterDev/Brimless-App/blob/main/SECURITY.md

A few engineering and safety decisions I tried to get right:

1. **Centralized fail-closed safety guard (`SystemSafetyGuard.swift`):** Every deletion path goes through explicit allowlists rather than broad denylists. Standard cleanup (`isSafeToTrash`) only allows direct non-Apple children of specific `~/Library` folders, resolves symlinks at every ancestor depth to prevent symlink-escape attacks into protected paths, and hard-blocks `/System`, `/Library`, `/usr`, `/private`, `/Volumes`, `com.apple.*`, Brimless itself, Keychains, and dotfiles. Personal folders (`Downloads`, `Documents`, `Desktop`) are blocked from `isSafeToTrash` and Quick Scan; they are only reachable through a separate opt-in path inside Big Files (`isSafeUserSelectedPersonalFile`) that requires explicit user clicks and never auto-selects anything.
2. **Trash-first + Put Back:** Every user-facing removal uses `FileManager.trashItem` (or Finder recycle for `/Applications` bundles) and logs original/Trash paths to a local owner-only (`0600`) JSON file auto-pruned at 90 days or 500 entries. Putting an item back validates both paths through the safety guard and recreates missing parent folders only if the parent path also passes the guard.
3. **Conservative uninstaller matching:** `AppScannerService` matches leftovers strictly by exact bundle ID, bundle-ID suffixes, `group.` / team-ID prefixes, or exact app names (filtered by a generic-word blocklist and minimum length) rather than fuzzy string matching. Missing a weird leftover folder is preferable to deleting another app's data.
4. **Honest memory framing:** macOS manages unified memory aggressively and drops cached files on demand, so Brimless leads with live memory pressure and active apps (with hover-to-quit) instead of "free RAM boosters." Refresh Caches is kept as a secondary, clearly explained action.
5. **Hardware telemetry without private frameworks or extra permissions:** Battery cycle count, maximum capacity, live charging wattage (when reported by macOS), and Apple Silicon chip temperatures are read via public IOKit properties / HID thermal sensors with adaptive background polling.
6. **Signing, notarization, and updates:** Release binaries are signed inside-out with Developer ID + Hardened Runtime and **zero entitlements**, Apple notarized, stapled, and published with SHA-256 checksums. Updates use pinned Sparkle 2 with `SUVerifyUpdateBeforeExtraction = true` and `SURequireSignedFeed = true`; the EdDSA public key is committed in `scripts/SparklePublicKey.txt` so anyone can verify it matches the shipped app bundle.
7. **Tests:** 49 Swift Testing unit tests across 15 suites cover `SystemSafetyGuard` (including symlink escapes and Trash guard boundaries), leftover matching, Big Files cancellation/hardlink deduplication, drag-and-drop rejection, Cleanup History Put Back (including `.app` bundles), scoped dev caches, and threshold rules on macOS CI.

Trade-offs: no Full Disk Access means Mail, Safari, and Photos are intentionally out of scope, and the app is direct-download (DMG / ZIP / Homebrew tap) rather than Mac App Store because the App Store sandbox blocks uninstaller, LaunchAgents, and Homebrew inspection.

Would love feedback on `SystemSafetyGuard`, the update pipeline, or any macOS edge cases I missed.

---

## 3. AlternativeTo Listing Draft

- **Name:** Brimless
- **Official Website:** `https://ashusterdev.github.io/Brimless-App/`
- **Source Code:** `https://github.com/aShusterDev/Brimless-App`
- **License:** Open Source — BSD 3-Clause
- **Cost:** Free (optional Ko-fi tips, no paid tiers or feature locks)
- **Platform:** macOS (14 Sonoma+, Apple Silicon & Intel Universal)
- **Categories / Tags:** System Cleaner, Uninstaller, System Monitor, Software Updater, Menu Bar Utility, Open Source, Privacy-Focused
- **Alternative To:** CleanMyMac, Pearcleaner, AppCleaner, PureMac, Mole, OnyX

### Short Tagline (under 140 chars)
`Free, open-source, Apple-notarized macOS cleaner, uninstaller, software updater, and system monitor that never asks for Full Disk Access.`

### Description
Brimless is a free, open-source (BSD 3-Clause), native SwiftUI utility for macOS 14 Sonoma and later (Apple Silicon and Intel). It combines a review-first Quick Scan, Clean App Uninstaller (with drag-and-drop), Software Updater (Mac App Store, Sparkle, Microsoft Office, and Homebrew), Safe System Junk & opt-in Developer Caches cleanup, Big Files inspector, Startup Items (`~/Library/LaunchAgents`) manager, Cleanup History with one-click Put Back, and live memory, battery (cycles, maximum capacity, charging wattage), and CPU thermal telemetry in the app and menu bar.

Unlike most Mac cleaners, Brimless never asks for Full Disk Access, never requires an account, collects zero telemetry, and moves every removed item to the macOS Trash (nothing is permanently deleted unless you explicitly choose and confirm Empty Trash). Official releases starting with v2.0.0 are Apple Developer ID–signed, Apple notarized, and ship with EdDSA-verified Sparkle 2 updates and SHA-256 checksums.

---

## 4. `awesome-mac` Listing Draft

Target repository: `https://github.com/jaywcjlove/awesome-mac` (section: **System Related Tools** or **Cleaning & Uninstalling**)

### Suggested Markdown Line
```markdown
* [Brimless](https://ashusterdev.github.io/Brimless-App/) - Free, Apple-notarized native SwiftUI macOS cleaner, app uninstaller, software updater, big files inspector, and RAM/battery/thermal menu bar monitor that never asks for Full Disk Access. [![Open-Source Software][OSS Icon]](https://github.com/aShusterDev/Brimless-App) ![Freeware][Freeware Icon]
```

*(Note: verify the exact badge macro names used in `awesome-mac/README.md` at PR time before submitting, and keep the description to one concise sentence.)*
