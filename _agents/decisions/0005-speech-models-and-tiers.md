# 0005: Speech models and device tiers

- **Status:** Accepted; the languages of the first release are superseded by 0013
- **Date:** 2026-12-06

## Context

The brief proposed Moonshine v2 streaming for English, per-language streaming Zipformer models for
other languages, Nemotron 3.5 streaming on 6 GB+ phones, and Silero VAD, with about 500 MB of models
loaded at once on a 4 GB phone.

## Decision

- **VAD:** Silero VAD v5 through sherpa-onnx.
- **ASR, standard tier:** one streaming Zipformer transducer per language through sherpa-onnx's
  `OnlineRecognizer`, including English. Moonshine is not used.
- **ASR, high tier (≥ 5.5 GB RAM reported, which covers "6 GB" phones):** the multilingual Nemotron
  3.5 streaming int8 model, when its pack is installed and the user enables it.
- **Languages in the first release:** English, Spanish, French, German, Russian and Chinese: the
  languages with a streaming Zipformer, Opus-MT models in both directions with English and a Piper
  voice.
- **Budget:** a least-recently-used model cache with a byte budget per tier (see `ARCHITECTURE.md`).

## Rationale

sherpa-onnx 2.0.3 supports Moonshine only in the offline recognizer (`OfflineMoonshineModelConfig`);
its online recognizer and C API have no Moonshine model, so Moonshine cannot give live captions
through the runtime the brief chose. Streaming Zipformers exist for English and keep one recognizer
type for every language. The tier threshold sits below 6 GB because Android reports total memory
minus reserved memory.

## Alternatives considered

- **Moonshine offline on each utterance:** no live captions; may be added later as a second pass.
- **Whisper:** rejected by the brief (no streaming, slow on budget CPUs).

## Consequences

- A language is offered only when all of its packs exist in the catalog.
- Nemotron's supported languages must be checked before offering it for a language.
