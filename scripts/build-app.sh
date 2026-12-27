#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="Brimless"
BUNDLE_ID="com.brimless.mac"
VERSION="${VERSION:-2.0.0}"
BUILD_NUMBER="${BUILD_NUMBER:-200}"
ENTITLEMENTS_PATH="$ROOT_DIR/scripts/Brimless.entitlements"
SIGNING_IDENTITY="${SIGNING_IDENTITY:-}"
KEYCHAIN_PATH="${KEYCHAIN_PATH:-}"

UNIVERSAL=false
SKIP_DMG=false
ALLOW_AD_HOC=false

for arg in "$@"; do
  case "$arg" in
    --universal) UNIVERSAL=true ;;
    --no-dmg) SKIP_DMG=true ;;
    --ad-hoc) ALLOW_AD_HOC=true ;;
    -h|--help)
      cat <<'USAGE'
Usage: scripts/build-app.sh [--universal] [--no-dmg] [--ad-hoc]

Options:
  --universal   Build a universal (arm64 + x86_64) binary.
  --no-dmg      Skip creating the styled DMG installer.
  --ad-hoc      Explicitly sign ad-hoc for local development (never use for releases).

Environment variables:
  VERSION            CFBundleShortVersionString (SemVer, default: 2.0.0)
  BUILD_NUMBER       Monotonic CFBundleVersion integer (default: 200)
  SIGNING_IDENTITY   Developer ID Application identity (auto-detected if omitted)
  KEYCHAIN_PATH      Optional keychain path for codesign (used in CI)
USAGE
      exit 0
      ;;
    *)
      echo "Unknown option: $arg" >&2
      exit 1
      ;;
  esac
done

# Enforce strict 3-part SemVer (no 4-part versions) and monotonic integer CFBundleVersion
if ! [[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$ ]]; then
  echo "Error: VERSION '$VERSION' must follow 3-part SemVer (e.g. 2.0.0)." >&2
  exit 1
fi
if ! [[ "$BUILD_NUMBER" =~ ^[1-9][0-9]*$ ]]; then
  echo "Error: BUILD_NUMBER '$BUILD_NUMBER' must be a positive monotonically increasing integer." >&2
  exit 1
fi

# Resolve signing mode explicitly: never fall back to ad-hoc silently.
if [ "$ALLOW_AD_HOC" = true ]; then
  if [ -n "$SIGNING_IDENTITY" ]; then
    echo "Error: --ad-hoc cannot be combined with SIGNING_IDENTITY." >&2
    exit 1
  fi
  SIGN_MODE="ad-hoc"
else
  if [ -z "$SIGNING_IDENTITY" ]; then
    KEYCHAIN_ARGS=()
    if [ -n "$KEYCHAIN_PATH" ]; then
      KEYCHAIN_ARGS=("$KEYCHAIN_PATH")
    fi
    DETECTED="$(security find-identity -v -p codesigning "${KEYCHAIN_ARGS[@]}" 2>/dev/null \
      | grep "Developer ID Application:" \
      | head -n 1 \
      | sed -E 's/.*"([^"]+)".*/\1/' || true)"
    if [ -n "$DETECTED" ]; then
      SIGNING_IDENTITY="$DETECTED"
    else
      echo "Error: No 'Developer ID Application' signing identity found." >&2
      echo "Set SIGNING_IDENTITY for release builds, or pass --ad-hoc explicitly for local development." >&2
      exit 1
    fi
  fi
  SIGN_MODE="developer-id"
fi

DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
FRAMEWORKS_DIR="$CONTENTS_DIR/Frameworks"

rm -rf "$APP_BUNDLE" "$DIST_DIR/$APP_NAME.dmg" "$DIST_DIR/$APP_NAME-macOS.zip"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

echo "==> Building $APP_NAME ($VERSION, build $BUILD_NUMBER)..."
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
  BIN_DIR="$(swift build -c release ${EXTRA_FLAGS[@]+"${EXTRA_FLAGS[@]}"} --show-bin-path --package-path "$ROOT_DIR")"
  BIN_PATH="$BIN_DIR/$APP_NAME"
fi

cp "$BIN_PATH" "$MACOS_DIR/$APP_NAME"
chmod +x "$MACOS_DIR/$APP_NAME"
echo "==> Built binary architectures: $(lipo -archs "$MACOS_DIR/$APP_NAME")"

# Embed any dynamic frameworks (e.g. Sparkle.framework once added in Phase 2)
if [ -d "$BIN_DIR/Sparkle.framework" ]; then
  echo "==> Embedding Sparkle.framework..."
  mkdir -p "$FRAMEWORKS_DIR"
  ditto "$BIN_DIR/Sparkle.framework" "$FRAMEWORKS_DIR/Sparkle.framework"
  if ! otool -l "$MACOS_DIR/$APP_NAME" | grep -q "@executable_path/../Frameworks"; then
    install_name_tool -add_rpath "@executable_path/../Frameworks" "$MACOS_DIR/$APP_NAME"
  fi
fi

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
    <string>BSD 3-Clause License</string>
</dict>
</plist>
EOF

# Inside-out code signing helper (never relies on codesign --deep for release builds)
sign_target() {
  local target="$1"
  local use_entitlements="${2:-false}"
  local cmd=(codesign --force --verbose=2)

  if [ "$SIGN_MODE" = "developer-id" ]; then
    cmd+=(--options runtime --timestamp --sign "$SIGNING_IDENTITY")
    if [ -n "$KEYCHAIN_PATH" ]; then
      cmd+=(--keychain "$KEYCHAIN_PATH")
    fi
    if [ "$use_entitlements" = "true" ] && [ -f "$ENTITLEMENTS_PATH" ]; then
      cmd+=(--entitlements "$ENTITLEMENTS_PATH")
    fi
  else
    cmd+=(--sign -)
  fi

  cmd+=("$target")
  "${cmd[@]}"
}

if [ "$SIGN_MODE" = "developer-id" ]; then
  echo "==> Signing $APP_NAME.app inside-out with Developer ID + Hardened Runtime..."
else
  echo "==> Signing $APP_NAME.app inside-out (explicit --ad-hoc local-dev mode)..."
fi

# 1. Sign nested frameworks, XPC services, helpers, and dylibs deepest-first
if [ -d "$FRAMEWORKS_DIR" ]; then
  # Sign nested XPC services and helper apps first
  while IFS= read -r -d '' nested; do
    sign_target "$nested" false
  done < <(find "$FRAMEWORKS_DIR" \( -name "*.xpc" -o -name "*.app" \) -print0 | sort -z -r)

  # Sign nested standalone executables (e.g. Sparkle Autoupdate) and dylibs
  while IFS= read -r -d '' bin; do
    if [ -f "$bin" ] && file "$bin" | grep -q "Mach-O"; then
      sign_target "$bin" false
    fi
  done < <(find "$FRAMEWORKS_DIR" -type f \( -perm +111 -o -name "*.dylib" \) -print0 | sort -z -r)

  # Sign top-level .framework bundles
  while IFS= read -r -d '' fw; do
    sign_target "$fw" false
  done < <(find "$FRAMEWORKS_DIR" -maxdepth 1 -name "*.framework" -print0)
fi

if [ -d "$CONTENTS_DIR/Helpers" ]; then
  while IFS= read -r -d '' helper; do
    sign_target "$helper" false
  done < <(find "$CONTENTS_DIR/Helpers" -mindepth 1 -maxdepth 1 -print0)
fi

# 2. Sign the main executable
sign_target "$MACOS_DIR/$APP_NAME" true

# 3. Sign the outer .app bundle last
sign_target "$APP_BUNDLE" true

echo "==> Verifying code signature..."
codesign --verify --deep --strict --verbose=2 "$APP_BUNDLE"

echo "==> Packaging ZIP archive..."
(cd "$DIST_DIR" && /usr/bin/ditto -c -k --sequesterRsrc --keepParent "$APP_NAME.app" "$APP_NAME-macOS.zip")

if [ "$SKIP_DMG" = false ]; then
  echo "==> Packaging branded drag-to-Applications DMG..."
  "$ROOT_DIR/scripts/package-dmg.sh" "$APP_BUNDLE" "$DIST_DIR/$APP_NAME.dmg"
  if [ "$SIGN_MODE" = "developer-id" ]; then
    echo "==> Signing DMG with Developer ID..."
    sign_target "$DIST_DIR/$APP_NAME.dmg" false
    codesign --verify --verbose=2 "$DIST_DIR/$APP_NAME.dmg"
  fi
fi

echo ""
echo "Done! Artifacts created in $DIST_DIR:"
ls -lh "$DIST_DIR"
