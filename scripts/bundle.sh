#!/usr/bin/env bash
# Builds in release mode and assembles build/NotchPing.app and build/notch.
#
#   NOTCHPING_SIGN_IDENTITY   code signing identity (default: "NotchPing Local" if present, else ad-hoc)
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${NOTCHPING_VERSION:-0.1.1}"
BUILD="${NOTCHPING_BUILD:-1}"
# local builds are "dev" builds with their own identity, so they never clash with an installed release (ADR 0009)
BUNDLE_ID="${NOTCHPING_BUNDLE_ID:-io.github.adrian2518.notchping.dev}"
case "$BUNDLE_ID" in *.dev) DISPLAY_NAME="NotchPing Dev" ;; *) DISPLAY_NAME="NotchPing" ;; esac

swift build -c release --product NotchPing
swift build -c release --product notch

APP="build/NotchPing.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/NotchPing "$APP/Contents/MacOS/NotchPing"
cp .build/release/notch "build/notch"

# app icon (regenerate with scripts/make-icon.sh)
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

# localizations: Localizable.xcstrings → <lang>.lproj/Localizable.strings
xcrun xcstringstool compile Resources/Localizable.xcstrings --output-directory "$APP/Contents/Resources" >/dev/null

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>NotchPing</string>
    <key>CFBundleDisplayName</key><string>${DISPLAY_NAME}</string>
    <key>CFBundleIdentifier</key><string>${BUNDLE_ID}</string>
    <key>CFBundleExecutable</key><string>NotchPing</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>${VERSION}</string>
    <key>CFBundleVersion</key><string>${BUILD}</string>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>CFBundleLocalizations</key><array><string>en</string><string>es</string></array>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSUIElement</key><true/>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSHumanReadableCopyright</key><string>MIT License</string>
</dict>
</plist>
PLIST

# A stable signing identity keeps macOS permissions (Full Disk Access, Accessibility) across rebuilds;
# with ad-hoc signing they must be granted again after every build. See CONTRIBUTING.md.
IDENTITY="${NOTCHPING_SIGN_IDENTITY:-}"
if [ -z "$IDENTITY" ] && security find-identity -p codesigning | grep -q "NotchPing Local"; then
    IDENTITY="NotchPing Local"
fi
if [ -n "$IDENTITY" ]; then
    codesign --force --sign "$IDENTITY" "$APP" >/dev/null
    echo "signed with: $IDENTITY"
else
    codesign --force --sign - "$APP" >/dev/null
    echo "signed ad-hoc (no stable identity: permissions reset on every build)"
fi

echo "Done:"
echo "  app: $APP      (open $APP)"
echo "  cli: build/notch   (cp build/notch /usr/local/bin/)"
