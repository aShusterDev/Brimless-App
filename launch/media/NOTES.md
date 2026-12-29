# Brimless v2.0.0 — Launch Media & Ko-fi Upload Guide

Target Ko-fi page: **https://ko-fi.com/brimlessapp**  
All imagery in this folder has **snow OFF** and uses real `v2.0.0` screenshots (zero fabricated UI flows, zero fake clicks).

> **Hold until `v2.0.0` publishes:** Upload and paste this refresh on launch day once `v2.0.0` is live as Latest on GitHub Releases so every notarization and Sparkle update statement matches the active download.

---

## Exact Ko-fi Upload Order

### 1. Cover Image (Banner)
- **File:** `launch/media/kofi-cover-2400x800.png` (`2400×800` @2x Retina, Ko-fi's 3:1 cover ratio)
- **Cover headline:** `Review first. Remove with confidence. Restore anytime.`
- **Where:** Ko-fi → **Your Page** → **Edit Page** → **Cover Image**

### 2. Profile Picture (Avatar)
- **File:** `launch/media/kofi-avatar-1024x1024.png` (`1024×1024`, clean non-holiday logo, snow OFF)
- **Where:** Ko-fi → **Your Page** → **Edit Page** → **Profile Picture**

### 3. Gallery Set (10 Consistent `3200×2000` Frameless High-Res Slides)
Upload in this order under **Ko-fi → Gallery → Add Image** (paste the caption below each slide):

1. `launch/media/gallery/01-quick-scan.png`  
   *Caption:* **Quick Scan** — Review memory pressure, safe caches, app updates, and unused apps with nothing pre-selected.
2. `launch/media/gallery/02-memory.png`  
   *Caption:* **Memory & Health Telemetry** — Monitor live memory pressure, quit heavy apps directly, and view battery cycles, charging wattage, and chip temperature.
3. `launch/media/gallery/03-applications.png`  
   *Caption:* **Clean App Uninstaller** — Inspect exact-matched ~/Library leftovers alongside any third-party app before removal.
4. `launch/media/gallery/04-software-updater.png`  
   *Caption:* **Software Updater** — Track newer versions across the Mac App Store, Sparkle feeds, Microsoft Office, and Homebrew.
5. `launch/media/gallery/05-system-junk.png`  
   *Caption:* **System Junk & Developer Caches** — Preview third-party app caches, logs, orphaned leftovers, and opt-in developer caches with everything unchecked by default.
6. `launch/media/gallery/06-big-files.png`  
   *Caption:* **Big Files** — Scans Library caches with zero permission prompts; Downloads, Documents, and Desktop stay strictly opt-in.
7. `launch/media/gallery/07-startup-items.png`  
   *Caption:* **Startup Items** — Pause or remove third-party LaunchAgents and open macOS System Settings Login Items directly.
8. `launch/media/gallery/08-cleanup-history.png`  
   *Caption:* **Cleanup History** — Local 90-day / 500-item history so every cleanup stays reversible from inside Brimless.
9. `launch/media/gallery/09-settings.png`  
   *Caption:* **Settings & Menu Bar Preview** — Customize your menu bar readout, temperature units, signed daily updates, and history retention.
10. `launch/media/gallery/10-menu-bar.png`  
    *Caption:* **Menu Bar Widget** — Live RAM pressure, charging wattage, maximum battery capacity, and chip temperature at a glance.

### 4. Intro Video (`30s`, 16:9 `1920×1080` MP4)
- **Video:** `launch/media/brimless-intro-v2-30s.mp4`
- **Poster / Thumbnail:** `launch/media/brimless-intro-poster.png` (rendered from the end card)
- **Where:** Upload to YouTube (Unlisted or Public, using `brimless-intro-poster.png` as custom thumbnail) or Vimeo, then embed the video URL in a pinned **Ko-fi Post** announcing `v2.0.0` (and optionally attach directly to your `r/macapps` post).

---

## Paste-Ready Ko-fi Copy (Final Text)

### Bio / Short Tagline (Top of Page)
```text
Creator of Brimless — a free, open-source, Apple-notarized native SwiftUI utility for macOS. Review first. Remove with confidence. Restore anytime.
```

### About Section
```text
Brimless is a calm, free, open-source (BSD 3-Clause) native SwiftUI utility for macOS 14 Sonoma and later (Apple Silicon & Intel), available in multiple languages.

Review first. Remove with confidence. Restore anytime.

What Brimless does:
• Quick Scan — sweeps memory pressure, safe caches, app updates, and unused apps with nothing pre-selected so you choose every item.
• Memory & Health Telemetry — monitor live memory pressure and active apps, plus battery cycles, maximum capacity, live charging wattage, and CPU temperature in the app and menu bar.
• Clean App Uninstaller — select or drag any third-party app to inspect its ~/Library leftovers before removing it cleanly.
• Software Updater — check updates across the Mac App Store, Sparkle feeds, Microsoft Office, and Homebrew.
• Safe System Junk, Opt-In Developer Caches & Big Files — scans Library caches with zero permission prompts while Downloads, Documents, and Desktop stay opt-in and never auto-selected.
• Reversible Cleanup History — every removed file and uninstalled app moves to macOS Trash and is recorded locally (90 days / 500 items) so you can restore anything anytime.

Built on strict trust boundaries: never asks for Full Disk Access, zero accounts, zero telemetry, Apple Developer ID signed & notarized starting with v2.0.0, and signed, verified automatic updates.

Download free: https://ashusterdev.github.io/Brimless-App/
Source code: https://github.com/aShusterDev/Brimless-App
Homebrew: brew install --cask aShusterDev/tap/brimless

Every feature in Brimless is free forever. Optional tips here help cover the annual Apple Developer Program membership that keeps Brimless notarized for everyone.
```

### Status Update (Launch Day)
```text
Brimless v2.0.0 is live — Apple notarized, signed automatic updates, Big Files, reversible cleanup history, live charging wattage & thermal telemetry, still 100% free and never asks for Full Disk Access.
```

### Goal Title & Description (Optional Ko-fi Goal)
- **Title:** `Annual Apple Developer Program Membership`
- **Target:** `CA$119` (or `US$99`)
- **Description:**
```text
Covers the annual Apple Developer Program fee so every Brimless release stays Developer ID signed and Apple notarized — free for everyone, with zero subscriptions or paywalls.
```

### Auto Thank-You Message
```text
Thank you so much for supporting Brimless! Your tip goes straight toward keeping the app Apple-notarized, free, and open source for every Mac user. Appreciate you keeping the coffee full and the Macs light. — Alex
```
