#!/usr/bin/env bash
set -euo pipefail

# Submits Brimless release artifacts to Apple's notary service, staples the
# notarization ticket, and verifies Gatekeeper acceptance (spctl + stapler).
#
# Supported credential modes (checked in order; never echoed to logs):
#   1. Keychain profile:      NOTARY_PROFILE
#   2. App Store Connect API: NOTARY_KEY_PATH + NOTARY_KEY_ID + NOTARY_ISSUER_ID
#   3. Apple ID + App Pass:   NOTARY_APPLE_ID + NOTARY_TEAM_ID + NOTARY_APP_PASSWORD

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_BUNDLE="$ROOT_DIR/dist/Brimless.app"
DMG_PATH="$ROOT_DIR/dist/Brimless.dmg"
ZIP_PATH=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --app)
      APP_BUNDLE="$2"
      shift 2
      ;;
    --dmg)
      DMG_PATH="$2"
      shift 2
      ;;
    --zip)
      ZIP_PATH="$2"
      shift 2
      ;;
    -h|--help)
      cat <<'USAGE'
Usage: scripts/notarize.sh [--app <path>] [--dmg <path>] [--zip <path>]

Submits the DMG with `xcrun notarytool submit --wait` (notarizing both the
DMG and the .app inside it), staples the ticket to the DMG and .app bundle,
repackages any optional ZIP from the stapled .app, and verifies DMG, app,
and extracted ZIP app with `xcrun stapler validate` and `spctl -a -vv`.

Environment variables (provide ONE authentication mode):
  Mode 1 (Keychain profile):
    NOTARY_PROFILE

  Mode 2 (App Store Connect API key):
    NOTARY_KEY_PATH
    NOTARY_KEY_ID
    NOTARY_ISSUER_ID

  Mode 3 (Apple ID + app-specific password):
    NOTARY_APPLE_ID
    NOTARY_TEAM_ID
    NOTARY_APP_PASSWORD
USAGE
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      exit 1
      ;;
  esac
done

resolve_abs_path() {
  local p="$1"
  local dir base
  dir="$(cd "$(dirname "$p")" && pwd)"
  base="$(basename "$p")"
  printf '%s/%s\n' "$dir" "$base"
}

if [[ ! -d "$APP_BUNDLE" ]]; then
  echo "Error: App bundle not found at $APP_BUNDLE" >&2
  exit 1
fi
APP_BUNDLE="$(resolve_abs_path "$APP_BUNDLE")"

if [[ ! -f "$DMG_PATH" ]]; then
  echo "Error: DMG not found at $DMG_PATH" >&2
  exit 1
fi
DMG_PATH="$(resolve_abs_path "$DMG_PATH")"

if [[ -n "$ZIP_PATH" ]]; then
  if [[ ! -f "$ZIP_PATH" ]]; then
    echo "Error: ZIP archive not found at $ZIP_PATH" >&2
    exit 1
  fi
  ZIP_PATH="$(resolve_abs_path "$ZIP_PATH")"
fi

# Build notarytool auth arguments without printing secret values.
AUTH_ARGS=()
if [[ -n "${NOTARY_PROFILE:-}" ]]; then
  AUTH_ARGS=(--keychain-profile "$NOTARY_PROFILE")
elif [[ -n "${NOTARY_KEY_PATH:-}" && -n "${NOTARY_KEY_ID:-}" && -n "${NOTARY_ISSUER_ID:-}" ]]; then
  AUTH_ARGS=(--key "$NOTARY_KEY_PATH" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER_ID")
elif [[ -n "${NOTARY_APPLE_ID:-}" && -n "${NOTARY_TEAM_ID:-}" && -n "${NOTARY_APP_PASSWORD:-}" ]]; then
  AUTH_ARGS=(--apple-id "$NOTARY_APPLE_ID" --team-id "$NOTARY_TEAM_ID" --password "$NOTARY_APP_PASSWORD")
else
  echo "Error: Missing Apple notarization credentials." >&2
  echo "Provide NOTARY_PROFILE, OR (NOTARY_KEY_PATH, NOTARY_KEY_ID, NOTARY_ISSUER_ID), OR (NOTARY_APPLE_ID, NOTARY_TEAM_ID, NOTARY_APP_PASSWORD)." >&2
  exit 1
fi

submit_artifact() {
  local artifact="$1"
  if [[ ! -f "$artifact" ]]; then
    echo "ERROR: Artifact not found before notarization submit: $artifact" >&2
    exit 1
  fi
  local label
  label="$(basename "$artifact")"
  local result_file
  result_file="$(mktemp /tmp/brimless-notary-XXXXXX.json)"
  trap 'rm -f "$result_file"' RETURN

  echo "==> Submitting $label to Apple notarization service..."
  set +e
  xcrun notarytool submit "$artifact" "${AUTH_ARGS[@]}" --wait --output-format json >"$result_file" 2>&1
  local submit_exit=$?
  set -e

  local parsed
  parsed="$(/usr/bin/python3 - "$result_file" <<'PY'
import json, sys
path = sys.argv[1]
raw = open(path, "r", encoding="utf-8", errors="replace").read().strip()
try:
    data = json.loads(raw)
    print(f"{data.get('status', 'Unknown')}|{data.get('id', '')}")
except Exception:
    print("ParseError|")
PY
)"
  local status="${parsed%%|*}"
  local submission_id="${parsed#*|}"

  if [[ "$submit_exit" -ne 0 || "$status" != "Accepted" ]]; then
    echo "ERROR: Notarization failed for $label (status=$status, exit=$submit_exit)." >&2
    cat "$result_file" >&2
    if [[ -n "$submission_id" ]]; then
      echo "" >&2
      echo "==> Fetching Apple notarytool log for submission $submission_id..." >&2
      xcrun notarytool log "$submission_id" "${AUTH_ARGS[@]}" >&2 || true
    fi
    exit 1
  fi

  echo "==> Notarization Accepted for $label (submission $submission_id)."
}

verify_app_gatekeeper() {
  local app_path="$1"
  local context="$2"
  echo "==> Validating stapled app ($context)..."
  xcrun stapler validate "$app_path"

  echo "==> Verifying Gatekeeper acceptance ($context)..."
  local spctl_out
  spctl_out="$(spctl -a -vv --type execute "$app_path" 2>&1)"
  echo "$spctl_out"
  if ! echo "$spctl_out" | grep -q "accepted"; then
    echo "ERROR: spctl did not report accepted for $app_path ($context)" >&2
    exit 1
  fi
  if ! echo "$spctl_out" | grep -q "Notarized Developer ID"; then
    echo "ERROR: spctl did not report 'Notarized Developer ID' for $app_path ($context)" >&2
    exit 1
  fi
}

# 1. Submit the DMG (notarizes both the DMG and every binary inside the .app bundle)
submit_artifact "$DMG_PATH"

# 2. Staple the notarization ticket to the DMG and the .app bundle
echo "==> Stapling notarization ticket to $(basename "$DMG_PATH")..."
xcrun stapler staple "$DMG_PATH"

echo "==> Stapling notarization ticket to $(basename "$APP_BUNDLE")..."
xcrun stapler staple "$APP_BUNDLE"

# 3. Validate stapled DMG and .app bundle
echo "==> Validating stapled DMG..."
xcrun stapler validate "$DMG_PATH"
verify_app_gatekeeper "$APP_BUNDLE" "dist app bundle"

# 4. If a ZIP archive is shipped (Sparkle update archive), repackage it from the already-stapled .app
#    using canonical absolute paths — no redundant second Apple notary submission needed since the
#    app inside is already notarized & stapled — then verify by extracting and running stapler + spctl.
if [[ -n "$ZIP_PATH" ]]; then
  echo "==> Repackaging $(basename "$ZIP_PATH") with stapled app bundle..."
  rm -f "$ZIP_PATH"
  (cd "$(dirname "$APP_BUNDLE")" && /usr/bin/ditto -c -k --sequesterRsrc --keepParent "$(basename "$APP_BUNDLE")" "$ZIP_PATH")
  if [[ ! -s "$ZIP_PATH" ]]; then
    echo "ERROR: Repackaged ZIP archive missing or empty at $ZIP_PATH" >&2
    exit 1
  fi

  TMP_EXTRACT="$(mktemp -d /tmp/brimless-zip-verify-XXXXXX)"
  trap 'rm -rf "$TMP_EXTRACT"' EXIT
  /usr/bin/ditto -x -k "$ZIP_PATH" "$TMP_EXTRACT"
  EXTRACTED_APP="$TMP_EXTRACT/$(basename "$APP_BUNDLE")"
  if [[ ! -d "$EXTRACTED_APP" ]]; then
    echo "ERROR: Extracted app bundle not found at $EXTRACTED_APP" >&2
    exit 1
  fi
  verify_app_gatekeeper "$EXTRACTED_APP" "extracted ZIP app bundle"
fi

echo "==> Notarization, stapling, and Gatekeeper verification passed!"
