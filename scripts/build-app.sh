#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="Brimless"
BUNDLE_ID="com.brimless.mac"
VERSION="${VERSION:-2.0.0}"
BUILD_NUMBER="${BUILD_NUMBER:-$(date -u +%Y%m%d).1}"
SIGNING_IDENTITY="${SIGNING_IDENTITY:-}"
KEYCHAIN_PATH="${KEYCHAIN_PATH:-}"
SPARKLE_FEED_URL="https://github.com/aShusterDev/Brimless-App/releases/latest/download/appcast.xml"
SPARKLE_PUBLIC_KEY_FILE="$ROOT_DIR/scripts/SparklePublicKey.txt"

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
  BUILD_NUMBER       Date-based monotonic CFBundleVersion (YYYYMMDD.N, default: today.1)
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

# Enforce strict 3-part SemVer (no 4-part versions) and date-based monotonic CFBundleVersion (YYYYMMDD.N)
if ! [[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$ ]]; then
  echo "Error: VERSION '$VERSION' must follow 3-part SemVer (e.g. 2.0.0)." >&2
  exit 1
fi
if ! [[ "$BUILD_NUMBER" =~ ^[0-9]{8}\.[1-9][0-9]*$ ]]; then
  echo "Error: BUILD_NUMBER '$BUILD_NUMBER' must follow date-based YYYYMMDD.N format (e.g. 20261227.1)." >&2
  exit 1
fi

# Read committed Sparkle EdDSA public key (not a secret — lives in repo)
SPARKLE_PUBLIC_KEY=""
if [ -f "$SPARKLE_PUBLIC_KEY_FILE" ]; then
  SPARKLE_PUBLIC_KEY="$(grep -vE '^\s*(#|$)' "$SPARKLE_PUBLIC_KEY_FILE" | head -n 1 | tr -d '[:space:]' || true)"
fi

# Resolve signing mode explicitly: never fall back to ad-hoc silently.
if [ "$ALLOW_AD_HOC" = true ]; then
  if [ -n "$SIGNING_IDENTITY" ]; then
    echo "Error: --ad-hoc cannot be combined with SIGNING_IDENTITY." >&2
    exit 1
  fi
  SIGN_MODE="ad-hoc"
else
  if [ -z "$SPARKLE_PUBLIC_KEY" ]; then
    echo "Error: scripts/SparklePublicKey.txt does not contain a Sparkle EdDSA public key." >&2
    echo "Generate one with Sparkle's generate_keys and commit the public key before building a release." >&2
    exit 1
  fi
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

# Embed Sparkle.framework (universal arm64 + x86_64 from SwiftPM artifact)
SPARKLE_SRC=""
if [ -d "$BIN_DIR/Sparkle.framework" ]; then
  SPARKLE_SRC="$BIN_DIR/Sparkle.framework"
else
  SPARKLE_SRC="$(find "$ROOT_DIR/.build/artifacts" -path "*/Sparkle.xcframework/macos-*/Sparkle.framework" -type d 2>/dev/null | head -n 1 || true)"
fi

if [ -z "$SPARKLE_SRC" ] || [ ! -d "$SPARKLE_SRC" ]; then
  echo "Error: Sparkle.framework not found in build outputs or .build/artifacts." >&2
  exit 1
fi

echo "==> Embedding Sparkle.framework from $SPARKLE_SRC..."
mkdir -p "$FRAMEWORKS_DIR"
ditto "$SPARKLE_SRC" "$FRAMEWORKS_DIR/Sparkle.framework"
if ! otool -l "$MACOS_DIR/$APP_NAME" | grep -q "@executable_path/../Frameworks"; then
  install_name_tool -add_rpath "@executable_path/../Frameworks" "$MACOS_DIR/$APP_NAME"
fi

echo "==> Generating minimalist macOS app icon..."
swift "$ROOT_DIR/scripts/generate-icon.swift" "$RESOURCES_DIR/AppIcon.icns"

echo "==> Copying localization resources..."
LOCALIZATION_PLIST_ENTRIES=""
for lproj in "$ROOT_DIR/Sources/Brimless/Resources"/*.lproj; do
  [ -d "$lproj" ] || continue
  lproj_name="$(basename "$lproj")"
  locale_code="${lproj_name%.lproj}"
  ditto "$lproj" "$RESOURCES_DIR/$lproj_name"
  LOCALIZATION_PLIST_ENTRIES="${LOCALIZATION_PLIST_ENTRIES}        <string>${locale_code}</string>
"
done
if [ -d "$BIN_DIR/Brimless_BrimlessCore.bundle" ]; then
  ditto "$BIN_DIR/Brimless_BrimlessCore.bundle" "$RESOURCES_DIR/Brimless_BrimlessCore.bundle"
fi

echo "==> Writing Info.plist..."
SPARKLE_PUBLIC_KEY_PLIST=""
if [ -n "$SPARKLE_PUBLIC_KEY" ]; then
  SPARKLE_PUBLIC_KEY_PLIST="    <key>SUPublicEDKey</key>
    <string>$SPARKLE_PUBLIC_KEY</string>"
fi

cat > "$CONTENTS_DIR/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleLocalizations</key>
    <array>
${LOCALIZATION_PLIST_ENTRIES}    </array>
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
    <key>CFBundleDocumentTypes</key>
    <array>
        <dict>
            <key>CFBundleTypeName</key>
            <string>macOS Application</string>
            <key>CFBundleTypeRole</key>
            <string>Viewer</string>
            <key>LSHandlerRank</key>
            <string>Alternate</string>
            <key>LSItemContentTypes</key>
            <array>
                <string>com.apple.application-bundle</string>
            </array>
        </dict>
    </array>
    <key>SUFeedURL</key>
    <string>$SPARKLE_FEED_URL</string>
$SPARKLE_PUBLIC_KEY_PLIST
    <key>SUEnableAutomaticChecks</key>
    <true/>
    <key>SUScheduledCheckInterval</key>
    <integer>86400</integer>
    <key>SUAllowsAutomaticUpdates</key>
    <false/>
    <key>SUEnableSystemProfiling</key>
    <false/>
    <key>SUEnableJavaScript</key>
    <false/>
    <key>SUVerifyUpdateBeforeExtraction</key>
    <true/>
    <key>SURequireSignedFeed</key>
    <true/>
</dict>
</plist>
EOF

# Inside-out code signing helper (never relies on codesign --deep for release builds;
# zero entitlements needed under Hardened Runtime. Local --ad-hoc builds intentionally
# skip --options runtime so library validation does not block loading an ad-hoc framework).
sign_target() {
  local target="$1"
  local cmd=(codesign --force --verbose=2)

  if [ "$SIGN_MODE" = "developer-id" ]; then
    cmd+=(--options runtime --timestamp --sign "$SIGNING_IDENTITY")
    if [ -n "$KEYCHAIN_PATH" ]; then
      cmd+=(--keychain "$KEYCHAIN_PATH")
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

# 1. Sign nested Sparkle XPC services, helper apps, standalone binaries, and framework deepest-first
if [ -d "$FRAMEWORKS_DIR/Sparkle.framework" ]; then
  SPARKLE_VER="$FRAMEWORKS_DIR/Sparkle.framework/Versions/B"
  if [ -d "$SPARKLE_VER/XPCServices/Installer.xpc" ]; then
    sign_target "$SPARKLE_VER/XPCServices/Installer.xpc"
  fi
  if [ -d "$SPARKLE_VER/XPCServices/Downloader.xpc" ]; then
    sign_target "$SPARKLE_VER/XPCServices/Downloader.xpc"
  fi
  if [ -f "$SPARKLE_VER/Autoupdate" ]; then
    sign_target "$SPARKLE_VER/Autoupdate"
  fi
  if [ -d "$SPARKLE_VER/Updater.app" ]; then
    sign_target "$SPARKLE_VER/Updater.app"
  fi
  sign_target "$FRAMEWORKS_DIR/Sparkle.framework"
fi

if [ -d "$CONTENTS_DIR/Helpers" ]; then
  while IFS= read -r -d '' helper; do
    sign_target "$helper"
  done < <(find "$CONTENTS_DIR/Helpers" -mindepth 1 -maxdepth 1 -print0)
fi

# 2. Sign the main executable
sign_target "$MACOS_DIR/$APP_NAME"

# 3. Sign the outer .app bundle last
sign_target "$APP_BUNDLE"

echo "==> Verifying code signature..."
codesign --verify --deep --strict --verbose=2 "$APP_BUNDLE"

echo "==> Packaging ZIP archive..."
(cd "$DIST_DIR" && /usr/bin/ditto -c -k --sequesterRsrc --keepParent "$APP_NAME.app" "$APP_NAME-macOS.zip")

if [ "$SKIP_DMG" = false ]; then
  echo "==> Packaging branded drag-to-Applications DMG..."
  "$ROOT_DIR/scripts/package-dmg.sh" "$APP_BUNDLE" "$DIST_DIR/$APP_NAME.dmg"
  if [ "$SIGN_MODE" = "developer-id" ]; then
    echo "==> Signing DMG with Developer ID..."
    sign_target "$DIST_DIR/$APP_NAME.dmg"
    codesign --verify --verbose=2 "$DIST_DIR/$APP_NAME.dmg"
  fi
fi

echo ""
echo "Done! Artifacts created in $DIST_DIR:"
ls -lh "$DIST_DIR"
