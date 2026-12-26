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
MOUNT_DIR="/Volumes/Brimless"

cleanup() {
  if [[ -d "$MOUNT_DIR" ]]; then
    hdiutil detach "$MOUNT_DIR" -force >/dev/null 2>&1 || true
  fi
  rm -rf "$STAGE_DIR" "$RW_DMG"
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

# Create temporary read-write DMG
hdiutil create -volname "Brimless" -srcfolder "$STAGE_DIR" -ov -format UDRW "$RW_DMG" >/dev/null

# Mount and style the Finder window with custom Retina background & drag-to-Applications layout
hdiutil attach -readwrite -noverify -noautoopen "$RW_DMG" -mountpoint "$MOUNT_DIR" >/dev/null
sleep 1

# Style Finder window via AppleScript (best-effort if Finder GUI is available; falls back cleanly on headless CI)
osascript <<'APPLESCRIPT' || true
tell application "Finder"
  tell disk "Brimless"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set bounds of container window to {240, 180, 900, 580}
    set viewOptions to the icon view options of container window
    set arrangement of viewOptions to not arranged
    set icon size of viewOptions to 108
    set text size of viewOptions to 13
    set background picture of viewOptions to file ".background:background.tiff"
    set position of item "Brimless.app" of container window to {175, 216}
    set position of item "Applications" of container window to {485, 216}
    update without registering applications
    delay 1
    close
  end tell
end tell
APPLESCRIPT

sync
hdiutil detach "$MOUNT_DIR" >/dev/null
sleep 1

# Compress to final read-only UDZO DMG
rm -f "$OUTPUT_DMG"
hdiutil convert "$RW_DMG" -format UDZO -imagekey zlib-level=9 -o "$OUTPUT_DMG" >/dev/null
echo "Packaged styled DMG at $OUTPUT_DMG"
