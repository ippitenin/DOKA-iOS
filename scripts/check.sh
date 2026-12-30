#!/bin/bash
# Проверки перед pull request, те же выполняет GitHub: сборка без
# предупреждений в своём коде, все тесты, синтаксис строк и plist.
#
#   scripts/check.sh           на готовой сборке: быстро, но предупреждения
#                              видны только в пересобранных файлах
#   scripts/check.sh --clean   с нуля, как на GitHub
#   scripts/check.sh --release только выпускная сборка: в ней нет отладочного
#                              кода, и забытый `#if DEBUG` виден лишь здесь
#   DOKA_SIM=<udid> scripts/check.sh   на своём симуляторе. По имени Xcode
#                              берёт только тот, где iOS самая новая
set -euo pipefail
cd "$(dirname "$0")/.."

SIM="${DOKA_SIM:-iPhone 17}"
DERIVED="${DOKA_DERIVED:-.build}"
LOG="$DERIVED/check.log"
RESULT="$DERIVED/check.xcresult"
[ "${1:-}" = "--clean" ] && rm -rf "$DERIVED/Build"
mkdir -p "$DERIVED"
rm -rf "$RESULT"
DESTINATION="platform=iOS Simulator,name=$SIM"
[[ "$SIM" =~ ^[0-9A-F-]{36}$ ]] && DESTINATION="id=$SIM"

run() {
  xcodebuild -project DOKA.xcodeproj -scheme DOKA -sdk iphonesimulator \
    -destination "$DESTINATION" -derivedDataPath "$DERIVED" "$@"
}
fail() {
  grep -E "error:" "$LOG" | grep -v 'builtin-' | sort -u | head -40
  echo "Сборка не прошла, полный журнал: $LOG"
  exit 1
}

if [ "${1:-}" = "--release" ]; then
  ./scripts/tinyasr.sh
  xcodegen generate >/dev/null
  run -configuration Release ONLY_ACTIVE_ARCH=YES build > "$LOG" 2>&1 || fail
  echo "Выпускная сборка прошла"
  exit 0
fi

echo "1. Строки, plist и Быстрые команды"
plutil -lint -s App/Resources/*.lproj/*.strings {Keyboard,Widgets}/Resources/*.lproj/Localizable.strings \
  App/Info.plist Keyboard/Info.plist Widgets/Info.plist Shared/AppGroup.entitlements
./scripts/check-localization.py
./scripts/check-shortcut.py

echo "2. Сборка"
./scripts/tinyasr.sh
xcodegen generate >/dev/null
# На свежем сервере служба симуляторов просыпается не сразу, и сборка падает со
# словами «нет такого устройства».
for _ in $(seq 30); do
  xcrun simctl list devices available | grep -qE "$SIM(\)| \()" && break
  sleep 2
done
run build-for-testing > "$LOG" 2>&1 || fail

# Только свой код: на чужие пакеты предупреждения не наши.
if grep "warning:" "$LOG" | grep -E "$PWD/(App|Keyboard|Live|Shared|Tests|Widgets)/" | sort -u | grep .; then
  echo "Предупреждения в своём коде, их быть не должно"
  exit 1
fi

echo "3. Тесты"
status=0
# Зависший тест падает через минуту и не держит остальные.
run test-without-building -resultBundlePath "$RESULT" \
  -test-timeouts-enabled YES -maximum-test-execution-time-allowance 60 > "$LOG" 2>&1 || status=$?
xcrun xcresulttool get test-results summary --path "$RESULT" | python3 -c '
import json, sys
s = json.load(sys.stdin)
print("всего %(totalTestCount)d, прошло %(passedTests)d, упало %(failedTests)d, пропущено %(skippedTests)d" % s)
for f in s.get("testFailures", []):
    print("  ✗", f["testName"], "—", f["failureText"][:300])
'
exit $status
