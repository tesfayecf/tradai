# 0014: A streaming recognizer for Slovak

- **Status:** Accepted
- **Date:** 2026-12-07

## Context

[Decision 0010](0010-offline-recognizer-and-own-opus-mt-exports.md) gave Slovak the offline
Omnilingual CTC model, because the sherpa-onnx `asr-models` release has no streaming recognizer for
it. Being offline, Omnilingual re-decodes the whole utterance for each caption and once more at the
end, and it writes lower case without punctuation. On 2026-12-07 the project owner made Catalan,
Spanish, English and Slovak the languages that must work reliably
([decision 0013](0013-chinese-and-russian-are-no-longer-offered.md)).

`neurlang/zipformer2-66m-streaming-sk` on Hugging Face is a 66 M-parameter streaming Zipformer2
transducer for Slovak, fine-tuned from icefall's English streaming Zipformer on 3,300 hours of
Slovak, and published in the sherpa-onnx layout (`encoder.int8.onnx`, `decoder.int8.onnx`,
`joiner.int8.onnx`, `tokens.txt`; 72 MB). Licence: CC BY 4.0.

Measured on the development machine (`tool/bench/asr_bench.py`, sherpa-onnx 2.0.3, 2 threads, audio
fed in 100 ms chunks with the app's 1.5 s of padding; Omnilingual re-decoding every 1.2 s like
`OfflineBufferedRecognizer`), on the first 79 utterances (939 s) of the FLEURS Slovak test set:

| Recognizer | WER | Compute per second of audio | Wait for the final text |
| --- | --- | --- | --- |
| Omnilingual 300M CTC (before) | 21.5 % | 0.67 s | 1.3 s mean, 1.8 s p90 |
| zipformer2-66m-streaming-sk | 10.8 % | 0.02 s | 28 ms mean, 45 ms p90 |
| Nemotron 3.5 streaming, language `sk` | 28.2 % | 0.14 s | 192 ms mean, 222 ms p90 |

## Decision

- Slovak uses `zipformer2-66m-streaming-sk` through the existing streaming-transducer path: pack
  `asr-sk`, downloaded file by file from Hugging Face at the fixed revision
  `724357ffb7c7fa1c7137ac05b5fb3699b175c71a`, so the files cannot change under the app.
- The Omnilingual recognizer now serves Catalan only.
- Slovak uses this recognizer on every tier: Nemotron, when the user enables it on the high tier,
  no longer serves Slovak, since it makes more than twice the errors (table above).

## Rationale

On real Slovak speech it halves the word error rate, needs about a thirtieth of the compute, gives
true live captions, and has the final text ready as soon as speech ends. It needs no new code: the
app already runs streaming transducers. It also writes capitals and some punctuation, which the
translation model handles better than lower-case text without punctuation. The owner's priority is
Slovak reliability (decision 0013).

## Alternatives considered

- **Keep Omnilingual:** twice the errors, and the slowest recognizer in the app.
- **Nemotron 3.5 for everyone:** about 680 MB in memory; offered only on phones with 6 GB or more.
- **Whisper-based Slovak models (KInIT):** offline and far larger; not runnable in real time on a
  budget phone.

## Consequences

- The Slovak pack is 72 MB instead of the 292 MB Omnilingual download. A Slovak–English
  conversation no longer loads a recognizer larger than the listen budget; Catalan still does.
- CC BY 4.0: the pack's licence text credits the author, and the licences screen shows it.
- Known limits (model card): English words are spelled letter by letter; numbers come out as words or
  digits inconsistently.
- The model was trained partly on the Lili corpus, the speaker of the Piper voice `sk_SK-lili`, so
  the Slovak round-trip model test is easier for it than real speech. The FLEURS numbers above are the
  reference. Its accuracy on a phone's microphone is not measured.
- Slovak's recognizer in decision 0010 (point 1) is superseded by this record.
