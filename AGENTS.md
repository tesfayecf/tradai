# AGENTS.md

The entry point for any AI coding agent (Claude Code, Codex, Cursor, Aider and others) working in this
repository. It is tool-agnostic. Read it in full, then follow the links for detail. Keep it short and
accurate: update it in the same change that makes it wrong.

## Project overview

Tradai is an offline conversation translator for two people sharing one phone: voice detection →
streaming speech recognition → translation → speech synthesis, all on the device, with a split screen
and one button per speaker. Two people can also link their own phones on the local network and hear
each other in headphones. It targets budget Android phones with 4 GB of RAM; iOS comes later.
High-risk areas: the hand-written ONNX Runtime FFI binding (`lib/core/ort/ort_api.dart`: a wrong
function index or a leaked buffer crashes or corrupts memory), the Marian tokenizer and decoder
(`lib/pipeline/translation/`: a subtle change silently degrades every translation), the catalog
(`lib/catalog/catalog.dart`: a wrong file name breaks a language on every phone), and the link's
cryptography (`lib/link/crypto/`, `lib/link/handshake.dart`: a wrong key schedule or a reused nonce
silently removes the protection).

## Key facts

- Flutter 3.50.2 / Dart 3.14.2 app, Android first ([decision 0004](_agents/decisions/0004-android-first-ios-later.md)).
  Package `tradai`, application id `com.tradai.tradai`.
- Six dependencies only: the packages `sherpa_onnx`, `piper_phonemize`, `archive`, `ffi`, `material_ui`, and TinyASR's
  library, which `tool/tinyasr/build.sh` builds from its source. Everything
  else is our own code ([decision 0061](_agents/decisions/0061-tinyasr-is-a-sixth-library.md)).
- Platform code is ours: Kotlin in `android/app/src/main/kotlin/com/tradai/tradai/` behind the method
  channel `tradai/native` and the event channels `tradai/mic`, `tradai/import`, `tradai/link` (phones
  found on the network), `tradai/route` (headphones), `tradai/focus` (who has the phone's sound) and
  `tradai/memory` (memory runs low) (`lib/core/platform/native_bridge.dart`).
- Models run in two isolates: listen (VAD + ASR) and speak (translation + TTS)
  (`lib/pipeline/listen_worker.dart`, `lib/pipeline/speak_worker.dart`), behind an LRU byte budget.
- Translation uses Opus-MT ONNX models through ONNX Runtime, loaded from the copy sherpa-onnx ships,
  with our own tokenizer and greedy decoder ([decision 0006](_agents/decisions/0006-opus-mt-onnx-through-our-own-ffi.md)),
  which reuses a key/value cache through a merged decoder. Every model is our own export: tiny models
  wherever Helsinki-NLP has one, except base models for Spanish → English and English ↔ German, which
  translate clearly better, with direct pairs (`Catalog.directPairs`) where one model is faster
  and smaller than the route through English
  ([decisions 0015](_agents/decisions/0015-faster-translation.md),
  [0033](_agents/decisions/0033-italian-dutch-russian-and-ukrainian.md) and
  [0035](_agents/decisions/0035-quality-over-speed-for-recognizers-and-translation.md)). Catalan uses an offline NeMo Conformer
  ([decision 0016](_agents/decisions/0016-a-faster-recognizer-for-catalan.md)). Russian and Ukrainian (one model) and Slovak
  use TinyASR, which runs in its own library (`lib/core/tinyasr/`), and English the offline Parakeet ([decision 0060](_agents/decisions/0060-tinyasr-recognizes-ukrainian-russian-and-slovak.md)). Nemotron is the only streaming recognizer left (greedy search). Catalan text gets punctuation
  from a small model, and the listen and speak memory budgets follow the pair
  ([decisions 0017 and 0018](_agents/decisions/0017-quality-pass-recognizers-voices-and-memory-plan.md)).
  Spanish, French, German, Italian and Dutch use NVIDIA's offline FastConformers
  (CC BY 4.0, all our own exports). All but Catalan are decoded in windows, and
  the memory plan keeps both recognizers of a pair first
  ([decisions 0032](_agents/decisions/0032-nvidia-fastconformer-replaces-kroko.md) and 0033), after
  the larger translation direction. The encoders of English, French, Dutch and Catalan keep their
  depthwise convolutions in float (decision 0035).
- Piper voices need phonemes from `piper_phonemize`; sherpa-onnx 2.0 ignores `dataDir`
  ([decision 0007](_agents/decisions/0007-piper-voices-and-gpl-licence.md)). The app is GPL-3.0-or-later.
- The toolchain is self-contained in `.sdk/` (Flutter, Android SDK, JDK, pub cache, Gradle home):
  always `. tool/env.sh` first; never use or install SDKs in the home folder.
- Language packs are downloaded at run time into the app's external files folder, never bundled (the only bundled asset is a licence text); offline
  they are imported from a folder the user picks (`PackImporter.kt`), not `adb push`ed.
- Two phones link over TCP on a shared Wi-Fi network or a hotspot, found by DNS-SD, with no server
  (`lib/link/`, [decision 0020](_agents/decisions/0020-two-phones-linked-on-the-local-network.md)):
  our own pure-Dart X25519 and ChaCha20-Poly1305, a six-digit code both people compare, and text
  only: each phone recognizes its own person and the other phone translates and speaks. With
  headphones the microphone stays on while the translation plays.
- The automatic mode (`lib/ui/automatic_screen.dart`) finds out which of up to three mapped languages
  each utterance is in, with SpeechBrain's ECAPA identifier, trained further by us (`lib/pipeline/language_identifier.dart`,
  `automatic_recognizer.dart`), and refuses the others ([decision 0037](_agents/decisions/0037-an-automatic-mode-that-finds-out-the-language.md)).

## Quick start for agents

```bash
tool/setup_sdk.sh                                 # once: toolchain into .sdk/ (git-ignored)
. tool/env.sh                                     # every shell: use only the project's .sdk/
flutter pub get
flutter analyze                                   # must report no issues
flutter test                                      # model tests skip without packs
tool/model_tests.sh <packs-dir>                   # with real models (see DEVELOP.md)
node cmd/check-docs.mjs                           # context docs: links, PRD rule, index
flutter build apk --release --split-per-abi       # Android release APKs
tool/emulator.sh build && tool/e2e/run.sh <packs-dir>   # end-to-end on the Docker emulator
```

The full gate is in [`run-the-quality-gate.md`](_agents/workflows/run-the-quality-gate.md); all
commands are in [`DEVELOP.md`](DEVELOP.md).

## Repository map

| Path | What is there |
| --- | --- |
| `lib/app/` | App widget, startup, `AppServices` and `AppScope` |
| `lib/conversation/` | `ConversationController` and the ports it depends on (audio, listen, speak, the other phone); the cross-talk guard |
| `lib/link/` | Link between two phones: discovery port, handshake, encrypted connection, `LinkService`, session messages, our own cryptography |
| `lib/ui/` | Conversation screen, speaker panel, link and automatic screens, packs and settings screens |
| `lib/ui/strings/` | Every text of the interface in every language of the app (`AppStrings`, one class per language), the interface language and its scope |
| `lib/pipeline/punctuation/` | Punctuation, truecasing and sentence boundaries for Catalan text |
| `lib/pipeline/` | Isolate workers, recognizer, synthesizer, segmenter, model cache, sentence splitter |
| `lib/pipeline/translation/` | SentencePiece tokenizer, Marian translator (cached greedy decoding), pivot routing |
| `lib/core/ort/` | ONNX Runtime C API binding |
| `lib/core/tinyasr/` | TinyASR C API binding |
| `lib/core/platform/` | Native bridge |
| `lib/core/download/`, `lib/core/storage/` | Download that resumes, retries and checks the SHA-256, `.tar.bz2` extraction; settings file |
| `lib/catalog/` | Catalog of languages and packs, the SHA-256 of their files, installer, pack store |
| `assets/licences/` | The one bundled asset: ONNX Runtime's `ThirdPartyNotices.txt`, shown on the licences page (a licence text, not a model; [decision 0028](_agents/decisions/0028-notices-of-the-code-inside-the-native-libraries.md)) |
| `android/` | Gradle config, manifest, Kotlin audio, foreground service, pack import, network discovery and headphones |
| `ios/` | Generated by `flutter create`; not maintained yet |
| `test/` | Unit, widget and opt-in model tests, mirroring `lib/` |
| `tool/` | `setup_sdk.sh` and `env.sh` (toolchain in `.sdk/`), `fetch_packs.dart` (install packs on a computer), `pack_digests.dart` (the SHA-256 of what the catalog downloads), `link_peer.dart` (a computer plays the other linked phone), `model_tests.sh`, `tinyasr/` (builds TinyASR's library), `opus_mt/`, `nemo/`, `punct/` and `lid/` (model export and training), `kaggle.sh` and `training/` (training runs and [their log](tool/training/README.md)), `licences/` and `upload_release_licences.sh` (licence files of our releases), `bench/` (model benchmarks), `emulator.sh` and `emulator/` (Docker emulator), `store/` (images of the Play listing), `e2e/` (end-to-end test) |
| `store/` | The Google Play listing: texts, answers to the Console's forms, images, and the brand proposals ([`README.md`](store/README.md)); the images are drawn by `tool/store/render.mjs` |
| `docs/privacy/` | The privacy policy, a web page of its own; it must change with what the app stores, sends or requests |
| `cmd/` | `check-docs.mjs` |
| `_agents/` | Project memory, decision records, PRDs, workflows (index below) |
| `.claude/` | Claude Code settings and command pointers only: no project knowledge |

## Context index

Everything in [`_agents/`](_agents/README.md). Read the file when the "when" column applies.

### Memory (`_agents/memory/`)

| File | Contains | Read when |
| --- | --- | --- |
| [`project-context.md`](_agents/memory/project-context.md) | What the app is, users, status, non-goals | Starting on the project; deciding whether something belongs in it |
| [`conventions.md`](_agents/memory/conventions.md) | Dart, Kotlin, test, git and documentation habits | Before writing code or tests |
| [`lessons-learned.md`](_agents/memory/lessons-learned.md) | What went wrong before and what it taught | Before touching TTS, ASR, the tokenizer or the toolchain |
| [`open-questions.md`](_agents/memory/open-questions.md) | Deferred work, unverified behaviour | Before starting a feature; when you find a bug you will not fix |

### Decisions (`_agents/decisions/`, append-only)

Index and rules: [`README.md`](_agents/decisions/README.md); template: [`TEMPLATE.md`](_agents/decisions/TEMPLATE.md).

| Record | Read before |
| --- | --- |
| [0001 context system](_agents/decisions/0001-context-system-agents-docs-and-prds.md) | Changing where documentation or agent instructions live |
| [0002 Flutter](_agents/decisions/0002-flutter-for-android-and-ios.md) | Changing the framework or adding a platform |
| [0003 minimal dependencies](_agents/decisions/0003-minimal-dependencies-own-platform-code.md) | Superseded by 0061 |
| [0004 Android first](_agents/decisions/0004-android-first-ios-later.md) | Working on iOS |
| [0005 speech models and tiers](_agents/decisions/0005-speech-models-and-tiers.md) | Changing recognizers, VAD, tiers or the memory budget |
| [0006 Opus-MT through our FFI](_agents/decisions/0006-opus-mt-onnx-through-our-own-ffi.md) | Changing translation or the ONNX Runtime binding |
| [0007 Piper and GPL](_agents/decisions/0007-piper-voices-and-gpl-licence.md) | Changing voices, the phonemizer or the licence |
| [0008 pack delivery](_agents/decisions/0008-pack-delivery-download-or-folder-import.md) | Changing how packs are downloaded, imported or marked installed |
| [0009 Docker emulator](_agents/decisions/0009-docker-emulator-for-end-to-end-tests.md) | Changing the emulator image or the end-to-end tests |
| [0010 offline recognizer, own exports](_agents/decisions/0010-offline-recognizer-and-own-opus-mt-exports.md) | Touching Catalan or Slovak, the offline recognizer, or the Opus-MT exports |
| [0011 hands-free turn-taking](_agents/decisions/0011-hands-free-turn-taking-and-one-button-per-moment.md) | Changing how turns start and end, the microphone button, the pause or the conversation hints |
| [0012 public repository](_agents/decisions/0012-the-repository-is-public.md) | Changing the repository's visibility or where the Catalan and Slovak models are hosted |
| [0013 no Chinese or Russian](_agents/decisions/0013-chinese-and-russian-are-no-longer-offered.md) | Adding or removing a language, or adding a multi-target translation model |
| [0014 Slovak streaming recognizer](_agents/decisions/0014-a-streaming-recognizer-for-slovak.md) | Changing the Slovak recognizer or comparing recognizers (`tool/bench/`) |
| [0015 faster translation](_agents/decisions/0015-faster-translation.md) | Changing translation models, pairs, the decoder or the Opus-MT exports |
| [0016 Catalan recognizer](_agents/decisions/0016-a-faster-recognizer-for-catalan.md) | Changing the Catalan recognizer or the offline recognizer path |
| [0017 quality pass](_agents/decisions/0017-quality-pass-recognizers-voices-and-memory-plan.md) | Changing the English recognizer, beam search, the voices or the memory budgets |
| [0018 Catalan punctuation](_agents/decisions/0018-punctuation-for-catalan.md) | Changing the punctuation model or what text the turns show |
| [0019 final text without waiting](_agents/decisions/0019-final-text-without-waiting.md) | Changing the segmenter, the padding, the caption interval or anything that adds to the wait for the final text |
| [0020 two linked phones](_agents/decisions/0020-two-phones-linked-on-the-local-network.md) | Changing the link between two phones, its discovery, protocol or cryptography, full duplex or the cross-talk guard |
| [0021 long English utterances in windows](_agents/decisions/0021-decode-long-english-utterances-in-windows.md) | Changing how an offline recognizer decodes a long utterance, its caption share, or enabling windows for another model |
| [0022 many voices and languages](_agents/decisions/0022-a-listening-mode-for-many-voices-and-languages.md) | Building or changing the room mode, speaker or language identification, or voices per speaker |
| [0023 female and male voices](_agents/decisions/0023-a-female-and-a-male-voice-for-each-language.md) | Changing a voice, the voice setting, or adding a speaker to a pack |
| [0024 XNNPACK and quantization](_agents/decisions/0024-xnnpack-and-quantization-of-the-translation-models.md) | Enabling an ONNX Runtime execution provider, changing the quantization of a model, or `tool/bench/ort_bench.dart` |
| [0025 Slovak without training](_agents/decisions/0025-slovak-and-catalan-without-training-what-worked.md) | Changing the text a voice reads, Slovak punctuation, or putting a denoiser or a level normalizer in front of a recognizer |
| [0026 voices and their licences](_agents/decisions/0026-voices-whose-whole-licence-chain-allows-commercial-use.md) | Adding or changing a voice, or anything monetization or licensing depends on |
| [0027 licences of the models and native libraries](_agents/decisions/0027-licences-of-the-models-and-native-libraries.md) | Adding or changing any model pack or native library, the licences page, or anything monetization depends on |
| [0028 notices of the native libraries](_agents/decisions/0028-notices-of-the-code-inside-the-native-libraries.md) | Updating `sherpa_onnx` or ONNX Runtime, or changing what the licences page shows for the native libraries |
| [0029 large downloads and unused packs](_agents/decisions/0029-advice-before-large-downloads-and-removing-unused-packs.md) | Changing the Wi-Fi advice, the size threshold, or how packs the catalog dropped are listed and deleted |
| [0030 the interface in the languages of the app](_agents/decisions/0030-the-interface-in-the-languages-of-the-app.md) | Adding or changing any text the person reads, the interface language setting, or adding a language |
| [0031 a publisher's licence is enough](_agents/decisions/0031-a-publishers-model-licence-is-enough.md) | Judging a model by the data it was trained on, or adding a model whose card names unclear data |
| [0032 FastConformer replaces Kroko](_agents/decisions/0032-nvidia-fastconformer-replaces-kroko.md) | Changing the Spanish, French or German recognizer, the windows of an offline recognizer, or how the memory plan splits a pair that does not fit |
| [0033 Italian, Dutch, Russian and Ukrainian](_agents/decisions/0033-italian-dutch-russian-and-ukrainian.md) | Adding a language, a direct translation pair or a language with one voice, or changing the French and German translation models |
| [0034 a price on Google Play](_agents/decisions/0034-a-price-on-google-play-first-ads-perhaps-later.md) | Changing the price, adding ads, an in-app purchase or donations, or anything about how the app is sold or tested on Play |
| [0035 quality over speed](_agents/decisions/0035-quality-over-speed-for-recognizers-and-translation.md) | Changing the quantization of a recognizer, choosing a tiny or a base translation model, the windows' decode budget, or how the memory plan splits a pair |
| [0036 a second of audio before speech](_agents/decisions/0036-a-second-of-audio-before-speech-measured-on-whole-test-sets.md) | Changing the pre-roll, the detector's settings or what audio an offline recognizer decodes, or benchmarking the pipeline's word errors (`final_latency.dart`) |
| [0037 automatic mode](_agents/decisions/0037-an-automatic-mode-that-finds-out-the-language.md) | Changing the automatic mode, the language identifier or its thresholds, or how many mappings it takes |
| [0038 the identifier trained further](_agents/decisions/0038-the-language-identifier-trained-further.md) | Training or exporting the language identifier, changing `LanguageGuess`'s limits, or replacing a pack's files with others of the same size |
| [0039 silence around every offline decode](_agents/decisions/0039-silence-around-every-offline-decode.md) | Changing what audio an offline recognizer decodes, or comparing recognizers through the pipeline |
| [0040 base translation models without unused words](_agents/decisions/0040-base-translation-models-without-the-words-they-never-use.md) | Exporting, trimming or replacing a base translation model, or its word lists |
| [0041 Dutch, Ukrainian and Italian trained further](_agents/decisions/0041-dutch-ukrainian-and-italian-recognizers-trained-further.md) | Training a recognizer further, choosing its training or test recordings, or changing the Dutch, Ukrainian or Italian recognizer |
| [0042 translation models trained further](_agents/decisions/0042-translation-models-trained-further.md) | Training a translation model further, choosing its teacher, its text or its tests, or changing the English → Ukrainian model |
| [0043 Spanish ↔ English trained further](_agents/decisions/0043-spanish-and-english-trained-further.md) | Changing the Spanish–English models, or releasing any model retrained at the same size (it needs a new pack id) |
| [0044 people talking behind the speaker](_agents/decisions/0044-recognizers-trained-with-people-talking-behind.md) | Training or releasing a recognizer (what it must be tested on), or changing the Dutch, Ukrainian or Italian one |
| [0045 German ↔ English with three decoder layers](_agents/decisions/0045-german-and-english-with-three-decoder-layers.md) | Changing the German translation models, or making a base translation model smaller |
| [0046 every training run is recorded](_agents/decisions/0046-every-training-run-is-recorded.md) | Training or measuring a model on Kaggle, changing `tool/kaggle.sh` or a `*_kaggle.py` script, or adding training data |
| [0047 read from across the table](_agents/decisions/0047-a-conversation-screen-read-from-across-the-table.md) | Changing the conversation screen, how its text is sized or scrolled, the menu between the halves, or the colours |
| [0048 downloads that check themselves](_agents/decisions/0048-downloads-that-check-themselves-and-go-on.md) | Changing a URL or a release of the catalog, how downloads retry, resume or are checked, the free space check, or the packs screen |
| [0049 downloads in the background](_agents/decisions/0049-downloads-go-on-in-the-background.md) | Changing `DownloadService.kt`, a foreground service, its notification or its permission, or `targetSdk` |
| [0050 audio focus](_agents/decisions/0050-audio-focus-and-interruptions.md) | Changing what happens during a call, an alarm or music, the capture service, or when the app holds the phone's sound |
| [0051 a failed isolate starts again](_agents/decisions/0051-a-failed-isolate-starts-again-and-low-memory.md) | Changing how the workers report failures or end, how the controller starts them, or what is freed when memory is low |
| [0052 the phonemizer's data](_agents/decisions/0052-the-phonemizers-data-copied-by-our-own-code.md) | Upgrading `piper_phonemize`, or changing what the app does before its first screen |
| [0053 Flutter's own widgets](_agents/decisions/0053-flutters-own-widgets-in-the-languages-of-the-app.md) | Using a widget of Flutter's that shows or speaks a text of its own, or adding a language |
| [0054 every model gets a written sentence](_agents/decisions/0054-every-model-gets-a-written-sentence.md) | Changing what text goes into a translation model, the sentence splitter, or testing a translation model |
| [0055 German recognizer with rehearsal](_agents/decisions/0055-a-german-recognizer-that-rehearses-what-it-knew.md) | Training a recognizer that NVIDIA trained on data we lack, or changing the German one |
| [0056 Spanish recognizer under CC BY 4.0](_agents/decisions/0056-a-spanish-recognizer-from-the-version-under-cc-by.md) | Changing the Spanish recognizer, or taking a model from somebody else's conversion |
| [0058 the icon](_agents/decisions/0058-the-icon-is-one-voice-across-the-line.md) | Changing the launcher icon, the notification icon, the brand colours or the Play images |
| [0059 models loaded ahead](_agents/decisions/0059-models-loaded-before-the-first-tap-and-the-answer.md) | Changing when models are loaded, or what the app does while nothing happens |
| [0060 TinyASR](_agents/decisions/0060-tinyasr-recognizes-ukrainian-russian-and-slovak.md) | Changing the Russian, Ukrainian or Slovak recognizer, or trying TinyASR, Peel Listen 1 or another candidate for a language |
| [0061 a sixth library](_agents/decisions/0061-tinyasr-is-a-sixth-library.md) | Adding any package, Gradle library, native library or pod, or updating TinyASR |

### PRDs (`_agents/prds/`, immutable, historical)

[`README.md`](_agents/prds/README.md) is the index with dates and status. Read a PRD only to
understand the intent behind a past change, never to learn current behavior:
[`2026-12-06-offline-speech-translator-app.md`](_agents/prds/2026-12-06-offline-speech-translator-app.md),
[`2026-12-06-scope-minimal-dependencies-android-first.md`](_agents/prds/2026-12-06-scope-minimal-dependencies-android-first.md).

### Workflows (`_agents/workflows/`)

Index: [`README.md`](_agents/workflows/README.md).

| File | Read when |
| --- | --- |
| [`add-a-language.md`](_agents/workflows/add-a-language.md) | You add or change a language or a pack |
| [`add-a-decision-record.md`](_agents/workflows/add-a-decision-record.md) | You make a significant decision |
| [`run-the-quality-gate.md`](_agents/workflows/run-the-quality-gate.md) | You are about to commit |
| [`deliver-a-change-by-pull-request.md`](_agents/workflows/deliver-a-change-by-pull-request.md) | You are about to open a pull request |

## Human-oriented documents

- [`README.md`](README.md): what the app does, language packs, build, licence.
- [`DEVELOP.md`](DEVELOP.md): toolchain, running, tests (including model tests), definition of done.
- [`ARCHITECTURE.md`](ARCHITECTURE.md): pipeline, isolates, memory budget, code layout.
- [`ROADMAP.md`](ROADMAP.md): the steps to monetization and which are done.
- [`store/play-console.md`](store/play-console.md): what to enter in the Google Play Console, and why.

## Working rules

1. **The app must build and all tests must pass after every change**
   ([quality gate](_agents/workflows/run-the-quality-gate.md)); run the model tests when you touch
   `lib/core/ort/`, `lib/pipeline/` or `lib/catalog/`.
2. **Deliver by pull request** against `master`
   ([workflow](_agents/workflows/deliver-a-change-by-pull-request.md)).
3. **Record every significant decision** in `_agents/decisions/` before the change is delivered.
4. **Update project memory** in `_agents/` (and `ARCHITECTURE.md`, `README.md`) in the same change
   that makes it outdated, and tick a step in [`ROADMAP.md`](ROADMAP.md) in the change that completes it.
5. **PRDs are historical snapshots**: they live only in `_agents/prds/`, are never edited except for
   typos, and are never referenced from code, tests, scripts, configuration or comments.
6. **No new dependency** without superseding [decision 0061](_agents/decisions/0061-tinyasr-is-a-sixth-library.md).
7. **Never guess a model file name, URL or API.** Read the archive listing or the package source;
   translation changes must keep matching the Python reference.
8. **Nothing goes to a server.** No analytics, no cloud fallback; the network is used only to
   download packs and to link two phones directly on the local network
   ([decision 0020](_agents/decisions/0020-two-phones-linked-on-the-local-network.md)).
9. **Never invent rationale.** If a reason is not in the repository or from the owner, write
   "Rationale not documented" and add an entry to `_agents/memory/open-questions.md`.
10. **One home per fact.** Link instead of copying between `README.md`, `DEVELOP.md`, `_agents/` and
    `ARCHITECTURE.md`.
