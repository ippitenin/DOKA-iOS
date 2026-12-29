# Contributing to DOKA for iPhone

<p><a href="CONTRIBUTING.ru.md">Русская версия</a></p>

Thanks for your interest. The project is small, and most rules here appeared after something broke.

## Getting started

Tools and first build are described in [README.md](README.md#build-from-source). Daily commands:

```bash
./scripts/dev.sh                 # build and run in the simulator
./scripts/check.sh               # everything GitHub checks on a pull request
./scripts/ui-check.sh            # taps, accessibility and end-to-end dictation on three iPhones
./scripts/device.sh trial        # install on your iPhone, signed with Signing.local
```

The Xcode project is generated from `project.yml`. Edit that file and do not commit `DOKA.xcodeproj`.
Architecture and known traps are in [CLAUDE.md](CLAUDE.md), in Russian. Please read the part about the area you change.

## Checks

`./scripts/check.sh` runs in under a minute on Apple silicon after the first build:

1. syntax of `.strings` and property lists, then `check-localization.py` (the same keys in Russian and English, no dead or missing ones) and `check-shortcut.py` (the signed shortcuts are intact);
2. a build without warnings in our own code. Run it with `--clean` before a pull request, otherwise only rebuilt files are checked;
3. all unit tests, including dictation from the tap to the text: a voice from a file replaces the microphone, and tinyasr recognizes it for real.

If your change is visible on screen, also run `./scripts/ui-check.sh`. It taps through the app on three iPhone sizes,
checks that nothing jumps, and dictates with the Russian voice of your Mac. GitHub does not run these tests.

The simulator cannot check the microphone, the keyboard in other apps or background work. Go through the affected
areas in [SMOKE.md](SMOKE.md) on a real iPhone and list them in the pull request.

## Conventions

- Code and comments are written in Russian.
- Interface text goes through `L("key")`, and the key must exist in both `ru.lproj` and `en.lproj`.
- `import CTinyASR` stays in `TinyASREngine.swift`, `import WhisperKit` stays in the Whisper files.
- tinyasr and its models are pinned in `scripts/tinyasr.sh` by commit, revision and SHA-256. An update needs a new
  measurement on real recordings.
- Never commit voice recordings. For measurements put them into the app folder on the device, see `CLAUDE.md`.
- Conventional commits with a Russian description: `feat:`, `fix:`, `docs:`, `chore:`, `ci:`. Changes reach `main` only through pull requests.

## Bug reports

Tell us the iPhone model, iOS version, speech engine and what you expected to see. For keyboard problems add the message
shown under the Dictate button. Never paste an API key into an issue.

## Rights to contributions

By opening a pull request you agree that your contribution is distributed under GPL-3.0. You also grant the project
author, Ilya Pitenin, a non-exclusive, perpetual, worldwide, royalty-free right to use, modify, sublicense and
distribute your contribution, including under another license.

While DOKA includes tinyasr, the app as a whole stays under GPL-3.0. The extra right covers only your own code.
