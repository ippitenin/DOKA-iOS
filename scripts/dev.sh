#!/bin/bash
# Сборка, установка и запуск в симуляторе одной командой.
set -euo pipefail
cd "$(dirname "$0")/.."

[ "${1:-build}" = "test" ] && exec ./scripts/check.sh

SIM="${DOKA_SIM:-iPhone 17}"

./scripts/tinyasr.sh
xcodegen generate >/dev/null
xcodebuild -project DOKA.xcodeproj -scheme DOKA -sdk iphonesimulator \
  -destination "platform=iOS Simulator,name=$SIM" -derivedDataPath .build \
  build 2>&1 | grep -E "error:|$PWD/.*warning:|BUILD" | grep -v 'builtin-' | sort -u

xcrun simctl terminate booted com.pitenin.doka 2>/dev/null || true
xcrun simctl install booted .build/Build/Products/Debug-iphonesimulator/DOKA.app
xcrun simctl launch booted com.pitenin.doka
