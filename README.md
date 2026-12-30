# Tradai

An offline conversation translator for two people sharing one phone. Each person gets half of the
screen and a microphone button. What one says is shown as live captions, translated when they pause,
and spoken aloud in the other person's language. Then the other person's half listens by itself, so after the
first tap the conversation goes back and forth hands-free; a tap interrupts the app or ends a
sentence early. Speech recognition, translation and speech synthesis
all run on the phone; nothing is sent to a server.

Languages: English, Spanish, Catalan and Slovak, plus French, German, Italian, Dutch, Russian and
Ukrainian, in any pair (most pairs without English are translated through English; a few have a
direct model, [decision 0033](_agents/decisions/0033-italian-dutch-russian-and-ukrainian.md)). Dutch
and Ukrainian recognize speech less accurately than the others. English and Catalan use offline recognizers, which
write the whole utterance again for each caption (about every 0.75 s), so earlier words can change as more is
said ([decision 0010](_agents/decisions/0010-offline-recognizer-and-own-opus-mt-exports.md),
[decision 0021](_agents/decisions/0021-decode-long-english-utterances-in-windows.md)); Slovak has
a streaming recognizer of its own ([decision 0014](_agents/decisions/0014-a-streaming-recognizer-for-slovak.md)).

Settings let you choose a female or a male voice for the translations; Slovak, Italian and
Ukrainian have a female voice only and Russian a male one
([decision 0023](_agents/decisions/0023-a-female-and-a-male-voice-for-each-language.md)).

The interface is in every language of the app: it follows the phone's
language, or the one chosen in Settings
([decision 0030](_agents/decisions/0030-the-interface-in-the-languages-of-the-app.md)).

Each half has a speaker button next to its language: muted, that person still reads the
translation of what the other says, but does not hear it.

## Two phones

Each person can also use their own phone, with headphones. On both phones, open the menu between the
halves and choose "Connect to another phone"; the phones must be on the same Wi-Fi network, or one joins the other's
hotspot, which works anywhere without internet. Both people check that their phones show the same
six digits. Then each phone listens to its own person, and the other person hears the translation
in their headphones in their own language and can talk at the same time. The phones talk to each
other directly and encrypted; nothing goes through the internet
([decision 0020](_agents/decisions/0020-two-phones-linked-on-the-local-network.md)).

## Automatic translation

With "Automatic translation" in the same menu nobody has to press a button for each turn. Choose up to three
languages and what each is translated into (Spanish into English, English into Spanish, French into
English), tap the microphone once and speak one at a time: the app finds out which of the languages it
hears and says the translation. It tells you when it hears a language that is not in your list. A
sentence works better than a single word: after three seconds of speech about 98 of 100 guesses among
three languages are right, after one second about 90
([decision 0037](_agents/decisions/0037-an-automatic-mode-that-finds-out-the-language.md)).

## How it works

Voice detection (Silero VAD) → speech recognition (NVIDIA's offline FastConformers for English,
Spanish, French, German, Italian, Dutch, Russian and Ukrainian, an offline Conformer with
punctuation for Catalan, a streaming Zipformer
for Slovak, or Nemotron 3.5 on phones with 6 GB of RAM or more) → translation
(Opus-MT) → speech synthesis (Piper voices). The app mutes
the microphone while it speaks, except with headphones, on a linked phone or in the automatic mode. Details:
[`ARCHITECTURE.md`](ARCHITECTURE.md).

## Language packs

Models are not in the app; they are downloaded once per language from the packs screen (about
485 MB for English and Spanish, up to 735 MB for the largest pair, Slovak and Ukrainian; the Nemotron recognizer that phones
with 6 GB of RAM or more can use is another 475 MB). One button downloads what the two languages need. The app checks
first that the phone has room for it, goes on by itself after a dropped connection and while you use other apps, and
checks the SHA-256 of every file.
A download of 50 MB or more on mobile data asks for confirmation first and recommends Wi-Fi; packs an older version left on the phone, which nothing uses
any more, are listed under "No longer used" on the packs screen and can be deleted there. On a phone without internet, prepare them on a computer, copy the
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
Settings → Licences. Opus-MT models are Apache-2.0 by the University of Helsinki (Helsinki-NLP),
according to their Hugging Face model cards. The recognizers are
CC BY 4.0 (NVIDIA's Parakeet and FastConformers, the Catalan and Slovak models) or OpenMDW-1.1
(Nemotron) ([decision 0032](_agents/decisions/0032-nvidia-fastconformer-replaces-kroko.md)).
Voice detection is MIT (Silero) and Catalan punctuation Apache-2.0
([decision 0027](_agents/decisions/0027-licences-of-the-models-and-native-libraries.md)). The same
page shows the notices of ONNX Runtime and of the code inside the speech libraries
([decision 0028](_agents/decisions/0028-notices-of-the-code-inside-the-native-libraries.md)). Every
voice is one whose whole training chain allows commercial use, with attribution where the licence
asks for it ([decision 0026](_agents/decisions/0026-voices-whose-whole-licence-chain-allows-commercial-use.md)).
