# Brimless Release Checklist

Follow these steps in order for every public release (`v2.x.y`).

## Before Publishing

1. **Changelog (`CHANGELOG.md`):**
   - Add a `## [X.Y.Z] — YYYY-MM-DD` section at the top with at most 6 short, user-facing bullet points (no engineering jargon or internal symbols). These bullets are parsed directly into the Sparkle `appcast.xml` What's New sheet.
2. **Website Version & Size Stamp (`docs/index.html`):**
   - Update the Download & Install metadata bar (`.dl-meta-bar`):
     - **Version & Date:** `vX.Y.Z · Mon YYYY`
     - **Download Size:** `<DMG MB> MB DMG · <ZIP MB> MB ZIP` (verify exact sizes from the published release assets once built, or update in a fast follow-up commit if sizes shift).
3. **Tests & Release Build:**
   - Run `swift test` and `swift build -c release` cleanly on `main`.
   - Confirm CI (`Build & Test (macOS)`) is green on the PR before merging.

## Publishing the Release

4. **Run the Release Workflow:**
   - Trigger `.github/workflows/release.yml` via `workflow_dispatch` on `main` with clean SemVer (`X.Y.Z`, no hyphen) so it signs, notarizes, staples, generates `appcast.xml` + `checksums.txt`, and publishes as **Latest**.
   - Pre-releases with a hyphen (e.g. `2.0.3-rc.1`) automatically publish with `--prerelease` and never overwrite Latest.

## After Publishing

5. **Verify Live Appcast Feed:**
   - Run:
     ```bash
     curl -fsSL https://github.com/aShusterDev/Brimless-App/releases/latest/download/appcast.xml
     ```
   - Confirm the `<sparkle:shortVersionString>` matches `X.Y.Z`, the `<enclosure>` URL points to the new tag, and the What's New `<li>` bullets render clean plain text (no double-encoded entities).
6. **Verify Notarized Artifacts on a Clean Account:**
   - Download `Brimless.dmg` and `Brimless-macOS.zip` from the published GitHub Release.
   - Extract `Brimless-macOS.zip` and verify:
     ```bash
     spctl -a -vvv -t exec /path/to/extracted/Brimless.app
     ```
7. **Sync Website Download Sizes (if changed):**
   - Check `gh release view vX.Y.Z --json assets` and ensure `docs/index.html` `.dl-meta-bar` matches the published `vX.Y.Z` version, date, DMG MB, and ZIP MB.
8. **Update Homebrew Tap:**
   - Run `./scripts/update-homebrew-cask.sh X.Y.Z` and push `aShusterDev/homebrew-tap`.
   - Verify with `brew update && brew info --cask aShusterDev/tap/brimless`.
