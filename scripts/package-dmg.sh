#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_BUNDLE="${1:-$ROOT_DIR/dist/Brimless.app}"
OUTPUT_DMG="${2:-$ROOT_DIR/dist/Brimless.dmg}"
BG_TIFF="$ROOT_DIR/assets/dmg-background.tiff"

if [[ ! -d "$APP_BUNDLE" ]]; then
  echo "App bundle not found: $APP_BUNDLE" >&2
  exit 1
fi

if [[ ! -f "$BG_TIFF" ]]; then
  swift "$ROOT_DIR/scripts/generate-dmg-artwork.swift" "$ROOT_DIR/assets" "$ROOT_DIR/assets/logo.png"
  tiffutil -cathidpicheck "$ROOT_DIR/assets/dmg-bg-1x.png" "$ROOT_DIR/assets/dmg-bg-2x.png" -out "$BG_TIFF"
  rm -f "$ROOT_DIR/assets/dmg-bg-1x.png" "$ROOT_DIR/assets/dmg-bg-2x.png"
fi

STAGE_DIR="/tmp/brimless-dmg-stage-$$"
RW_DMG="/tmp/brimless-rw-$$.dmg"
BMK_FILE="/tmp/brimless-dmg-bmk-$$.bin"
MOUNT_DIR="/Volumes/Brimless"

cleanup() {
  if [[ -d "$MOUNT_DIR" ]]; then
    hdiutil detach "$MOUNT_DIR" -force >/dev/null 2>&1 || true
  fi
  rm -rf "$STAGE_DIR" "$RW_DMG" "$BMK_FILE"
}
trap cleanup EXIT

# Detach any previously mounted Brimless volume
if [[ -d "$MOUNT_DIR" ]]; then
  hdiutil detach "$MOUNT_DIR" -force >/dev/null 2>&1 || true
fi

mkdir -p "$STAGE_DIR/.background"
cp -R "$APP_BUNDLE" "$STAGE_DIR/Brimless.app"
ln -s /Applications "$STAGE_DIR/Applications"
cp "$BG_TIFF" "$STAGE_DIR/.background/background.tiff"
chflags hidden "$STAGE_DIR/.background" 2>/dev/null || true

# Create temporary read-write HFS+ DMG with extra headroom for .DS_Store
hdiutil create -volname "Brimless" -srcfolder "$STAGE_DIR" -ov -fs HFS+ -format UDRW "$RW_DMG" >/dev/null

# Mount headlessly (works identically on local Macs and headless GitHub Actions CI — zero Finder GUI needed)
hdiutil attach -readwrite -noverify -noautoopen -nobrowse "$RW_DMG" -mountpoint "$MOUNT_DIR" >/dev/null

# Generate a genuine macOS Bookmark (`pBBk`) targeting the mounted volume's `.background/background.tiff`
# and build a deterministic `.DS_Store` (bounds, hidden chrome, Retina background, icon positions).
swift - "$MOUNT_DIR/.background/background.tiff" "$BMK_FILE" <<'SWIFT'
import Foundation
let target = URL(fileURLWithPath: CommandLine.arguments[1])
let out = URL(fileURLWithPath: CommandLine.arguments[2])
let data = try target.bookmarkData(options: [.suitableForBookmarkFile], includingResourceValuesForKeys: nil, relativeTo: nil)
try data.write(to: out)
SWIFT

BG_DIR_INODE="$(stat -f%i "$MOUNT_DIR/.background")"
BG_FILE_INODE="$(stat -f%i "$MOUNT_DIR/.background/background.tiff")"
python3 "$ROOT_DIR/scripts/generate-dmg-dsstore.py" "$MOUNT_DIR/.DS_Store" "$BMK_FILE" "$BG_DIR_INODE" "$BG_FILE_INODE"
chflags hidden "$MOUNT_DIR/.background" 2>/dev/null || true

sync
hdiutil detach "$MOUNT_DIR" >/dev/null
sleep 1

# Compress to final read-only UDZO DMG
rm -f "$OUTPUT_DMG"
hdiutil convert "$RW_DMG" -format UDZO -imagekey zlib-level=9 -o "$OUTPUT_DMG" >/dev/null
echo "Packaged styled DMG at $OUTPUT_DMG"
