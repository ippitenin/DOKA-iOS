#!/bin/bash
# Нажатия и проверка доступности сразу на нескольких iPhone: ничего не прыгает,
# текст не обрезан, цели для пальца не мелкие. Там же сквозные тесты: диктовка
# голосом, который озвучил Mac, от нажатия до текста в буфере обмена.
#
#   scripts/ui-check.sh                                 все экраны
#   scripts/ui-check.sh HomeLayoutTests                 один набор
#   DOKA_UI_SIMS="udid1 udid2" scripts/ui-check.sh      на своих симуляторах
set -euo pipefail
cd "$(dirname "$0")/.."

DERIVED="${DOKA_DERIVED:-.build}"
ONLY=(); for name in "$@"; do ONLY+=("-only-testing:DOKAUITests/$name"); done
SIMS="${DOKA_UI_SIMS:-$(xcrun simctl list devices available -j | python3 -c '
import json, sys
names = ["iPhone 17", "iPhone 17e", "iPhone 17 Pro Max"]
found = {}
for devices in json.load(sys.stdin)["devices"].values():
    for d in devices: found[d["name"]] = d["udid"]
print(" ".join(found[n] for n in names if n in found))')}"

xcodegen generate >/dev/null
FIRST=${SIMS%% *}
xcodebuild -project DOKA.xcodeproj -scheme DOKAUI -sdk iphonesimulator -destination "id=$FIRST" \
  -derivedDataPath "$DERIVED" build-for-testing > "$DERIVED/ui-build.log" 2>&1 \
  || { grep -E "error:" "$DERIVED/ui-build.log" | sort -u | head -20; exit 1; }

# Голос вместо микрофона для EndToEndTests. Без русского голоса на Mac они
# пропускаются, остальные идут как обычно.
case "$DERIVED" in /*) VOICE="$DERIVED/voice.wav" ;; *) VOICE="$PWD/$DERIVED/voice.wav" ;; esac
SPEAKER=$(say -v '?' | awk '/ru_RU/ && !name {name = $1} END {print name}')
if [ -n "$SPEAKER" ]; then
  say -v "$SPEAKER" -o "$VOICE" --data-format=LEI16@16000 "Отправь мне ссылку на макеты в телеграме"
  export TEST_RUNNER_DOKA_VOICE="$VOICE"
else
  echo "Русского голоса нет, сквозные тесты пропущены: Системные настройки → Универсальный доступ → Устная речь"
fi

status=0; pids=()
for sim in $SIMS; do
  ( rm -rf "$DERIVED/ui-$sim.xcresult"
    xcodebuild -project DOKA.xcodeproj -scheme DOKAUI -sdk iphonesimulator -destination "id=$sim" \
      -derivedDataPath "$DERIVED" -resultBundlePath "$DERIVED/ui-$sim.xcresult" ${ONLY[@]+"${ONLY[@]}"} \
      test-without-building > "$DERIVED/ui-$sim.log" 2>&1 ) & pids+=($!)
done
for pid in "${pids[@]}"; do wait "$pid" || status=1; done
for sim in $SIMS; do
  xcrun xcresulttool get test-results summary --path "$DERIVED/ui-$sim.xcresult" | python3 -c '
import json, sys
s = json.load(sys.stdin)
device = s["devicesAndConfigurations"][0]["device"]["deviceName"]
print(device + ": прошло %(passedTests)d из %(totalTestCount)d" % s)
for f in s.get("testFailures", []): print("  ✗", f["testName"], f["failureText"][:400])'
done
exit $status
