# Architecture

Tradai is an offline, two-person conversation translator for phones. Every model runs on the
device; the network is used only to download language packs, which can also be copied onto the
device by hand, and to link two phones directly on a local network. Android is the built and tested target; the Dart code stays platform-neutral so
iOS can follow ([decision 0004](_agents/decisions/0004-android-first-ios-later.md)).

## Pipeline

A cascade of small specialist models, one stage after another:

```
mic (16 kHz mono float) ─► VAD (Silero) ─► ASR (offline: TinyASR, FastConformer, Conformer; or streaming Nemotron)
        ▲                                            │ partial text ─► live caption
        │ muted while speaking                       ▼ final text at end of utterance
                                                     (Catalan: + punctuation and capitals)
   speaker ◄── TTS (Piper VITS / Kokoro) ◄── MT (Opus-MT Marian, direct or through English)
                one sentence at a time
```

- **Voice activity detection:** Silero VAD through sherpa-onnx. It decides when speech starts
  (the second of audio before it is fed to the recognizer too, so the first word is not cut;
  [decision 0036](_agents/decisions/0036-a-second-of-audio-before-speech-measured-on-whole-test-sets.md)) and when the utterance
  ends (0.8 s of silence by default; 0.5 or 1.3 s in the settings). A streaming recognizer then gets 0.8 s of silence padding (1.1 s with the
  0.5 s pause) so the last syllables are decoded, and a fresh stream is created for the next utterance.
- **Speech recognition:** every recognizer but Nemotron is offline and hears a whole buffer at a time:
  - **Russian, Ukrainian and Slovak** use TinyASR ([decision 0060](_agents/decisions/0060-tinyasr-recognizes-ukrainian-russian-and-slovak.md)), models of about 55 MB in memory that run in
    the library of the same name (`TinyAsrModel`, `lib/core/tinyasr/`; `TinyAsrDecoder`). Russian and Ukrainian share one model, told the language of
    each utterance. A pack holds the published `.gz` files, which are unpacked into native memory when the model loads. TinyASR looks for speech with a detector
    of its own and may answer with nothing.
  - **English, Spanish, French, German, Italian and Dutch** use offline NeMo FastConformer transducers of about 110 M parameters, which
    write capitals and punctuation: Parakeet-TDT 110M for English
    ([decision 0017](_agents/decisions/0017-quality-pass-recognizers-voices-and-memory-plan.md)) and NVIDIA's
    `stt_<language>_fastconformer_hybrid_large_pc` for the others, of which only the transducer branch is used
    ([decisions 0032](_agents/decisions/0032-nvidia-fastconformer-replaces-kroko.md)
    and [0033](_agents/decisions/0033-italian-dutch-russian-and-ukrainian.md)). Their weights are 8-bit; in the encoders of
    English, French, Dutch and Catalan the depthwise convolutions stay in float, which removes up to
    1.7 points of word errors and decodes faster
    ([decision 0035](_agents/decisions/0035-quality-over-speed-for-recognizers-and-translation.md)).
  - **Nemotron 3.5**, a streaming multilingual model (sherpa-onnx `OnlineRecognizer`, greedy search, as a beam hurt it), can replace them on devices
    with at least 6 GB of RAM (not for Catalan, which it lacks, nor Slovak, Russian and Ukrainian, where it is less accurate); the language is
    set per stream with the `language` option ([decision 0005](_agents/decisions/0005-speech-models-and-tiers.md)).

  Catalan uses an **offline** NeMo Conformer-Transducer (`OfflineRecognizer`, model type
  `nemo_transducer`, [decision 0016](_agents/decisions/0016-a-faster-recognizer-for-catalan.md)): `OfflineBufferedRecognizer` implements the same `StreamingRecognizer`
  interface by buffering the utterance's audio, re-decoding the buffer for a live caption at
  most once per 0.75 s of new audio and only while captions have taken less than a share of the time
  heard so far (a sixth, for Catalan a tenth), and decoding it
  once more at the end (or earlier, see below). All but Catalan decode an
  utterance longer than 8 s in windows (English loses no words with them, the other FastConformers a few tenths of a
  point, Catalan too much to use them): the tokens with 4 s of audio after them are committed, the
  buffer is cut 3 s before the first token that is not, and later decodes cover only that window;
  on a device that decodes such a window in more than 1.2 s (the 0.6 s the pause leaves and 0.6 s
  after it), the three numbers shrink in proportion, to half at the most
  ([decisions 0021](_agents/decisions/0021-decode-long-english-utterances-in-windows.md) and
  [0035](_agents/decisions/0035-quality-over-speed-for-recognizers-and-translation.md)). The segmenter ends
  utterances at 20 s
  ([decision 0010](_agents/decisions/0010-offline-recognizer-and-own-opus-mt-exports.md)).
  When the utterance has been quiet for 0.2 s (the detector still waits out its 0.8 s pause), the
  segmenter tells the recognizer to prepare its final text: the offline recognizers decode the
  buffer then, so the final text is ready when the detector ends the utterance; a streaming
  recognizer needs only 0.8 s of padding after the detector's own silence
  ([decision 0019](_agents/decisions/0019-final-text-without-waiting.md)). An offline recognizer hears 0.2 s of
  digital silence around every buffer it decodes (`SilencePaddedDecoder`), or it loses first and last words
  ([decision 0039](_agents/decisions/0039-silence-around-every-offline-decode.md)).
  The Catalan recognizer writes lower-case text without punctuation, so `PunctuatingRecognizer`
  runs a small int8 punctuation, truecasing and sentence-boundary model (`Punctuator`, our
  ONNX Runtime binding and SentencePiece) on the final text, which the turn then shows and
  translates ([decision 0018](_agents/decisions/0018-punctuation-for-catalan.md)).
- **Translation:** Opus-MT (Marian) models exported to ONNX, run through the ONNX Runtime library that
  sherpa-onnx already ships, called directly with `dart:ffi`. The tokenizer (SentencePiece unigram) and
  the greedy decoder are our own Dart code
  ([decision 0006](_agents/decisions/0006-opus-mt-onnx-through-our-own-ffi.md)). The decoder is a
  merged ONNX model: the first step runs without past key values, every later step feeds only the
  newest token plus the previous step's key/value cache (`use_cache_branch`). The pairs in
  `Catalog.directPairs` have direct models; other pairs without English pivot through English. Decoding
  stops when the output starts repeating a phrase, a known failure of greedy decoding on short
  inputs. Every model gets its text in the form of a written sentence, with a capital letter and a final
  mark (`asSentence`): given a bare word, some answer with figures they learnt by heart
  ([decision 0054](_agents/decisions/0054-every-model-gets-a-written-sentence.md)). English, Spanish, Catalan, French, German, Italian, Dutch and Russian use the tiny Opus-MT
  models (35 MB per direction), Slovak, Ukrainian and the direct pairs other than Catalan ↔ Spanish
  the base ones (about 100 MB), and so do Spanish → English and English ↔ German, which translate
  2.3 to 3.2 chrF points better with them; English → Ukrainian, Spanish → English, the tiny English → Spanish and, with half of the decoder's layers, English ↔ German are trained further by us; all are exported by us and hosted as GitHub release assets
  ([decisions 0015](_agents/decisions/0015-faster-translation.md),
  [0033](_agents/decisions/0033-italian-dutch-russian-and-ukrainian.md),
  [0035](_agents/decisions/0035-quality-over-speed-for-recognizers-and-translation.md) and
  [0042](_agents/decisions/0042-translation-models-trained-further.md),
  [0043](_agents/decisions/0043-spanish-and-english-trained-further.md)).
- **Speech synthesis:** sherpa-onnx `OfflineTts` with Piper VITS voices (fp32 files for English,
  Spanish and Catalan, [decision 0017](_agents/decisions/0017-quality-pass-recognizers-voices-and-memory-plan.md)); text is converted to phonemes
  with `piper_phonemize` (espeak-ng)
  ([decision 0007](_agents/decisions/0007-piper-voices-and-gpl-licence.md)), whose data `EspeakData` copies out of
  the assets behind the first screen ([decision 0052](_agents/decisions/0052-the-phonemizers-data-copied-by-our-own-code.md)). Most languages have a
  female and a male voice, chosen in the settings (`AppSettings.voice`, `Catalog.voiceFor`; Spanish's
  male voice is a speaker of the `sharvard` pack;
  [decision 0023](_agents/decisions/0023-a-female-and-a-male-voice-for-each-language.md)). Slovak,
  Italian and Ukrainian have a female voice only and Russian a male one, which they use whatever the
  setting ([decision 0033](_agents/decisions/0033-italian-dutch-russian-and-ukrainian.md)). Before synthesis the text goes
  through `normalizeForSpeech` (`lib/pipeline/speech_text.dart`), which writes out Slovak numbers,
  units and abbreviations that espeak-ng reads wrongly
  ([decision 0025](_agents/decisions/0025-slovak-and-catalan-without-training-what-worked.md)). Kokoro is not offered
  yet ([open questions](_agents/memory/open-questions.md)).

## Conversation rules

- **Split screen, one button per speaker.** The top half faces the other person (rotated 180°). The
  language of each half is fixed; only the [automatic mode](#automatic-mode) detects the language.
- **Mute per language.** Each half has a speaker button next to its language. Muting a language
  silences the voice that person would hear: what the other person says is still recognized,
  translated and shown, but not synthesized (`SpeakRequest.speak` is false, so its voice is not
  even loaded), and what is queued or playing for that half stops at once. The state lives in
  `ConversationController` for the session only. Linked, only this phone's half has the button.
  Hands-free hand-over happens after speech, so while a language is muted the speaker keeps the
  microphone.
- **Half-duplex.** While the app speaks, the microphone frames are dropped natively and the
  recognizer is reset afterwards, so the app never translates its own voice. A linked phone with
  headphones is the exception ([below](#two-linked-phones)), and so is the automatic mode with them.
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

## When something goes wrong

The conversation must not stay stuck and must not lose what was said, whatever overlaps or fails.

- **The last wish wins.** `ConversationController._listenTo` is the one way to listening; a later call, a stop or a
  failure ends an earlier one that still waits. `Microphone` runs one change of the recorder at a time towards what the phase says,
  `EngineSlot` holds one engine of each kind, and linking and the automatic mode change one after the other (`_changeMode`).
- **Interruptions** ([decision 0050](_agents/decisions/0050-audio-focus-and-interruptions.md)). The app holds Android's audio focus while
  it listens or speaks (`SoundFocus`, `AudioFocus.kt`). A call or an alarm pauses the conversation (`interrupted`), which goes on by
  itself; the sentence that was cut off is played again. Another app that takes the sound for good stops it, and it says so.
- **Failed parts** ([decision 0051](_agents/decisions/0051-a-failed-isolate-starts-again-and-low-memory.md)). A recorder that stops is
  started again, once in ten seconds. An isolate that dies is started again, once until it works; the caption that was on screen counts as
  said, and turns in flight are asked again from the sentence they were at.
- **Low memory** frees the models the current side does not use (`MemoryWatch.kt`, `ModelCache.trim`).
- **Problems are typed** (`ProblemKind`, `LinkProblem`): `lib/ui/problem_text.dart` says them in the person's language, and the original text
  goes to the log (`logProblem`), never what people said. `problem` keeps the phone from listening until the next start; `lastProblem` does not.
- **Tests with random events.** `test/conversation/random_events_test.dart` and `test/link/random_link_test.dart` throw random sequences of
  taps, speech, failures, calls and lost links at a simulated phone and at simulated phones on a simulated network, on a clock of their own
  (`test/support/virtual_time.dart`), and check rules such as "the microphone is on exactly while the phone listens". A failure prints its seed and the
  shortest sequence that still fails.

## Two linked phones

Two people can each use their own phone
([decision 0020](_agents/decisions/0020-two-phones-linked-on-the-local-network.md)). The link
screen (`lib/ui/link_screen.dart`) starts the `LinkService` (`lib/link/link_service.dart`), which:

- **Finds the other phone.** It listens on TCP port 47862 (or any free port) and announces itself
  with DNS-SD as `_tradai._tcp`, with its id, its model name and its person's language
  (`LocalLink.kt` through `NsdManager`, event channel `tradai/link`). Every 5 s it also probes the
  Wi-Fi gateway on that port, which is the other phone when this one is on its hotspot. A person can
  type the other phone's address instead (`addresses.dart`).
- **Pairs.** `LinkConnection` (`link_connection.dart`) runs the handshake (`handshake.dart`): the
  caller commits to its X25519 key before it sees the other's and reveals it afterwards; both derive
  the keys with HKDF-SHA256 and a six-digit code from the transcript. Both people compare the code
  and confirm it; until both have, nothing else passes. Frames are length-prefixed (`frames.dart`)
  and every message is sealed with ChaCha20-Poly1305 (`crypto/`), one key per direction with a
  counter nonce. Pings detect a silent network; after a drop the caller redials with a resume
  ticket for up to a minute, without a new code, while messages wait in an outbox. Final texts the other
  phone has not answered are sent again, as those sent before the silence was noticed are lost; a phone
  that knows one already only repeats its answer. Two phones
  calling each other at once keep the call of the phone with the smaller id.
- **Carries text** (`session_messages.dart`): the person's language (`profile`), whether they are
  talking and how loud (`speech`), whether the phone plays a translation on its loudspeaker
  (`aloud`), live captions (`partial`), the final text with its language, loudness and length
  (`final`), and what the listener's phone did with it (`heard`: the translation, done, failed or
  dropped).

`ConversationController.startLinked(link)` makes the controller one person's side: the bottom side
is this phone's person, the top side the other phone. It listens to its own person only; their
final text goes to the other phone instead of being translated here, and the `heard` reports fill
in the translation shown under it. The other person's final text becomes a top turn, translated
into this person's language and spoken. Nothing is handed over and the top side never listens.
Packs: `Catalog.linkedPacks` (the voice detector, this person's recognizer and voice, and the
translation from the other person's language).

- **Full duplex.** `AudioRoutes.kt` reports headphones (wired, USB, Bluetooth A2DP or LE, hearing
  aids) on the event channel `tradai/route`. With headphones the controller asks `TradaiAudio` to
  keep the microphone on while it plays (`setFullDuplex`), so the person can talk over the
  translation and stop it; without them the phone stays half-duplex. When the headphones go away
  (`ACTION_AUDIO_BECOMING_NOISY`) the clip that plays stops and the phone is half-duplex again.
- **Cross-talk guard** (`lib/conversation/cross_talk.dart`). In one room both phones hear both
  people. An utterance's loudness is the mean of the louder half of its frames' dBFS, counting the
  half second before the voice detector fired. A phone does not send an utterance when the other
  phone heard speech at least 8 dB louder during at least half of it, and drops a received one that
  it heard itself at least 8 dB louder. It ignores what it hears while the other phone plays a
  translation on its loudspeaker (`aloud`, for 20 s at most). While its person talks it says so
  every second with the loudness, which covers recognizers without live captions (Catalan).
- **Network.** While the link screen is open, `LocalLink.kt` holds a low-latency Wi-Fi lock and,
  when Wi-Fi is not the default network (a hotspot without internet while mobile data is on),
  binds the process to Wi-Fi, following network changes.

The protocol and the cryptography are pure Dart and run on a computer: `test/link/` runs the link
over real TCP on the loopback interface, and `two_phones_test.dart` two whole phones talking through
it with fake speech engines.

## Automatic mode

One screen for everybody (`lib/ui/automatic_screen.dart`,
[decision 0037](_agents/decisions/0037-an-automatic-mode-that-finds-out-the-language.md)): the settings hold one to three
`LanguageMapping`s (`AppSettings.mappings`), and what is said in a mapping's language is translated
into its target. `ConversationController.startAutomatic` turns it on; there are no sides (everything
runs as the bottom one) and nothing is handed over.

In the listen isolate `AutomaticRecognizer` takes the place of the recognizer behind the segmenter. It
keeps the utterance's audio and asks the `LanguageIdentifier` (ECAPA-TDNN on ONNX Runtime) which of the
mapped languages it is: first after about 1.5 s of speech, then every second until it is sure. Then the
audio so far goes to that language's recognizer, captions start, and `ListenLanguage` lets the speak
isolate load the direction. At the end (or in the pause, with the anticipated decode) the language is
checked again on up to 5 s of speech, and a changed answer is decoded by the other recognizer. Speech
in no mapped language gives `ListenOtherLanguage` and no text; a doubtful utterance under 3 s is
refused once, which the screen shows as "say it again".

Packs: `Catalog.automaticPacks`. Memory: `DeviceTier.automaticBudgets`; the identifier stays outside the
caches, and a recognizer that does not fit is loaded when its language is spoken.

## Processes and isolates

| Where | What runs there |
| --- | --- |
| Android `TradaiAudio` (Kotlin) | `AudioRecord` capture (16 kHz, mono, `VOICE_RECOGNITION` source, echo canceler when available), `AudioTrack` playback, half-duplex gating |
| Android `CaptureService` (Kotlin) | Foreground service of type `microphone` that keeps the process alive while capturing |
| Android `LocalLink` (Kotlin) | DNS-SD announcing and browsing (`NsdManager`), the Wi-Fi gateway, the Wi-Fi lock and network binding while linking |
| Android `AudioRoutes` (Kotlin) | Whether headphones are connected; stops the clip when they go away |
| Android `AudioFocus`, `MemoryWatch`, `MicPermission` (Kotlin) | Who has the phone's sound; whether memory runs low; whether the microphone was refused for good, and the way to the phone's settings |
| Main isolate (Dart) | UI, `ConversationController`, `LinkService` and its sockets, the platform bridge, downloads, espeak-ng data extraction |
| Listen isolate (Dart) | VAD + ASR, streaming or offline (sherpa-onnx, TinyASR via FFI); language identification in the automatic mode (ONNX Runtime via FFI) |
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
as the speak isolate keeps room for the larger of its two directions (`Catalog.directionNeed`: the
route's translation models and the target's voice), and the controller sends the result with
`setBudget` to both workers when the pair changes. Some models are loaded before they are needed: what the
person at the bottom needs while nothing happens, and the recognizer of who answers while the app speaks, if
it fits beside the current one ([decision 0059](_agents/decisions/0059-models-loaded-before-the-first-tap-and-the-answer.md)). The recognizers come first because nothing can load
one ahead of the speech it must hear, while the speak isolate loads a direction's models while its
speaker talks ([decision 0032](_agents/decisions/0032-nvidia-fastconformer-replaces-kroko.md)). The
larger direction always fits, even when that takes the listen isolate below its fixed share: a
direction that did not fit would load its models for every sentence
([decision 0035](_agents/decisions/0035-quality-over-speed-for-recognizers-and-translation.md)).
Example: two FastConformers (136 MB each) exceed the 245 MB share, and a Catalan pair adds the 36 MB
punctuation model to the 142 MB recognizer. On the standard tier every pair keeps both recognizers and its larger
direction loaded; 28 of the 45 pairs, English–Spanish and English–German among them, stay loaded whole, and 17, such as Spanish–German
and Slovak–Ukrainian, keep one translation direction at a time.

## Code layout

| Path | Contents |
| --- | --- |
| `lib/main.dart`, `lib/app/` | Entry point, `MaterialApp`, theme, startup, `AppServices` (device tier, budgets, stores), what the licences screen adds to the Dart packages (`licences.dart`; `sherpa_onnx_notices.dart` for the code inside sherpa-onnx, `tinyasr_notices.dart` for TinyASR's; ONNX Runtime's notices are the asset `assets/licences/onnxruntime-third-party-notices.txt`) |
| `lib/conversation/` | `ConversationController`, turns, and the ports it depends on (`AudioPort`, `ListenEngine`, `SpeakEngine`, `PartnerLink` for the other phone) with adapters to the workers; the cross-talk guard |
| `lib/link/` | The link between two phones: `LinkService`, `LinkConnection`, handshake, frames, session messages, the discovery port, addresses, and `crypto/` (SHA-256, HKDF, X25519, ChaCha20-Poly1305) |
| `lib/core/platform/` | `NativeBridge`: method channel `tradai/native`, event channels `tradai/mic`, `tradai/import`, `tradai/link`, `tradai/route`, `tradai/focus` and `tradai/memory` |
| `lib/core/ort/` | Minimal ONNX Runtime C API bindings (`dart:ffi`) and a `OrtSessionRunner` |
| `lib/core/tinyasr/` | TinyASR's C API (`dart:ffi`): loads a model from its `.gz` files and recognizes a buffer |
| `lib/core/storage/` | Settings as a JSON file; app directories |
| `lib/core/download/` | HTTP download (`dart:io`) that resumes, retries and checks the SHA-256, and `.tar.bz2` extraction |
| `lib/catalog/` | Languages, model packs (URLs, sizes, files, SHA-256), installer, store of installed packs and the running download |
| `lib/pipeline/translation/` | SentencePiece tokenizer, Marian ONNX translator (cached greedy decoding), pivot router |
| `lib/pipeline/punctuation/` | `Punctuator` (punctuation, capitals and sentence boundaries) |
| `lib/pipeline/` | Utterance segmenter, recognizers (streaming and offline), synthesizer, LRU model cache, sentence splitter, isolate workers |
| `lib/ui/` | Conversation screen, speaker panel (the language choice opens inside the panel so it rotates with it), the conversation view, its list (`conversation_list.dart`: the newest turn whole, no line cut in half; [decision 0047](_agents/decisions/0047-a-conversation-screen-read-from-across-the-table.md)) and the microphone button they share with the link and automatic screens, link screen, packs screen, settings and licences. `lib/ui/strings/`: the interface texts in each language ([decision 0030](_agents/decisions/0030-the-interface-in-the-languages-of-the-app.md)) |
| `android/app/src/main/kotlin/com/tradai/tradai/` | `MainActivity`, `TradaiAudio`, `CaptureService`, `DownloadService`, `PackImporter`, `LocalLink`, `AudioRoutes`, `AudioFocus`, `MemoryWatch`, `MicPermission` |
| `test/` | Unit tests (pure Dart) and opt-in model tests that need downloaded models |
| `tool/` | `fetch_packs.dart` (install packs on a computer, then copy them to the phone), `model_tests.sh`, `tinyasr/build.sh` (TinyASR's library from its source), `opus_mt/` (export of our Opus-MT models and the Python reference of the translation tests) |

## Language packs

Packs live in the app-specific external files directory
(`/sdcard/Android/data/com.tradai.tradai/files/packs/<pack-id>/`, the `packsDir` of `deviceInfo`). A
pack is installed when its folder holds the `.installed` marker written after a verified download
and extraction. The catalog with exact URLs and file names is `lib/catalog/catalog.dart`, the SHA-256
of each file `lib/catalog/digests.dart` (written by `tool/pack_digests.dart`).

`downloadFile` (`lib/core/download/downloader.dart`) resumes with HTTP ranges, compares the whole file
with its SHA-256 once, in an isolate, and tries again by itself: without end and with growing pauses
when the connection drops, a few times when the server is in trouble or a file is damaged, never when
that cannot help. `PackInstaller` installs one pack and knows what a download still takes
(`needs`: bytes to fetch and the free space at the worst moment); `PackStore` runs one download of
several packs and tells the interface its stage, fraction, time left and typed failure
([decision 0048](_agents/decisions/0048-downloads-that-check-themselves-and-go-on.md)). The packs
screen shows the languages with one button and one bar, and every pack under "Details"
(`packs_details.dart`, names in `pack_names.dart`). Before a download it compares the free space
(`NativeBridge.freeBytes`) with what is needed.

While a download runs, `BackgroundDownload` (`lib/ui/background_download.dart`) shows it in a
notification through `DownloadService.kt`, a foreground service of type `dataSync` that keeps the
app's process and network alive in the background; the download itself stays in Dart
([decision 0049](_agents/decisions/0049-downloads-go-on-in-the-background.md)).

Before a download of 50 MB or more started from the packs screen, the app asks the platform whether
the network its traffic uses (the one the process is bound to, else the default) is metered
(`NativeBridge.networkCost`, method `isUnmetered`): on a metered one the user chooses between
Download anyway and Cancel; when that is not known the download starts with softer advice
(`lib/ui/download_advice.dart`, [decision 0029](_agents/decisions/0029-advice-before-large-downloads-and-removing-unused-packs.md)).
`PackStore.obsolete` lists installed folders (with the marker) that are not in the catalog, which
the packs screen offers to delete under "No longer used"; nothing is deleted without a tap.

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

See [`_agents/decisions/`](_agents/decisions/README.md): 0002 Flutter, 0061 minimal dependencies (0003 before it),
0004 Android first, 0005 speech models and tiers, 0006 Opus-MT through our own FFI, 0007 Piper voices
and the GPL licence, 0008 pack delivery, 0009 Docker emulator for end-to-end tests, 0010 offline recognizer and our own Opus-MT exports,
0011 hands-free turn-taking, 0012 public repository, 0013 Chinese and Russian no longer offered,
0014 a streaming recognizer for Slovak, 0015 faster translation, 0016 a faster recognizer for Catalan,
0017 a quality pass (beam search, Parakeet, voices, memory plan), 0018 punctuation for Catalan,
0019 the final text without waiting, 0020 two phones linked on the local network,
0021 long English utterances decoded in windows, 0029 advice before large downloads and removing unused packs,
0035 quality over speed (float depthwise convolutions, base translation models, full windows),
0036 a second of audio before speech, measured on whole test sets,
0037 an automatic mode that finds out the language, 0038 its language identifier trained further, 0039 silence around every offline decode,
0040 base translation models without the words they never use, 0041 Dutch, Ukrainian and Italian recognizers trained further,
0042 translation models trained further, 0043 Spanish ↔ English trained further at the same size,
0044 recognizers trained with people talking behind the speaker, 0045 German ↔ English with three of the six decoder layers,
0050 audio focus and interruptions, 0051 a failed isolate starts again and unused models go when memory is low,
0055 a German recognizer that rehearses what it knew, 0056 a Spanish recognizer from the version under CC BY 4.0,
0060 TinyASR recognizes Ukrainian, Russian and Slovak.
