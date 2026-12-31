#!/bin/bash
# Runs the iPhone UI tests. Usage: Tools/test-ios.sh <name> "<xcodebuild destination>" [extra xcodebuild arguments]
# Example: Tools/test-ios.sh Simulator "platform=iOS Simulator,name=iPhone 17 Pro"
cd "$(dirname "$0")/.." || exit 1
mkdir -p build
case "$2" in *id=0*) # A real device
  [ "${PHONE_IS_FREE:-}" = 1 ] || { echo "This takes over a real iPhone for about 5 minutes. Ask its owner first, then run again with PHONE_IS_FREE=1."; exit 2; };;
esac
name="$1"; destination="$2"; shift 2
rm -rf "build/$name.xcresult"
export TEST_RUNNER_RUN_ID="$(date +%s)"
# No diagnostics: on a real iPhone they can hold personal settings.
xcodebuild test -project Checkdown.xcodeproj -scheme Checkdown -destination "$destination" -derivedDataPath build/DerivedData-ios \
  -resultBundlePath "build/$name.xcresult" -allowProvisioningUpdates -collect-test-diagnostics never "$@" > "build/$name.log" 2>&1
code=$?
grep -E "error:|Test Case .*(passed|failed|skipped)|MEASURED|TEST (SUCCEEDED|FAILED)|BUILD FAILED" "build/$name.log" | grep -v "appintents" | cut -c1-330 | sort -u
exit $code
