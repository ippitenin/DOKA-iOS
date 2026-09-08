#!/bin/bash
# Управление симулятором из терминала: скриншоты и тапы.
# Координаты тапов — в точках экрана устройства (как в SwiftUI), пересчёт
# в экранные координаты Mac делается по фактическому размеру окна Simulator.
set -euo pipefail

OUT_DIR="${SIM_OUT_DIR:-/tmp/doka-sim}"
mkdir -p "$OUT_DIR"

device_size() {   # логический размер экрана устройства в точках
  local shot="$OUT_DIR/.probe.png"
  xcrun simctl io booted screenshot "$shot" >/dev/null 2>&1
  local px py
  px=$(sips -g pixelWidth "$shot" | awk '/pixelWidth/{print $2}')
  py=$(sips -g pixelHeight "$shot" | awk '/pixelHeight/{print $2}')
  echo "$((px / 3)) $((py / 3))"   # все актуальные iPhone — @3x
}

window_frame() {
  osascript -e 'tell application "System Events" to tell process "Simulator" to get {position, size} of window 1' \
    | tr -d ' ' | tr ',' ' '
}

case "${1:-}" in
  shot)
    NAME="${2:-screen}"
    xcrun simctl io booted screenshot "$OUT_DIR/$NAME.png" >/dev/null
    sips -Z 700 "$OUT_DIR/$NAME.png" --out "$OUT_DIR/$NAME-small.png" >/dev/null
    echo "$OUT_DIR/$NAME-small.png"
    ;;
  tap)
    X="$2"; Y="$3"
    read -r DW DH < <(device_size)
    read -r WX WY WW WH < <(window_frame)
    # Окно Simulator = экран устройства плюс полоса заголовка сверху.
    TITLE=$(python3 -c "print(round($WH - $WW * $DH / $DW))")
    SX=$(python3 -c "print(round($WX + $X * $WW / $DW))")
    SY=$(python3 -c "print(round($WY + $TITLE + $Y * ($WH - $TITLE) / $DH))")
    osascript -e 'tell application "Simulator" to activate' \
              -e "delay 0.2" \
              -e "tell application \"System Events\" to click at {$SX, $SY}"
    echo "tap ($X,$Y) → экран ($SX,$SY)"
    ;;
  info)
    read -r DW DH < <(device_size)
    read -r WX WY WW WH < <(window_frame)
    echo "устройство: ${DW}x${DH} pt, окно: ${WW}x${WH} @ ${WX},${WY}"
    ;;
  *)
    echo "использование: sim.sh shot [имя] | tap X Y | info"
    exit 1
    ;;
esac
