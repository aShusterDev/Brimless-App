#!/usr/bin/env bash
set -euo pipefail

# Updates aShusterDev/homebrew-tap Casks/brimless.rb with a new version and SHA-256.
# Usage: ./scripts/update-homebrew-cask.sh <version> <dmg_path>

VERSION="${1:-}"
DMG_PATH="${2:-dist/Brimless.dmg}"
TAP_REPO="${TAP_REPO:-aShusterDev/homebrew-tap}"

if [[ -z "$VERSION" ]]; then
  echo "Usage: $0 <version> [path/to/Brimless.dmg]" >&2
  exit 1
fi

if [[ ! -f "$DMG_PATH" ]]; then
  echo "DMG not found: $DMG_PATH" >&2
  exit 1
fi

SHA256="$(shasum -a 256 "$DMG_PATH" | awk '{print $1}')"
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

git clone "https://github.com/${TAP_REPO}.git" "$WORK_DIR/tap"
mkdir -p "$WORK_DIR/tap/Casks"

cat > "$WORK_DIR/tap/Casks/brimless.rb" <<EOF
cask "brimless" do
  version "${VERSION}"
  sha256 "${SHA256}"

  url "https://github.com/aShusterDev/Brimless-App/releases/download/v#{version}/Brimless.dmg"
  name "Brimless"
  desc "Lightweight native SwiftUI macOS memory monitor, app uninstaller, junk cleaner, and software updater"
  homepage "https://ashusterdev.github.io/Brimless-App/"

  depends_on macos: ">= :sonoma"

  app "Brimless.app"

  zap trash: [
    "~/Library/Preferences/com.brimless.mac.plist",
    "~/Library/Caches/com.brimless.mac",
  ]
end
EOF

cd "$WORK_DIR/tap"
git add Casks/brimless.rb
if ! git diff --cached --quiet; then
  git commit -m "Update brimless cask to v${VERSION}"
  git push origin main
  echo "Updated ${TAP_REPO} Casks/brimless.rb to v${VERSION} (${SHA256})"
else
  echo "Homebrew cask already up to date at v${VERSION}"
fi
