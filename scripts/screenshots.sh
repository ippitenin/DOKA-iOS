#!/bin/bash
# Экраны для README: media/<экран>-<язык>.png. Снимаются в отдельном симуляторе
# на придуманных данных (App/Core/Demo.swift), настоящие записи сюда не попадают.
set -euo pipefail
cd "$(dirname "$0")/.."

NAME="DOKA Screenshots"
BUNDLE=com.pitenin.doka
APP=.build/Build/Products/Debug-iphonesimulator/DOKA.app
[ -d "$APP" ] || { echo "Сначала собери приложение: ./scripts/check.sh"; exit 1; }
CTL=scripts/dokactl/dokactl
xcrun -sdk iphonesimulator swiftc -target arm64-apple-ios26.0-simulator -o "$CTL" scripts/dokactl/main.swift

DEVICE=$(xcrun simctl create "$NAME" "iPhone 17")
trap 'xcrun simctl shutdown "$DEVICE" >/dev/null 2>&1; xcrun simctl delete "$DEVICE"' EXIT
xcrun simctl boot "$DEVICE"
xcrun simctl bootstatus "$DEVICE" >/dev/null
xcrun simctl status_bar "$DEVICE" override --time 9:41 --batteryState discharging --batteryLevel 100 \
  --wifiBars 3 --cellularMode active --cellularBars 4 --operatorName ""
xcrun simctl install "$DEVICE" "$APP"

mkdir -p media
for lang in ru en; do
  if [ "$lang" = ru ]; then region=ru_RU clock=true; else region=en_US clock=false; fi
  xcrun simctl spawn "$DEVICE" defaults write -g AppleICUForce24HourTime -bool "$clock"
  # Экран, раздел и нарисованное состояние диктовки.
  for screen in "home tab0 -" "dictation tab0 recording" "history tab1 -" "dashboard tab4 -"; do
    read -r title target state <<<"$screen"
    [ "$state" = - ] && state=
    SIMCTL_CHILD_DOKA_DEMO_DATA=many SIMCTL_CHILD_DOKA_DEMO_KEYBOARD=added SIMCTL_CHILD_DOKA_DEMO_STATE="$state" \
      xcrun simctl launch --terminate-running-process "$DEVICE" "$BUNDLE" \
      -AppleLanguages "($lang)" -AppleLocale "$region" -keepAlive NO >/dev/null
    sleep 3
    # Первый запуск долгий, и одиночная просьба до приложения не доходила.
    for _ in 1 2 3; do xcrun simctl spawn "$DEVICE" "$CTL" "$target" >/dev/null; sleep 1; done
    xcrun simctl io "$DEVICE" screenshot "media/$title-$lang.png" >/dev/null 2>&1
    sips -Z 1200 "media/$title-$lang.png" >/dev/null
  done
done
ls -la media
