<p align="center">
  <img src="media/doka-icon.png" alt="DOKA" width="150">
</p>

<h1 align="center">DOKA for iPhone</h1>

<p align="center">
  <b>Voice dictation that runs on the phone and types into any app.</b><br>
  Speak Russian, English or Ukrainian and get punctuated text, with no network and no account.
</p>

<p align="center">
  <b>English</b> · <a href="README.ru.md">Русский</a>
</p>

<p align="center">
  <a href="https://github.com/ippitenin/DOKA-iOS/actions/workflows/build.yml"><img alt="Build" src="https://github.com/ippitenin/DOKA-iOS/actions/workflows/build.yml/badge.svg"></a>
  <img alt="iOS 26+" src="https://img.shields.io/badge/iOS-26%2B-1f2328?logo=apple">
  <img alt="Swift, SwiftUI" src="https://img.shields.io/badge/Swift-SwiftUI-f05138?logo=swift&logoColor=white">
  <a href="LICENSE"><img alt="GPL-3.0 license" src="https://img.shields.io/badge/license-GPL--3.0-blue"></a>
</p>

<p align="center">
  <img src="media/home-en.png" alt="Home screen, DOKA is ready to dictate" width="200">
  <img src="media/dictation-en.png" alt="Voice recording with a live wave" width="200">
  <img src="media/history-en.png" alt="Dictation history by day" width="200">
  <img src="media/dashboard-en.png" alt="Dashboard with speed and statistics" width="200">
</p>

DOKA records your voice, recognizes it on the iPhone and gives the text back. The DOKA keyboard does the
same inside Notes, messengers, mail and other apps. A version for Mac lives in
[DOKA-macOS](https://github.com/ippitenin/DOKA-macOS).

> There is no build to download yet. For now DOKA for iPhone is installed from source, see
> [Build from source](#build-from-source).

## Features

- **Offline recognition.** The [tinyasr](https://github.com/dkaraush/tinyasr) model ships inside the app,
  about 45 MB. It works right after installation, in airplane mode too.
- **Mixed speech.** English words inside a Russian phrase usually stay in Latin script:
  “Мне нравится эта идея, let's do it tomorrow.”
- **A keyboard for any app.** Tap Dictate, speak, tap the checkmark, and the text appears at the cursor.
- **The Action button with any keyboard.** Hold the side button, say a phrase, hold it again and tap the globe: DOKA inserts the text at the cursor and brings your keyboard back. The Dynamic Island shows the recording.
- **Control Center, Lock Screen and Siri.** The same Dictate command, no need to open the app.
- **Dictionary.** Your own replacements plus a built-in list of 352 names: “в телеграме” becomes “в Telegram”.
- **History and statistics.** The last 200 dictations with search and export, word counts, speaking speed and how it compares with typing.
- **File transcription.** Audio and video right on the iPhone, offline. Transcripts are kept in a library with a player and timestamps and export to TXT, SRT and VTT. The Nexara cloud service can also tell speakers apart.

### How well it works

Measured on an iPhone 15 Pro with iOS 27.2.1 on December 29, 2026. One speaker, short everyday phrases in Russian.

| What | Result |
|---|---|
| 80 phrases read aloud, 478 words | no errors |
| 20 of the same phrases whispered | 24 wrong words out of 120 |
| Time to recognize a 4–8 s phrase | 0.06 s, median |
| Time to recognize 40–60 s of speech | 1.3 s, median |
| App memory with the model loaded | about 90 MB, up to 204 MB on long recordings |

Other voices, accents and noisy places may give different numbers.

## How to use it

The app has a detailed guide with pictures: Settings → How to use DOKA.

### The DOKA keyboard

iOS does not let keyboards use the microphone, so the app records and the keyboard asks it to.

1. Open **First steps** in the app and tap **Open Settings**.
2. Tap **Keyboards**, turn on DOKA and **Allow Full Access**. The keyboard needs it to receive text from the app.
3. Go back to DOKA and turn on **DOKA keyboard** on the home screen.

While standby is on, the microphone is active and iOS shows an orange dot. Sound between dictations is
discarded at once and never saved. Standby turns itself off after an hour without dictation and comes back
when you open DOKA. You can also turn it on from the keyboard itself.

### The Action button

iPhone 15 Pro and later have it. Set it up once:

1. In DOKA's settings open **Action button** → **Set up the button** and tap **Add shortcut**.
2. In iPhone Settings open **Action Button** → **Shortcut** and choose **DOKA Dictation**.
3. Hold the button, say a phrase and hold it again. Answer **Allow** and **Always Allow** to the two questions iPhone asks.

The same **Set up the button** page shows whether the shortcut reached DOKA. The button vibrates even without the
permissions.

The first press starts recording, the second one ends it. iOS does not tell apps when the button is released. With the
DOKA keyboard open the text appears at the cursor by itself, with another keyboard it appears when you tap the globe.
It waits for the keyboard for one minute and lands on the clipboard right away. Recording can also end by itself after
three seconds of silence.

## Speech engines

| Engine | Where it runs | Languages | Notes |
|---|---|---|---|
| tinyasr, default | on the iPhone | Russian, English, Ukrainian | inside the app, nothing to download |
| Apple SpeechTranscriber | on the iPhone | no Russian | the system downloads the language |
| Whisper (WhisperKit) | on the iPhone | many | 0.5–1.6 GB download |
| Nexara | in the cloud | many | needs an API key |

## Privacy

| Engine | What leaves the iPhone |
|---|---|
| tinyasr, Apple, Whisper | nothing, recognition runs on the device |
| Nexara | the recording goes to `api.nexara.ru` |

History, statistics and the dictionary are stored on the iPhone. Dictation audio is deleted right after
recognition unless you choose to keep it in Settings. The Nexara key is kept in the Keychain. The keyboard does not
read the clipboard and has no network code. Files are transcribed on the iPhone, and go to Nexara only if you choose it.

## Build from source

You need a Mac with Xcode 26 or newer, [XcodeGen](https://github.com/yonaskolb/XcodeGen) and Rust. Rust builds the
tinyasr library.

```bash
brew install xcodegen rustup
export PATH="/opt/homebrew/opt/rustup/bin:$PATH"
rustup toolchain install stable --profile minimal \
  --target aarch64-apple-ios,aarch64-apple-ios-sim,aarch64-apple-darwin

git clone https://github.com/ippitenin/DOKA-iOS.git
cd DOKA-iOS
./scripts/dev.sh             # build and run in the simulator
```

The first build downloads tinyasr and its models, about 40 MB, and checks their hashes.

To install DOKA on your own iPhone, a free Apple ID is enough:

```bash
cp Signing.local.example Signing.local   # put your Team ID and bundle id there
./scripts/device.sh trial
```

With a free account the app works for 7 days, then run the command again. More in [CONTRIBUTING.md](CONTRIBUTING.md).

## Credits

Versions and notices are in [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md).

- [tinyasr](https://github.com/dkaraush/tinyasr), GPL-3.0 with an additional permission for app stores
- [WhisperKit](https://github.com/argmaxinc/argmax-oss-swift), MIT
- [Silero VAD](https://github.com/snakers4/silero-vad), MIT

## License

[GPL-3.0](LICENSE) © Ilya Pitenin

You may use, study, change and share DOKA. Copies and derivative works must stay under GPL-3.0, with complete
source code and the original copyright notice.
