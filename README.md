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

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="media/hero-en-dark.webp">
  <img src="media/hero-en-light.webp" alt="DOKA on three screens: home, voice recording with a live wave, and the DOKA keyboard in Reminders">
</picture>

DOKA records your voice, recognizes it on the iPhone and gives the text back. The DOKA keyboard does the
same inside Notes, messengers, mail and other apps. A version for Mac lives in
[DOKA-macOS](https://github.com/ippitenin/DOKA-macOS).

> There is no build to download yet. For now DOKA for iPhone is installed from source, see
> [Build from source](#build-from-source).

## Three ways to dictate

<table>
  <tr>
    <td width="33%" align="center">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="media/keyboard-en-dark.webp">
        <img src="media/keyboard-en-light.webp" alt="Dictating with the DOKA keyboard in Reminders: a tap, a voice wave, finished text at the cursor" width="260">
      </picture>
    </td>
    <td width="33%" align="center">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="media/action-en-dark.webp">
        <img src="media/action-en-light.webp" alt="Recording with the Action button: a regular keyboard in Reminders and a running timer in the Dynamic Island" width="260">
      </picture>
    </td>
    <td width="33%" align="center">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="media/dictation-en-dark.webp">
        <img src="media/dictation-en-light.webp" alt="Voice recording inside the DOKA app" width="260">
      </picture>
    </td>
  </tr>
  <tr>
    <td valign="top"><b>The DOKA keyboard</b><br>Tap Dictate, say a phrase and tap the checkmark. The text appears at the cursor in any app.</td>
    <td valign="top"><b>The Action button</b><br>Hold the side button, say a phrase and hold it again. Any keyboard will do, the text goes in when you tap the globe.</td>
    <td valign="top"><b>The app</b><br>Tap the big button on the home screen and speak. The finished text lands on the clipboard right away.</td>
  </tr>
</table>

Control Center, the Lock Screen and Siri run the same Dictate command.

## Dynamic Island

You can see the recording even when DOKA is in the background. The island starts, finishes or cancels a dictation, and
the finished text shows up there too.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="media/island-en-dark.webp">
  <img src="media/island-en-light.webp" alt="Dynamic Island, compact and expanded: DOKA on standby, recording, text copied">
</picture>

## Screens

<table>
  <tr>
    <td width="33%" align="center">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="media/history-en-dark.webp">
        <img src="media/history-en-light.webp" alt="Dictation history by day" width="240">
      </picture>
    </td>
    <td width="33%" align="center">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="media/files-en-dark.webp">
        <img src="media/files-en-light.webp" alt="Files section with the transcript library" width="240">
      </picture>
    </td>
    <td width="33%" align="center">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="media/transcript-en-dark.webp">
        <img src="media/transcript-en-light.webp" alt="Conversation transcript with speakers and a player" width="240">
      </picture>
    </td>
  </tr>
  <tr>
    <td valign="top"><b>History</b><br>The last 200 dictations with search, export and playback.</td>
    <td valign="top"><b>Files</b><br>Audio and video are transcribed right on the iPhone, offline.</td>
    <td valign="top"><b>Transcript</b><br>Timestamps, a player and export to TXT, SRT and VTT. The Nexara cloud service tells speakers apart.</td>
  </tr>
  <tr>
    <td width="33%" align="center">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="media/dictionary-en-dark.webp">
        <img src="media/dictionary-en-light.webp" alt="Replacement dictionary" width="240">
      </picture>
    </td>
    <td width="33%" align="center">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="media/dashboard-en-dark.webp">
        <img src="media/dashboard-en-light.webp" alt="Dashboard with speaking speed and a chart" width="240">
      </picture>
    </td>
    <td width="33%" align="center">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="media/settings-en-dark.webp">
        <img src="media/settings-en-light.webp" alt="DOKA settings" width="240">
      </picture>
    </td>
  </tr>
  <tr>
    <td valign="top"><b>Dictionary</b><br>Your own replacements plus 352 built-in names. “В телеграме” becomes “в Telegram”.</td>
    <td valign="top"><b>Dashboard</b><br>How much you dictated, how fast you speak and how that compares with typing.</td>
    <td valign="top"><b>Settings</b><br>Engine, speech language, keyboard, sounds and storage.</td>
  </tr>
</table>

## Features

- **Offline recognition.** The [tinyasr](https://github.com/dkaraush/tinyasr) model ships inside the app,
  about 45 MB. It works right after installation, in airplane mode too.
- **Mixed speech.** English words inside a Russian phrase usually stay in Latin script:
  “Мне нравится эта идея, let's do it tomorrow.”
- **Statistics.** Word counts, speaking speed and a comparison with typing, measured by a built-in test.
- **Two interface languages**, English and Russian, with light and dark themes.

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

## Setup

The app has a detailed guide with pictures: Settings → How to use DOKA.

<details>
<summary><b>DOKA keyboard, 3 steps</b></summary>

iOS does not let keyboards use the microphone, so the app records and the keyboard asks it to.

1. Open **First steps** in the app and tap **Open Settings**.
2. Tap **Keyboards**, turn on DOKA and **Allow Full Access**. The keyboard needs it to receive text from the app.
3. Go back to DOKA and turn on **DOKA keyboard** on the home screen.

While standby is on, the microphone is active and iOS shows an orange dot. Sound between dictations is
discarded at once and never saved. Standby turns itself off after an hour without dictation and comes back
when you open DOKA. You can also turn it on from the keyboard itself.

</details>

<details>
<summary><b>Action button, iPhone 15 Pro and later</b></summary>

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

</details>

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
