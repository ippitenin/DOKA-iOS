#!/bin/bash
# Экраны для README: media/<экран>-<язык>.png. Снимаются в отдельном симуляторе
# с придуманными диктовками, настоящие записи сюда не попадают.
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
xcrun simctl privacy "$DEVICE" grant microphone "$BUNDLE"
DATA="$(xcrun simctl get_app_container "$DEVICE" "$BUNDLE" data)/Library/Application Support/DOKA"

mkdir -p "$DATA" media
for lang in ru en; do
  # Первая фраза идёт на экран диктовки, все вместе — в историю.
  phrase=$(python3 - "$lang" "$DATA/history.json" <<'PY'
import json, sys, time, uuid
phrases = {
    "ru": ["Мне нравится эта идея, let's do it tomorrow.",
           "Привет! Макеты готовы, ссылка на Figma в Telegram.",
           "Перенеси встречу на четверг и предупреди команду.",
           "Купить молоко, хлеб и немного яблок.",
           "Проверь, пожалуйста, pull request до обеда."],
    "en": ["I like this idea, let's do it tomorrow.",
           "Hi! The mockups are ready, the Figma link is in Telegram.",
           "Move the meeting to Thursday and let the team know.",
           "Buy milk, bread and some apples.",
           "Please review the pull request before lunch."],
}[sys.argv[1]]
now = time.time() - 978307200          # точка отсчёта Date в Swift
records = [{"id": str(uuid.uuid4()).upper(), "text": text, "date": now - 420 - i * 2700,
            "duration": 4.0 + i, "language": "auto", "speechDuration": 3.2 + i,
            "model": "tinyasr-en-ru-uk", "provider": "tinyasr"} for i, text in enumerate(phrases)]
json.dump(records, open(sys.argv[2], "w"), ensure_ascii=False)
print(phrases[0])
PY
)
  xcrun simctl terminate "$DEVICE" "$BUNDLE" 2>/dev/null || true
  if [ "$lang" = ru ]; then region=ru_RU clock=true; else region=en_US clock=false; fi
  xcrun simctl spawn "$DEVICE" defaults write -g AppleICUForce24HourTime -bool "$clock"
  SIMCTL_CHILD_DOKA_DEMO_TEXT="$phrase" xcrun simctl launch "$DEVICE" "$BUNDLE" \
    -AppleLanguages "($lang)" -AppleLocale "$region" -keepAlive YES -setupCardHidden YES >/dev/null
  sleep 5
  for screen in "tab0 dictation" "tab1 history" "settings settings"; do
    read -r target title <<<"$screen"
    xcrun simctl spawn "$DEVICE" "$CTL" "$target" >/dev/null
    sleep 1.5
    xcrun simctl io "$DEVICE" screenshot "media/$title-$lang.png" >/dev/null 2>&1
    sips -Z 1200 "media/$title-$lang.png" >/dev/null
  done
done
ls -la media
