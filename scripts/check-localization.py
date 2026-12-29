#!/usr/bin/env python3
"""Строки интерфейса: одинаковые ключи в ru и en, без повторов и пустых
значений, совпадают подстановки, каждый ключ из кода определён, мёртвых нет.

Синтаксис проверяет plutil в scripts/check.sh. По образцу
scripts/check-localization.sh из DOKA-macOS.
"""
import pathlib
import re
import sys
from collections import Counter

ROOT = pathlib.Path(__file__).resolve().parent.parent
# Где лежат строки и какой код ими пользуется.
BUNDLES = {
    "Приложение": ("App/Resources", ["App", "Shared", "Live"]),
    "Клавиатура": ("Keyboard/Resources", ["Keyboard"]),
    "Виджеты": ("Widgets/Resources", ["Widgets", "Live"]),
}
# Ключи, которые код собирает на ходу: L("transcribe.detail.\(rawValue)").
DYNAMIC_PREFIXES = ("transcribe.detail.", "transcribe.diarizeSetting.", "audioRetention.")

ENTRY = re.compile(r'^"((?:[^"\\]|\\.)+)"\s*=\s*"((?:[^"\\]|\\.)*)";', re.M)
PLACEHOLDER = re.compile(r"%[0-9.$]*(?:@|ld|lu|d|f|s)")
USAGE = re.compile(r'\b(?:L|LocalizedStringResource)\(\s*"([^"\\]+)"')


def main() -> int:
    problems = []
    for name, (resources, sources) in BUNDLES.items():
        found = {}
        for lang in ("ru", "en"):
            text = (ROOT / resources / f"{lang}.lproj/Localizable.strings").read_text(encoding="utf-8")
            pairs = ENTRY.findall(text)
            problems += [f"{name}, {lang}: повтор ключа {key}"
                         for key, count in Counter(key for key, _ in pairs).items() if count > 1]
            problems += [f"{name}, {lang}: пустое значение {key}" for key, value in pairs if not value.strip()]
            found[lang] = dict(pairs)
        ru, en = found["ru"], found["en"]
        problems += [f"{name}: ключ {key} есть только в {'ru' if key in ru else 'en'}"
                     for key in sorted(ru.keys() ^ en.keys())]
        problems += [f"{name}: подстановки ru и en не совпадают в {key}"
                     for key in sorted(ru.keys() & en.keys())
                     if PLACEHOLDER.findall(ru[key]) != PLACEHOLDER.findall(en[key])]
        used = {key for folder in sources for path in (ROOT / folder).rglob("*.swift")
                for key in USAGE.findall(path.read_text(encoding="utf-8"))}
        problems += [f"{name}: ключа {key} нет в строках, на экране будет он сам" for key in sorted(used - ru.keys())]
        problems += [f"{name}: ключ {key} нигде не используется"
                     for key in sorted(ru.keys() - used) if not key.startswith(DYNAMIC_PREFIXES)]
        print(f"   {name}: {len(ru)} ключей")
    for problem in problems:
        print("   ✗", problem)
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
