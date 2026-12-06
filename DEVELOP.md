# Developing Tradai

How to set up, test and change the app. What it is: [`README.md`](README.md); how it is built:
[`ARCHITECTURE.md`](ARCHITECTURE.md); agent entry point: [`AGENTS.md`](AGENTS.md).

## Toolchain

- Flutter 3.50.2 (Dart 3.14.2). On the development machine it lives in `~/sdk/flutter`; put
  `~/sdk/flutter/bin` on `PATH`.
- Android SDK in `~/sdk/android` (`ANDROID_HOME`), platform 36, Java 21.
- Node (any recent version) for `cmd/check-docs.mjs`.
- iOS needs macOS and Xcode and is not set up yet
  ([decision 0004](_agents/decisions/0004-android-first-ios-later.md)).

```bash
export PATH=$HOME/sdk/flutter/bin:$PATH ANDROID_HOME=$HOME/sdk/android
flutter pub get
```

## Running

```bash
flutter run                                   # on a connected phone (USB debugging)
flutter build apk --release --split-per-abi   # build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
```

Install packs from the app's packs screen, or import them from a folder (see [`README.md`](README.md#language-packs)).

## Tests

```bash
flutter test                                  # unit and widget tests; model tests are skipped
```

### Model tests

Tests that load real models run on a Linux x64 computer with the Linux builds of sherpa-onnx,
ONNX Runtime and piper-phonemize from the pub cache. Install the packs once, then run the suite with
the helper, which sets the `TRADAI_*` environment variables the tests read:

```bash
dart run tool/fetch_packs.dart ~/tradai-packs vad-silero-v5 asr-en asr-es voice-en voice-es voice-fr \
  mt-en-es mt-es-en mt-en-fr mt-fr-en mt-en-de mt-de-en mt-en-ru mt-ru-en mt-en-zh mt-zh-en
dart run tool/fetch_packs.dart ~/tradai-packs asr-nemotron-3.5-streaming   # optional, 475 MB
tool/model_tests.sh ~/tradai-packs                                         # all tests
tool/model_tests.sh ~/tradai-packs test/translation                        # one folder
```

What they check:

- Translation: tokens and output text equal what Hugging Face's `MarianTokenizer` and a Python
  ONNX Runtime greedy decode produce, for all ten directions.
- Speech: a sentence synthesized by a Piper voice is recognized again (English, Spanish, Nemotron),
  and a Spanish → French request goes through translation and synthesis in the speak isolate.

Tests for a model whose pack is missing fail with the missing pack named.

### Device test

`integration_test/device_pipeline_test.dart` runs the real speak and listen isolates on a phone or
emulator: English text is translated to Spanish and spoken, and that speech is recognized again.
It installs the four packs it needs (about 270 MB, so the device needs internet), because
`flutter test` reinstalls the app and so deletes its packs. It prints the time of each stage.

```bash
flutter test integration_test/device_pipeline_test.dart -d <device id>
```

On a 4 GB Android 15 x86_64 emulator (2026-12-06): speak isolate ready in 1.9 s, two sentences
translated and synthesized in 1.7 s, recognizer ready in 4.1 s, 2.7 s of speech recognized in 0.45 s.

## Common tasks

- Add a language: [`add-a-language.md`](_agents/workflows/add-a-language.md).
- Record a decision: [`add-a-decision-record.md`](_agents/workflows/add-a-decision-record.md).
- Before a commit: [`run-the-quality-gate.md`](_agents/workflows/run-the-quality-gate.md).

## Contribution workflow

Branch, commit and pull request rules:
[`deliver-a-change-by-pull-request.md`](_agents/workflows/deliver-a-change-by-pull-request.md).

## Definition of done

- The quality gate is green, including the model tests when the change touches models, the
  pipeline or the catalog.
- The release APK builds.
- `_agents/`, `ARCHITECTURE.md` and the READMEs describe the new state.
