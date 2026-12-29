#!/bin/bash
# Сборка, установка и запуск на подключённом iPhone одной командой.
# Подпись — команда компании; новое устройство Xcode сам регистрирует в профиле.
set -euo pipefail
cd "$(dirname "$0")/.."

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
xcodegen generate >/dev/null
xcodebuild -project DOKA.xcodeproj -scheme DOKA -destination "id=$DEVICE" \
  -derivedDataPath .build-device -allowProvisioningUpdates build 2>&1 \
  | grep -E "error:|warning:.*DOKA-iOS|BUILD" | sort -u

xcrun devicectl device install app --device "$DEVICE" \
  .build-device/Build/Products/Debug-iphoneos/DOKA.app
xcrun devicectl device process launch --device "$DEVICE" com.pitenin.doka
