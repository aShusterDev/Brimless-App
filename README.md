# Sweep

A clean, modern, minimalist macOS utility to flush memory, cleanly uninstall apps (including hidden leftover files), and clear safe system junk — free and open source.

## Features

- **Memory Monitor & Flush**
  - Live physical memory breakdown matching Activity Monitor (App Memory, Wired, Compressed, Cached Files, Swap, and Memory Pressure).
  - One-click **Flush Memory** powered by macOS's built-in `/usr/sbin/purge` via native Touch ID / administrator authentication.
  - Top active applications ranked by real physical memory footprint, with one-click quit.
  - Lightweight **Menu Bar** readout (`RAM %`) and quick flush popover.
- **Clean App Uninstaller**
  - Scans `/Applications` and `~/Applications` for third-party apps (never Apple/macOS built-in apps) with real app icons, versions, running status, and disk sizes.
  - Deep leftover scanner strictly scoped to user-level `~/Library` locations (`Application Support`, `Caches`, `Preferences`, `Containers`, `Group Containers`, `Saved Application State`, `Logs`, `HTTPStorages`, `WebKit`, `LaunchAgents`).
  - Select exactly what to keep or remove, and move everything safely to **Trash** (reversible!).
- **Strict System-File Safety Guard**
  - Fail-closed path validation (`SystemSafetyGuard`) physically blocks `/System`, `/Library`, `/usr`, `/bin`, `/sbin`, `/private`, `/Applications/Utilities`, `com.apple.*` bundles and caches, `Keychains`, `Safari`, `Mail`, `Messages`, `Photos`, `.GlobalPreferences`, and symlink escapes.
  - Sweep never deletes system data — uninstalled apps and user caches are always moved safely to Trash.
- **System Junk Cleanup**
  - Safely preview and clean third-party app caches (`~/Library/Caches`), application logs (`~/Library/Logs`), Xcode Derived Data (if present), and Trash.

## Download from GitHub

1. Go to the [Releases](https://github.com/aShusterDev/Sweep-App/releases) page and download `Sweep.dmg` (or `Sweep-macOS.zip`).
2. Open `Sweep.dmg` and drag **Sweep** into your **Applications** folder.
3. Because Sweep is an open-source, ad-hoc signed app (no paid Apple Developer notarization), macOS may warn on first launch. To open it:
   - Right-click **Sweep.app** → **Open** → **Open**, **or**
   - Run once in Terminal:
     ```bash
     xattr -cr /Applications/Sweep.app
     ```

## Build from Source

Requires macOS 14+ and Xcode Command Line Tools (`xcode-select --install`).

```bash
chmod +x scripts/build-app.sh
./scripts/build-app.sh
```

This builds `dist/Sweep.app`, `dist/Sweep.dmg`, and `dist/Sweep-macOS.zip`.

To build a Universal Binary (Apple Silicon + Intel):

```bash
./scripts/build-app.sh --universal
```

## Publishing a Release on GitHub

Push this repository to GitHub and push a version tag:

```bash
git init
git add .
git commit -m "Initial commit: Sweep macOS cleaner"
git branch -M main
git remote add origin https://github.com/aShusterDev/Sweep-App.git
git push -u origin main

git tag v1.0.0
git push origin v1.0.0
```

GitHub Actions will automatically compile a Universal Binary `.dmg` and `.zip` and attach them to your GitHub Release.

## License

MIT
