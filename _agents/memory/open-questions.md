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
  is English only, the link screens included (2026-12-08).
- **Beam search (2026-12-06).** Translation is greedy; a small beam over the cached decoder
  ([decision 0015](../decisions/0015-faster-translation.md)) might translate better at a few times
  the cost.
- **Moonshine second pass for English (2026-12-06).** Could improve the final English transcript
  after each utterance.
- **Other links between phones (2026-12-08).** Bluetooth (RFCOMM or BLE), Wi-Fi Direct or Aware,
  and a hotspot made by the app and shared by a QR code were not built ([decision 0020](../decisions/0020-two-phones-linked-on-the-local-network.md)); two
  phones need a shared Wi-Fi network or one phone's hotspot.
- **The link on iOS (2026-12-08).** Discovery with `NWBrowser` and `NWListener`,
  `NSLocalNetworkUsageDescription` and `NSBonjourServices` (`_tradai._tcp`) in `Info.plist`, and
  headphone routes from `AVAudioSession`.
- **Target API 37 (2026-12-08).** Apps that target Android 17 need the runtime permission
  `ACCESS_LOCAL_NETWORK` (nearby devices group) to find and reach the other phone; the app targets
  36 and does not ask for it.

- **Catalan caption latency (2026-12-06).** The offline recognizer re-decodes the whole
  utterance for each caption (every 1.2 s of new audio, up to 20 s) and once more at the end
  ([decision 0010](../decisions/0010-offline-recognizer-and-own-opus-mt-exports.md)). With the
  Conformer of [decision 0016](../decisions/0016-a-faster-recognizer-for-catalan.md) this costs 0.24 s
  per second of audio and the final text arrives 0.44 s after the end of speech on the development
  machine; on a budget ARM phone it is not measured. If decodes take longer than 1.2 s the caption
  lags and the final text arrives late. Possible fixes: widen the interval with the measured decode
  time, or skip captions for Catalan.
- **Flaky round-trip tests (2026-12-07).** With the Omnilingual recognizer the model tests "round
  trip ca/sk" failed now and then on one expected word, a different one per run ("ďakuerm" for
  "ďakujem", "kdeje" for "kde je", "sius plau" for "si us plau"). Unverified cause: the Piper
  voices are synthesized with noise. Catalan (the Conformer) and Slovak (decision 0014) now use
  other recognizers. On 2026-12-08 "round trip sk" failed once in a full model-test run, with the
  text cut short ("kde je vlaková stanica? poprosím si kávu s mojej kom", without "ďakujem"); it
  passed alone and in the full run again, on this branch and on `master`.

## Unverified

- **Two linked phones (2026-12-08).** The link ([decision 0020](../decisions/0020-two-phones-linked-on-the-local-network.md)) was tested on the
  development machine: two phones' controllers over real TCP on the loopback interface with fake
  speech engines, the screens with a fake link, and the Kotlin side by building the APK. Not
  verified on two physical phones: discovery and the gateway probe on real Wi-Fi networks and
  hotspots, networks that keep devices apart, reconnecting when Wi-Fi changes, full duplex with
  real headphones, the battery cost of the low-latency Wi-Fi lock, and the delay end to end.
- **Cross-talk thresholds (2026-12-08).** The guard's 8 dB margin and 50 % overlap, the loudness
  measure (mean of the louder half of the frames), the 20 s limit of a loudspeaker playing on the
  other phone and the 4 s after which a silent partner counts as quiet are estimates, not measured
  with two phones in a room.
- **Bluetooth speakers count as headphones (2026-12-08).** Speakers are A2DP devices too; with one,
  a linked phone keeps its microphone on while the translation plays, and may hear it.
- **Pack downloads while linking (2026-12-08).** While the link screen is open and Wi-Fi is not
  the default network, the whole process is bound to Wi-Fi, so a download started then goes through
  Wi-Fi, and fails if that network has no internet.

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

- **Room mode (2026-12-10).** Open points of [decision 0022](../decisions/0022-a-listening-mode-for-many-voices-and-languages.md):
  the file names and sizes of a Whisper language-identification pack and a speaker-embedding model
  (not read from a listing yet); which multi-speaker pack each language uses; how many source
  languages each memory tier holds; whether speed alone tells two Catalan or Slovak speakers apart;
  the cosine threshold and the shortest utterance that identifies a speaker reliably. Nothing is
  measured on a phone.
