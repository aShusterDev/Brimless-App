<div align="center">
  <br />
  <img src="assets/logo.png" alt="Brimless Logo" width="128" height="128" />
  <h1>Brimless</h1>
  <p><strong>A clean, modern, minimalist macOS utility to monitor memory pressure, uninstall apps cleanly, inspect big files, update software, and clear safe clutter.</strong></p>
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
  <img src="assets/app-preview.png" alt="Brimless Quick Scan for macOS" width="840" />
</div>

<br />

### Why Brimless?

Most Mac cleaners are expensive, bloated, or full of upsells. **Brimless** is a native SwiftUI utility designed for clarity and safety — completely free and open source.

---

### What's Inside

<table>
  <tr>
    <td width="50%" valign="middle">
      <strong>Quick Scan &amp; Review-First Cleanup</strong><br /><br />
      Sweep memory pressure, safe caches, available app updates, and rarely used apps with everything unchecked by default so you choose what to clean.
    </td>
    <td width="50%" valign="middle">
      <strong>Memory &amp; Menu Bar</strong><br /><br />
      Monitor live memory pressure, quit heavy apps on hover, and optionally refresh purgeable caches from the main window or customizable menu bar widget.
    </td>
  </tr>
  <tr>
    <td width="50%" valign="middle">
      <strong>Battery &amp; Thermal Health</strong><br /><br />
      Track battery cycle count, maximum capacity, live charging wattage, and CPU temperature with calm amber alerts below 20% unplugged or above 70&deg;C.
    </td>
    <td width="50%" valign="middle">
      <strong>Clean App Uninstaller (with Drag &amp; Drop)</strong><br /><br />
      Select or drag any third-party app onto Brimless or its Dock icon to review its <code>~/Library</code> leftovers before moving everything safely to Trash.
    </td>
  </tr>
  <tr>
    <td width="50%" valign="middle">
      <strong>Software Updater &amp; Startup Items</strong><br /><br />
      Track updates across Mac App Store, Sparkle, Microsoft Office, and Homebrew, and manage <code>~/Library/LaunchAgents</code> with a direct shortcut to System Settings Login Items.
    </td>
    <td width="50%" valign="middle">
      <strong>Safe Junk, Big Files &amp; Cleanup History</strong><br /><br />
      Preview app caches, orphaned leftovers, opt-in developer caches, and big files before moving them to Trash, with one-click <strong>Put Back</strong> from a local 90-day / 500-item log.
    </td>
  </tr>
</table>

<br />

<details>
  <summary><strong>More Screenshots</strong> — Memory, Uninstaller, System Junk, Big Files, Startup Items, History, Settings &amp; Menu Bar</summary>
  <br />
  <table>
    <tr>
      <td align="center" width="50%">
        <strong>Memory &amp; Active Applications</strong><br />
        <img src="assets/screenshots/memory.png" alt="Brimless Memory View" width="420" />
      </td>
      <td align="center" width="50%">
        <strong>Clean App Uninstaller</strong><br />
        <img src="assets/screenshots/applications.png" alt="Brimless Applications Uninstaller" width="420" />
      </td>
    </tr>
    <tr>
      <td align="center" width="50%">
        <strong>System Junk (Unchecked by Default)</strong><br />
        <img src="assets/screenshots/system-junk.png" alt="Brimless System Junk" width="420" />
      </td>
      <td align="center" width="50%">
        <strong>Big Files (Zero-Prompt Defaults)</strong><br />
        <img src="assets/screenshots/big-files.png" alt="Brimless Big Files" width="420" />
      </td>
    </tr>
    <tr>
      <td align="center" width="50%">
        <strong>Software Updater</strong><br />
        <img src="assets/screenshots/software-updater.png" alt="Brimless Software Updater" width="420" />
      </td>
      <td align="center" width="50%">
        <strong>Startup Items &amp; Login Items Shortcut</strong><br />
        <img src="assets/screenshots/startup-items.png" alt="Brimless Startup Items" width="420" />
      </td>
    </tr>
    <tr>
      <td align="center" width="50%">
        <strong>Cleanup History &amp; Put Back</strong><br />
        <img src="assets/screenshots/cleanup-history.png" alt="Brimless Cleanup History" width="420" />
      </td>
      <td align="center" width="50%">
        <strong>Settings &amp; Live Menu Bar Preview</strong><br />
        <img src="assets/screenshots/settings.png" alt="Brimless Settings" width="420" />
      </td>
    </tr>
    <tr>
      <td align="center" colspan="2">
        <strong>Menu Bar Popover (RAM, Charging Wattage &amp; Chip Temperature)</strong><br />
        <img src="assets/screenshots/menu-bar.png" alt="Brimless Menu Bar Popover" width="320" />
      </td>
    </tr>
  </table>
</details>

---

### Safe by Design

> [!NOTE]
> **Brimless never requires Full Disk Access.** It is designed so it cannot touch `/System`, `/Library`, Apple built-in apps (`com.apple.*`), Keychains, browsing history, or logins — it only scans personal folders when you explicitly ask, and never auto-selects personal files. Nothing is permanently deleted except when you explicitly empty the Trash inside Brimless, which always asks first.

- **Native Universal Binary** — Runs natively on **macOS 14 Sonoma or later** across both **Apple Silicon (M1–M4 `arm64`)** and **Intel (`x86_64`)** Macs with dynamic VM page-size telemetry (16 KB on Apple Silicon, 4 KB on Intel).
- **Native Swift & SwiftUI** — Built natively for macOS, with signed and verified automatic updates inside the app.
- **Lightweight Native Architecture** — Built in native Swift and SwiftUI with adaptive background polling so Brimless stays quiet in the menu bar.
- **No Accounts, No Tracking** — No analytics, no telemetry, no background daemons. Cleanup History is stored locally on your Mac (`0600`, auto-pruned at 90 days / 500 items, clearable anytime in Settings). Brimless only contacts the network to check for its own signed updates and to look up app updates you asked about. See the full list on the [privacy page](https://ashusterdev.github.io/Brimless-App/privacy.html).

---

### Supported Languages

Brimless follows your macOS language and per-app language preferences (**System Settings → General → Language & Region → Applications**).

- **English** (`en`) — Base
- **Russian / Русский** (`ru`)
- **Hebrew / עברית** (`he`, full RTL layout)
- **Spanish / Español** (`es`) — machine-translated, community review welcome
- **French / Français** (`fr`) — machine-translated, community review welcome
- **German / Deutsch** (`de`) — machine-translated, community review welcome
- **Portuguese (Brazil) / Português do Brasil** (`pt-BR`) — machine-translated, community review welcome
- **Japanese / 日本語** (`ja`) — machine-translated, community review welcome

See [LOCALIZATION.md](LOCALIZATION.md) for review status and RTL spot-check instructions.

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
  <sub>BSD 3-Clause License · Free &amp; Open Source · <a href="SECURITY.md">Security Policy</a> · <a href="LOCALIZATION.md">Supported Languages</a> · <a href="CHANGELOG.md">Changelog</a> · <a href="https://ashusterdev.github.io/Brimless-App/privacy.html">Privacy &amp; Network Calls</a></sub>
</div>
