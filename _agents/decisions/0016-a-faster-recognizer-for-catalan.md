# 0016: A faster recognizer for Catalan

- **Status:** Accepted
- **Date:** 2026-12-07

## Context

[Decision 0010](0010-offline-recognizer-and-own-opus-mt-exports.md) gave Catalan the offline
Omnilingual CTC model, because no streaming recognizer for Catalan exists in the sherpa-onnx
`asr-models` release. Omnilingual is large (366 MB in memory, more than the standard tier's listen
budget of 234 MB, so it evicted every other recognizer) and, being offline, the app re-decodes the
whole utterance for each caption and once more at the end. The project owner made Catalan one of
the four languages that must work reliably and asked for a faster Catalan recognizer
([decision 0013](0013-chinese-and-russian-are-no-longer-offered.md)).

`projecte-aina/stt_ca-es_conformer_transducer_large` (Barcelona Supercomputing Center, CC BY 4.0) is
a 120 M-parameter NeMo Conformer-Transducer fine-tuned from NVIDIA's Spanish model on 7,426 hours
of Catalan and Spanish; it outputs lower-case text without punctuation. It is published only as a
`.nemo` file. The ONNX copies on Hugging Face (`ferran-artero/…-onnx`, `OpenVoiceOS/…-onnx`) use a
combined decoder-joiner layout that sherpa-onnx cannot load, so we export it ourselves with
sherpa-onnx's NeMo transducer procedure (`tool/nemo/export_transducer.py`: encoder, decoder and
joiner, dynamically quantized to int8).

Measured on the development machine (`tool/bench/asr_bench.py`, sherpa-onnx 2.0.3, 2 threads,
offline models re-decoding every 1.2 s like `OfflineBufferedRecognizer`), on the first 80
utterances (953 s) of the FLEURS Catalan test set. The references write numbers as digits and the
Conformer writes them as words, which counts against it:

| Recognizer | WER | Compute per second of audio | Wait for the final text | In memory |
| --- | --- | --- | --- | --- |
| Omnilingual 300M CTC (before) | 18.4 % | 0.57 s | 1.1 s mean, 1.7 s p90 | 366 MB |
| stt_ca-es_conformer_transducer_large, int8 | 5.0 % | 0.24 s | 0.44 s mean, 0.64 s p90 | 142 MB |

## Decision

- Catalan uses the Conformer-Transducer through the existing offline path (`OfflineBufferedRecognizer`
  over a sherpa-onnx `OfflineRecognizer` with model type `nemo_transducer`): pack `asr-ca`, with
  `encoder.int8.onnx`, `decoder.int8.onnx`, `joiner.int8.onnx` and `tokens.txt`, hosted as assets
  `asr-ca.<file>` of the GitHub release `asr-1` of this repository.
- Omnilingual is removed from the catalog and the app: Catalan and Slovak no longer use it, and no
  other language needs it. Its code path (`AsrKind.offlineOmnilingualCtc`) is replaced by
  `AsrKind.offlineNemoTransducer`. The benchmark script still supports it for comparisons.
- The model is bilingual (Catalan and Spanish) but serves Catalan only; Spanish keeps its streaming
  Zipformer.

## Rationale

About a quarter of the word errors, a bit over twice less compute, a final text ready in under half
a second instead of over a second, and 142 MB instead of 366 MB, so the standard tier's listen
budget holds it next to a streaming recognizer instead of evicting everything. No new code path:
only the model configuration of the existing offline decoder changed.

## Alternatives considered

- **Keep Omnilingual:** four times the errors and over twice the compute.
- **The ONNX copies on Hugging Face:** a layout sherpa-onnx cannot load; they are the same weights.
- **`nvidia/stt_ca_conformer_transducer_large` (Catalan only):** not measured; the Aina model is
  newer and trained on far more Catalan.
- **A streaming Catalan model:** none exists for sherpa-onnx; training one needs GPUs and thousands
  of hours of audio, which this machine lacks.
- **`CLiC-UB/stt_ca-es_conformer_transducer_large-rapnic-all`:** CC BY-NC 4.0, so not usable in a
  GPL app that others may distribute commercially.

## Consequences

- Catalan users download a 142 MB pack instead of the 292 MB Omnilingual pack; a pack already
  downloaded stays in the phone's storage, unlisted, like those of the dropped languages.
- The model is offline: captions are decoded again from the start every 1.2 s, as before.
- CC BY 4.0: the pack's licence text credits the authors, and the licences screen shows it.
- The model was trained partly on Parlament-Parla and Common Voice; FLEURS (read Wikipedia
  sentences) is out of domain for it, but it is not a phone microphone either. ARM speed is not
  measured (`open-questions.md`).
- The export needs NeMo (about 5 GB of Python packages); it is documented in `DEVELOP.md` and is
  not part of the quality gate.
