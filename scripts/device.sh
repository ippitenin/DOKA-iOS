#!/bin/bash
# Сборка, установка и запуск на подключённом iPhone одной командой.
#
#   scripts/device.sh         подпись командой компании. Телефон должен быть в её
#                             списке устройств, добавляет его владелец аккаунта
#   scripts/device.sh trial   пробная DOKA рядом с основной, подпись своей
#                             командой из Signing.local. У бесплатной команды
#                             подпись живёт 7 дней, потом ставим заново
set -euo pipefail
cd "$(dirname "$0")/.."

SPEC=project.yml PROJECT=DOKA BUNDLE=com.pitenin.doka DERIVED=.build-device SIGNING=()
if [ "${1:-}" = "trial" ]; then
  [ -f Signing.local ] || { echo "Нет файла Signing.local: скопируй Signing.local.example и впиши свою команду"; exit 1; }
  set -a; . ./Signing.local; set +a
  SPEC=project.trial.yml PROJECT=DOKA-trial BUNDLE="$DOKA_TRIAL_ID" DERIVED=.build-trial
  SIGNING=(-allowProvisioningDeviceRegistration)
fi

# Первый спаренный физический iPhone, либо явно заданный UDID.
DEVICE="${DOKA_DEVICE:-$(xcrun devicectl list devices --json-output /dev/stdout 2>/dev/null \
  | python3 -c '
import json, sys
text = sys.stdin.read()
devices = json.loads(text[text.index("{"):])["result"]["devices"]
for d in devices:
    hw = d["hardwareProperties"]
    if hw.get("reality") == "physical" and hw.get("platform") == "iOS" \
       and d["connectionProperties"].get("pairingState") == "paired":
        print(hw["udid"]); break
')}"
[ -n "$DEVICE" ] || { echo "iPhone не найден: подключи по кабелю и нажми «Доверять»"; exit 1; }

./scripts/tinyasr.sh
xcodegen generate --spec "$SPEC" >/dev/null
xcodebuild -project "$PROJECT.xcodeproj" -scheme DOKA -destination "id=$DEVICE" \
  -derivedDataPath "$DERIVED" -allowProvisioningUpdates ${SIGNING[@]+"${SIGNING[@]}"} build 2>&1 \
  | grep -E "error:|$PWD/.*warning:|BUILD" | grep -v 'builtin-' | sort -u

xcrun devicectl device install app --device "$DEVICE" \
  "$DERIVED/Build/Products/Debug-iphoneos/DOKA.app"
xcrun devicectl device process launch --device "$DEVICE" "$BUNDLE"
