# Lessons learned

Pitfalls that already cost time. Each entry is dated and says where the fix lives.

- **sherpa-onnx 2.0 dropped espeak-ng (2026-12-06).** `dataDir` in the TTS configs is ignored since
  2.0.0; Piper voices need phonemes from `piper_phonemize`, passed as `phonemeCodepoints` in
  `OfflineTtsGenerationConfig`. Older examples on the web still pass `dataDir`.
- **sherpa-onnx has no streaming Moonshine (2026-12-06).** Only `OfflineMoonshineModelConfig`
  exists; see [decision 0005](../decisions/0005-speech-models-and-tiers.md).
- **Marian ids are not SentencePiece ids (2026-12-06).** Opus-MT maps spm pieces to ids through
  `vocab.json`; using the spm model's own ids gives garbage translations.
- **The ONNX Runtime GitHub repository returned 404 from the development machine (2026-12-06).** The
  C API header was taken from the `onnxruntime-android` AAR on Maven Central and a Linux library from
  the `Microsoft.ML.OnnxRuntime` NuGet package.
- **Streaming recognizers lose the last syllables without padding (2026-12-06).** With 0.5 s of
  silence padding after the VAD end, about 1 run in 10 lost the end of the sentence ("train st");
  1.5 s fixed it. `recognizer.reset(stream)` left undecoded audio that leaked into the next
  utterance and `inputFinished()` makes the stream reject later audio, so `finish()` creates a new
  stream instead (`lib/pipeline/recognizer.dart`).
- **The VAD reports speech 0.3–0.4 s late (2026-12-06).** A 400 ms pre-roll sometimes dropped the
  first word with Nemotron; the listen worker uses 600 ms. Silero's default `maxSpeechDuration` of
  5 s splits long sentences; it is set to 30 s.
- **Greedy Opus-MT en-zh loops on short inputs (2026-12-06).** "I don't understand." produced
  "我不明白,我不明白,…". The decoder stops at a repeated tail (`trimRepeatedTail` in
  `lib/pipeline/translation/marian_translator.dart`); token-level checks missed it because the same
  text was tokenized differently each time.
- **The Opus-MT tokenizer needs the spm character map (2026-12-06).** zh-en input applies NFKC
  (`，` → `,`) through the model's precompiled charsmap; without it the ids differ from the reference.
- **Nemotron's `language` option matters (2026-12-06).** Spanish audio with `en` gave an empty
  result; short codes (`es`) and `auto` work, unknown values fall back to `auto`.
- **Popups do not rotate with `RotatedBox` (2026-12-06).** Menus open in the overlay, upside down
  for the person opposite; the speaker panel uses inline chips instead.
- **`adb push` into `Android/data/<package>/` is unreadable by the app (2026-12-06).** On Android 11+
  the pushed folders belong to the shell user; packs are imported through the folder picker instead
  ([decision 0008](../decisions/0008-pack-delivery-download-or-folder-import.md)).
- **`flutter test integration_test` uninstalls the app first (2026-12-06),** which deletes its packs;
  the device test installs the packs it needs itself.

