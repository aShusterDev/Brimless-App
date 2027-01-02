# Brimless Release Checklist

Follow these steps in order for every public release (`v2.x.y`).

## Before Publishing

1. **Changelog (`CHANGELOG.md`):**
   - Add a `## [X.Y.Z] - YYYY-MM-DD` section at the top with at most 6 short, user-facing bullet points (no engineering jargon or internal symbols).
   - `.github/workflows/release.yml` validates this section before building (`scripts/generate-appcast.sh --extract-only --require-bullets`) so a stable release cannot ship a generic appcast without What's New bullets.
2. **Tests & Release Build:**
   - Run `swift test` and `swift build -c release` cleanly on the release PR branch.
   - Confirm CI (`Build & Test (macOS)`) is green before merging to `main`.

## Publishing the Release

3. **Run the Release Workflow:**
   - Trigger `.github/workflows/release.yml` via `workflow_dispatch` on `main` with clean SemVer (`X.Y.Z`, no hyphen) so it signs, notarizes, staples, generates `appcast.xml` + `checksums.txt`, and publishes as **Latest**.
   - Pre-releases with a hyphen (e.g. `2.0.4-rc.1`) automatically publish with `--prerelease` and never overwrite Latest.

## After Publishing

4. **Verify Live Appcast Feed:**
   - Run:
     ```bash
     curl -fsSL https://github.com/aShusterDev/Brimless-App/releases/latest/download/appcast.xml
     ```
   - Confirm `<sparkle:shortVersionString>` matches `X.Y.Z`, `<enclosure>` points to the new tag, and `<description>` contains the `<ul><li>` What's New bullets from `CHANGELOG.md`.
5. **Verify Notarized Artifacts on a Clean Account:**
   - Download `Brimless.dmg` and `Brimless-macOS.zip` from the published GitHub Release.
   - Extract `Brimless-macOS.zip` and verify:
     ```bash
     spctl -a -vvv -t exec /path/to/extracted/Brimless.app
     ```
6. **Sync Website Version Stamp (`docs/index.html`) via PR:**
   - Because `main` is PR-only (`Protect main` ruleset) and `release.yml` runs with least-privilege `GITHUB_TOKEN`, the release workflow does not push directly to `main`. Instead, run the one-command updater on a short branch and merge via PR (CI enforces `scripts/check-website-version.sh` so drift cannot survive unnoticed):
     ```bash
     git checkout -b chore/website-stamp-vX.Y.Z origin/main
     ./scripts/update-website-release.sh --from-release vX.Y.Z
     ./scripts/check-website-version.sh
     ```
   - **Manual `sed` fallback** (exact `#release-stamp` attributes in `docs/index.html`):
     ```bash
     sed -i '' -E \
       -e 's/data-release-version="[^"]*">v[^<]*</data-release-version="X.Y.Z">vX.Y.Z</' \
       -e 's/data-release-date="[^"]*">[^<]*</data-release-date="Mon YYYY">Mon YYYY</' \
       -e 's/data-release-dmg-size="[^"]*">[^<]*</data-release-dmg-size="DMG_MB MB">DMG_MB MB</' \
       -e 's/data-release-zip-size="[^"]*">[^<]*</data-release-zip-size="ZIP_MB MB">ZIP_MB MB</' \
       docs/index.html
     ```
7. **Update Homebrew Tap:**
   - Run `./scripts/update-homebrew-cask.sh X.Y.Z` and push `aShusterDev/homebrew-tap`.
   - Verify with `brew update && brew info --cask aShusterDev/tap/brimless`.
