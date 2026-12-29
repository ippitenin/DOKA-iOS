#!/bin/bash
# Собирает Vendor/: библиотеку tinyasr (Rust, C API) и её модели.
# Всё закреплено: исходники коммитом, модели ревизией и SHA-256. Меняешь
# версию — меняй и хэши, затем прогоняй тесты и замер на своих записях.
#
#   scripts/tinyasr.sh           собрать, если Vendor/ нет или версия другая
#   scripts/tinyasr.sh --force   собрать заново
#
# Нужен Rust: brew install rustup && rustup toolchain install stable \
#   --profile minimal --target aarch64-apple-ios,aarch64-apple-ios-sim,aarch64-apple-darwin
set -euo pipefail
cd "$(dirname "$0")/.."

SOURCE_REPO="https://github.com/dkaraush/tinyasr.git"
SOURCE_COMMIT="8bdecc4d2bdd3eb53f3c7961372f8b102ea86dd0"
MODEL_BASE="https://huggingface.co/TelegramMessenger/TinyASR/resolve/fd84d0d9d53869464859e521b7e783ddae89f056/models"
# имя в Vendor/models | имя архива | SHA-256 архива
MODELS=(
  "en-ru-uk.tzf|en-ru-uk.tzf.gz|5215d4e6c90b9c119f1267862d83833ba5b6ea9c28c5df4ebefe4265e26f2f53"
  "silero_vad.onnx|silero_vad.onnx.gz|4f4fd094f7d05a852d037c5c190c91fd2c0b87047f4f788da63ad7322e7fbc13"
  "tinylid.bin|tinylid.bin.gz|40237963d6012b31ac8a62a3efe887f0a1a1a07ed6dd99bf0b3e48b739029876"
)
TARGETS=(aarch64-apple-ios aarch64-apple-ios-sim aarch64-apple-darwin)

VENDOR="$PWD/Vendor"
WORK="$PWD/.build/tinyasr"
# Отпечаток версии: по нему видно, что Vendor/ собран из этих же исходников и моделей.
STAMP="$SOURCE_COMMIT $(printf '%s\n' "${MODELS[@]}" | shasum -a 256 | cut -c1-16)"

if [ "${1:-}" != "--force" ] && [ "$(cat "$VENDOR/.stamp" 2>/dev/null)" = "$STAMP" ]; then
  exit 0
fi

export PATH="/opt/homebrew/opt/rustup/bin:$HOME/.cargo/bin:$PATH"
command -v cargo >/dev/null || { echo "Нет Rust. Как поставить, написано в начале scripts/tinyasr.sh"; exit 1; }
mkdir -p "$WORK/download" "$VENDOR/models"
rm -f "$VENDOR/.stamp"

fetch_source() {
  # Полный репозиторий весит 2 ГБ из-за моделей, берём только код.
  local src="$WORK/source"
  [ -d "$src/.git" ] || git init -q "$src"
  git -C "$src" remote get-url origin >/dev/null 2>&1 || git -C "$src" remote add origin "$SOURCE_REPO"
  git -C "$src" sparse-checkout set --no-cone /src/ /include/ /Cargo.toml /LICENSE /LICENSE-EXCEPTION.md
  git -C "$src" cat-file -e "$SOURCE_COMMIT" 2>/dev/null \
    || git -C "$src" fetch -q --depth 1 --filter=blob:none origin "$SOURCE_COMMIT"
  git -C "$src" checkout -q --force "$SOURCE_COMMIT"
}

fetch_model() {
  local name archive sha
  IFS='|' read -r name archive sha <<<"$1"
  local file="$WORK/download/$archive"
  if ! echo "$sha  $file" | shasum -a 256 -c --status 2>/dev/null; then
    curl -sSfL --retry 4 --retry-all-errors -o "$file.part" "$MODEL_BASE/$archive"
    echo "$sha  $file.part" | shasum -a 256 -c --status || { echo "Хэш не совпал: $archive"; exit 1; }
    mv "$file.part" "$file"
  fi
  gunzip -c "$file" > "$VENDOR/models/$name"
}

build_target() {
  # Своя папка на цель: общая заставила бы сборки ждать друг друга.
  ( cd "$WORK/source" && IPHONEOS_DEPLOYMENT_TARGET=26.0 cargo build -q --release --features c-api \
      --target "$1" --target-dir "$WORK/target-$1" )
}

# Ждём каждую задачу отдельно: голый wait проглотил бы ошибку.
wait_all() { local pid; for pid in "$@"; do wait "$pid"; done; }

pids=(); fetch_source & pids+=($!)
for model in "${MODELS[@]}"; do fetch_model "$model" & pids+=($!); done
wait_all "${pids[@]}"

pids=(); for target in "${TARGETS[@]}"; do build_target "$target" & pids+=($!); done
wait_all "${pids[@]}"

HEADERS="$WORK/headers"
rm -rf "$HEADERS" "$VENDOR/tinyasr.xcframework"
mkdir -p "$HEADERS"
cp "$WORK/source/include/tinyasr.h" "$WORK/source/include/tinylid.h" "$HEADERS/"
cat > "$HEADERS/module.modulemap" <<'MAP'
module CTinyASR {
    header "tinyasr.h"
    header "tinylid.h"
    export *
}
MAP

args=()
for target in "${TARGETS[@]}"; do
  args+=(-library "$WORK/target-$target/$target/release/libtinyasr.a" -headers "$HEADERS")
done
xcodebuild -create-xcframework "${args[@]}" -output "$VENDOR/tinyasr.xcframework" >/dev/null
cp "$WORK/source/LICENSE" "$VENDOR/LICENSE-tinyasr"
cp "$WORK/source/LICENSE-EXCEPTION.md" "$VENDOR/LICENSE-EXCEPTION-tinyasr.md"

echo "$STAMP" > "$VENDOR/.stamp"
echo "Vendor/ собран: tinyasr ${SOURCE_COMMIT:0:10}"
