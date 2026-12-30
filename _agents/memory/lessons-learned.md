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
- **`pgrep -f` and `pkill -f` match the command line of the shell that runs them (2026-12-08).**
  `until [ -z "$(pgrep -f 'flutter.*build')" ]` matched the shell running the loop itself and never
  ended; wait on the build's process id or its output file instead. A `pkill -f share.sh` inside a
  command that contained "share.sh" killed that very command (exit 144): write the pattern with a
  bracket, `pkill -f "[s]hare.sh"`, or kill by process id.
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
  (`UtteranceSegmenter`). The test still failed in 2 of 20 runs with a final text cut short ("está la
  esta" for "está la estación") and lost the first word in 4 of 20. Causes found by feeding the same
  synthesized sentence 160 times through the pipeline with each method: the beam search (28 of 160 final
  texts did not end with the last word, 7 with greedy search, whatever the padding: 0.8, 1.5 or 3.0 s) and a
  test pre-roll of 0.4 s where the app uses 0.6 s (the first word was lost in at least 4 of 26 runs with
  0.4 s and in none of 40 with 0.6 s).
  Nemotron now decodes greedily ([decision 0017](../decisions/0017-quality-pass-recognizers-voices-and-memory-plan.md),
  which also improves its word errors) and the test uses the app's pre-roll; 40 runs in a row passed.
  **Check a model's decoding method on the model itself**: the beam that helped Kroko hurt Nemotron.
- **Test sets of read sentences are longer than conversation turns (2026-12-08).** FLEURS utterances
  last 9.5 s (English), 11.5 s (Catalan), 11.6 s (Spanish, Slovak) at the median; the shortest 40 last
  3.6 to 6.2 s. An offline recognizer re-decodes the buffer, so its compute and its wait grow with the
  length: measure on both, and say which. `tool/bench/final_latency.dart` takes any folder of WAV files.
- **Windows suit one offline recognizer and not the other (2026-12-08).** Decoding a long utterance in
  windows left English word errors unchanged (9.50 % on 300 FLEURS utterances, whole or windowed) and
  raised Catalan's from 4.55 % to 5.43 and 5.51 % with the settings tried, even with few seams. Check
  every model separately ([decision 0021](../decisions/0021-decode-long-english-utterances-in-windows.md)).
- **Padding a benchmark with digital silence flatters anything that waits for quiet (2026-12-08).** The
  anticipation of the end looked reliable (7 of 8 utterances) with exact zeros after the speech and did
  not work at all in a room with noise at 0.02 RMS. Put the audio in a room (`final_latency.dart` takes
  `peak:noise`) before judging a rule that depends on loudness
  ([decision 0019](../decisions/0019-final-text-without-waiting.md)).
- **A cancelled subscription can hang a widget test (2026-12-08).** Cancelling a subscription to a
  broadcast stream returns a future of the root zone, which the fake clock of `testWidgets` never
  completes, so `await subscription.cancel()` (as in `ConversationController.endLinked`) waits
  forever there. The link screen's tests let the real event loop turn with `tester.runAsync`
  (`settle` in `test/ui/link_screen_test.dart`) and unmount the screen before `tearDown` disposes
  what it uses.
- **`ensureVisible` moves a list on the next frame (2026-12-08).** `scrollUntilVisible` does not
  drag when the target is already built in the list's cache extent, off screen, and the jump it
  ends with shows only after a frame: pump before tapping the target.
- **Judge a recognizer by its translation too (2026-12-12).** The Spanish FastConformer made 0.7
  points more word errors than Kroko over the whole FLEURS test set, a significant gap, yet the
  app's translator turned both into equally good English (chrF 52.32 against 52.45). Most of the gap
  was missing accents, which word errors count and the translator ignores. FLEURS sentences are the
  same in every language, so a recognizer's text can be translated and scored against another
  language's references ([decision 0032](../decisions/0032-nvidia-fastconformer-replaces-kroko.md)).
- **Give the end-to-end test only the packs it needs (2026-12-12).** `tool/e2e/run.sh` pushes every
  pack in the folder it is given, so a working folder of several GB filled the emulator's data disk
  and the import failed with `ENOSPC`. Hard-link the listed packs into a folder of their own
  (`cp -al`). A packs folder left on the emulator by an earlier install belongs to that install's
  user id; the new install cannot list it and the app does not start ("Permission denied"), so
  delete it as root after an uninstall that did not clean it.
- **Quantize the depthwise convolutions of a Conformer last, if at all (2026-12-15).** Dynamic
  quantization of everything, as `quantize_dynamic` does by default, turns each depthwise
  convolution into an 8-bit `ConvInteger` with one scale for the whole tensor. In NVIDIA's
  FastConformers that cost up to 1.7 points of word errors (Dutch), and on x86 ONNX Runtime ran it
  slower than the float convolution; keeping them in float costs 0.2 MB. Per-channel scales for all
  the weights won back only 0.35 of the 1.7 points. Find such a culprit by excluding one kind of node at a time and scoring each variant on
  the same utterances ([decision 0035](../decisions/0035-quality-over-speed-for-recognizers-and-translation.md)).
- **Fewer word errors may not reach the translation (2026-12-15).** Removing 0.7 and 1.7 points of
  word errors from French and Dutch left the chrF of their text translated to English unchanged
  (59.8 and 59.7, 45.2 and 45.8), far below the chrF of the reference transcript translated (65.4,
  57.7). Measure both, as above; a better translation model moved chrF by 2 to 3 points
  ([decision 0035](../decisions/0035-quality-over-speed-for-recognizers-and-translation.md)).
- **Re-quantizing gives different bytes (2026-12-15).** The same float encoder quantized again
  with another ONNX Runtime version gave the same size and different bytes, with word errors 0.13
  points apart on 200 utterances: that is the noise of a re-quantization, so a smaller difference
  between two quantizations means nothing.
- **FLEURS English and Dutch are quiet recordings (2026-12-16).** The median RMS of a clip's loudest
  100 ms is 0.003 (English) and 0.008 (Dutch), against 0.04 to 0.18 in the other languages. Through
  the pipeline, Dutch scaled to a speaking level with its own room tone around it had 2.7 more
  points of word errors than as recorded, and a pre-roll that looked worse as recorded was better at
  that level. Score a pipeline change at a speaking level too (`final_latency.dart` `peak:noise`)
  before trusting a result on quiet recordings ([decision 0036](../decisions/0036-a-second-of-audio-before-speech-measured-on-whole-test-sets.md)).
- **A busy computer changes the recognizer's text (2026-12-16).** An offline recognizer sets its
  captions and windows by how long its decodes take, so the same clip gave a different text when
  other jobs ran: 50 of 200 German clips in one test. Compare texts with `TRADAI_DECODE_COST` set
  and measure waits on an idle machine with the runs pinned to the same kind of core, the two
  versions at the same time and then with the cores swapped. A suspended laptop spoils any wait
  measured across it: check `journalctl -g Suspending` for the run's time
  ([decision 0036](../decisions/0036-a-second-of-audio-before-speech-measured-on-whole-test-sets.md)).
- **A folder that exists is not a folder that is complete (2026-12-27).** `extractEspeakNgData` of
  `piper_phonemize` skips the copy when its folder exists, so a first start that was interrupted left the
  voices without their data for good. Write to a temporary name and rename at the end
  ([decision 0052](../decisions/0052-the-phonemizers-data-copied-by-our-own-code.md)).
- **Closing a stream nobody listened to never finishes (2026-12-27).** The future of `StreamController.close()` completes when the listener got
  the end; without a listener it never does. `await events.close()` in the workers' `spawn` and `dispose` made a missing native library
  prepare for ever instead of failing, and hung a benchmark for three hours. Do not await it (`unawaited`), and give code that waits for
  another part a limit.
- **A finished future can hang a widget test (2026-12-27).** `Future.value()` kept in a field that is created in `setUp` belongs to the real
  zone; awaiting it inside `testWidgets` waits for ever, like the cancelled subscription above. Keep null until there is something to
  wait for (`EngineSlot`, `LinkService`).
- **An isolate that ends leaves its models behind (2026-12-27).** They are native memory; only the Dart heap goes with the isolate. Free them
  before the error leaves the isolate, or its successor loads a second copy ([decision 0051](../decisions/0051-a-failed-isolate-starts-again-and-low-memory.md)).
- **Check that a random test can fail (2026-12-27).** Run it against the code before the fix. The link's found the restart that a late stop undid in
  every seed, which hid the lost messages: those needed a test of their own. A simulated phone is only as good as its order of events: replies
  and events of an isolate or of Android reach Dart one by one, never several in one turn.
- **A word on its own is not a sentence to a translation model (2026-12-27).** Base Opus-MT models answered bare
  lower-case words with memorized scraps of tables: Slovak "no" → "4." in Spanish, "neho" → "< 0.001" in English. The Catalan
  models wrote "Ò" as `<0xC3><0x92>` in one sentence in a hundred. Neither showed in chrF or BLEU, which hide one odd
  answer in a hundred. Test a model on the thousand most frequent words too, as the recognizer writes them, and look in
  every output for figures, signs and codes the source lacks ([decision 0054](../decisions/0054-every-model-gets-a-written-sentence.md)).
- **A dictionary is a poor judge of single words (2026-12-27).** Against a bilingual dictionary the sentence form looked 3.5
  points worse ("right" → "Bien." instead of "derecho", "entre" → "Come in." instead of "between"); against what people
  meant when they wrote one word as a whole sentence (Tatoeba) it was 7 chrF points better.
- **A size does not tell a spliced file from a whole one (2026-12-27).** A partial download of an older version was continued
  with the bytes of the new one and passed the size check. Every download is now checked against its SHA-256
  ([decision 0048](../decisions/0048-downloads-that-check-themselves-and-go-on.md)).
