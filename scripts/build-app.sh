#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="Brimless"
BUNDLE_ID="com.brimless.mac"
VERSION="${VERSION:-1.4.0}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"
UNIVERSAL=false
SKIP_DMG=false

for arg in "$@"; do
  case "$arg" in
    --universal) UNIVERSAL=true ;;
    --no-dmg) SKIP_DMG=true ;;
  esac
done

DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

rm -rf "$APP_BUNDLE" "$DIST_DIR/$APP_NAME.dmg" "$DIST_DIR/$APP_NAME-macOS.zip"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

echo "==> Building $APP_NAME ($VERSION)..."
EXTRA_FLAGS=()
if [ -n "${SWIFTPM_CACHE_PATH:-}" ]; then
  EXTRA_FLAGS+=(--cache-path "$SWIFTPM_CACHE_PATH")
fi
if [ "${SWIFTPM_DISABLE_SANDBOX:-false}" = "true" ]; then
  EXTRA_FLAGS+=(--disable-sandbox)
fi

if [ "$UNIVERSAL" = true ]; then
  swift build -c release --arch arm64 --arch x86_64 ${EXTRA_FLAGS[@]+"${EXTRA_FLAGS[@]}"} --package-path "$ROOT_DIR"
  BIN_DIR="$(swift build -c release --arch arm64 --arch x86_64 ${EXTRA_FLAGS[@]+"${EXTRA_FLAGS[@]}"} --show-bin-path --package-path "$ROOT_DIR")"
  BIN_PATH="$BIN_DIR/$APP_NAME"
  if [ ! -f "$BIN_PATH" ] && [ -f "$ROOT_DIR/.build/apple/Products/Release/$APP_NAME" ]; then
    BIN_PATH="$ROOT_DIR/.build/apple/Products/Release/$APP_NAME"
  fi
else
  swift build -c release ${EXTRA_FLAGS[@]+"${EXTRA_FLAGS[@]}"} --package-path "$ROOT_DIR"
  BIN_PATH="$(swift build -c release ${EXTRA_FLAGS[@]+"${EXTRA_FLAGS[@]}"} --show-bin-path --package-path "$ROOT_DIR")/$APP_NAME"
fi

cp "$BIN_PATH" "$MACOS_DIR/$APP_NAME"
chmod +x "$MACOS_DIR/$APP_NAME"
echo "==> Built binary architectures: $(lipo -archs "$MACOS_DIR/$APP_NAME")"

echo "==> Generating minimalist macOS app icon..."
swift "$ROOT_DIR/scripts/generate-icon.swift" "$RESOURCES_DIR/AppIcon.icns"

echo "==> Writing Info.plist..."
cat > "$CONTENTS_DIR/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleDisplayName</key>
    <string>$APP_NAME</string>
    <key>CFBundleExecutable</key>
    <string>$APP_NAME</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>$BUNDLE_ID</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>$APP_NAME</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>$VERSION</string>
    <key>CFBundleVersion</key>
    <string>$BUILD_NUMBER</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.utilities</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSSupportsAutomaticGraphicsSwitching</key>
    <true/>
    <key>NSHumanReadableCopyright</key>
    <string>MIT License</string>
</dict>
</plist>
EOF

echo "==> Ad-hoc code signing $APP_NAME.app..."
codesign --force --deep --sign - "$APP_BUNDLE"

echo "==> Packaging ZIP archive..."
(cd "$DIST_DIR" && /usr/bin/ditto -c -k --sequesterRsrc --keepParent "$APP_NAME.app" "$APP_NAME-macOS.zip")

if [ "$SKIP_DMG" = false ]; then
  echo "==> Packaging drag-to-Applications DMG..."
  DMG_STAGING="$(mktemp -d)"
  cp -R "$APP_BUNDLE" "$DMG_STAGING/"
  ln -s /Applications "$DMG_STAGING/Applications"
  hdiutil create \
    -volname "$APP_NAME" \
    -srcfolder "$DMG_STAGING" \
    -ov \
    -format UDZO \
    "$DIST_DIR/$APP_NAME.dmg" >/dev/null
  rm -rf "$DMG_STAGING"
fi

echo ""
echo "Done! Artifacts created in $DIST_DIR:"
ls -lh "$DIST_DIR"
