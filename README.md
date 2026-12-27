<div align="center">
  <br />
  <img src="assets/logo.png" alt="Brimless Logo" width="128" height="128" />
  <h1>Brimless</h1>
  <p><strong>A clean, modern, minimalist macOS utility to flush memory, uninstall apps cleanly, update software, and clear safe clutter.</strong></p>
  <p>
    <a href="https://github.com/aShusterDev/Brimless-App/releases/latest/download/Brimless.dmg"><img src="https://img.shields.io/github/v/release/aShusterDev/Brimless-App?style=for-the-badge&logo=apple&logoColor=0b1f1c&label=Download%20for%20macOS&color=3ddbb8&labelColor=22272e" alt="Download Brimless for macOS" /></a>
    &nbsp;
    <a href="https://ashusterdev.github.io/Brimless-App/"><img src="https://img.shields.io/badge/Website-Visit%20Site-1e232a?style=for-the-badge&logo=safari&logoColor=3ddbb8&color=22272e&labelColor=1b2b28" alt="Visit Brimless Website" /></a>
    &nbsp;
    <a href="https://ko-fi.com/brimlessapp"><img src="https://img.shields.io/badge/Buy%20Me%20a%20Coffee-Ko--fi-1e232a?style=for-the-badge&logo=ko-fi&logoColor=3ddbb8&color=22272e&labelColor=1b2b28" alt="Support Brimless on Ko-fi" /></a>
  </p>
  <p>
    <a href="https://github.com/aShusterDev/Brimless-App/actions/workflows/ci.yml"><img src="https://github.com/aShusterDev/Brimless-App/actions/workflows/ci.yml/badge.svg" alt="CI" /></a>
    <img src="https://img.shields.io/github/v/release/aShusterDev/Brimless-App?style=flat-square&label=Latest%20Release&color=3ddbb8&labelColor=1e232a" alt="Latest Release" />
    <img src="https://img.shields.io/badge/macOS-14%20Sonoma%2B-1e232a?style=flat-square&logo=apple&logoColor=white" alt="macOS 14 Sonoma+" />
    <img src="https://img.shields.io/badge/Universal-Apple%20Silicon%20%26%20Intel-1e232a?style=flat-square" alt="Apple Silicon & Intel" />
    <img src="https://img.shields.io/badge/Built%20with-Native%20SwiftUI-1e232a?style=flat-square&logo=swift&logoColor=F05138" alt="Native SwiftUI" />
    <img src="https://img.shields.io/badge/License-BSD%203--Clause-1e232a?style=flat-square" alt="BSD 3-Clause License" />
  </p>
  <br />
  <img src="assets/app-preview.png" alt="Brimless macOS App Preview" width="840" />
</div>

<br />

### Why Brimless?

Most Mac cleaners are expensive, bloated, or full of upsells. **Brimless** is a native SwiftUI utility designed for clarity and safety — completely free and open source.

---

### What's Inside

<table>
  <tr>
    <td width="50%" valign="middle">
      <strong>Quick Scan &amp; One-Click Cleanup</strong><br /><br />
      Sweep memory pressure, safe temporary caches, available app updates, and rarely used applications in a single click — with color-coded expandable breakdowns so you stay in control of everything cleaned.
    </td>
    <td width="50%" valign="middle">
      <strong>Memory, Battery &amp; Menu Bar</strong><br /><br />
      Live memory telemetry matching Activity Monitor, hover-to-quit active apps, zero-password cache flush, optional high-RAM notifications, and a customizable menu bar widget with battery health &amp; thermal status.
    </td>
  </tr>
  <tr>
    <td width="50%" valign="middle">
      <strong>Clean App Uninstaller</strong><br /><br />
      Inspect any installed third-party app alongside its leftover caches, preferences, containers, logs, and support files in <code>~/Library</code>, then move everything safely to Trash.
    </td>
    <td width="50%" valign="middle">
      <strong>Software Updater</strong><br /><br />
      Scan installed Mac App Store, Microsoft Office, Sparkle, and Homebrew apps for newer versions (<code>vX.Y → vX.Z</code>) with clean, summarized release changelogs.
    </td>
  </tr>
  <tr>
    <td width="50%" valign="middle">
      <strong>Safe System Junk &amp; Ghost Files</strong><br /><br />
      Preview and move third-party app caches, logs, orphaned leftovers from deleted apps, and Xcode Derived Data safely to Trash — plus optional Trash inspection.
    </td>
    <td width="50%" valign="middle">
      <strong>Startup Items &amp; Auto-Updates</strong><br /><br />
      Pause or remove third-party login agents in <code>~/Library/LaunchAgents</code> (highlighting orphaned helpers), and stay current with built-in one-click automatic updates.
    </td>
  </tr>
</table>

---

### Safe by Design

> [!NOTE]
> **Brimless never requires Full Disk Access.** It is designed so it cannot touch `/System`, `/Library`, Apple built-in apps (`com.apple.*`), Keychains, browsing history, or logins — it only scans personal folders when you explicitly ask, and never auto-selects personal files. Nothing is permanently deleted except when you explicitly empty the Trash inside Brimless, which always asks first.

- **Native Universal Binary** — Runs natively on **macOS 14 Sonoma or later** across both **Apple Silicon (M1–M4 `arm64`)** and **Intel (`x86_64`)** Macs with dynamic VM page-size telemetry (16 KB on Apple Silicon, 4 KB on Intel).
- **Native Swift & SwiftUI** — Built natively for macOS with only Sparkle 2 as an external dependency for signed updates.
- **No Accounts, No Tracking** — No analytics, no telemetry, no background daemons. Brimless only contacts the network to check for its own signed updates and to look up app updates you asked about. See the full list on the [privacy page](https://ashusterdev.github.io/Brimless-App/privacy.html).

---

### How to Install

#### Direct Installer (DMG)
1. Click **Download for macOS** at the top (or grab the latest `Brimless.dmg` from [GitHub Releases](https://github.com/aShusterDev/Brimless-App/releases/latest)).
2. Open `Brimless.dmg` and drag **Brimless.app** into your **Applications** folder.
3. Launch **Brimless** — future updates install automatically from inside the app.

#### Or via Homebrew
```bash
brew install --cask aShusterDev/tap/brimless
```

<div align="center">
  <br />
  <img src="assets/install-guide.png" alt="Drag Brimless.app into Applications" width="560" />
</div>

---

<div align="center">
  <sub>BSD 3-Clause License · Free &amp; Open Source · <a href="SECURITY.md">Security Policy</a> · <a href="CHANGELOG.md">Changelog</a> · <a href="https://ashusterdev.github.io/Brimless-App/privacy.html">Privacy &amp; Network Calls</a></sub>
</div>
