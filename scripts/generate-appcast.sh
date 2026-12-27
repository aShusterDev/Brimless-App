#!/usr/bin/env bash
set -euo pipefail

# Generates and cryptographically signs a Sparkle 2 appcast.xml for a Brimless
# release archive, then verifies both the archive EdDSA signature and the
# signed feed XML (required by SUVerifyUpdateBeforeExtraction + SURequireSignedFeed).
#
# Hosting strategy: appcast.xml is uploaded as a GitHub Release asset so
# SUFeedURL points to:
#   https://github.com/aShusterDev/Brimless-App/releases/latest/download/appcast.xml
# No CI commit-back to main is needed.

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
VERSION=""
BUILD_NUMBER=""
ZIP_PATH="$ROOT_DIR/dist/Brimless-macOS.zip"
OUTPUT_PATH="$ROOT_DIR/dist/appcast.xml"
DOWNLOAD_URL=""
NOTES_FILE=""
SIGN_TOOL=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --version) VERSION="$2"; shift 2 ;;
    --build) BUILD_NUMBER="$2"; shift 2 ;;
    --zip) ZIP_PATH="$2"; shift 2 ;;
    --output) OUTPUT_PATH="$2"; shift 2 ;;
    --download-url) DOWNLOAD_URL="$2"; shift 2 ;;
    --notes-file) NOTES_FILE="$2"; shift 2 ;;
    --sign-tool) SIGN_TOOL="$2"; shift 2 ;;
    -h|--help)
      cat <<'USAGE'
Usage: scripts/generate-appcast.sh --version <semver> --build <YYYYMMDD.N> --download-url <url> [options]

Options:
  --version <semver>       CFBundleShortVersionString (e.g. 2.0.0)
  --build <YYYYMMDD.N>     Date-based CFBundleVersion (e.g. 20261227.1)
  --zip <path>             Path to Brimless-macOS.zip (default: dist/Brimless-macOS.zip)
  --output <path>          Output appcast XML path (default: dist/appcast.xml)
  --download-url <url>     Public HTTPS URL of the release ZIP asset
  --notes-file <path>      Optional plain-text / markdown release notes file
  --sign-tool <path>       Optional path to Sparkle's sign_update binary

Environment variables:
  SPARKLE_PRIVATE_KEY      Private EdDSA key (passed via stdin; never logged or written to git)
USAGE
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      exit 1
      ;;
  esac
done

if [[ -z "$VERSION" || -z "$BUILD_NUMBER" || -z "$DOWNLOAD_URL" ]]; then
  echo "Error: --version, --build, and --download-url are required." >&2
  exit 1
fi

if [[ ! -f "$ZIP_PATH" ]]; then
  echo "Error: Release archive not found at $ZIP_PATH" >&2
  exit 1
fi

if [[ -z "${SPARKLE_PRIVATE_KEY:-}" ]]; then
  echo "Error: SPARKLE_PRIVATE_KEY environment variable is required to sign the archive and appcast." >&2
  exit 1
fi

if [[ -z "$SIGN_TOOL" ]]; then
  SIGN_TOOL="$(find "$ROOT_DIR/.build/artifacts" -path "*/Sparkle/bin/sign_update" -type f 2>/dev/null | head -n 1 || true)"
fi

if [[ -z "$SIGN_TOOL" || ! -x "$SIGN_TOOL" ]]; then
  echo "Error: Sparkle's sign_update binary not found. Run 'swift package resolve' first or pass --sign-tool." >&2
  exit 1
fi

BYTE_LEN="$(stat -f%z "$ZIP_PATH")"
PUB_DATE="$(LC_ALL=C date -u "+%a, %d %b %Y %H:%M:%S +0000")"
RELEASE_LINK="https://github.com/aShusterDev/Brimless-App/releases/tag/v${VERSION}"

echo "==> Signing $(basename "$ZIP_PATH") with Sparkle EdDSA..."
ED_SIG="$(printf '%s' "$SPARKLE_PRIVATE_KEY" | "$SIGN_TOOL" --ed-key-file - -p "$ZIP_PATH" | tr -d '[:space:]')"
if [[ -z "$ED_SIG" ]]; then
  echo "Error: sign_update produced an empty EdDSA signature." >&2
  exit 1
fi

echo "==> Verifying archive EdDSA signature..."
printf '%s' "$SPARKLE_PRIVATE_KEY" | "$SIGN_TOOL" --verify --ed-key-file - "$ZIP_PATH" "$ED_SIG"

echo "==> Rendering appcast XML to $OUTPUT_PATH..."
/usr/bin/python3 - "$OUTPUT_PATH" "$VERSION" "$BUILD_NUMBER" "$PUB_DATE" "$DOWNLOAD_URL" "$BYTE_LEN" "$ED_SIG" "$RELEASE_LINK" "${NOTES_FILE:-}" <<'PY'
import html, pathlib, sys

out_path, ver, build, pub_date, dl_url, length, ed_sig, rel_link, notes_path = sys.argv[1:10]

bullets = []
if notes_path and pathlib.Path(notes_path).is_file():
    for raw in pathlib.Path(notes_path).read_text(encoding="utf-8", errors="replace").splitlines():
        line = raw.strip()
        if line.lower().startswith("#") and ("detailed" in line.lower() or "technical" in line.lower()):
            break
        if line.startswith(("- ", "* ", "• ")):
            bullets.append(html.escape(line[2:].strip()))
        if len(bullets) >= 6:
            break

if bullets:
    items_html = "".join(f"<li>{b}</li>" for b in bullets)
    desc_html = f"<h3>What's New in Brimless {html.escape(ver)}</h3><ul>{items_html}</ul>"
else:
    desc_html = f"<p>Brimless {html.escape(ver)} is available. See <a href=\"{html.escape(rel_link)}\">GitHub Releases</a> for full notes.</p>"

xml = f"""<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle" xmlns:dc="http://purl.org/dc/elements/1.1/">
  <channel>
    <title>Brimless Releases</title>
    <link>https://ashusterdev.github.io/Brimless-App/</link>
    <description>Signed software updates for Brimless on macOS.</description>
    <language>en</language>
    <item>
      <title>Brimless {html.escape(ver)}</title>
      <link>{html.escape(rel_link)}</link>
      <pubDate>{html.escape(pub_date)}</pubDate>
      <sparkle:version>{html.escape(build)}</sparkle:version>
      <sparkle:shortVersionString>{html.escape(ver)}</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>14.0</sparkle:minimumSystemVersion>
      <description><![CDATA[{desc_html}]]></description>
      <enclosure
        url="{html.escape(dl_url)}"
        length="{html.escape(length)}"
        type="application/octet-stream"
        sparkle:edSignature="{html.escape(ed_sig)}" />
    </item>
  </channel>
</rss>
"""

pathlib.Path(out_path).write_text(xml, encoding="utf-8")
PY

echo "==> Signing appcast feed XML (for SURequireSignedFeed)..."
printf '%s' "$SPARKLE_PRIVATE_KEY" | "$SIGN_TOOL" --ed-key-file - "$OUTPUT_PATH"

echo "==> Verifying signed appcast feed XML..."
printf '%s' "$SPARKLE_PRIVATE_KEY" | "$SIGN_TOOL" --verify --ed-key-file - "$OUTPUT_PATH"

echo "==> Validating XML structure..."
/usr/bin/xmllint --noout "$OUTPUT_PATH"

echo "==> Signed and verified appcast ready at $OUTPUT_PATH"
