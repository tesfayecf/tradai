# 0007: Piper voices with piper_phonemize; the app is GPL-3.0

- **Status:** Accepted
- **Date:** 2026-12-06

## Context

sherpa-onnx 2.0.0 removed espeak-ng and piper-phonemize (changelog: "Remove espeak-ng and
piper-phonemize from sherpa-onnx"). Piper VITS and Kokoro voices now need phonemes from the caller,
which the sherpa-onnx examples get from the `piper_phonemize` package (GPL-3.0, wraps espeak-ng).

## Decision

Use Piper VITS voices (int8 where available) and `piper_phonemize` for phonemes. Kokoro is an
optional voice on the high tier. Android system TTS is not used. The app is licensed GPL-3.0-or-later.

## Rationale

The brief named Piper voices and noted that Piper and espeak-ng are GPL-3.0, "fine for an
open-source app". No other offline phonemizer covers our languages.

## Alternatives considered

- **Lexicon files only:** no lexicon covers arbitrary translated text.
- **Android system TTS:** quality and language availability depend on the phone; the brief named it
  as the last resort only.

## Consequences

- The source must be published under GPL-3.0 with the app.
- `piper_phonemize` ships espeak-ng data (about 19 MB) as assets, extracted once at first start.
