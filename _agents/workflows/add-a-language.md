# Workflow: add a language

A language is offered only when it has a recognizer, a voice and translation models in both
directions with English. The recognizer is a streaming transducer where one exists; otherwise an
offline NeMo transducer serves the language (Catalan:
[decision 0016](../decisions/0016-a-faster-recognizer-for-catalan.md)).

1. Find the packs: a streaming transducer in the sherpa-onnx `asr-models` release or, in the same
   layout, on Hugging Face (pin the revision in the URL, as `asr-sk` does: decision 0014; compare it
   with `tool/bench/asr_bench.py`), or an offline NeMo model exported with `tool/nemo/export_transducer.py`; a Piper voice in the `tts-models` release (int8 if available),
   and `Xenova/opus-mt-<xx>-en` and `Xenova/opus-mt-en-<xx>` on Hugging Face. List each archive
   (`curl -sL <url> | tar tjf -`) and copy the exact file names; never guess them. The Xenova export
   must have `onnx/decoder_model_merged_quantized.onnx`; pin its revision in `_xenovaRevisions`.
   Prefer a tiny Helsinki-NLP model (`opus-mt_tiny_*`) when one exists, and a direct model for a
   pair that matters, over the pivot through English. Otherwise, or when there is no Xenova export,
   export the Helsinki-NLP model yourself and host it
   ([`DEVELOP.md`](../../DEVELOP.md#exporting-translation-models)); the catalog then uses `_ownMtPack`.
2. Check the licences of all three: read each model card, and for a voice walk its training chain
   ([decision 0026](../decisions/0026-voices-whose-whole-licence-chain-allows-commercial-use.md)).
   Every model must allow commercial use. Give each pack a `licence` that names the creator, the
   licence as written in `licenceLinks` and what this project changed, and a `source` that links
   its model card ([decision 0027](../decisions/0027-licences-of-the-models-and-native-libraries.md)).
3. Add the packs and the language to `lib/catalog/catalog.dart`, including the espeak-ng voice
   name from the Piper voice's `.onnx.json` (`espeak.voice`). The translation model must be
   single-target: a multi-target model has `>>xxx<<` tokens in its `vocab.json` and needs the
   target-language token support that
   [decision 0013](../decisions/0013-chinese-and-russian-are-no-longer-offered.md) removed. Add the
   language to Nemotron's `languages` and `languageOptions` only if its prompt dictionary has it.
   Add the language's texts as a class of `AppStrings` in `lib/ui/strings/` (the panel hints and
   the whole interface; the tests in `test/ui/strings_test.dart` fail without it), and a name for
   it in `languageNames` of every other language
   ([decision 0028](../decisions/0028-the-interface-in-the-languages-of-the-app.md)).
4. Run the model tests for the new packs ([`DEVELOP.md`](../../DEVELOP.md#model-tests)): the
   translation reference check against the Python `MarianTokenizer`, recognition of a test WAV and
   synthesis of a sentence.
5. Update the language list in `README.md` and [`project-context.md`](../memory/project-context.md).
