#!/bin/bash
# Builds the app and runs the tests in parallel.
set -euo pipefail
cd "$(dirname "$0")"
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
T=$(mktemp -d "${TMPDIR:-/tmp}/liuli.XXXXXX"); trap 'rm -rf "$T"' EXIT
export CLANG_MODULE_CACHE_PATH="$T/cache"
SW=(xcrun --sdk macosx swiftc -swift-version 5 -target arm64-apple-macos26.0 -module-cache-path "$T/cache" ${SWIFT_EXTRA:-})
"${SW[@]}" Sources/Core.swift Tests/main.swift -o "$T/tests" & A=$!
"${SW[@]}" -O -parse-as-library Sources/*.swift -o "$T/ttAuth" & B=$!
R=0; wait $A || R=1; wait $B || R=1; [ $R = 0 ] || exit 1
"$T/tests"
APP="$T/tt Auth.app"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$T/ttAuth" "$APP/Contents/MacOS/"; cp Info.plist "$APP/Contents/"; cp Icon/AppIcon.icns "$APP/Contents/Resources/"
codesign --force --sign - --options runtime --entitlements Liuli.entitlements "$APP"
codesign --verify --strict "$APP"
rm -rf "tt Auth.app"; ditto "$APP" "tt Auth.app"
echo "完成：$PWD/tt Auth.app"
