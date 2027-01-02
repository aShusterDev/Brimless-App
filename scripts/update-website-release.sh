#!/usr/bin/env bash
set -euo pipefail

# Updates the release stamp (#release-stamp) in docs/index.html to match a
# published Brimless release.
#
# Usage:
#   ./scripts/update-website-release.sh --from-release v2.0.3
#   ./scripts/update-website-release.sh --version 2.0.3 --date "Jan 2027" --dmg-size "7.6 MB" --zip-size "6.5 MB"

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
HTML_FILE="$ROOT_DIR/docs/index.html"
FROM_RELEASE=""
VERSION=""
RELEASE_DATE=""
DMG_SIZE=""
ZIP_SIZE=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --from-release) FROM_RELEASE="$2"; shift 2 ;;
    --version) VERSION="${2#v}"; shift 2 ;;
    --date) RELEASE_DATE="$2"; shift 2 ;;
    --dmg-size) DMG_SIZE="$2"; shift 2 ;;
    --zip-size) ZIP_SIZE="$2"; shift 2 ;;
    --file) HTML_FILE="$2"; shift 2 ;;
    -h|--help)
      sed -n '3,10p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      exit 1
      ;;
  esac
done

if [[ -n "$FROM_RELEASE" ]]; then
  TAG="${FROM_RELEASE}"
  [[ "$TAG" == v* ]] || TAG="v${TAG}"
  GH_BIN="$(command -v gh || echo /opt/homebrew/bin/gh)"
  if [[ ! -x "$GH_BIN" ]]; then
    echo "Error: gh CLI not found. Install gh or pass --version/--date/--dmg-size/--zip-size manually." >&2
    exit 1
  fi

  RELEASE_JSON="$("$GH_BIN" release view "$TAG" --json tagName,publishedAt,assets)"
  eval "$(/usr/bin/python3 - "$RELEASE_JSON" <<'PY'
import datetime, json, shlex, sys

data = json.loads(sys.argv[1])
tag = data["tagName"]
ver = tag[1:] if tag.startswith("v") else tag
dt = datetime.datetime.fromisoformat(data["publishedAt"].replace("Z", "+00:00"))
date_str = dt.strftime("%b %Y")

sizes = {a["name"]: a["size"] for a in data.get("assets", [])}
if "Brimless.dmg" not in sizes or "Brimless-macOS.zip" not in sizes:
    print("Error: Release is missing Brimless.dmg or Brimless-macOS.zip assets.", file=sys.stderr)
    sys.exit(1)

dmg_mb = f"{sizes['Brimless.dmg'] / 1_000_000:.1f} MB"
zip_mb = f"{sizes['Brimless-macOS.zip'] / 1_000_000:.1f} MB"

print(f"VERSION={shlex.quote(ver)}")
print(f"RELEASE_DATE={shlex.quote(date_str)}")
print(f"DMG_SIZE={shlex.quote(dmg_mb)}")
print(f"ZIP_SIZE={shlex.quote(zip_mb)}")
PY
  )"
fi

if [[ -z "$VERSION" || -z "$RELEASE_DATE" || -z "$DMG_SIZE" || -z "$ZIP_SIZE" ]]; then
  echo "Error: Provide --from-release vX.Y.Z, or all of --version, --date, --dmg-size, and --zip-size." >&2
  exit 1
fi

/usr/bin/python3 - "$HTML_FILE" "$VERSION" "$RELEASE_DATE" "$DMG_SIZE" "$ZIP_SIZE" <<'PY'
import pathlib, re, sys

html_path, ver, rel_date, dmg_size, zip_size = sys.argv[1:6]
path = pathlib.Path(html_path)
text = path.read_text(encoding="utf-8")

replacements = [
    (
        r'data-release-version="[^"]*">v[^<]*<',
        f'data-release-version="{ver}">v{ver}<',
        "data-release-version",
    ),
    (
        r'data-release-date="[^"]*">[^<]*<',
        f'data-release-date="{rel_date}">{rel_date}<',
        "data-release-date",
    ),
    (
        r'data-release-dmg-size="[^"]*">[^<]*<',
        f'data-release-dmg-size="{dmg_size}">{dmg_size}<',
        "data-release-dmg-size",
    ),
    (
        r'data-release-zip-size="[^"]*">[^<]*<',
        f'data-release-zip-size="{zip_size}">{zip_size}<',
        "data-release-zip-size",
    ),
]

for pattern, repl, label in replacements:
    text, count = re.subn(pattern, repl, text, count=1)
    if count != 1:
        print(f"Error: Expected 1 match for {label} in {html_path}, found {count}.", file=sys.stderr)
        sys.exit(1)

path.write_text(text, encoding="utf-8")
print(f"Updated {html_path}: v{ver} | {rel_date} | {dmg_size} DMG | {zip_size} ZIP")
PY
