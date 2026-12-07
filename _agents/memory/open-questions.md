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

- **Catalan and Slovak caption latency (2026-12-06).** The offline recognizer re-decodes the whole
  utterance for each caption (every 1.2 s of new audio, up to 20 s) and once more at the end
  ([decision 0010](../decisions/0010-offline-recognizer-and-own-opus-mt-exports.md)). On the Linux
  development machine a 5.4 s utterance took about 1 s of recognition in total (about 170 ms per
  second of audio, partial decodes included); on a budget ARM phone it is not measured. If decodes
  take longer than 1.2 s the caption lags and the final text arrives late. Possible fixes: widen the
  interval with the measured decode time, or skip captions for these languages.
- **Hosting of the Opus-MT exports (2026-12-06, updated 2026-12-07).** The four Catalan and Slovak
  directions are release assets of this repository (`models-1`, uploaded). The repository is
  private, so the app's download, which has no GitHub login, gets HTTP 404. The owner confirmed on a
  phone that the ca/sk translation packs cannot be downloaded, while the other packs work. Fix:
  make the repository public, or host the exports elsewhere and change the catalog URL. Until then,
  import them from a folder. Rationale for GitHub releases over another host not documented beyond
  the owner's choice.

## Unverified

- **Behaviour on a physical phone (2026-12-06).** Verified on a 4 GB Android 15 x86_64 emulator:
  startup, in-app download and extraction, folder import, the microphone foreground service, model
  loading (about 435 MB PSS with English and Spanish loaded) and the device test. Not verified:
  a real microphone and speaker (half-duplex and echo in a room), ARM performance on a budget phone,
  and armeabi-v7a devices.
- **Quiet speaker stream in the emulator (2026-12-06).** Speech recorded through the emulator's
  gRPC `streamAudio` peaks around -27 dBFS (about -40 dBFS RMS) at any media volume. Not checked on
  a phone whether the app's playback level is low.

- **Turn-taking thresholds (2026-12-06).** Hands-free turn-taking and its thresholds
  ([decision 0011](../decisions/0011-hands-free-turn-taking-and-one-button-per-moment.md)) are
  not tried with real users:
  - the pause lengths (0.5, 0.8, 1.3 s);
  - 0.9 s of speech before "Didn't catch that";
  - two letters before a final counts as speech.

  Unknown: whether hands-free hand-over misfires in a noisy room (the other side listens, and
  background talk becomes a turn), and whether a vibration is enough of a cue when the phone lies
  on a table.
- **Localized accessibility labels (2026-12-06).** The microphone button's labels ("Start
  listening", "Stop listening", "Finish speaking", "Stop speaking") are English in both halves;
  the end-to-end test finds the button by them.
