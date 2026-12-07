# 0006: Translation with Opus-MT ONNX models through our own ONNX Runtime FFI

- **Status:** Accepted; the decoder without past and the pivot for every pair without English are superseded by 0015
- **Date:** 2026-12-06

## Context

The brief preferred Bergamot (Firefox Translations int8 Marian models via bergamot-translator), with
Opus-MT as the fallback. The app is Flutter, for Android and later iOS.

## Decision

Use Opus-MT Marian models in ONNX format (the `Xenova/opus-mt-*` int8 exports: encoder, decoder
without past, `source.spm`, `target.spm`, `vocab.json`, `config.json`). Run them with the ONNX
Runtime library that the `sherpa_onnx` plugin already ships, through a minimal `dart:ffi` binding of
the ONNX Runtime C API written by us. The SentencePiece unigram tokenizer and the greedy decoder are
our own Dart code, checked against Hugging Face's `MarianTokenizer` and a Python ONNX Runtime run.
Pairs without English pivot through English. A translator is behind an interface so a Bergamot
engine can be added later.

## Rationale

- There is no maintained, verified Flutter binding for bergamot-translator. Building marian-dev with
  intgemm/ruy for Android and iOS is a large native project, and the Android app that ships Firefox
  models (offline-translator) uses slimt, which is GPL-2.0.
- ONNX Runtime 1.28.2 is already inside the APK through sherpa-onnx; reusing it adds no binary and no
  version conflict. A second ONNX Runtime package would load a second copy of the library.
- The whole translation path runs on the Linux development machine, so it is tested before it
  reaches a phone.

## Alternatives considered

- **Bergamot via `mariannmt_wrapper`:** unverified, compiles native code from source snapshots.
- **CTranslate2:** another large native build per platform.
- **NLLB, SeamlessM4T, HY-MT, Madlad:** excluded by the brief (licence or memory).

## Consequences

- An Opus-MT direction is about 113 MB on disk (int8 encoder + decoder), larger than a Bergamot
  model (about 31 MB). With pivoting, up to four directions may be needed; the LRU cache keeps the
  budget.
- Opus-MT models are CC-BY-4.0: the app shows attribution in its licences screen.
