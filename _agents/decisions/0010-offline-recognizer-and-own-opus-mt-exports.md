# 0010: An offline recognizer for Catalan and Slovak, and our own Opus-MT exports

- **Status:** Accepted; Slovak's recognizer (point 1) is superseded by 0014, Catalan's by 0016, the exports (point 4) by 0015
- **Date:** 2026-12-06

## Context

Catalan and Slovak were requested. [Decision 0005](0005-speech-models-and-tiers.md) offers a language
only when it has a streaming recognizer, a Piper voice and Opus-MT models in both directions with
English. For these two languages that rule cannot be met as written:

- The sherpa-onnx `asr-models` release has no streaming recognizer for Catalan. Nemotron 3.5 (high
  tier only) understands Slovak (`"sk"` is in its prompt dictionary) but not Catalan; a 4 GB phone
  cannot run it at all.
- There are no `Xenova/opus-mt-*` ONNX exports for `ca` or `sk`, in either direction. The Helsinki-NLP
  models `opus-mt-en-ca`, `opus-mt-ca-en`, `opus-mt-en-sk` and `opus-mt-sk-en` exist as PyTorch
  models only.
- Piper voices exist: `ca_ES-upc_ona-medium` and `sk_SK-lili-medium`, both as int8 archives in the
  sherpa-onnx `tts-models` release.

## Decision

1. **Recognizer.** Both languages use the sherpa-onnx Omnilingual ASR CTC model
   (`sherpa-onnx-omnilingual-asr-1600-languages-300M-ctc-v2-int8-2026-02-05`, pack `asr-omnilingual`,
   292 MB download, 366 MB in memory). It is an offline model and takes no language option. Slovak
   uses Nemotron instead when the user enables it on the high tier; Catalan always uses Omnilingual
   (`Catalog.recognizerFor` falls back to the language's own pack when Nemotron does not list the
   language).
2. **Offline recognizer in the listen pipeline.** `OfflineBufferedRecognizer` implements the same
   `StreamingRecognizer` interface as the streaming transducers, so the segmenter and the listen
   worker are unchanged. It buffers the utterance's audio; `text` decodes the whole buffer at most
   once per 1.2 s of new audio and otherwise returns the last text (live captions with bounded work);
   `finish` decodes the whole buffer; `reset` clears it. The sherpa object sits behind the small
   `OfflineDecoder` interface so the throttling is unit-tested with a fake. The catalog models the
   difference with `AsrKind` (`streamingTransducer`, `offlineOmnilingualCtc`) and the `model` file.
3. **Memory.** The model is larger than the standard-tier listen budget (234 MB). `ModelCache`
   already loads a single entry that exceeds the budget after evicting every other entry, so the
   listen isolate holds only Omnilingual while Catalan or Slovak is active; the overshoot is
   documented in `ARCHITECTURE.md`.
4. **Translation exports.** The four directions are exported by us with `tool/opus_mt/export.py` in
   the layout the app already reads (`encoder_model_quantized.onnx`, `decoder_model_quantized.onnx`,
   `config.json`, `vocab.json`, `source.spm`, `target.spm`) and hosted as assets of the GitHub release
   `models-1` of this repository, named `opus-mt-<from>-<to>.<file>`. The catalog builds these packs
   with `_ownMtPack`; the on-device file names are unchanged. The procedure is in `DEVELOP.md`.
5. **No target-language token.** The vocabularies of `opus-mt-en-ca` and `opus-mt-en-sk` contain no
   `>>xxx<<` tokens (checked), so, unlike en-zh, the new directions are single-target and take none.

## Rationale

- Omnilingual is the only sherpa-onnx recognizer that covers Catalan and covers Slovak without
  Nemotron. Whisper base is also offline and is weaker for these languages (project owner's
  assessment).
- Buffering and re-decoding the utterance keeps live captions without changing the segmenter,
  the worker events or the conversation controller. The cost is that a caption decode grows with
  the utterance (the segmenter ends utterances at 20 s).
- With no upstream ONNX exports, exporting ourselves is the only way to offer the Helsinki-NLP models;
  GitHub release assets are free, stable, HTTPS and need no new dependency. The export procedure
  reproduces the layout, quantization and opset of the Xenova exports, so the tokenizer and decoder
  code are unchanged.

## Alternatives considered

- **Whisper base (offline):** weaker for Catalan and Slovak; same offline-buffering problem.
- **Nemotron for Slovak only:** unavailable on 4 GB phones, the target of the app.
- **Dropping the "streaming recognizer" rule silently:** rejected; this record is the exception to
  decision 0005's consequence "a language is offered only when all of its packs exist".
- **Hosting the exports on Hugging Face:** not chosen; the owner chose GitHub releases.
  Rationale not documented beyond that.

## Consequences

- Catalan and Slovak captions lag: each caption is a full re-decode of the utterance, and the final
  text is available only after the last decode (about the utterance length times the model's
  real-time factor). Speed on a budget ARM phone is not measured
  ([open questions](../memory/open-questions.md)).
- The Omnilingual pack is 292 MB to download and 366 MB in memory, the largest recognizer after
  Nemotron. On a standard-tier phone it exceeds the listen budget, so switching to or from Catalan or
  Slovak unloads and reloads recognizers.
- Omnilingual writes lower case without punctuation and makes character-level slips (the round-trip
  test heard "cafer" for "cafè" and "staníca" for "stanica"); the translation model sees that text.
- **Decoder size.** The exports keep an untied int8 output projection, so the decoder is about 33 MB
  larger than Xenova's (93 MB against 60 MB for en-es); the translations are the same. Each new
  direction therefore downloads about 33 MB more than an equivalent Xenova pack.
- The four exports are our responsibility: a re-export means uploading new assets to the release (or
  a new release tag) and updating the sizes in the catalog.
- Licences: Omnilingual is Apache-2.0 (its pack's LICENSE). The Hugging Face model cards of every
  Opus-MT checkpoint the app downloads, the Xenova-exported ones included, say Apache-2.0
  (checked 2026-12-06), so the catalog states Apache-2.0; this corrects the CC-BY 4.0 in
  [decision 0006](0006-opus-mt-onnx-through-our-own-ffi.md), which named the Opus-MT project's
  general licence rather than these checkpoints'. The Catalan voice's dataset is CC BY-SA 3.0 ES,
  the Slovak voice's is CC0.
