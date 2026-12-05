#!/bin/bash
# Builds a notarized, universal (Intel + Apple silicon) DMG of the Mac app in dist/.
# Needs Xcode signed in to the team's Apple account (Xcode → Settings → Accounts).
set -euo pipefail
cd "$(dirname "$0")/.."

ARCHIVE=build/TextWrappedMac.xcarchive
rm -rf "$ARCHIVE" build/export-devid build/notarized build/dmg-stage
xcodegen generate >/dev/null
xcodebuild archive -project TextWrapped.xcodeproj -scheme TextWrappedMac -configuration Release \
  -destination 'generic/platform=macOS' -archivePath "$ARCHIVE" -allowProvisioningUpdates \
  ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO -quiet

cat > build/ExportDeveloperID.plist <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>developer-id</string>
  <key>signingStyle</key><string>automatic</string>
  <key>destination</key><string>upload</string>
</dict></plist>
PLIST
# Signs with Developer ID and uploads to Apple's notary service.
xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportOptionsPlist build/ExportDeveloperID.plist \
  -exportPath build/export-devid -allowProvisioningUpdates -quiet

echo "Waiting for notarization…"
until xcodebuild -exportNotarizedApp -archivePath "$ARCHIVE" -exportPath build/notarized >/dev/null 2>&1; do sleep 30; done
APP="build/notarized/Text Wrapped.app"
spctl -a -t exec -vv "$APP"

mkdir -p build/dmg-stage dist
ditto "$APP" "build/dmg-stage/Text Wrapped.app"
ln -s /Applications build/dmg-stage/Applications
VERSION=$(plutil -extract CFBundleShortVersionString raw "$APP/Contents/Info.plist")
DMG="dist/Text-Wrapped-$VERSION-universal.dmg"
rm -f "$DMG"
hdiutil create -volname "Text Wrapped" -srcfolder build/dmg-stage -fs HFS+ -format UDZO -imagekey zlib-level=9 -ov "$DMG" >/dev/null
echo "Built $DMG"
