#!/usr/bin/env bash
# Packs build/NotchPing.app into build/NotchPing-<version>.dmg (drag-to-Applications layout).
# Run scripts/bundle.sh first. Signs the DMG with the same identity as the app when one is available.
set -euo pipefail
cd "$(dirname "$0")/.."

APP="build/NotchPing.app"
[ -d "$APP" ] || { echo "missing $APP: run scripts/bundle.sh first" >&2; exit 1; }
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$APP/Contents/Info.plist")
DMG="build/NotchPing-${VERSION}.dmg"

STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"

rm -f "$DMG"
hdiutil create -quiet -volname "NotchPing ${VERSION}" -srcfolder "$STAGE" -fs HFS+ -format UDZO -imagekey zlib-level=9 "$DMG"

IDENTITY="${NOTCHPING_SIGN_IDENTITY:-}"
if [ -z "$IDENTITY" ] && security find-identity -p codesigning | grep -q "NotchPing Local"; then
    IDENTITY="NotchPing Local"
fi
if [ -n "$IDENTITY" ]; then
    codesign --force --sign "$IDENTITY" "$DMG"
fi

(cd build && shasum -a 256 "$(basename "$DMG")" | tee "$(basename "$DMG").sha256")
echo "Done: $DMG"
