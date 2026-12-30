#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app=".build/InkbarSmoke.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
xcrun swiftc -swift-version 6 -warnings-as-errors -Osize -target "$(uname -m)-apple-macosx26.0" \
    Sources/{AppDelegate,Artwork,Backdrop,Controls,Panel,Settings}.swift Tools/SmokeTest.swift \
    -o "$app/Contents/MacOS/InkbarSmoke"
sed -e 's/$(EXECUTABLE_NAME)/InkbarSmoke/' -e 's/$(PRODUCT_NAME)/InkbarSmoke/' \
    -e 's/$(PRODUCT_BUNDLE_IDENTIFIER)/io.github.jvdmce.inkbar.smoketest/' \
    -e 's/$(MARKETING_VERSION)/1.2.1/' -e 's/$(CURRENT_PROJECT_VERSION)/4/' \
    -e 's/$(MACOSX_DEPLOYMENT_TARGET)/26.0/' Resources/Info.plist > "$app/Contents/Info.plist"
/usr/bin/plutil -replace CFBundleDisplayName -string InkbarSmoke "$app/Contents/Info.plist"
cp Resources/Dusk@2x.png Resources/Inkbar.icns Resources/PrivacyInfo.xcprivacy LICENSE PRIVACY.md "$app/Contents/Resources/"
codesign --force --sign - --timestamp=none --options runtime --entitlements Resources/Inkbar.entitlements "$app"
"$app/Contents/MacOS/InkbarSmoke"
