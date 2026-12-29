#!/bin/bash
# Сборка, установка и запуск в симуляторе одной командой.
set -euo pipefail
cd "$(dirname "$0")/.."

SIM="${DOKA_SIM:-iPhone 17}"

./scripts/tinyasr.sh
xcodegen generate >/dev/null
xcodebuild -project DOKA.xcodeproj -scheme DOKA -sdk iphonesimulator \
  -destination "platform=iOS Simulator,name=$SIM" -derivedDataPath .build \
  "${1:-build}" 2>&1 | grep -E "error:|warning:.*DOKA-iOS|BUILD|TEST" | sort -u

[ "${1:-build}" = "test" ] && exit 0

xcrun simctl terminate booted com.pitenin.doka 2>/dev/null || true
xcrun simctl install booted .build/Build/Products/Debug-iphonesimulator/DOKA.app
xcrun simctl launch booted com.pitenin.doka
