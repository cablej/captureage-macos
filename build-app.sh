#!/usr/bin/env bash
# Builds "dist/CaptureAge for Mac.app" and a zip of it. Run on macOS.
set -euo pipefail
cd "$(dirname "$0")"
NAME="CaptureAge for Mac"
APP="dist/$NAME.app"
PLIST="$APP/Contents/Info.plist"
VERSION="${VERSION:-1.0.0}"

rm -rf dist && mkdir -p dist
osacompile -o "$APP" app/main.applescript
cp captureage-macos.sh "$APP/Contents/Resources/captureage-macos.sh"
chmod +x "$APP/Contents/Resources/captureage-macos.sh"
cp README.md "$APP/Contents/Resources/README.md"
[ -f app/icon.icns ] && cp app/icon.icns "$APP/Contents/Resources/applet.icns"

pb() { /usr/libexec/PlistBuddy -c "$1" "$PLIST"; }
pb "Set :CFBundleIdentifier io.github.captureage-macos" 2>/dev/null || pb "Add :CFBundleIdentifier string io.github.captureage-macos"
pb "Add :CFBundleShortVersionString string $VERSION" 2>/dev/null || pb "Set :CFBundleShortVersionString $VERSION"
pb "Add :CFBundleURLTypes array"
pb "Add :CFBundleURLTypes:0 dict"
pb "Add :CFBundleURLTypes:0:CFBundleURLName string AoE2 DE game link"
pb "Add :CFBundleURLTypes:0:CFBundleURLSchemes array"
pb "Add :CFBundleURLTypes:0:CFBundleURLSchemes:0 string aoe2de"

codesign --force --deep --sign - "$APP"
(cd dist && ditto -c -k --keepParent "$NAME.app" "CaptureAge-for-Mac.zip")
echo "Built $APP and dist/CaptureAge-for-Mac.zip"
