#!/bin/bash
# Builds the iPhone app for TestFlight. Uses the Apple account signed in to Xcode.
#   Tools/release-ios.sh          build, sign, check and upload
#   Tools/release-ios.sh check    the same without uploading; saves release/Checkdown.ipa
set -euo pipefail
cd "$(dirname "$0")/.."
archive=build/Checkdown.xcarchive; log=build/release-ios.log
xcodegen generate --quiet
rm -rf "$archive" build/export-ios; mkdir -p build release
echo "Building…"
xcodebuild archive -project Checkdown.xcodeproj -scheme Checkdown -destination "generic/platform=iOS" -derivedDataPath build/DerivedData-ios \
  -archivePath "$archive" -allowProvisioningUpdates > "$log" 2>&1 || { grep -E "error:" "$log"; exit 1; }
echo "Signing for App Store Connect…"
xcodebuild -exportArchive -archivePath "$archive" -exportPath build/export-ios -exportOptionsPlist Tools/ExportiOS.plist -allowProvisioningUpdates >> "$log" 2>&1 || { tail -15 "$log"; exit 1; }
cp build/export-ios/Checkdown.ipa release/
[ "${1:-}" = check ] && { echo "Saved release/Checkdown.ipa"; exit 0; }
echo "Uploading…"
plutil -replace destination -string upload Tools/ExportiOS.plist -o build/ExportiOS-upload.plist
xcodebuild -exportArchive -archivePath "$archive" -exportPath build/upload-ios -exportOptionsPlist build/ExportiOS-upload.plist -allowProvisioningUpdates >> "$log" 2>&1 \
  || { grep -A2 "error:" "$log" | tail -3; echo "If the app record is missing, follow step 1 in Docs/TESTFLIGHT.md."; exit 1; }
echo "Uploaded. It appears in TestFlight after Apple finishes processing."
