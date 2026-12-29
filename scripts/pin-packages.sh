#!/bin/bash
# Кладёт закреплённые версии пакетов в сгенерированный проект. Зовёт XcodeGen.
#
#   scripts/pin-packages.sh --save   наоборот: запомнить версии из проекта,
#                                    когда зависимость обновили намеренно
set -euo pipefail
cd "$(dirname "$0")/.."

INSIDE=project.xcworkspace/xcshareddata/swiftpm
if [ "${1:-}" = "--save" ]; then
  cp "DOKA.xcodeproj/$INSIDE/Package.resolved" Package.resolved
  echo "Обнови версии в THIRD_PARTY_LICENSES.md"
  exit 0
fi
for project in DOKA.xcodeproj DOKA-trial.xcodeproj; do
  [ -d "$project" ] || continue
  mkdir -p "$project/$INSIDE"
  cp Package.resolved "$project/$INSIDE/Package.resolved"
done
