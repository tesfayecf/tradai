# Open questions, deferred work and technical debt

Current as of 2026-12-06. Add an entry when a decision record says "Rationale not documented", when
work is deferred, or when you find debt. Remove an entry when it is resolved.

## Deferred work

- **iOS (2026-12-06).** Swift implementation of the `tradai/native` and `tradai/mic` channels,
  `AVAudioSession` (`playAndRecord`, `defaultToSpeaker`), `NSMicrophoneUsageDescription`, CocoaPods
  setup, and loading ONNX Runtime with `DynamicLibrary.process()`
  ([decision 0004](../decisions/0004-android-first-ios-later.md)).
- **Bergamot engine (2026-12-06).** Smaller and faster than Opus-MT; needs a native build of
  bergamot-translator for Android and iOS ([decision 0006](../decisions/0006-opus-mt-onnx-through-our-own-ffi.md)).
- **Background downloads (2026-12-06).** Downloads run while the app is open and resume with HTTP
  range requests after an interruption; the brief asked for WorkManager.
- **Kokoro voices (2026-12-06).** The available int8 Kokoro archive covers Chinese and English only
  and needs lexicon and jieba handling; not offered yet.
- **Interface language (2026-12-06).** Panel hints are in each panel's language; all other UI text
  is English only.
- **Beam search (2026-12-06).** Translation is greedy and re-runs the decoder without a key/value
  cache each step; the merged decoder with past key values and a small beam would be faster and better.
- **Moonshine second pass for English (2026-12-06).** Could improve the final English transcript
  after each utterance.

## Unverified

- **Behaviour on a physical phone (2026-12-06).** Verified on a 4 GB Android 15 x86_64 emulator:
  startup, in-app download and extraction, folder import, the microphone foreground service, model
  loading (about 435 MB PSS with English and Spanish loaded) and the device test. Not verified:
  a real microphone and speaker (half-duplex and echo in a room), ARM performance on a budget phone,
  and armeabi-v7a devices.
