#!/usr/bin/env python3
"""Итог тестов: сколько прошло, что упало и какие были самыми долгими.

На GitHub другого журнала под рукой нет. Для теста, который не уложился в
отведённое время, печатается, где в этот момент стоял главный поток.
"""
import json
import subprocess
import sys
import tempfile
from pathlib import Path

RESULT = sys.argv[1]


def results(kind: str) -> dict:
    return json.loads(subprocess.run(["xcrun", "xcresulttool", "get", "test-results", kind, "--path", RESULT],
                                     capture_output=True, check=True).stdout)


def durations(node: dict, suite: str = "") -> list:
    if node.get("nodeType") == "Test Suite":
        suite = node["name"]
    own = [(node.get("durationInSeconds") or 0, f"{suite}.{node['name']}")] if node.get("nodeType") == "Test Case" else []
    return own + [pair for child in node.get("children", []) for pair in durations(child, suite)]


def main_threads() -> list:
    """Чем был занят главный поток: Xcode снимает это с зависшего теста. Первые
    полсотни вызовов одинаковы у всех тестов, нужен хвост."""
    with tempfile.TemporaryDirectory() as folder:
        subprocess.run(["xcrun", "xcresulttool", "export", "attachments", "--path", RESULT, "--output-path", folder],
                       capture_output=True)
        stacks = []
        for file in Path(folder).iterdir():
            if file.suffix not in (".txt", ".spindump", ".ips"):
                continue
            lines = file.read_text(errors="replace").splitlines()
            start = next((i for i, line in enumerate(lines) if "com.apple.main-thread" in line), None)
            if start is not None:
                end = next((i for i in range(start + 1, len(lines)) if lines[i].startswith("  Thread ")), len(lines))
                stacks.append("\n".join(line.strip()[:170] for line in lines[start + 1:end][-40:] if line.strip()))
        return stacks


summary = results("summary")
print("всего %(totalTestCount)d, прошло %(passedTests)d, упало %(failedTests)d, пропущено %(skippedTests)d" % summary)
failures = summary.get("testFailures", [])
for failure in failures:
    print("  ✗", failure["testName"], "—", failure["failureText"][:300])
slowest = sorted((pair for node in results("tests")["testNodes"] for pair in durations(node)), reverse=True)[:5]
print("самые долгие: " + ", ".join(f"{name} {seconds:.1f} с" for seconds, name in slowest))
if any("time allowance" in failure["failureText"] for failure in failures):
    for stack in main_threads():
        print("--- где стоял главный поток\n" + stack)
