# Open questions, deferred work and technical debt

Current as of 2026-12-06. Add an entry when a decision record says "Rationale not documented", when
work is deferred, or when you find debt. Remove an entry when it is resolved.

## Deferred work

- **The full-precision weights of the trained models have no backup (2026-12-27).** The releases hold the 8-bit files only. The weights
  a further training starts from are in the git-ignored `models/kaggle/` of the machine that ran it and in private Kaggle runs; their
  SHA-256 are in `tool/training/runs/`. Where to keep a copy is the owner's choice
  ([decision 0046](../decisions/0046-every-training-run-is-recorded.md)).
- **Languages the app lacks are refused only half of the time (2026-12-25).** In the automatic mode,
  speech in 14 other languages of FLEURS was refused in 51 % of the sets of three languages after 3 s,
  53 % with the identifier of [decision 0038](../decisions/0038-the-language-identifier-trained-further.md);
  the rest goes to a recognizer and comes out as nonsense. The share counts the app's languages only; the
  model also scores 97 others, which might tell, but the further training did not cover their scores.
- **The automatic mode is not tried on a phone (2026-12-24).** Measured on the development machine
  with read speech (FLEURS) only ([decision 0037](../decisions/0037-an-automatic-mode-that-finds-out-the-language.md)): not known are
  the identifier's time on ARM, its accuracy on real conversation, accents and rooms, and the wait when
  a third recognizer has to be loaded on a 4 GB phone. Its texts in the interface were not reviewed by
  native speakers.
- **Digests of `asr-6` and `models-6` are of files not published yet (2026-12-27).** The table in
  `lib/catalog/digests.dart` has those of the staged files. After publishing, before building an app
  that uses them: `dart run tool/pack_digests.dart --check` must report 0 problems; if a file was
  staged again, run it without `--check` (with `--staged` before publishing)
  ([decision 0048](../decisions/0048-downloads-that-check-themselves-and-go-on.md)).
- **The Spanish and German recognizers and four voices are still archives (2026-12-27).** Unpacking
  the Spanish one took 32 s on the development server (the `archive` package's bzip2 decoder), so
  probably minutes on a budget phone, and it needs 380 MB of free space for 137 MB of files. Publishing
  the files of these six archives in a release of our own, one asset per file, would end both; it needs
  the owner's word, and new pack ids if the files keep their places (decision 0048).
- **Downloads in the background are not built or tried yet (2026-12-27).** `DownloadService.kt` and the
  changes of `MainActivity.kt`, `PackImporter.kt` and the manifest were written without a Kotlin
  compiler ([decision 0049](../decisions/0049-downloads-go-on-in-the-background.md)). To try, on Android
  13 or later and on an older one: leave the app during a download (home, screen off for five minutes,
  another app) and see that it goes on; the notification's text, its progress, a tap on it and the last
  one when it is done; Pause, then Continue; airplane mode for a minute, in front and in the background;
  swiping the app away, then opening it (Continue, with less left); a download that fails at once; the
  notification permission refused. For the six hours of Android 15: `adb shell device_config put
  activity_manager data_sync_fgs_timeout_duration 60000`, leave the app for a minute: the service
  must stop without a crash and the download go on when the app is opened (delete the setting after).
- **The notification permission is asked with the microphone, not with the first download
  (2026-12-27).** On Android 13 and later a person who downloads before talking sees no progress outside the
  app. Asking earlier would put a system question between the button and the download; for the owner
  (decision 0049).
- **The new downloads are not tried on a phone (2026-12-27).** Tested on the development machine against
  a local server: the time SHA-256 and unpacking take on ARM, the first estimate of the time left
  (1.4 MB/s of unpacking is a guess), a change from Wi-Fi to mobile data in the middle, and the free
  space Android reports. The new texts in ten languages were not reviewed by native speakers.
- **The Wi-Fi advice and the removal of unused packs are not tried on a phone (2026-12-12).**
  Tested with fakes only ([decision 0029](../decisions/0029-advice-before-large-downloads-and-removing-unused-packs.md)):
  whether `NET_CAPABILITY_NOT_METERED` is right on a hotspot or a metered Wi-Fi of real phones, and
  what the screen looks like with real leftovers. The 50 MB threshold is a choice, not a measurement.
- **The new voices were not listened to (2026-12-12).** Only round-trip word errors and pitch were
  measured, on the development machine. Catalan's voice is x_low (16 kHz); the retrained medium
  one read back worse. Slovak, the retrained voices of Spanish, French and German, and the voices of
  Italian, Dutch, Russian and Ukrainian need a listening test and an ARM measurement.
- **Spanish captions without accents (2026-12-12).** The Spanish FastConformer often leaves out
  accents ("volveria", "reunion", "mas") and writes old contractions ("desta", "deste"): about 0.6
  of its 0.7 points of extra word errors against Kroko. The translations are as good as Kroko's, but
  the captions show them. A table of accented forms from the Spanish Opus-MT SentencePiece model's
  frequencies would fix common words, not rarer verb forms; not built
  ([decision 0032](../decisions/0032-nvidia-fastconformer-replaces-kroko.md)). French drops some
  too ("plait").
- **Six pairs reload a recognizer on the standard tier (2026-12-12, updated 2026-12-15).** Their
  larger direction leaves too little for both recognizers, so each change of speaker loads one
  (about 0.4 s on x86, unmeasured on ARM): Catalan–Ukrainian (a tiny and a base model and the voice,
  [decision 0033](../decisions/0033-italian-dutch-russian-and-ukrainian.md)) and, since the base
  models of [decision 0035](../decisions/0035-quality-over-speed-for-recognizers-and-translation.md), Spanish–German, Spanish–Slovak, German–Catalan, German–Slovak and Slovak–Ukrainian.
  Slovak–Ukrainian loaded a translation model for every sentence before (its larger direction did
  not fit the speak share). Direct base models between Spanish and German (`opus-mt-es-de`,
  `opus-mt-de-es`), one model instead of two, might let Spanish–German fit; not measured.
- **English–Spanish keeps one direction at a time on the standard tier (2026-12-15).** With the base
  Spanish → English model ([decision 0035](../decisions/0035-quality-over-speed-for-recognizers-and-translation.md)) the pair needs 525 MiB against the tier's 520, so at a change of
  speaker the speak isolate loads that speaker's direction while they talk; 29 of the 45 pairs do,
  English–German too. A short turn ("Sí.") can end before the load does. The 520 MiB figure was
  never measured on a phone; 526 MiB would keep English–Spanish whole. Measure the memory of the
  app on a 4 GB phone with the pair loaded before raising it.
- **Training data of TinyASR (2026-12-31).** Its author names YODAS v3 (CC BY 3.0) as the main source, not the others. The owner accepted a
  publisher's model licence as enough ([decision 0031](../decisions/0031-a-publishers-model-licence-is-enough.md)). No legal review of the
  models was decided before a first paid release.
- **Copies of TinyASR's files (2026-12-31).** The app downloads them from its author's repository ([decision 0060](../decisions/0060-tinyasr-recognizes-ukrainian-russian-and-slovak.md)). Publishing them in a release of
  ours, with a `NOTICE.md`, would keep the languages if it goes away; it needs the owner.
- **English, Dutch and Italian have recognizers that are better but for a flaw (2026-12-31).** Peel Listen 1 drops words of speakers with a foreign accent, TinyASR's Dutch is worse on parliament speech
  and among loud people, its Italian on short speech; all win on most other recordings ([decision 0060](../decisions/0060-tinyasr-recognizes-ukrainian-russian-and-slovak.md)). The owner may weigh them differently; a newer version of either is worth the same tests.
- **TinyASR's empty answers (2026-12-31).** A voice detector of its own looks for speech first, and a few short or loud-background clips come back empty ([decision 0060](../decisions/0060-tinyasr-recognizes-ukrainian-russian-and-slovak.md)). Not tried: other thresholds.
- **Licence files in our own releases: uploaded (2026-12-12).** The licence text and a `NOTICE.md`
  are attached to `models-2`, `asr-1` and `punct-1` (`tool/upload_release_licences.sh`; DEVELOP.md,
  "Licence files of our releases"). Future releases must carry them too.
- **Revisions and notices of the originals of our own exports (2026-12-12).** The revision of the
  Helsinki-NLP models behind `models-2` and of the `.nemo` file behind `asr-1` was not recorded
  (only the punctuation model's is, in decision 0018), so the `NOTICE.md` files say "not recorded".
  The model cards' own copyright lines and any `NOTICE` file of the originals were not read for
  them; CC BY 4.0 asks to keep a copyright notice the creator supplies, and Apache-2.0 to carry on
  an original's `NOTICE`.
- **Notices of the native libraries: what could not be verified (2026-12-12).** The licences page
  now shows ONNX Runtime's whole `ThirdPartyNotices.txt` and a notice for each library sherpa-onnx
  links ([decision 0028](../decisions/0028-notices-of-the-code-inside-the-native-libraries.md)).
  Not known: which of the 67 ONNX Runtime components `csukuangfj/onnxruntime-libs` compiled into
  its build (so none is dropped); whether `armeabi-v7a`, `x86` and `x86_64` are built from the same
  sources (only the arm64 libraries were opened); the exact Eigen and KISS FFT versions in the
  stripped library (taken from sherpa-onnx's `cmake` files). A new `sherpa_onnx` version needs the
  audit redone; a test fails until then.
- **GPL and ad SDKs (2026-12-12).** Bundling a proprietary SDK (AdMob) in a GPL-3.0 app is a
  licence conflict, and the phonemizer's authors cannot be asked for an exception. Monetizing with
  ads needs a phonemizer that is not GPL; none covers Catalan, Slovak or German (checked
  2026-12-12). The owner chose a price on Play first and may add ads later
  ([decision 0034](../decisions/0034-a-price-on-google-play-first-ads-perhaps-later.md)).
- **A paid app on Play: open points (2026-12-14).** Why a price rather than a supporter purchase
  or donations: rationale not documented. Not decided: whether the APKs stay free on the GitHub
  releases, and whether ads would come by making the paid app free (for good) or as a second, free
  app. Not checked: whether promotion codes can give the testers of the closed test and the open
  beta the app for free, since testers on those tracks have to buy a paid app
  ([decision 0034](../decisions/0034-a-price-on-google-play-first-ads-perhaps-later.md)).
- **iOS (2026-12-06).** Swift implementation of the `tradai/native` and `tradai/mic` channels,
  `AVAudioSession` (`playAndRecord`, `defaultToSpeaker`), `NSMicrophoneUsageDescription`, CocoaPods
  setup, and loading ONNX Runtime with `DynamicLibrary.process()`
  ([decision 0004](../decisions/0004-android-first-ios-later.md)).
- **Bergamot engine (2026-12-06).** Smaller and faster than Opus-MT; needs a native build of
  bergamot-translator for Android and iOS ([decision 0006](../decisions/0006-opus-mt-onnx-through-our-own-ffi.md)).
- **Kokoro voices (2026-12-06).** The available int8 Kokoro archive covers Chinese and English only
  and needs lexicon and jieba handling; not offered yet. With Chinese dropped (decision 0013), it
  could only serve English.
- **Interface translations were not reviewed (2026-12-12).** The texts of the interface in Spanish,
  French, German, Catalan and Slovak were written by Claude, not by native speakers, and were not
  seen on a phone; the longest may not fit a small phone in every language
  ([decision 0030](../decisions/0030-the-interface-in-the-languages-of-the-app.md)).
- **Some texts stay English whatever the interface language (2026-12-12, updated 2026-12-27).** The text of the
  capture service's notification (`CaptureService.kt`), and the error under "Tradai could not start".
- **Phone locale list (2026-12-12).** The interface follows the phone's primary locale only; with
  Japanese first and Spanish second in the phone's list it is English. Whether to use the first
  language of the list that the app has is not decided.
- **Beam search in translation (2026-12-06, measured 2026-12-08).** Beams of 2 and 4 gave the same
  chrF as greedy on FLEURS en→es at 4 to 8 times the time
  ([decision 0017](../decisions/0017-quality-pass-recognizers-voices-and-memory-plan.md)); not
  worth it unless a model is shown to gain from it.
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

- **Offline recognizers on a phone (2026-12-06, updated 2026-12-12).** English (Parakeet), Spanish,
  French, German (FastConformers) and Catalan re-decode the buffer for captions (every 0.75 s) and decode
  once for the final text; all but Catalan decode utterances over 8 s in windows that shrink on a slow device
  ([decisions 0019](../decisions/0019-final-text-without-waiting.md),
  [0021](../decisions/0021-decode-long-english-utterances-in-windows.md) and
  [0032](../decisions/0032-nvidia-fastconformer-replaces-kroko.md)). On the development machine
  the final text is ready as the detector ends the utterance, because it is decoded during the pause.
  **Nothing is measured on an ARM phone.** A simulation that slows every processing time
  (`tool/bench/final_latency.dart`, the slowdown argument; it assumes the work scales linearly) says: Catalan
  waits less than before at 4 and 8 times slower; English waits less than before up to 8 times slower
  on sentences and up to 16 times slower on short turns, and 11 % more on sentences at 16 times (501
  against 452 ms), with a p90 above the old one from 8 times. Since the larger decode budget of
  [decision 0035](../decisions/0035-quality-over-speed-for-recognizers-and-translation.md), English
  waits 806 ms at 16 times against 588 before (p90 1545 against 1188), Dutch 381 against 268, and
  neither loses words to smaller windows. Measure the real factor (seconds of
  Parakeet decoding per second of audio: 0.011 on the development machine) and the wait. If English
  is slower on a phone than the old Kroko was: lower the windows' floor (0.5 now), the caption share
  or more decoder threads (4 are 10 % faster than 2 on x86); Kroko English is not an option, it is
  not licensed ([decision 0027](../decisions/0027-licences-of-the-models-and-native-libraries.md)).
- **Anticipating the end in a noisy room (2026-12-08).** The segmenter calls a pause quiet when a frame's
  RMS is below 12 % of the utterance's loudest frame and below 0.02 ([decision 0019](../decisions/0019-final-text-without-waiting.md)).
  In a room with white noise at 0.02 RMS no pause qualifies and the English final text waits its whole
  decode: 74 ms at ×1 and 655 ms at ×8, against 7 and 167 ms in a quiet room
  (`final_latency.dart`, last argument `0.15:0.02`). Real rooms, other noises and the code before this
  work in a room were not measured. A prototype that is not in the code anticipated in the noisy room
  with a second Silero detector, with a minimum silence of 0.2 s, as the early-pause signal (about 0.002
  of real time on x86); it needs the segmenter's and the detector's tests, a model test, and the room runs
  again before and after. Until then a noisy room on a slow phone is the case where English can wait
  longer than it did with the Kroko recognizer it replaced.
- **Flaky round-trip tests (2026-12-07).** With the Omnilingual recognizer the model tests "round
  trip ca/sk" failed now and then on one expected word, a different one per run ("ďakuerm" for
  "ďakujem", "kdeje" for "kde je", "sius plau" for "si us plau"). Unverified cause: the Piper
  voices are synthesized with noise. Catalan (the Conformer) and Slovak (decision 0014) now use
  other recognizers. On 2026-12-08 "round trip sk" failed once in a full model-test run, with the
  text cut short ("kde je vlaková stanica? poprosím si kávu s mojej kom", without "ďakujem"); it
  passed alone and in the full run again, on this branch and on `master`.

- **Italian's encoder with its depthwise convolutions in float (2026-12-16).** Decoded whole, the
  full Italian test set had 0.17 fewer points of word errors ([−0.29, −0.06]); the check through
  the pipeline was not finished, so Italian keeps its encoder ([decision 0036](../decisions/0036-a-second-of-audio-before-speech-measured-on-whole-test-sets.md)).
- **Unfinished translation comparisons (2026-12-16).** Base against tiny models on the whole
  FLORES devtest was not finished for Russian → English and the four Catalan directions, nor
  direct models (`opus-mt-fr-es` and others) against the route through English for French, Spanish
  and German ([decision 0036](../decisions/0036-a-second-of-audio-before-speech-measured-on-whole-test-sets.md)).

- **Models tidied once would load in about half the time (2026-12-27).** Loading is processor time that ONNX Runtime
  spends on simplifying the graph, and follows the number of nodes, not the size: `tool/bench/first_tap.dart` waited 3.4 s for the
  Slovak recognizer (69 MB) and 2.2 s for the English voice (19 MB), but 1.0 s for the English recognizer (131 MB), on the busy
  development machine. Saved once with ONNX Runtime 1.32's basic optimizations and loaded again, the English voice took 0.41 instead of 0.81 s of
  processor time with exactly the same sound, the Slovak encoder 0.79 instead of 1.47 s. Not done: it needs new files in a
  release, a check of the texts of the recognizer, and that the ONNX Runtime of the app reads them; sherpa-onnx has no
  setting for it. Nothing is measured on a phone.

## Unverified

- **Models loaded ahead, on a phone (2026-12-30).** How much sooner the microphone and the first answer are
  ready, what the idle app holds in memory and whether playback stutters while the second recognizer loads
  ([decision 0059](../decisions/0059-models-loaded-before-the-first-tap-and-the-answer.md)).
- **The quality pass of decision 0035 on a phone (2026-12-15).** Everything in [decision 0035](../decisions/0035-quality-over-speed-for-recognizers-and-translation.md) was measured on
  the x86 development machine: the word errors and speed of the recognizers with float depthwise
  convolutions, the base translation models (3.6 to 4.7 times slower per sentence than the tiny
  ones), and the wait for the final text with the larger decode budget, whose slower devices are a
  simulation (`final_latency.dart`, slowdown). On a phone, measure the time per sentence of the
  base Spanish → English and English ↔ German models, the load of a direction at a change of
  speaker, and whether the 0.6 s of grace after the pause is noticed.
- **The second of pre-roll on a phone (2026-12-16).** The 1.0 s pre-roll of
  [decision 0036](../decisions/0036-a-second-of-audio-before-speech-measured-on-whole-test-sets.md) makes every utterance decode 0.4 s more audio; its wait was measured on the
  x86 development machine only, a phone simulated by multiplying the decode times.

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

- **TinyASR on a phone (2026-12-31).** Its time was measured on x86 only, where it takes about twice the processor time of the FastConformers and seven times that of the old Slovak recognizer
  ([decision 0060](../decisions/0060-tinyasr-recognizes-ukrainian-russian-and-slovak.md)); the library was built for the three processors but not run on ARM.

- **Behaviour on a physical phone (2026-12-06, updated 2026-12-14).** The owner ran the app on
  their own 4 GB phone and it works correctly (2026-12-14, roadmap step 4); no figures were
  recorded. Before that it was verified on a 4 GB Android 15 x86_64 emulator: startup, in-app
  download and extraction, folder import, the microphone foreground service, model loading (about
  435 MB PSS with English and Spanish loaded) and the device test. Not measured: speed, memory and
  battery on an ARM phone, and armeabi-v7a devices.
- **Quiet speaker stream in the emulator (2026-12-06).** Speech recorded through the emulator's
  gRPC `streamAudio` peaks around -27 dBFS (about -40 dBFS RMS) at any media volume. Not checked on
  a phone whether the app's playback level is low.

- **Interruptions, restarts and low memory are not tried on a phone (2026-12-27).** [Decisions 0050](../decisions/0050-audio-focus-and-interruptions.md)
  and [0051](../decisions/0051-a-failed-isolate-starts-again-and-low-memory.md) were tested with a simulated phone only, and their Kotlin was not even
  compiled where it was written. To try: a call that comes while listening and while speaking, taken in the phone app and ended there; an alarm;
  a navigation voice; music started from the notification shade; a call while two phones are linked; two quick taps on the microphone (the capture
  service must not end the app); the microphone refused once, twice, and allowed again in the settings; `adb shell am send-trim-memory
  com.tradai.tradai RUNNING_CRITICAL`. Not known: whether 15 s between two looks at the memory is enough on a 4 GB phone.
- **What sturdiness does not cover (2026-12-27).** An app that takes the microphone without asking for the sound gives silence, not an interruption
  (`isClientSilenced` would tell). An isolate that hangs, or a native crash, is not noticed or ends the app. A linked phone with an app from before
  these changes translates a text that is sent again after a break a second time.

- **The emulator's microphone stops after the first playback (2026-12-12).** In the end-to-end
  test of 0.2.0 the audio HAL logged `pcm_readi failed ... I/O error` from the moment the first
  translation stopped playing, and every later turn heard nothing (en→es and ca→sk passed, es→en and
  sk→ca failed). The 0.1.8 APK failed the same way on the same emulator (9 failures against 6), and
  nothing in the audio code changed between them, so it looks like the emulator, not the app. Not
  found: why, or whether a phone's microphone ever does the same. The device test, which skips the
  microphone, passed.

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
  The other languages' recognizers were not measured with and without restoration (the
  FastConformers write punctuation themselves); the model's languages include Spanish, French, Italian, Portuguese, Romanian and
  Catalan, not Slovak.
- **Dutch recognizes less accurately (2026-12-12, improved 2026-12-25).** Trained further
  ([decision 0041](../decisions/0041-dutch-ukrainian-and-italian-recognizers-trained-further.md)), it makes 17.7 % word
  errors on FLEURS through the pipeline, against 6 to 13 % for the other languages. Most of the gain
  is on speech like the training data; on parliament speech it gained 0.5 points. Everyday conversation is not
  measured. A larger teacher for pseudo-labels was not tried.
- **People talking nearby are written down (2026-12-26).** In the app's pipeline (`tool/bench/conditions_kaggle.py`, 200 FLEURS clips a
  condition, word errors in %), four people talking 10 dB below the speaker cost every recognizer far more than street noise or a quiet voice:

  | | Clean | People, −10 dB | People, −5 dB | Place noise, −10 dB | −5 dB | Quiet voice |
  | --- | --- | --- | --- | --- | --- | --- |
  | Catalan | 5.8 | 17.2 | 39.4 | 6.6 | 7.6 | 6.3 |
  | Spanish (`asr-es-3`; `asr-es-2`) | 6.6; 6.4 | 14.2; 18.0 | 33.0; 45.1 | 7.8; 7.1 | 9.2; 8.7 | 7.5; 6.9 |
  | English | 9.3 | 18.4 | 42.3 | 10.1 | 12.5 | 9.9 |
  | French | 10.6 | 27.3 | 56.1 | 13.3 | 19.4 | 11.9 |
  | Russian | 12.8 | 31.3 | 57.2 | 16.2 | 20.6 | 15.3 |
  | Slovak | 11.1 | 38.3 | 63.9 | 14.0 | 19.3 | 14.3 |
  | German (`asr-de-3`; the original) | 8.0; 7.9 | 17.3; 49.5 | 34.0; 85.8 | 10.2; 12.0 | 17.1; 19.1 | 9.7; 9.5 |
  | Dutch (`asr-nl-3`; `asr-nl-2`; the original) | 16.2; 15.8; 22.0 | 29.0; 69.7; 52.3 | 50.9; 94.5; 79.4 | 19.1; 18.6; 22.2 | 22.5; 23.1; 26.8 | 18.7; 18.0; 22.3 |
  | Italian (`asr-it-3`; `asr-it-2`; the original) | 6.0; 6.0; 6.5 | 25.0; 82.1; 76.7 | 66.0; 114.4; 112.6 | 6.7; 7.1; 7.6 | 8.9; 10.0; 10.7 | 5.9; 6.0; 8.9 |
  | Ukrainian (`asr-uk-3`; `asr-uk-2`; the original) | 24.7; 24.3; 27.5 | 51.7; 107.2; 109.8 | 88.8; 124.4; 134.2 | 34.6; 35.0; 40.2 | 48.3; 48.6; 56.6 | 29.9; 28.3; 35.8 |

  `asr-nl-2`, released with app 0.6.0, was worse among people than the model it replaced (+17.4 points), and `asr-it-2` slightly (+5.4). Trained
  with people talking behind the speaker, Dutch, Ukrainian, Italian and German got far better, and Spanish better ([decision 0044](../decisions/0044-recognizers-trained-with-people-talking-behind.md)); the other
  recognizers have not had that training yet. Ukrainian, Russian and Slovak have used TinyASR since; its figures, on the first 100 of these clips, are in [decision 0060](../decisions/0060-tinyasr-recognizes-ukrainian-russian-and-slovak.md).
- **The tiny models lose accented capitals (2026-12-27).** Their word lists have no piece for most of them, nor for "€": English → Spanish lacks
  Á, É, Í, Ó, Ú and Ñ, those to Catalan À, È, Í, Ò, Ú and Ç, and French, Italian, Dutch and Russian some too. The model answers with the unknown
  word, which the app drops: "África" can come out as "frica" (5 of the 1,012 FLORES sentences from English to Spanish, 5 to Catalan, about 14 from Spanish to
  Catalan). The Catalan models often spell the letter in byte codes instead, which the app now reads
  ([decision 0054](../decisions/0054-every-model-gets-a-written-sentence.md)). Not tried: forbidding the unknown word in the decoder, as Marian itself
  does by default, or sentences with such letters when a tiny model is trained further.
- **English → Ukrainian writes "??" now and then (2026-12-26).** Trained further
  ([decision 0042](../decisions/0042-translation-models-trained-further.md)), it no longer answers in Russian (a detector flagged 48 of 1,292
  everyday sentences before, 2 now, both false alarms), but in 2 of 1,012 written sentences it writes "??" for a dash or a quotation
  mark, which its teacher did not know. None in 3,292 everyday sentences.
- **Ukrainian voice, and voices for Italian and Russian (2026-12-12).** `uk_UA-lada` has a
  round-trip word-error rate of 40.5 %, partly espeak's Ukrainian, and reads quote marks aloud.
  Italian has no male voice and Russian no female one with a licence chain that can be walked
  (decision 0033). Dutch's female `nathalie` speaks only about 14 Hz above the male `pim`.
- **Slovak voice (2026-12-08).** Every Slovak voice tried (Piper `sk_SK-lili`, a Coqui VITS voice)
  has a round-trip word-error rate above 20 % and UTMOS around 2; a better Slovak voice is the
  largest remaining quality gap.

- **Room mode (2026-12-10).** Open points of [decision 0022](../decisions/0022-a-listening-mode-for-many-voices-and-languages.md):
  the file names and sizes of a Whisper language-identification pack and a speaker-embedding model
  (not read from a listing yet); which multi-speaker pack each language uses; how many source
  languages each memory tier holds; whether speed alone tells two Catalan or Slovak speakers apart;
  the cosine threshold and the shortest utterance that identifies a speaker reliably. Nothing is
  measured on a phone.

- **ARM speed of inference (2026-12-11).** XNNPACK is not in the ONNX Runtime libraries we ship and
  the quantization variants were compared on x86 only
  ([decision 0024](../decisions/0024-xnnpack-and-quantization-of-the-translation-models.md)). Unknown:
  whether XNNPACK helps the fp32 voices on a phone, and whether signed per-tensor 8-bit translation
  models are faster than the current ones there.

- **Slovak punctuation and voice (2026-12-11).** No punctuation model we know covers Slovak
  ([decision 0025](../decisions/0025-slovak-and-catalan-without-training-what-worked.md)): perfect
  punctuation is worth about 4 chrF on Slovak→English translation, the Romance model halves it. Not
  tried: hotwords, a rule-based sentence splitter for Slovak, base against tiny and int8 against float
  translation models for Catalan, another Slovak voice. The Slovak number and unit rules were checked
  only against my knowledge of the grammar, not by a native speaker.
