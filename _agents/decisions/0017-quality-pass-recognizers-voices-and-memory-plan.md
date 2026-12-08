# 0017: A quality pass: beam search, Parakeet for English, better voices, a memory plan

- **Status:** Accepted
- **Date:** 2026-12-08

## Context

The project owner asked for the next optimization to raise the quality of transcription,
translation and speech, with the timing kept constant. The bottleneck order was measured on the
development machine (x86, sherpa-onnx 2.0.3, 2 threads) with FLEURS test utterances
(`tool/bench/asr_bench.py`), UTMOS (SpeechMOS `utmos22_strong`) and round-trip word errors for the
voices (`tool/bench/tts_synth.dart` renders them through the app's own phonemizer and synthesizer;
the scoring scripts are described in [`DEVELOP.md`](../../DEVELOP.md)).

Streaming recognizers (Kroko English, Spanish, French, German; the Slovak Zipformer) ran with
greedy search. Piper voices were int8 and the Spanish one (davefx) was the weakest.

## Decision

1. **Beam search for streaming recognizers.** `OnlineRecognizerConfig` uses
   `modified_beam_search` with `maxActivePaths: 8`, except for Nemotron (`AsrModel.beamSearch`),
   which uses greedy search: on it the beam made more word errors, cost more and made the final text
   lose its last words four times as often (table below).
2. **English uses NVIDIA's Parakeet-TDT 110M** (sherpa-onnx's int8 export, pack `asr-en-2`) through
   the offline NeMo transducer path of [decision 0016](0016-a-faster-recognizer-for-catalan.md).
   It writes capitals and punctuation.
3. **Voices:** Spanish uses `es_MX-claude-high` (espeak voice `es-419`, pack `voice-es-2`); English,
   Spanish and Catalan use the **fp32** Piper files (`voice-en-2`, `voice-es-2`, `voice-ca-2`).
   Slovak, French and German voices are unchanged. The `Synthesizer` can take noise scales; the
   defaults (0.667 and 0.8) are kept.
4. **Pair-aware memory plan.** The English and Spanish recognizers together take 279 MiB against the
   234 MiB listen share of a 4 GB phone. The listen and speak isolates now get their budget from
   what the chosen pair needs (`Catalog.memoryNeeds`, `DeviceTier.budgetsFor`), as long as the
   speak isolate's translators and voices still fit in the rest; both workers accept `setBudget`.
5. Packs whose files changed get **new ids**, because archive packs are not size-checked, so
   phones that have the old ones download the new ones.

## Rationale

Measured on the development machine:

| Change | Before | After |
| --- | --- | --- |
| Beam 8, English (Kroko, 100 FLEURS utterances) | WER 18.4 % | 15.2 % (beam 16: 14.5 %) |
| Beam 8, Slovak (100 utterances) | 11.0 % | 9.7 % |
| Beam 8, Spanish (100 utterances) | 6.6 % | 6.5 % |
| Compute of beam 8 | 0.020–0.035 | 0.027–0.038 of real time |
| Beam 8 on Nemotron English (60 FLEURS utterances), **not adopted** | WER 12.8 %, compute 0.140, final text 179 ms after the end | 14.9 %, 0.186, 224 ms |
| Beam 8 on Nemotron Spanish (60 utterances), **not adopted** | WER 6.2 %, compute 0.139, 183 ms | 6.4 %, 0.188, 243 ms |
| Beam 8 on Nemotron Spanish, one synthesized sentence 160 times: final texts that do not end with its last word, **not adopted** | 7 of 160 | 28 of 160 (at 0.8, 1.5 and 3.0 s of padding alike) |
| Parakeet vs Kroko beam 8, English (60 utterances) | 13.9 % | 8.5 % (8.0 % with beam) |
| Spanish voice, int8: davefx → claude | UTMOS 2.37, round-trip WER 3.9 % | UTMOS 3.24, 3.0 % |
| fp32 instead of int8 | UTMOS en 4.30 → 4.47, es 3.24 → 3.48, ca 3.06 → 3.20 | RTF 0.107 → 0.038 (es), 0.106 → 0.037 (en) |

Beam 16 gains little over 8 and costs more, so 8 was kept. The fp32 files synthesize 2.3 to 2.8 times
faster than the int8 ones on x86, so the speech starts earlier despite the better quality.

Parakeet is slower than Kroko in compute (0.065 against 0.023 of real time, final text after about
110 ms against 33 ms) and, being offline, shows captions in steps like Catalan; the word-error rate
drops by 40 %. For the Slovak voice noise scales 0.3/0.8 gave a little better UTMOS (1.99 against
1.89) but still a round-trip WER around 22 %: not adopted, because the voice itself is the limit.

## Alternatives considered

- **Beam search in translation** (beam 2 and 4 over the cached decoder): chrF identical to greedy
  (en→es 54.9 both) at 4 to 8 times the time (13.6 ms against 56 to 110 ms per sentence). Rejected.
- **NeMo streaming English models** (480 and 1040 ms chunks, 60 FLEURS utterances): WER 34.6 % and
  23.9 %, worse than Kroko (13.9 %). Not used.
- **A beam for the Catalan Conformer:** 5.41 % against 5.28 % greedy and slower. Not used.
- **A beam for Nemotron:** worse on every measure above (`asr_bench.py` kinds `streaming` and
  `streaming-beam`); found when the Nemotron Spanish round-trip test failed in 2 of 20 runs with the
  beam and in none of 40 without it.
- **Moonshine for Spanish** (3.7 % WER on 60 utterances, but 1.6 s to the final text against 37 ms
  for Kroko): too slow for the timing constraint.
- **Other voices** (English lessac, ryan, libritts_r, hfc_female; Spanish miro, sharvard, ald,
  daniela): lower UTMOS or higher round-trip errors than the chosen ones (English amy fp32: UTMOS
  4.47, 3.6 % round-trip WER; the best other English voice, ryan high: 4.34 and 5.3 %).

## Consequences

- English captions appear in steps (the offline path) and English needs 131 MB of listen memory;
  the pair-aware plan keeps both recognizers of a pair loaded. The longer wait for the final text
  that Parakeet and the beam first caused is removed by [decision 0019](0019-final-text-without-waiting.md).
- Everything above is measured on x86. **ARM speed of Parakeet and of the fp32 voices is not
  measured** ([open questions](../memory/open-questions.md)).
- Slovak speech quality stays the weakest of the four languages: no better Slovak Piper voice
  exists among the ones tried (`sk_SK-lili`, a Coqui VITS voice gave 24 % round-trip WER).
