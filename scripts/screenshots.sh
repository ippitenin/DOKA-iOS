#!/bin/bash
# Картинки для README: media/*.webp на двух языках и в двух темах.
#
#   scripts/screenshots.sh                      снять и собрать всё, минут 15
#   DOKA_LANGS=ru DOKA_THEMES=dark scripts/…    только часть снимков
#   scripts/screenshots.sh --assemble           собрать заново из готовых снимков
#
# Снимается в отдельном симуляторе на придуманных данных (App/Core/Demo.swift),
# настоящие записи сюда не попадают. Клавиатура и диктовка в «Напоминаниях»
# настоящие, голос озвучивает Mac. Нужны webp и ffmpeg из Homebrew.
set -euo pipefail
cd "$(dirname "$0")/.."

NAME="DOKA Screenshots"
BUNDLE=com.pitenin.doka
DERIVED="$PWD/${DOKA_DERIVED:-.build}"
WORK="$DERIVED/showcase" RAW="$DERIVED/showcase/raw" PNG="$DERIVED/showcase/png"
CTL=scripts/dokactl/dokactl
RECORDER=
for tool in cwebp img2webp ffmpeg xcodegen; do
  command -v "$tool" >/dev/null || { echo "Нет $tool: brew install webp ffmpeg xcodegen"; exit 1; }
done

# Тест из DOKAUITests. Сразу после прошлого теста симулятор иногда не запускает
# DOKA («No such process»), поэтому пауза и вторая попытка.
ui_test() {
  local log="$WORK/${1//\//-}.log"
  for _ in 1 2; do
    sleep 3
    xcodebuild -project DOKA.xcodeproj -scheme DOKAUI -sdk iphonesimulator -destination "id=$DEVICE" \
      -derivedDataPath "$DERIVED" -only-testing:"DOKAUITests/$1" test-without-building >"$log" 2>&1 && return
  done
  grep -E "error: -" "$log" | sort -u | head
  exit 1
}

boot() {
  xcrun simctl boot "$DEVICE"
  xcrun simctl bootstatus "$DEVICE" >/dev/null
  xcrun simctl status_bar "$DEVICE" override --time 9:41 --batteryState discharging --batteryLevel 100 \
    --wifiBars 3 --cellularMode active --cellularBars 4 --operatorName ""
}

# Часовой пояс, в котором сейчас 9:41, вида GMT+0317.
zone() {
  python3 -c '
import time
now = time.gmtime(); shift = (9 * 60 + 41 - now.tm_hour * 60 - now.tm_min + 720) % 1440 - 720
print("GMT%s%02d%02d" % ("+" if shift >= 0 else "-", *divmod(abs(shift), 60)))'
}

# Экран приложения: имя, раздел для dokactl, нарисованное состояние.
screen() {
  local folder="$1" title="$2" target="$3" state="$4" standby=NO
  [ "$title" = home ] || [ "$title" = settings ] && standby=YES
  # Часы на снимке показывают 9:41, и для DOKA сейчас столько же. Иначе в
  # истории стояли бы диктовки из будущего.
  SIMCTL_CHILD_DOKA_DEMO_DATA=many SIMCTL_CHILD_DOKA_DEMO_KEYBOARD=added SIMCTL_CHILD_DOKA_DEMO_STATE="$state" \
    SIMCTL_CHILD_TZ="$(zone)" \
    xcrun simctl launch --terminate-running-process "$DEVICE" "$BUNDLE" -keepAlive "$standby" >/dev/null
  sleep 3
  # Первый запуск долгий, и одиночная просьба до приложения не доходила.
  for _ in 1 2 3; do xcrun simctl spawn "$DEVICE" "$CTL" "$target" >/dev/null; sleep 1; done
  xcrun simctl io "$DEVICE" screenshot "$folder/$title.png" >/dev/null 2>&1
}

shoot() {
  ./scripts/tinyasr.sh
  xcodegen generate >/dev/null
  mkdir -p "$WORK"
  xcrun -sdk iphonesimulator swiftc -target arm64-apple-ios26.0-simulator -o "$CTL" scripts/dokactl/main.swift
  xcrun simctl delete "$NAME" 2>/dev/null || true
  DEVICE=$(xcrun simctl create "$NAME" "iPhone 17")
  trap '[ -z "$RECORDER" ] || kill -INT "$RECORDER"; xcrun simctl shutdown "$DEVICE" >/dev/null 2>&1; xcrun simctl delete "$DEVICE"' EXIT
  xcodebuild -project DOKA.xcodeproj -scheme DOKAUI -destination "id=$DEVICE" \
    -derivedDataPath "$DERIVED" build-for-testing >"$WORK/build.log" 2>&1 \
    || { grep -E "error:" "$WORK/build.log" | sort -u | head; exit 1; }

  local lang region clock keyboard phrase speaker folder theme
  for lang in ${DOKA_LANGS:-ru en}; do
    if [ "$lang" = ru ]; then
      region=ru_RU clock=true keyboard="ru_RU@sw=Russian;hw=Automatic" speaker=Milena phrase="Отправить команде ссылку на Фигму в телеграме"
    else
      region=en_US clock=false keyboard="en_US@sw=QWERTY;hw=Automatic" speaker=Samantha phrase="Send the team the Figma link in Telegram"
    fi
    boot
    xcrun simctl install "$DEVICE" "$DERIVED/Build/Products/Debug-iphonesimulator/DOKA.app"
    xcrun simctl privacy "$DEVICE" grant microphone "$BUNDLE"
    # Язык всего телефона: «Напоминания» и клавиатура берут его, а не язык DOKA.
    xcrun simctl spawn "$DEVICE" defaults write -g AppleLanguages -array "$lang"
    xcrun simctl spawn "$DEVICE" defaults write -g AppleLocale "$region"
    xcrun simctl spawn "$DEVICE" defaults write -g AppleICUForce24HourTime -bool "$clock"
    xcrun simctl spawn "$DEVICE" defaults write -g AppleKeyboards -array "$keyboard"
    xcrun simctl shutdown "$DEVICE"
    boot
    say -v "$speaker" -o "$WORK/voice-$lang.wav" --data-format=LEI16@16000 "$phrase"
    export TEST_RUNNER_DOKA_LANG="$lang" TEST_RUNNER_DOKA_VOICE="$WORK/voice-$lang.wav"

    TEST_RUNNER_DOKA_SHOTS="$RAW/$lang-island" ui_test IslandWalk
    for theme in ${DOKA_THEMES:-light dark}; do
      xcrun simctl ui "$DEVICE" appearance "$theme"
      folder="$RAW/$lang-$theme"
      mkdir -p "$folder"
      # Иначе на первом экране стояло бы «назад в Напоминания».
      xcrun simctl terminate "$DEVICE" com.apple.reminders 2>/dev/null || true
      for item in "home tab0 -" "dictation tab0 recording" "history tab1 -" "files tab2 -" "transcript tab2 record" \
                  "dictionary tab3 -" "dashboard tab4 -" "settings settings -"; do
        read -r title target state <<<"$item"
        [ "$state" = - ] && state=
        screen "$folder" "$title" "$target" "$state"
      done
      export TEST_RUNNER_DOKA_SHOTS="$folder"
      ui_test KeyboardWalk/testIslandOverReminders
      record "$folder"
      echo "снято: $lang, $theme"
    done
    xcrun simctl shutdown "$DEVICE"
  done
}

# Диктовка в «Напоминаниях»: запись всего экрана, из неё кадры от отметки до отметки.
record() {
  local folder="$1" video="$1/dictation.mov" began start end
  xcrun simctl io "$DEVICE" recordVideo --codec h264 --force "$video" 2>"$WORK/record.log" & RECORDER=$!
  until grep -q "Recording started" "$WORK/record.log"; do sleep 0.05; done
  began=$(python3 -c 'import time; print(time.time())')
  ui_test KeyboardWalk/testDictationInReminders
  kill -INT "$RECORDER"; wait "$RECORDER" || true
  RECORDER=
  start=$(python3 -c "print(max(0, $(cat "$folder/start.time") - $began))")
  end=$(python3 -c "print($(cat "$folder/end.time") - $began)")
  rm -rf "$folder/frames"; mkdir -p "$folder/frames"
  ffmpeg -v error -ss "$start" -to "$end" -i "$video" -vf "fps=15,scale=560:-2" "$folder/frames/%04d.png"
}

assemble() {
  rm -rf "$PNG"; mkdir -p "$PNG" media
  swift scripts/make-showcase.swift "$RAW" "$PNG"
  local file folder
  for file in "$PNG"/*.png; do
    [ "$(basename "$file")" = social-preview.png ] && { cp "$file" media/; continue; }
    cwebp -quiet -q 92 -m 6 "$file" -o "media/$(basename "${file%.png}").webp"
  done
  for folder in "$PNG"/frames-*; do
    img2webp -loop 0 -lossy -q 80 -m 4 -d 67 "$folder"/*.png -o "media/keyboard-${folder##*/frames-}.webp" >/dev/null
  done
  du -sh media
}

[ "${1:-}" = "--assemble" ] || shoot
assemble
