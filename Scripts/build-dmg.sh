#!/bin/bash
# Build a signed Release app into build/<name>-<version>.dmg. Usage: build-dmg.sh [version]
set -euo pipefail

cd "$(dirname "$0")/.." || exit 1
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
IDENTITY="Tinycast Self-Signed"
DERIVED="build/DerivedData"

if ! security find-identity -p codesigning | grep -q "$IDENTITY"; then
    echo "✗ '$IDENTITY' code-signing identity not found — create it once (docs/signing.md)." >&2
    exit 1
fi

echo "▸ Building signed app (Release)…"
xcodebuild -project Tinycast.xcodeproj -scheme Tinycast -configuration Release \
    -derivedDataPath "$DERIVED" \
    CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="$IDENTITY" OTHER_CODE_SIGN_FLAGS="--timestamp=none" \
    ${1:+MARKETING_VERSION="$1"} \
    build

NAME="$(xcodebuild -project Tinycast.xcodeproj -target Tinycast -configuration Release \
    -showBuildSettings 2>/dev/null | awk -F' = ' '/^ *PRODUCT_NAME = / && !found {print $2; found = 1}')"
APP="$DERIVED/Build/Products/Release/${NAME}.app"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")"
DMG="build/${NAME}-${VERSION}.dmg"

echo "▸ Packaging ${DMG}"
Scripts/make-dmg.sh "$APP" "$DMG"

echo "✓ $DMG"