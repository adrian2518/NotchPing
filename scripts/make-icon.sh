#!/usr/bin/env bash
# Renders the icon (SwiftUI, Sources/NotchPing/Lab/DesignSheet.swift) at every size and builds Resources/AppIcon.icns.
# Uses a debug build: the icon generator is a development tool that release builds do not include.
set -euo pipefail
cd "$(dirname "$0")/.."
swift build --product NotchPing
mkdir -p Resources build/icon
rm -rf build/icon/AppIcon.iconset
.build/debug/NotchPing --make-icon "$PWD/build/icon"
iconutil -c icns build/icon/AppIcon.iconset -o Resources/AppIcon.icns
echo "Done: Resources/AppIcon.icns"
