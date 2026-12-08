# Architecture

Tradai is an offline, two-person conversation translator for phones. Every model runs on the
device; the network is used only to download language packs, which can also be copied onto the
device by hand. Android is the built and tested target; the Dart code stays platform-neutral so
iOS can follow ([decision 0004](_agents/decisions/0004-android-first-ios-later.md)).

## Pipeline

A cascade of small specialist models, one stage after another:

```
mic (16 kHz mono float) ─► VAD (Silero) ─► ASR (streaming Zipformer / Nemotron, offline Parakeet and Conformer)
        ▲                                            │ partial text ─► live caption
        │ muted while speaking                       ▼ final text at end of utterance
                                                     (Catalan: + punctuation and capitals)
   speaker ◄── TTS (Piper VITS / Kokoro) ◄── MT (Opus-MT Marian, direct or through English)
                one sentence at a time
```

- **Voice activity detection:** Silero VAD through sherpa-onnx. It decides when speech starts
  (a 0.6 s pre-roll is fed to the recognizer so the first word is not cut) and when the utterance
  ends (0.8 s of silence by default; 0.5 or 1.3 s in the settings). A streaming recognizer then gets 0.8 s of silence padding (1.1 s with the
  0.5 s pause) so the last syllables are decoded, and a fresh stream is created for the next utterance.
- **Speech recognition:** sherpa-onnx `OnlineRecognizer`, one streaming transducer per language
  (Zipformer) for Spanish, French and German, decoded with `modified_beam_search` (8 active paths;
  Nemotron, which the beam hurt, uses greedy search,
  [decision 0017](_agents/decisions/0017-quality-pass-recognizers-voices-and-memory-plan.md)).
  English uses the offline NeMo Parakeet-TDT 110M, which writes capitals and punctuation, through
  the same buffered path as Catalan. On devices with at least 6 GB of RAM, the multilingual Nemotron 3.5 streaming model can
  replace them (not for Catalan, which Nemotron lacks, nor Slovak, where it is less accurate); the language is set per stream with the
  `language` option ([decision 0005](_agents/decisions/0005-speech-models-and-tiers.md)).
  Slovak has its own streaming Zipformer2 from Hugging Face
  ([decision 0014](_agents/decisions/0014-a-streaming-recognizer-for-slovak.md)).
  Catalan uses an **offline** NeMo Conformer-Transducer (`OfflineRecognizer`, model type
  `nemo_transducer`, [decision 0016](_agents/decisions/0016-a-faster-recognizer-for-catalan.md)): `OfflineBufferedRecognizer` implements the same `StreamingRecognizer`
  interface by buffering the utterance's audio, re-decoding the buffer for a live caption at
  most once per 0.75 s of new audio and only while captions have taken less than a share of the time
  heard so far (a sixth for English, a tenth for Catalan), and decoding it once more at the end (or
  earlier, see below). English, whose word errors were measured not to rise with it, decodes an
  utterance longer than 8 s in windows: the tokens with 4 s of audio after them are committed, the
  buffer is cut 3 s before the first token that is not, and later decodes cover only that window;
  on a device that decodes such a window in more than the 0.6 s the pause leaves, the three numbers
  shrink in proportion, to half at the most
  ([decision 0020](_agents/decisions/0020-decode-long-english-utterances-in-windows.md)). The segmenter ends
  utterances at 20 s
  ([decision 0010](_agents/decisions/0010-offline-recognizer-and-own-opus-mt-exports.md)).
  When the utterance has been quiet for 0.2 s (the detector still waits out its 0.8 s pause), the
  segmenter tells the recognizer to prepare its final text: the offline recognizers decode the
  buffer then, so the final text is ready when the detector ends the utterance; a streaming
  recognizer needs only 0.8 s of padding after the detector's own silence
  ([decision 0019](_agents/decisions/0019-final-text-without-waiting.md)).
  The Catalan recognizer writes lower-case text without punctuation, so `PunctuatingRecognizer`
  runs a small int8 punctuation, truecasing and sentence-boundary model (`Punctuator`, our
  ONNX Runtime binding and SentencePiece) on the final text, which the turn then shows and
  translates ([decision 0018](_agents/decisions/0018-punctuation-for-catalan.md)).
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
- **Speech synthesis:** sherpa-onnx `OfflineTts` with Piper VITS voices (fp32 files for English,
  Spanish and Catalan, [decision 0017](_agents/decisions/0017-quality-pass-recognizers-voices-and-memory-plan.md)); text is converted to phonemes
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
larger than the whole budget is still loaded alone: only Nemotron (about 680 MB) is, and it is
offered only on the high tier. The split is a default: `DeviceTier.budgetsFor` gives the listen
isolate what the chosen pair's recognizers and punctuation model need (`Catalog.memoryNeeds`) as long
as the translators and voices still fit in the rest of the tier's budget, and the controller sends
the result with `setBudget` to both workers when the pair changes. Example: English (Parakeet,
131 MB) and Spanish (streaming) together exceed 234 MB, and a Catalan pair adds the 36 MB
punctuation model to the 142 MB recognizer.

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
| `lib/pipeline/punctuation/` | `Punctuator` (punctuation, capitals and sentence boundaries) |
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
0014 a streaming recognizer for Slovak, 0015 faster translation, 0016 a faster recognizer for Catalan,
0017 a quality pass (beam search, Parakeet, voices, memory plan), 0018 punctuation for Catalan,
0019 the final text without waiting, 0020 long English utterances decoded in windows.
