# Workflow: add a language

A language is offered only when it has a streaming recognizer, a voice and translation models in
both directions with English.

1. Find the packs: a streaming transducer in the sherpa-onnx `asr-models` release, a Piper voice in
   the `tts-models` release (int8 if available), and `Xenova/opus-mt-<xx>-en` and
   `Xenova/opus-mt-en-<xx>` on Hugging Face. List each archive (`curl -sL <url> | tar tjf -`) and
   copy the exact file names; never guess them.
2. Check the licences of all three and add them to the licences screen data.
3. Add the packs and the language to `lib/catalog/catalog.dart`, including the espeak-ng voice
   name from the Piper voice's `.onnx.json` (`espeak.voice`) and any target-language token the
   translation model needs.
4. Run the model tests for the new packs ([`DEVELOP.md`](../../DEVELOP.md#model-tests)): the
   translation reference check against the Python `MarianTokenizer`, recognition of a test WAV and
   synthesis of a sentence.
5. Update the language list in `README.md` and [`project-context.md`](../memory/project-context.md).
