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
  text was tokenized differently each time. Chinese is no longer offered (decision 0013); the
  safeguard stays for every direction.
- **The Opus-MT tokenizer needs the spm character map (2026-12-06).** zh-en input applies NFKC
  (`，` → `,`) through the model's precompiled charsmap; without it the ids differ from the reference.
  Since Chinese was dropped, the real-model test of the map is es-en (`…` → `...`).
- **Nemotron's `language` option matters (2026-12-06).** Spanish audio with `en` gave an empty
  result; short codes (`es`) and `auto` work, unknown values fall back to `auto`.
- **Popups do not rotate with `RotatedBox` (2026-12-06).** Menus open in the overlay, upside down
  for the person opposite; the speaker panel uses inline chips instead.
- **`adb push` into `Android/data/<package>/` is unreadable by the app (2026-12-06).** On Android 11+
  the pushed folders belong to the shell user; packs are imported through the folder picker instead
  ([decision 0008](../decisions/0008-pack-delivery-download-or-folder-import.md)).
- **`flutter test integration_test` uninstalls the app first (2026-12-06),** which deletes its packs;
  the device test installs the packs it needs itself.
- **The emulator's PulseAudio client does not work in Docker (2026-12-06);** use its gRPC audio API
  ([decision 0009](../decisions/0009-docker-emulator-for-end-to-end-tests.md)).
- **uiautomator sees Flutter labels as `content-desc`, not `text` (2026-12-06);** a `Badge` label
  replaced the packs button's tooltip, so it now has an explicit `Semantics` label.
- **A split release APK cannot be replaced by a debug build (2026-12-06):** its version code is
  higher (4001 for x86_64), so uninstall before `flutter test integration_test`.
- **A pack can be complete in size and wrong in content (2026-12-06).** The Docker emulator's data
  disk runs with `cache=unsafe`; when the container died right after an import, the Silero VAD file
  kept its size but not its bytes, sherpa-onnx failed with "Protobuf parsing failed", and a new
  import skipped the file because the size matched. Installers now fsync before renaming and
  writing the marker, and the importer always copies.
- **A wait loop that pgreps its own command line never ends (2026-12-08).** `until [ -z "$(pgrep -f
  'flutter.*build')" ]` matched the shell running the loop itself; wait on the build's process id or
  its output file instead.
- **ONNX Runtime outputs that are not float cannot be read by our binding (2026-12-08).**
  `lib/core/ort/ort_api.dart` reads float tensors only, so the punctuation model is exported with a
  Cast to float on every output (`tool/punct/export.py`). The same applies to any model added later.
- **Recognizer output style matters to translation (2026-12-08).** Opus-MT lost up to 6 chrF points
  on lower-case, unpunctuated text of the same content (Tatoeba, ca→en 67.2 → 61.7); check what a
  recognizer writes before judging a translation pair
  ([decision 0018](../decisions/0018-punctuation-for-catalan.md)).
- **The decode of an offline recognizer depends on the trailing silence (2026-12-08).** NeMo features
  are normalized over the whole buffer, so decoding an utterance with 0.2 s of trailing quiet gives a
  slightly different text than with 0.8 s (a few words in 1,400, in both directions). Compare
  recognizer settings on words, not on identical text ([decision 0019](../decisions/0019-final-text-without-waiting.md)).
- **A streaming recognizer needs about 1.6 s of silence after the speech (2026-12-08):** the detector's
  own 0.8 s plus 0.8 s of padding lost no word in 60 Spanish and 60 Slovak utterances; 0.5 s of padding
  did. With the 0.5 s pause setting the padding is longer (`ListenConfig.streamingPaddingSeconds`).
- **A streaming model can return an empty final text after a good caption (2026-12-08).** The Nemotron
  Spanish round-trip test failed about once in ten runs: the second utterance had the caption "está la
  estación de" and an empty final text after the padding was fed (the synthesized sentence differs each
  run). The segmenter now falls back to the last non-empty caption when the final text is empty
  (`UtteranceSegmenter`); 15 runs in a row passed afterwards (it failed about once in ten before), which is evidence, not proof.
