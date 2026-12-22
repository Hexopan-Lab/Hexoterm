#!/usr/bin/env bash
# Builds dist/Hexoterm.app (release, ad-hoc signed unless SIGN_IDENTITY is set).
# ARCHS picks the CPU types, e.g. ARCHS="arm64", ARCHS="x86_64" or ARCHS="arm64 x86_64" for a universal app.
# Without it the app is built for this Mac.
set -euo pipefail
cd "$(dirname "$0")/.."

CONFIGURATION="${CONFIGURATION:-release}"
VERSION="${VERSION:-2.1.0}"
BUILD_NUMBER="${BUILD_NUMBER:-$(git rev-list --count HEAD 2>/dev/null || echo 1)}"
SIGN_IDENTITY="${SIGN_IDENTITY:--}"
OUTPUT_DIR="${OUTPUT_DIR:-dist}"
APP="$OUTPUT_DIR/Hexoterm.app"

# One build per CPU type (a plain cross-compile each), joined with lipo when there is more than one.
# Every build lands in the same folder, so each result is copied aside before the next one starts.
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
binaries=()
for arch in ${ARCHS:-$(uname -m)}; do
  swift build -c "$CONFIGURATION" --triple "$arch-apple-macosx14.0" --product Hexoterm
  cp "$(swift build -c "$CONFIGURATION" --triple "$arch-apple-macosx14.0" --show-bin-path)/Hexoterm" "$WORK/Hexoterm-$arch"
  binaries+=("$WORK/Hexoterm-$arch")
done

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
if [[ ${#binaries[@]} -eq 1 ]]; then
  cp "${binaries[0]}" "$APP/Contents/MacOS/Hexoterm"
else
  lipo -create "${binaries[@]}" -output "$APP/Contents/MacOS/Hexoterm"
fi
sed -e "s/__VERSION__/$VERSION/" -e "s/__BUILD__/$BUILD_NUMBER/" Resources/Bundle/Info.plist > "$APP/Contents/Info.plist"
cp -R Resources/Fonts "$APP/Contents/Resources/Fonts"
cp Assets/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp -R Assets/Icons "$APP/Contents/Resources/Icons"
cp LICENSE THIRD_PARTY_NOTICES.md "$APP/Contents/Resources/"

if [[ "$SIGN_IDENTITY" == "-" ]]; then
  codesign --force --sign - --timestamp=none "$APP"
else
  codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" --entitlements Resources/Bundle/Hexoterm.entitlements "$APP"
fi
codesign --verify --strict "$APP"
echo "Built $APP"
