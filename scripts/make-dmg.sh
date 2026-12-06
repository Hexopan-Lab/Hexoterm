#!/usr/bin/env bash
# Packs dist/Hexoterm.app into dist/Hexoterm-<version>-<label>.dmg with an Applications shortcut.
# Usage: scripts/make-dmg.sh [label]   (label defaults to this Mac's CPU type, e.g. arm64)
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${VERSION:-2.0.0}"
LABEL="${1:-$(uname -m)}"
OUTPUT_DIR="${OUTPUT_DIR:-dist}"
APP="$OUTPUT_DIR/Hexoterm.app"
DMG="$OUTPUT_DIR/Hexoterm-$VERSION-$LABEL.dmg"

[[ -d "$APP" ]] || { echo "Build the app first: scripts/build-app.sh" >&2; exit 1; }

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
cp -R "$APP" "$STAGE/Hexoterm.app"
ln -s /Applications "$STAGE/Applications"

rm -f "$DMG"
hdiutil create -volname "Hexoterm" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
echo "Built $DMG"
