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
CHANGELOG_FILE="$ROOT_DIR/CHANGELOG.md"
SIGN_TOOL=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --version) VERSION="$2"; shift 2 ;;
    --build) BUILD_NUMBER="$2"; shift 2 ;;
    --zip) ZIP_PATH="$2"; shift 2 ;;
    --output) OUTPUT_PATH="$2"; shift 2 ;;
    --download-url) DOWNLOAD_URL="$2"; shift 2 ;;
    --notes-file) NOTES_FILE="$2"; shift 2 ;;
    --changelog) CHANGELOG_FILE="$2"; shift 2 ;;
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
  --changelog <path>       Changelog file for version bullet extraction (default: CHANGELOG.md)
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
/usr/bin/python3 - "$OUTPUT_PATH" "$VERSION" "$BUILD_NUMBER" "$PUB_DATE" "$DOWNLOAD_URL" "$BYTE_LEN" "$ED_SIG" "$RELEASE_LINK" "${NOTES_FILE:-}" "${CHANGELOG_FILE:-}" <<'PY'
import html, pathlib, re, sys

out_path, ver, build, pub_date, dl_url, length, ed_sig, rel_link, notes_path, changelog_path = sys.argv[1:11]

def clean_md(text: str) -> str:
    text = re.sub(r"\[([^\]]+)\]\([^\)]+\)", r"\1", text)
    text = text.replace("**", "").replace("__", "").replace("`", "")
    return re.sub(r"\s+", " ", text).strip()

def extract_bullets(lines):
    found = []
    for raw in lines:
        line = raw.strip()
        lower = line.lower()
        if lower.startswith("#") and ("detailed" in lower or "technical" in lower or "full changelog" in lower):
            break
        if line.startswith(("- ", "* ", "• ")):
            cleaned = clean_md(line[2:])
            if cleaned:
                found.append(cleaned)
        if len(found) >= 6:
            break
    return found

def extract_changelog_section(path: pathlib.Path, version: str):
    if not path.is_file():
        return []
    text = path.read_text(encoding="utf-8", errors="replace").splitlines()
    base_ver = version.split("-", 1)[0]
    targets = [f"[{version}]", f"[{base_ver}]"]
    capturing = False
    section_lines = []
    for raw in text:
        stripped = raw.strip()
        if stripped.startswith("## "):
            if capturing:
                break
            if any(t in stripped for t in targets):
                capturing = True
                continue
        elif capturing:
            section_lines.append(raw)
    return extract_bullets(section_lines)

bullets = []
if notes_path and pathlib.Path(notes_path).is_file():
    bullets = extract_bullets(pathlib.Path(notes_path).read_text(encoding="utf-8", errors="replace").splitlines())
if not bullets and changelog_path:
    bullets = extract_changelog_section(pathlib.Path(changelog_path), ver)

if bullets:
    print(f"==> Embedded {len(bullets)} What's New bullet(s) in appcast.xml:")
    for b in bullets:
        print(f"    - {b}")
    items_html = "".join(f"<li>{html.escape(b, quote=False)}</li>" for b in bullets)
    desc_html = f"<h3>What's New in Brimless {html.escape(ver, quote=False)}</h3><ul>{items_html}</ul>"
else:
    print("==> No version bullets found; using fallback release link description.")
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
