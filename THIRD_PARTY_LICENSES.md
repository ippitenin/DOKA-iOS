# Third-party licenses

DOKA for iPhone is licensed under [GPL-3.0](LICENSE). The components below keep their own
licenses. Versions of Swift packages are pinned in [`Package.resolved`](Package.resolved), tinyasr and its
models are pinned in [`scripts/tinyasr.sh`](scripts/tinyasr.sh).

## tinyasr

The speech recognition library and its models are linked into and shipped inside the app.

| Component | Version | License | Source |
|---|---|---|---|
| tinyasr (Rust library, C API) | commit `8bdecc4d2b` | GPL-3.0-or-later with an additional permission for app stores | https://github.com/dkaraush/tinyasr |
| `en-ru-uk` recognizer, `tinylid` language detector | revision `fd84d0d9d5` | GPL-3.0-or-later with the same permission | https://huggingface.co/TelegramMessenger/TinyASR |
| Silero VAD | shipped with tinyasr | MIT | https://github.com/snakers4/silero-vad |

Additional permission under GNU GPL version 3 section 7, quoted from `LICENSE-EXCEPTION.md` of tinyasr:

> If you convey tinyasr (including its model files), or a covered work based on it, through an app
> store or similar digital distribution platform, the tinyasr copyright holders grant you additional
> permission to do so even if the platform's terms or technical measures conflict with the GPL. This
> applies only if you comply with the GPL in all other respects, including providing the Corresponding
> Source and license text to recipients, and impose no further restrictions beyond those the platform
> requires.

The models were trained primarily on [YODAS v3](https://huggingface.co/datasets/espnet/yodas3)
(ESPnet, [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/)); see the dataset card for
per-source attribution.

## Swift packages

| Component | Version | License | Source |
|---|---|---|---|
| WhisperKit (argmax-oss-swift) | 0.18.0 | MIT, © 2024 argmax, inc. | https://github.com/argmaxinc/argmax-oss-swift |
| swift-transformers | 1.1.9 | Apache-2.0 | https://github.com/huggingface/swift-transformers |
| swift-jinja | 2.5.0 | Apache-2.0 | https://github.com/huggingface/swift-jinja |
| swift-argument-parser | 1.8.2 | Apache-2.0 | https://github.com/apple/swift-argument-parser |
| swift-asn1 | 1.7.2 | Apache-2.0 | https://github.com/apple/swift-asn1 |
| swift-collections | 1.6.0 | Apache-2.0 | https://github.com/apple/swift-collections |
| swift-crypto | 4.5.2 | Apache-2.0 | https://github.com/apple/swift-crypto |
| yyjson | 0.12.0 | MIT, © 2020 YaoYuan | https://github.com/ibireme/yyjson |

Before the first public build, the app itself has to show these licenses and link to its source code.
