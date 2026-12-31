#!/bin/bash
# Plays a long session in a simulator and records the app's memory once a minute in Docs/evidence/endurance-simulator.txt
# Usage: Tools/endurance.sh <hands>
cd "$(dirname "$0")/.." || exit 1
mkdir -p build
out=Docs/evidence/endurance-simulator.txt
echo "Endurance run in a simulator (iPhone 17 Pro), $1 hands, started $(date -u +%FT%TZ)" > "$out"
TEST_RUNNER_ENDURANCE_HANDS="$1" Tools/test-ios.sh Endurance "platform=iOS Simulator,name=iPhone 17 Pro" -only-testing:CheckdownUITests/CheckdownUITests/testEndurance > build/endurance-result.txt &
test_pid=$!
while kill -0 $test_pid 2>/dev/null; do
  sleep 60
  pgrep -f "Checkdown.app/Checkdown -uitest" | head -1 | while read -r pid; do
    echo "$(date -u +%TZ) app memory $(( $(ps -o rss= -p "$pid") / 1024 )) MB" >> "$out"
  done
done
wait $test_pid; code=$?
cat build/endurance-result.txt >> "$out"
exit $code
