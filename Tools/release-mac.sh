#!/bin/bash
# Builds, notarizes and packages Checkdown for Mac. Uses the Apple account signed in to Xcode.
# Result: release/Checkdown-for-Mac-<version>.zip
set -euo pipefail
cd "$(dirname "$0")/.."
archive=build/CheckdownMac.xcarchive; out=build/export-mac; log=build/release-mac.log
xcodegen generate --quiet
rm -rf "$archive" "$out"; mkdir -p build release
echo "Building…"
xcodebuild archive -project Checkdown.xcodeproj -scheme CheckdownMac -destination "generic/platform=macOS" -derivedDataPath build/DerivedData-mac \
  -archivePath "$archive" -allowProvisioningUpdates > "$log" 2>&1 || { grep -E "error:" "$log"; exit 1; }
echo "Sending to Apple for notarization…"
xcodebuild -exportArchive -archivePath "$archive" -exportPath "$out" -exportOptionsPlist Tools/ExportMac.plist -allowProvisioningUpdates >> "$log" 2>&1 || { tail -15 "$log"; exit 1; }
echo "Waiting for Apple…"
for attempt in $(seq 1 60); do
  if xcodebuild -exportNotarizedApp -archivePath "$archive" -exportPath "$out" >> "$log" 2>&1; then break; fi
  [ "$attempt" = 60 ] && { tail -15 "$log"; exit 1; }
  sleep 20
done
app="$out/Checkdown for Mac.app"
xcrun stapler validate "$app"
version=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$app/Contents/Info.plist")
# A ZIP, not a disk image: macOS would check a disk image separately and it cannot be notarized with only an Xcode account.
package="release/Checkdown-for-Mac-$version.zip"; rm -f "$package"
ditto -c -k --keepParent "$app" "$package"
spctl -a -vv -t exec "$app"
shasum -a 256 "$package"
