#!/bin/bash
# Runs the core test suite and prints only failures and the summary. Extra arguments go to `swift test`.
cd "$(dirname "$0")/../Packages/CheckdownCore" || exit 1
mkdir -p ../../build
swift test --scratch-path "../../build/spm" "$@" > ../../build/test-core.log 2>&1
code=$?
sed $'s/\x1b\\[[0-9;]*m//g' ../../build/test-core.log | grep -E "error:|✘|warning: (unused|var|unre)|Test run with|recorded an issue|MEASURED" | grep -v "swift-frontend" | cut -c1-400 | sort -u | head -60
exit $code
