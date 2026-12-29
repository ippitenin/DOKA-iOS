#!/bin/bash
# Быстрая команда «Диктовка DOKA»: «Диктовать», и если текст есть, скопировать
# его. Из фона iOS не даёт приложению писать в буфер обмена, а ей даёт.
#
#   scripts/make-shortcut.sh         для основной сборки, файлы лежат в git
#   scripts/make-shortcut.sh trial   для пробной, идентификатор из Signing.local
#
# Внутри записан идентификатор приложения, поэтому у каждой сборки файл свой.
# Подписывает Apple: нужны сеть и вход в iCloud на этом Mac. Имени и почты в
# подписи нет.
set -euo pipefail
cd "$(dirname "$0")/.."

BUNDLE=com.pitenin.doka TEAM=$(sed -n 's/^ *DEVELOPMENT_TEAM: *//p' project.yml | head -1)
if [ "${1:-}" = "trial" ]; then
  set -a; . ./Signing.local; set +a
  BUNDLE=$DOKA_TRIAL_ID TEAM=$DOKA_TRIAL_TEAM
fi

OUT="Shortcuts/$BUNDLE"
mkdir -p "$OUT"
RAW=$(mktemp -d)
trap 'rm -rf "$RAW"' EXIT

make() { # имя команды, имя действия
  python3 - "$RAW/$1.shortcut" "$BUNDLE" "$TEAM" "$2" <<'PY'
import plistlib, sys, uuid
path, bundle, team, action = sys.argv[1:]
new = lambda: str(uuid.uuid4()).upper()
dictate, condition = new(), new()
text = {"Value": {"OutputUUID": dictate, "OutputName": action, "Type": "ActionOutput"},
        "WFSerializationType": "WFTextTokenAttachment"}
def step(name, **parameters): return {"WFWorkflowActionIdentifier": name, "WFWorkflowActionParameters": parameters}
steps = [
    # Без OpenWhenRun=False каждое нажатие выводило бы DOKA на экран.
    step(f"{bundle}.DictateIntent", UUID=dictate, OpenWhenRun=False, AppIntentDescriptor={
        "TeamIdentifier": team, "BundleIdentifier": bundle, "Name": "DOKA", "AppIntentIdentifier": "DictateIntent"}),
    # Первое нажатие текста не отдаёт, и копировать нечего. 100: «есть значение».
    step("is.workflow.actions.conditional", GroupingIdentifier=condition, WFControlFlowMode=0, WFCondition=100,
         WFInput={"Type": "Variable", "Variable": text}),
    step("is.workflow.actions.setclipboard", WFInput=text),
    step("is.workflow.actions.conditional", GroupingIdentifier=condition, WFControlFlowMode=2, UUID=new()),
]
with open(path, "wb") as file:
    plistlib.dump({"WFWorkflowActions": steps, "WFWorkflowMinimumClientVersion": 900,
                   "WFWorkflowMinimumClientVersionString": "900", "WFWorkflowClientVersion": "3514.0.4.200",
                   "WFWorkflowIcon": {"WFWorkflowIconStartColor": 4251333119, "WFWorkflowIconGlyphNumber": 59749},
                   "WFWorkflowImportQuestions": [], "WFWorkflowInputContentItemClasses": [],
                   "WFWorkflowOutputContentItemClasses": [], "WFWorkflowTypes": []}, file, fmt=plistlib.FMT_BINARY)
PY
  shortcuts sign --mode anyone --input "$RAW/$1.shortcut" --output "$OUT/$1.shortcut"
}
# ЛОВУШКА: только по одной. Подписи, запущенные разом, портят файлы друг друга,
# и на iPhone команда не открывается.
make "Диктовка DOKA" "Диктовать"
make "DOKA Dictation" "Dictate"
chmod 644 "$OUT"/*.shortcut
# Xcode копирует папку целиком и подмену файла внутри не замечает.
touch Shortcuts
./scripts/check-shortcut.py
