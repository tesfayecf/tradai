# Architecture

Tradai is an offline, two-person conversation translator for phones. Every model runs on the
device; the network is used only to download language packs, which can also be copied onto the
device by hand. Android is the built and tested target; the Dart code stays platform-neutral so
iOS can follow ([decision 0004](_agents/decisions/0004-android-first-ios-later.md)).

## Pipeline

A cascade of small specialist models, one stage after another:

```
mic (16 kHz mono float) ─► VAD (Silero) ─► ASR (streaming Zipformer / Nemotron, offline Omnilingual)
        ▲                                            │ partial text ─► live caption
        │ muted while speaking                       ▼ final text at end of utterance
   speaker ◄── TTS (Piper VITS / Kokoro) ◄── MT (Opus-MT Marian, direct or through English)
                one sentence at a time
```

- **Voice activity detection:** Silero VAD through sherpa-onnx. It decides when speech starts
  (a 0.6 s pre-roll is fed to the recognizer so the first word is not cut) and when the utterance
  ends (0.8 s of silence by default; 0.5 or 1.3 s in the settings). The recognizer then gets 1.5 s of silence padding so the last syllables
  are decoded, and a fresh stream is created for the next utterance.
- **Speech recognition:** sherpa-onnx `OnlineRecognizer`, one streaming transducer per language
  (Zipformer) for English, Spanish, French and German. On devices with at least 6 GB of RAM, the multilingual Nemotron 3.5 streaming model can
  replace them (not for Catalan, which Nemotron lacks, nor Slovak, where it is less accurate); the language is set per stream with the
  `language` option ([decision 0005](_agents/decisions/0005-speech-models-and-tiers.md)).
  Slovak has its own streaming Zipformer2 from Hugging Face
  ([decision 0014](_agents/decisions/0014-a-streaming-recognizer-for-slovak.md)).
  Catalan uses the **offline** sherpa-onnx Omnilingual CTC model
  (`OfflineRecognizer`): `OfflineBufferedRecognizer` implements the same `StreamingRecognizer`
  interface by buffering the utterance's audio, re-decoding the whole buffer for a live caption at
  most once per 1.2 s of new audio and decoding it once more at the end. The segmenter ends
  utterances at 20 s, within the model's 40 s limit
  ([decision 0010](_agents/decisions/0010-offline-recognizer-and-own-opus-mt-exports.md)).
- **Translation:** Opus-MT (Marian) models exported to ONNX, run through the ONNX Runtime library that
  sherpa-onnx already ships, called directly with `dart:ffi`. The tokenizer (SentencePiece unigram) and
  the greedy decoder are our own Dart code
  ([decision 0006](_agents/decisions/0006-opus-mt-onnx-through-our-own-ffi.md)). The decoder is a
  merged ONNX model: the first step runs without past key values, every later step feeds only the
  newest token plus the previous step's key/value cache (`use_cache_branch`). Catalan ↔ Spanish and
  Slovak → Spanish have direct models; other pairs without English pivot through English. Decoding
  stops when the output starts repeating a phrase, a known failure of greedy decoding on short
  inputs. English, Spanish and Catalan use the tiny Opus-MT models (35 MB per direction), Slovak
  the base ones (139 MB), all exported by us and hosted as GitHub release assets; French and German
  use the Xenova exports ([decision 0015](_agents/decisions/0015-faster-translation.md)).
- **Speech synthesis:** sherpa-onnx `OfflineTts` with Piper VITS voices; text is converted to phonemes
  with `piper_phonemize` (espeak-ng)
  ([decision 0007](_agents/decisions/0007-piper-voices-and-gpl-licence.md)). Kokoro is not offered
  yet ([open questions](_agents/memory/open-questions.md)).

## Conversation rules

- **Split screen, one button per speaker.** The top half faces the other person (rotated 180°). The
  language of each half is fixed; there is no automatic language detection.
- **Half-duplex.** While the app speaks, the microphone frames are dropped natively and the
  recognizer is reset afterwards, so the app never translates its own voice.
- **Turn-taking** ([decision 0011](_agents/decisions/0011-hands-free-turn-taking-and-one-button-per-moment.md)).
  With hands-free turn-taking (the default), when the translation of the listening side has been
  spoken the other side listens by itself. A tap on a button means what the moment needs
  (`ConversationController.tap`): interrupt the app while it speaks, end the utterance now while
  the person talks, otherwise start or stop listening. A start failure stays on screen as a
  `ConversationProblem` until the next start. Speech that gives no text is pointed out, and finals
  with fewer than two letters are dropped as noise.
- **Latency.** Captions update while words are recognized; translation starts when the speaker
  pauses; the translation is split into sentences and each is synthesized and played as soon as it
  is ready, while the next one is synthesized.

## Processes and isolates

| Where | What runs there |
| --- | --- |
| Android `TradaiAudio` (Kotlin) | `AudioRecord` capture (16 kHz, mono, `VOICE_RECOGNITION` source, echo canceler when available), `AudioTrack` playback, half-duplex gating |
| Android `CaptureService` (Kotlin) | Foreground service of type `microphone` that keeps the process alive while capturing |
| Main isolate (Dart) | UI, `ConversationController`, the platform bridge, downloads, espeak-ng data extraction |
| Listen isolate (Dart) | VAD + ASR, streaming or offline (sherpa-onnx) |
| Speak isolate (Dart) | Translation (ONNX Runtime via FFI) + phonemizer + TTS (sherpa-onnx) |

The isolates talk through `SendPort` messages (one channel per stage). Audio frames go
main → listen; recognition events listen → main; translation requests main → speak; translated text
and audio speak → main; audio main → Kotlin for playback.

## Memory budget

The device tier comes from total RAM, reported natively: below 5.5 GB is **standard**, otherwise
**high**. Models are loaded lazily into a least-recently-used cache with a byte budget (sum of the
model file sizes): standard 520 MB, high 1400 MB, split 45 % to the listen isolate and 55 % to the
speak isolate. Loading a model that does not fit evicts the least recently used ones first; a model
larger than the whole budget is still loaded alone: Nemotron (about 680 MB) and, on the standard
tier, the Omnilingual recognizer (about 366 MB against a listen budget of 234 MB). The cache evicts
every other recognizer first, so the listen isolate overshoots its budget by up to 132 MB while
Catalan is active (about 366 MB loaded, plus the VAD, which is kept outside the cache) and
other languages reload afterwards. Nemotron is offered only on the high tier.

## Code layout

| Path | Contents |
| --- | --- |
| `lib/main.dart`, `lib/app/` | Entry point, `MaterialApp`, theme, startup, `AppServices` (device tier, budgets, stores) |
| `lib/conversation/` | `ConversationController`, turns, and the ports it depends on (`AudioPort`, `ListenEngine`, `SpeakEngine`) with adapters to the workers |
| `lib/core/platform/` | `NativeBridge`: method channel `tradai/native`, event channels `tradai/mic` and `tradai/import` |
| `lib/core/ort/` | Minimal ONNX Runtime C API bindings (`dart:ffi`) and a `OrtSessionRunner` |
| `lib/core/storage/` | Settings as a JSON file; app directories |
| `lib/core/download/` | Resumable HTTP download (`dart:io`) and `.tar.bz2` extraction |
| `lib/catalog/` | Languages, model packs (URLs, sizes, files), installed-pack store |
| `lib/pipeline/translation/` | SentencePiece tokenizer, Marian ONNX translator (cached greedy decoding), pivot router |
| `lib/pipeline/` | Utterance segmenter, recognizers (streaming and offline), synthesizer, LRU model cache, sentence splitter, isolate workers |
| `lib/ui/` | Conversation screen, speaker panel (turns as chat bubbles; the language choice opens inside the panel so it rotates with it), packs screen, settings and licences |
| `android/app/src/main/kotlin/com/tradai/tradai/` | `MainActivity`, `TradaiAudio`, `CaptureService`, `PackImporter` |
| `test/` | Unit tests (pure Dart) and opt-in model tests that need downloaded models |
| `tool/` | `fetch_packs.dart` (install packs on a computer, then copy them to the phone), `model_tests.sh`, `opus_mt/` (export of our Opus-MT models and the Python reference of the translation tests) |

## Language packs

Packs live in the app-specific external files directory
(`/sdcard/Android/data/com.tradai.tradai/files/packs/<pack-id>/`, the `packsDir` of `deviceInfo`). A
pack is installed when its folder holds the `.installed` marker written after a verified download
and extraction. The catalog with exact URLs and file names is `lib/catalog/catalog.dart`.

Without internet, packs are imported from a folder. Files `adb push`ed into `Android/data` belong to
the shell user and the app cannot read them on Android 11 and later, so the app copies the packs
itself: the user copies the packs folder (made with `tool/fetch_packs.dart`) to the phone, for
example into `Download/`, and picks it with the Storage Access Framework
(`NativeBridge.importPacks`, method `importPacks`). `PackImporter.kt` reads the picked tree with
`DocumentsContract` and `ContentResolver`, accepts either a packs folder or a single pack folder,
and copies each pack (sub-folders included) through temporary files that are written to disk
(fsync) and renamed. Pack folder names must match `^[a-z0-9][a-z0-9._-]*$`. A pack's `.installed`
marker is removed first and copied last, so an interrupted import never marks a pack installed;
every file is copied again, so running an import again also repairs a damaged pack. Downloads and
archive extraction also write files to disk before the marker. Progress (bytes and files, five events per second at most) arrives on the event
channel `tradai/import` (`NativeBridge.importProgress`).

## Decisions

See [`_agents/decisions/`](_agents/decisions/README.md): 0002 Flutter, 0003 minimal dependencies,
0004 Android first, 0005 speech models and tiers, 0006 Opus-MT through our own FFI, 0007 Piper voices
and the GPL licence, 0008 pack delivery, 0009 Docker emulator for end-to-end tests, 0010 offline recognizer and our own Opus-MT exports,
0011 hands-free turn-taking, 0012 public repository, 0013 Chinese and Russian no longer offered,
0014 a streaming recognizer for Slovak, 0015 faster translation.
