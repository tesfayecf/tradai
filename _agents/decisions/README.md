# Decision log

Significant decisions about how Tradai is built, and why. One file per decision, named
`NNNN-<title>.md`, written from [`TEMPLATE.md`](TEMPLATE.md).

Rules: decisions are **append-only**. A decision that changes is **superseded** by a new record
(set the old status to `Superseded by NNNN`); it is never edited or deleted. A change records its
significant decisions here before it is delivered. Rationale must come from evidence in the
repository or from the project owner; where it is unknown the record says "Rationale not
documented" and the item is listed in [`../memory/open-questions.md`](../memory/open-questions.md).

| ID | Title | Status | Date |
| --- | --- | --- | --- |
| [0001](0001-context-system-agents-docs-and-prds.md) | One context system: `AGENTS.md`, `_agents/`, `DEVELOP.md`, `ARCHITECTURE.md` | Accepted | 2026-12-06 |
| [0002](0002-flutter-for-android-and-ios.md) | Flutter for one Android and iOS code base | Accepted | 2026-12-06 |
| [0003](0003-minimal-dependencies-own-platform-code.md) | Minimal dependencies; platform code is our own | Superseded by 0061 | 2026-12-06 |
| [0004](0004-android-first-ios-later.md) | Android first; iOS later | Accepted | 2026-12-06 |
| [0005](0005-speech-models-and-tiers.md) | Speech models and device tiers | Accepted; languages superseded by 0013 | 2026-12-06 |
| [0006](0006-opus-mt-onnx-through-our-own-ffi.md) | Translation with Opus-MT ONNX models through our own ONNX Runtime FFI | Accepted; decoder and pivot superseded by 0015 | 2026-12-06 |
| [0007](0007-piper-voices-and-gpl-licence.md) | Piper voices with piper_phonemize; the app is GPL-3.0 | Accepted | 2026-12-06 |
| [0008](0008-pack-delivery-download-or-folder-import.md) | Packs are downloaded in the app or imported from a folder | Accepted; what counts as installed amended by 0015 | 2026-12-06 |
| [0009](0009-docker-emulator-for-end-to-end-tests.md) | End-to-end tests run on an Android emulator in Docker | Accepted | 2026-12-06 |
| [0010](0010-offline-recognizer-and-own-opus-mt-exports.md) | An offline recognizer for Catalan and Slovak, and our own Opus-MT exports | Accepted; Slovak's recognizer superseded by 0014, Catalan's by 0016, the exports by 0015 | 2026-12-06 |
| [0011](0011-hands-free-turn-taking-and-one-button-per-moment.md) | Hands-free turn-taking, and one button that does what the moment needs | Accepted | 2026-12-06 |
| [0012](0012-the-repository-is-public.md) | The repository is public | Accepted | 2026-12-07 |
| [0013](0013-chinese-and-russian-are-no-longer-offered.md) | Chinese and Russian are no longer offered | Accepted; Russian offered again by 0033 | 2026-12-07 |
| [0014](0014-a-streaming-recognizer-for-slovak.md) | A streaming recognizer for Slovak | Accepted | 2026-12-07 |
| [0015](0015-faster-translation.md) | Faster translation: a key/value cache, tiny models and direct pairs | Accepted; the Xenova models of point 4 superseded by 0033, Spanish → English's tiny model by a base model in 0035 | 2026-12-07 |
| [0016](0016-a-faster-recognizer-for-catalan.md) | A faster recognizer for Catalan | Accepted | 2026-12-07 |
| [0017](0017-quality-pass-recognizers-voices-and-memory-plan.md) | A quality pass: beam search, Parakeet for English, better voices, a memory plan | Accepted | 2026-12-08 |
| [0018](0018-punctuation-for-catalan.md) | Punctuation and capitals for Catalan text before translation | Accepted | 2026-12-08 |
| [0019](0019-final-text-without-waiting.md) | The final text without waiting: decode in the pause, shorter padding, adaptive captions | Accepted | 2026-12-08 |
| [0020](0020-two-phones-linked-on-the-local-network.md) | Two phones linked on the local network | Accepted | 2026-12-08 |
| [0021](0021-decode-long-english-utterances-in-windows.md) | Long English utterances are decoded in windows, and offline captions cost less | Accepted; windows extended to Spanish, French and German by 0032, their decode budget raised by 0035 | 2026-12-08 |
| [0022](0022-a-listening-mode-for-many-voices-and-languages.md) | A listening mode for many voices and languages | Proposed | 2026-12-10 |
| [0023](0023-a-female-and-a-male-voice-for-each-language.md) | A female and a male voice for each language | Accepted; the voices superseded by 0026, one voice per language allowed by 0033 | 2026-12-10 |
| [0024](0024-xnnpack-and-quantization-of-the-translation-models.md) | XNNPACK is not available, and the translation models stay as they are | Accepted | 2026-12-11 |
| [0025](0025-slovak-and-catalan-without-training-what-worked.md) | Improving Slovak without training: text for the voice, yes; punctuation and denoising, no | Accepted | 2026-12-11 |
| [0026](0026-voices-whose-whole-licence-chain-allows-commercial-use.md) | Voices whose whole licence chain allows commercial use | Accepted; the voices of 0023 superseded | 2026-12-12 |
| [0027](0027-licences-of-the-models-and-native-libraries.md) | Licences of the models and native libraries, audited, and what the licences page shows | Accepted; two open items closed by 0028, the training-data question by 0031, Kroko replaced by 0032 | 2026-12-12 |
| [0028](0028-notices-of-the-code-inside-the-native-libraries.md) | The licences page shows the notices of the code inside the native libraries | Accepted | 2026-12-12 |
| [0029](0029-advice-before-large-downloads-and-removing-unused-packs.md) | Advice before large downloads, and removing packs nothing uses | Accepted | 2026-12-12 |
| [0030](0030-the-interface-in-the-languages-of-the-app.md) | The interface in the languages of the app | Accepted; extended to ten languages by 0033 | 2026-12-12 |
| [0031](0031-a-publishers-model-licence-is-enough.md) | A publisher's model licence is enough; training-data terms do not bind the app | Accepted | 2026-12-12 |
| [0032](0032-nvidia-fastconformer-replaces-kroko.md) | NVIDIA's FastConformer replaces Kroko for Spanish, French and German | Accepted; the split of a pair whose recognizers do not fit amended by 0035 | 2026-12-12 |
| [0033](0033-italian-dutch-russian-and-ukrainian.md) | Italian, Dutch, Russian and Ukrainian, tiny models for French and German, and direct pairs | Accepted; German's tiny models replaced by base models in 0035 | 2026-12-12 |
| [0034](0034-a-price-on-google-play-first-ads-perhaps-later.md) | A price on Google Play first; ads perhaps later | Accepted | 2026-12-14 |
| [0035](0035-quality-over-speed-for-recognizers-and-translation.md) | Quality over speed: recognizer encoders with float depthwise convolutions, base translation models for Spanish → English and English ↔ German, and full windows on slower phones | Accepted | 2026-12-15 |
| [0036](0036-a-second-of-audio-before-speech-measured-on-whole-test-sets.md) | A second of audio before speech, measured on whole test sets | Accepted | 2026-12-16 |
| [0037](0037-an-automatic-mode-that-finds-out-the-language.md) | An automatic mode that finds out the language | Accepted | 2026-12-24 |
| [0038](0038-the-language-identifier-trained-further.md) | The language identifier, trained further on the app's languages | Proposed | 2026-12-25 |
| [0039](0039-silence-around-every-offline-decode.md) | Silence around every offline decode | Proposed | 2026-12-25 |
| [0040](0040-base-translation-models-without-the-words-they-never-use.md) | Base translation models without the words they never use | Proposed | 2026-12-25 |
| [0041](0041-dutch-ukrainian-and-italian-recognizers-trained-further.md) | Dutch, Ukrainian and Italian recognizers trained further | Accepted | 2026-12-26 |
| [0042](0042-translation-models-trained-further.md) | Translation models trained further with a larger teacher | Accepted | 2026-12-26 |
| [0043](0043-spanish-and-english-trained-further.md) | Spanish ↔ English trained further at the same size | Accepted | 2026-12-27 |
| [0044](0044-recognizers-trained-with-people-talking-behind.md) | Recognizers trained with people talking behind the speaker | Accepted | 2026-12-27 |
| [0045](0045-german-and-english-with-three-decoder-layers.md) | German ↔ English with three of the six decoder layers | Accepted | 2026-12-27 |
| [0046](0046-every-training-run-is-recorded.md) | Every training run is recorded in the repository, on fixed versions of its data | Accepted | 2026-12-27 |
| [0047](0047-a-conversation-screen-read-from-across-the-table.md) | A conversation screen read from across the table | Accepted | 2026-12-27 |
| [0048](0048-downloads-that-check-themselves-and-go-on.md) | Downloads that check themselves and go on by themselves | Accepted | 2026-12-27 |
| [0049](0049-downloads-go-on-in-the-background.md) | Downloads go on in the background, in a foreground service of our own | Accepted | 2026-12-27 |
| [0050](0050-audio-focus-and-interruptions.md) | The conversation holds the phone's sound, and waits for calls and alarms | Accepted | 2026-12-27 |
| [0051](0051-a-failed-isolate-starts-again-and-low-memory.md) | A failed isolate starts again by itself, and unused models go when memory is low | Accepted | 2026-12-27 |
| [0052](0052-the-phonemizers-data-copied-by-our-own-code.md) | The phonemizer's data is copied by our own code, behind the first screen | Accepted | 2026-12-27 |
| [0053](0053-flutters-own-widgets-in-the-languages-of-the-app.md) | Flutter's own widgets speak the languages of the app | Accepted | 2026-12-27 |
| [0054](0054-every-model-gets-a-written-sentence.md) | Every translation model gets a written sentence | Accepted | 2026-12-27 |
| [0055](0055-a-german-recognizer-that-rehearses-what-it-knew.md) | A German recognizer that rehearses what it knew | Accepted | 2026-12-29 |
| [0056](0056-a-spanish-recognizer-from-the-version-under-cc-by.md) | A Spanish recognizer from the version under CC BY 4.0 | Accepted | 2026-12-29 |
| [0058](0058-the-icon-is-one-voice-across-the-line.md) | The icon is one voice across the line | Accepted | 2026-12-29 |
| [0059](0059-models-loaded-before-the-first-tap-and-the-answer.md) | Models are loaded before the first tap, and the other person's recognizer before their turn | Accepted | 2026-12-30 |
| [0060](0060-tinyasr-recognizes-ukrainian-russian-and-slovak.md) | TinyASR recognizes Ukrainian, Russian and Slovak | Accepted | 2026-12-31 |
| [0061](0061-tinyasr-is-a-sixth-library.md) | TinyASR is a sixth library, built from its source | Accepted | 2026-12-31 |
