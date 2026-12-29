#!/usr/bin/env python3
"""Целы ли готовые Быстрые команды в Shortcuts/.

Подписанный файл на вид одинаковый, что бы ни лежало внутри. Однажды подпись
двух команд разом смешала их, и iPhone ответил «данные имеют неверный формат».
Поэтому открываем подпись и читаем саму команду.
"""
import os
import plistlib
import struct
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent / "Shortcuts"
# Имя файла видит человек, имя действия стоит внутри команды.
ACTIONS = {"Диктовка DOKA": "Диктовать", "DOKA Dictation": "Dictate"}
CONDITION, COPY = "is.workflow.actions.conditional", "is.workflow.actions.setclipboard"


def workflow(path: Path) -> dict:
    """Команда из подписанного архива: подпись, архив Apple, внутри plist."""
    data = path.read_bytes()
    if data[:4] != b"AEA1":
        raise ValueError("файл не подписан")
    size = struct.unpack("<I", data[8:12])[0]
    certificate = plistlib.loads(data[12:12 + size])["SigningCertificateChain"][0]
    key = subprocess.run(["openssl", "x509", "-inform", "DER", "-pubkey", "-noout"],
                         input=certificate, capture_output=True, check=True).stdout
    reader, writer = os.pipe()
    os.write(writer, key)
    os.close(writer)
    archive = subprocess.run(["aea", "decrypt", "-i", str(path), "-sign-pub", f"/dev/fd/{reader}"],
                             capture_output=True, pass_fds=[reader])
    os.close(reader)
    if archive.returncode:
        raise ValueError("подпись не сходится")
    start = archive.stdout.find(b"bplist00")
    if start < 0:
        raise ValueError("внутри нет команды")
    try:
        return plistlib.loads(archive.stdout[start:], fmt=plistlib.FMT_BINARY)
    except Exception as error:
        raise ValueError("команда внутри повреждена, iPhone её не прочитает") from error


def problems(path: Path, bundle: str) -> tuple:
    steps = workflow(path)["WFWorkflowActions"]
    names = [step["WFWorkflowActionIdentifier"] for step in steps]
    if names != [f"{bundle}.DictateIntent", CONDITION, COPY, CONDITION]:
        return None, [f"действия не те: {names}"]
    dictate, condition, copy = (step["WFWorkflowActionParameters"] for step in steps[:3])
    found = []
    if dictate["AppIntentDescriptor"]["BundleIdentifier"] != bundle:
        found.append("команда от другого приложения")
    if dictate.get("OpenWhenRun") is not False:
        found.append("каждое нажатие открывало бы DOKA")
    for source in (condition["WFInput"]["Variable"]["Value"], copy["WFInput"]["Value"]):
        if source["OutputUUID"] != dictate["UUID"]:
            found.append("текст берётся не из «Диктовать»")
        if source["OutputName"] != ACTIONS[path.stem]:
            found.append(f"внутри чужой язык: {source['OutputName']}")
    return dictate["UUID"], sorted(set(found))


def main() -> int:
    failed, marks, count = False, {}, 0
    for folder in sorted(path for path in ROOT.iterdir() if path.is_dir()):
        for name in ACTIONS:
            path = folder / f"{name}.shortcut"
            try:
                mark, found = problems(path, folder.name)
            except (OSError, KeyError, ValueError, subprocess.CalledProcessError) as error:
                mark, found = None, [str(error)]
            if mark and mark in marks:
                found.append(f"то же содержимое, что у «{marks[mark]}»")
            marks[mark] = name
            count += 1
            for problem in found:
                failed = True
                print(f"   ✗ {folder.name}/{path.name}: {problem}")
    if not failed:
        print(f"   Быстрые команды: {count}, все читаются")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
