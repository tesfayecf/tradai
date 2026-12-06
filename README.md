# Tradai

An offline conversation translator for two people sharing one phone. Each person gets half of the
screen and a microphone button. What one says is shown as live captions, translated when they pause,
and spoken aloud in the other person's language. Speech recognition, translation and speech synthesis
all run on the phone; nothing is sent anywhere.

Languages: English, Spanish, French, German, Russian and Chinese, in any pair (pairs without English
are translated through English).

## How it works

Voice detection (Silero VAD) → streaming speech recognition (Zipformer, or Nemotron 3.5 on phones
with 6 GB of RAM or more) → translation (Opus-MT) → speech synthesis (Piper voices). The app mutes
the microphone while it speaks. Details: [`ARCHITECTURE.md`](ARCHITECTURE.md).

## Language packs

Models are not in the app; they are downloaded once per language from the packs screen (about
250–400 MB per language pair). On a phone without internet, prepare them on a computer, copy the
folder to the phone (USB file transfer, for example into `Download/`) and import it in the app with
Language packs → Import from a folder:

```bash
dart run tool/fetch_packs.dart ./packs --pair es en     # or pack ids, or --all
adb push ./packs /sdcard/Download/tradai-packs          # or copy by USB file transfer
```

Android 11 and later do not let the app read files that `adb push` puts straight into its own
`Android/data` folder, which is why the app copies the packs itself.

## Build

Android only for now (iOS is planned). With Flutter 3.50 and the Android SDK:

```bash
flutter build apk --release --split-per-abi
```

Developer setup, tests and conventions: [`DEVELOP.md`](DEVELOP.md). Agents start at
[`AGENTS.md`](AGENTS.md).

## Licence

GPL-3.0-or-later ([`LICENSE`](LICENSE)), because the phonemizer it uses (piper-phonemize with
espeak-ng) is GPL-3.0. The language models have their own licences, listed in the app under
Settings → Licences; Opus-MT models are CC-BY 4.0 by the University of Helsinki (Helsinki-NLP).
