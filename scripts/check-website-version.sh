#!/usr/bin/env bash
set -euo pipefail

# Verifies that docs/index.html (#release-stamp) matches the latest stable
# SemVer release tag (vX.Y.Z, ignoring pre-releases containing '-').

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
HTML_FILE="${1:-$ROOT_DIR/docs/index.html}"

if [[ ! -f "$HTML_FILE" ]]; then
  echo "Error: Website file not found at $HTML_FILE" >&2
  exit 1
fi

DOCS_VER="$(/usr/bin/python3 - "$HTML_FILE" <<'PY'
import pathlib, re, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
m = re.search(r'data-release-version="([^"]+)"', text)
if not m:
    print("", end="")
    sys.exit(0)
print(m.group(1).strip(), end="")
PY
)"

if [[ -z "$DOCS_VER" ]]; then
  echo "Error: Could not find data-release-version attribute in $HTML_FILE." >&2
  exit 1
fi

LATEST_TAG="$(git -C "$ROOT_DIR" tag -l 'v[0-9]*.[0-9]*.[0-9]*' \
  | grep -E '^v[0-9]+\.[0-9]+\.[0-9]+$' \
  | sort -V \
  | tail -n 1 || true)"

if [[ -z "$LATEST_TAG" ]]; then
  echo "Warning: No stable vX.Y.Z git tags found locally; skipping tag comparison (docs reports v${DOCS_VER})."
  exit 0
fi

LATEST_VER="${LATEST_TAG#v}"

if [[ "$DOCS_VER" != "$LATEST_VER" ]]; then
  echo "Error: Website release stamp in docs/index.html is v${DOCS_VER}, but latest stable tag is ${LATEST_TAG}." >&2
  echo "Fix with: ./scripts/update-website-release.sh --from-release ${LATEST_TAG}" >&2
  exit 1
fi

echo "Website version stamp verified: docs/index.html (v${DOCS_VER}) matches latest stable tag (${LATEST_TAG})."
