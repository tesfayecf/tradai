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
  and needs lexicon and jieba handling; not offered yet. With Chinese dropped (decision 0013), it
  could only serve English.
- **Interface language (2026-12-06).** Panel hints are in each panel's language; all other UI text
  is English only.
- **Beam search in translation (2026-12-06, measured 2026-12-08).** Beams of 2 and 4 gave the same
  chrF as greedy on FLEURS en→es at 4 to 8 times the time
  ([decision 0017](../decisions/0017-quality-pass-recognizers-voices-and-memory-plan.md)); not
  worth it unless a model is shown to gain from it.
- **Moonshine second pass for English (2026-12-06).** Could improve the final English transcript
  after each utterance.

- **Offline recognizers on a phone (2026-12-06, updated 2026-12-08).** English (Parakeet) and Catalan
  re-decode the buffer for captions (every 0.75 s) and decode once for the final text; English decodes
  utterances over 8 s in windows that shrink on a slow device
  ([decisions 0019](../decisions/0019-final-text-without-waiting.md) and
  [0020](../decisions/0020-decode-long-english-utterances-in-windows.md)). On the development machine
  the final text is ready as the detector ends the utterance, because it is decoded during the pause.
  **Nothing is measured on an ARM phone.** A simulation that slows every processing time
  (`tool/bench/final_latency.dart`, last argument; it assumes the work scales linearly) says: Catalan
  waits less than before at 4 and 8 times slower; English waits less than before up to 8 times slower
  on sentences and up to 16 times slower on short turns, and 11 % more on sentences at 16 times (501
  against 452 ms), with a p90 above the old one from 8 times. Measure the real factor (seconds of
  Parakeet decoding per second of audio: 0.011 on the development machine) and the wait. If English
  is slower on a phone than the old Kroko was: lower the windows' floor (0.5 now) or the caption share,
  more decoder threads (4 are 10 % faster than 2 on x86) or Kroko English for the standard tier.
- **Flaky round-trip tests (2026-12-07).** With the Omnilingual recognizer the model tests "round
  trip ca/sk" failed now and then on one expected word, a different one per run ("ďakuerm" for
  "ďakujem", "kdeje" for "kde je", "sius plau" for "si us plau"). Unverified cause: the Piper
  voices are synthesized with noise. Catalan (the Conformer) and Slovak (decision 0014) now use
  other recognizers and passed in every run so far; whether they are flaky is not known.

## Unverified

- **Slovak recognizer on a phone (2026-12-07).** The streaming Zipformer was measured on FLEURS
  recordings on the development machine, not with a phone's microphone or on an ARM CPU.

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

- **ARM speed of the quality pass (2026-12-08).** Parakeet (English, offline, 131 MB), the fp32
  Piper voices (English, Spanish, Catalan) and the 36 MB punctuation model were measured only on
  x86 ([decisions 0017 and 0018](../decisions/0017-quality-pass-recognizers-voices-and-memory-plan.md)).
  On a budget ARM phone Parakeet may need more than the 1.2 s caption interval for long utterances,
  and fp32 voices may not be faster than int8 there. Measure on a phone; the fix would be int8
  voices again (the old packs) or the caption interval of the Catalan note above.
- **Punctuation for other languages (2026-12-08).** Only Catalan text gets the punctuation model.
  Spanish, Slovak, French and German streaming recognizers were not measured with and without
  restoration; the model's languages include Spanish, French, Italian, Portuguese, Romanian and
  Catalan, not Slovak.
- **Slovak voice (2026-12-08).** Every Slovak voice tried (Piper `sk_SK-lili`, a Coqui VITS voice)
  has a round-trip word-error rate above 20 % and UTMOS around 2; a better Slovak voice is the
  largest remaining quality gap.
