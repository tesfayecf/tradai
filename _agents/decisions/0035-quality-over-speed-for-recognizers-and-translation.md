# 0035: Quality over speed: recognizer encoders with float depthwise convolutions, base translation models for Spanish → English and English ↔ German, and full windows on slower phones

- **Status:** Accepted
- **Date:** 2026-12-15

## Context

On 2026-12-15 the project owner said that the work on speed had gone too far and had degraded the
quality of transcription and translation, and asked to improve the models' quality while increasing
latency, and size, as little as possible.

Three earlier choices traded quality for speed or size: the NeMo recognizers run with all their
weights quantized to 8 bits; French and German moved to the tiny Opus-MT models, which lost 0.3 to 2.5 chrF
points ([decision 0033](0033-italian-dutch-russian-and-ukrainian.md)), as English ↔ Spanish had
before ([decision 0015](0015-faster-translation.md)); and long utterances are decoded in windows
that shrink on a slow device ([decision 0021](0021-decode-long-english-utterances-in-windows.md)).

Everything below was measured on the x86 development machine; **nothing on an ARM phone**. Word
errors are on the first 200 utterances of each FLEURS test set (lower case, without punctuation),
with a paired bootstrap 95 % interval of the difference; translation is chrF (sacrebleu) on the
first 200 sentences of FLORES-200 devtest.

## Decision

1. **The encoders of English, French, Dutch and Catalan keep their depthwise convolutions in
   float**; every other weight stays 8-bit as before. `tool/nemo/quantize.py` does it, and
   `tool/nemo/export_transducer.py` now calls it. The new encoders are in the release `asr-4`; the
   English pack is now four files of that release instead of sherpa-onnx's archive (its decoder,
   joiner and tokens are copies of the archive's), so a phone that has English downloads only the
   encoder. Spanish, German, Italian, Russian and Ukrainian keep their files: the change made no
   measurable difference there.
2. **Spanish → English, English → German and German → English use the base Opus-MT models**
   (`opus-mt-es-en`, `opus-mt-en-de`, `opus-mt-de-en`, exported by us into the release `models-4`).
   The packs keep their ids; the catalog's new file sizes make a phone download them. English →
   Spanish and the other languages keep their tiny models. `opus-mt-en-de` is CC BY 4.0, so
   `models-4` carries both licences.
3. **A long utterance's windows keep their full size on a slower device**: the decode budget they
   are measured against is what the pause leaves (0.6 s by default) plus 0.6 s after it
   (`ListenRecognizer.finalTextGraceSeconds`), so 1.2 s by default; they shrink, to half at the
   most, only beyond that.
4. **The speak isolate always keeps room for the larger of its two directions**
   (`DeviceTier.budgetsFor`), even when that takes the listen isolate below its fixed share. A
   direction that did not fit would load its models for every sentence.

## Rationale

The request and its limit (as little latency and size as possible) come from the owner (Context).
The measurements chose what to change.

**Quantization of the recognizers.** All-float encoders were the upper bound: French 10.90 →
10.16 %, Italian 10.33 → 9.89, Dutch 24.68 → 21.94, Ukrainian 25.43 → 24.75, Russian 12.79 →
12.90, but each encoder is 456 MB instead of 131, and two of them do not fit a 4 GB phone's
520 MiB. Quantizing one kind of node at a time on Dutch found the culprit:

| Dutch encoder | Size | Word errors |
| --- | --- | --- |
| All 8-bit, per tensor (shipped) | 131 MB | 24.68 % |
| All 8-bit, per channel (signed, unsigned) | 131 MB | 24.68, 24.33 |
| Depthwise convolutions in float | 131 MB | **23.03** |
| Pointwise convolutions in float | 171 MB | 24.29 |
| Only the matrix products 8-bit | 172 MB | 22.59 |
| All float | 456 MB | 21.94 |

Keeping the depthwise convolutions in float costs 0.2 MB and won back 1.65 of the 2.74 points;
quantizing only the matrix products won 0.43 more (not significant, [−1.00, +0.11]) for 41 MB. By
language (each encoder 0.2 MB larger, Catalan's 0.8 MB):

| Language | Before | Depthwise in float | Difference [95 %] |
| --- | --- | --- | --- |
| English | 9.08 % | 8.54 % | −0.54 [−0.96, −0.15] |
| French | 10.90 | 10.23 | −0.66 [−1.14, −0.15] |
| Dutch | 24.68 | 23.03 | −1.65 [−2.36, −0.98] |
| Catalan | 5.39 | 5.45 | +0.06 [−0.04, +0.18] |
| Spanish | 6.83 | 6.85 | +0.02 |
| German | 7.30 | 7.33 | +0.03 |
| Italian | 10.33 | 10.21 | −0.12 |
| Russian | 12.79 | 12.98 | +0.19 |
| Ukrainian | 25.43 | 25.46 | +0.03 [−0.47, +0.54] |

The same float encoder quantized again with another ONNX Runtime version gave different bytes and
0.13 points of difference (Spanish), so differences of that size are noise. French with float
depthwise convolutions is as good as all float (−0.07, [−0.46, +0.32]). The encoders also decode
faster (seconds per second of audio, 60 utterances, two quiet runs each): English 0.0116 and 0.0125
→ 0.0100 and 0.0111, French 0.0134 and 0.0141 → 0.0118 and 0.0112, Dutch 0.0146 and 0.0158 → 0.0124
and 0.0116, Catalan 0.0429 and 0.0459 → 0.0276 and 0.0288. Catalan is adopted for that speed, with
the same word errors; the five languages without a gain keep their files, so their users download
nothing.

The gains barely reach the translation: the recognizer's text translated by the app's tiny model
scored fr → en 59.8 before and 59.7 after, nl → en 45.2 and 45.8, en → es 51.0 and 50.8 (chrF over
all 200 utterances), against 65.4, 57.7 and 54.0 for the reference transcripts. They improve what
the turns show.

**Translation models.** The tiny models lose most where a base model is clearly better. Base
against tiny, chrF (fp32 through transformers for the first eight; for French and German the
figures of decision 0033, where the base models were Xenova's 8-bit exports):

| Direction | Tiny | Base | Gain |
| --- | --- | --- | --- |
| en → es | 54.4 | 55.1 | +0.7 |
| es → en | 55.1 | 57.9 | **+2.8** |
| en → it | 57.5 | 57.6 | +0.1 |
| it → en | 57.8 | 58.8 | +1.0 |
| en → nl | 57.5 | 56.8 | −0.7 |
| nl → en | 57.7 | 59.0 | +1.3 |
| en → ru | 54.1 | 54.7 | +0.6 |
| ru → en | 57.2 | 58.2 | +1.0 |
| en → fr | 66.7 | 67.9 | +1.2 |
| fr → en | 64.8 | 65.1 | +0.3 |
| en → de | 60.4 | 62.8 | **+2.4** |
| de → en | 63.8 | 66.3 | **+2.5** |

A base model is four times the download and several times slower per sentence, so it replaces a
tiny one only where it gains more than 2 points, the size of the largest losses decision 0033
accepted. With the app's own int8 decoder the three gain 3.2 (es → en, 54.8 → 58.0), 2.3 (en → de,
60.4 → 62.7) and 2.6 points (de → en, 63.8 → 66.4). They take 3.6 to 4.7 times as long per sentence
(`mt_bench.dart`, the same 200 sentences, mean and p90):

| Direction | Tiny | Base | Load of the model |
| --- | --- | --- | --- |
| es → en | 16.6 ms (24.3) | 77.5 ms (115.5) | 230 → 545 ms |
| en → de | 20.6 (30.9) | 74.6 (116.6) | 265 → 524 |
| de → en | 20.3 (31.6) | 74.2 (113.8) | 265 → 533 |

The time to the first spoken audio of a request grows less, because the voice takes most of it
(`speak_latency.dart`, 20 FLORES sentences, translation and synthesis of the first sentence): es →
en 1289 → 1390 ms, de → en 1366 → 1462, en → de 546 → 597, 7 to 9 % more.

**Windows.** Smaller windows cost words. Against the whole utterance decoded at once (100
utterances), full windows (8 / 4 / 3 s) cost English 0.18 points and French −0.29 (Spanish 0.25,
decision 0032; Dutch 1.24 on 200 utterances, decision 0033); half windows (4 / 2 / 1.5 s) cost
English 1.16, Spanish 0.63, French 1.39 and Dutch 2.33. For English, which decodes 8 s in about
0.08 s here, the budget of 0.6 s started to shrink the windows on a device 7.5 times slower than
the development machine and halved them at 15 times; with 1.2 s they shrink from 15 times. The
final text of a long utterance comes up to 0.6 s after the pause on a device too slow to decode a
full window inside it. The wait, before and after, with the new encoders (final text after the
end of the utterance, mean and p90 in brackets, ms, 30 FLEURS utterances, slower devices simulated
by `final_latency.dart`):

| Language | ×1 | ×4 | ×8 | ×16 |
| --- | --- | --- | --- | --- |
| English | 11 (97) → 8 (72) | 59 (385) → 43 (285) | 139 (549) → 118 (603) | 588 (1188) → **806** (1545) |
| French | 4 (2) → 3 (1) | 22 (1) → 17 (1) | 50 (232) → 52 (198) | |
| Dutch | 0 (0) → 0 (0) | 3 (0) → 0 (0) | 26 (100) → 23 (1) | 268 (472) → **381** (750) |
| Catalan (no windows) | 0 (0) → 0 (0) | 936 (3498) → 217 (1182) | 3362 (9431) → 1309 (4590) | |

Up to 8 times slower the wait is the same or shorter, but for English's p90 at ×8 (54 ms longer);
at 16 times the larger windows wait 0.1 to 0.2 s longer on average, and keep their words: before,
the same 30 utterances had 0.60 (English) and 2.79 points (Dutch) more word errors at ×16 than at
×1; after, 0.15 and 0.14 fewer. Catalan, which decodes the
whole utterance, gains the most from its faster encoder.

Through the whole pipeline (detector, segmenter, windows; 100 utterances, ×1) the word errors went
from 10.95 to 10.86 % in English (−0.09, [−0.50, +0.32]), 12.43 to 10.46 in French (−1.97,
[−3.03, −0.93]) and 28.68 to 26.79 in Dutch (−1.89, [−2.92, −0.91]), and the compute per second of
speech from 0.075 to 0.062, 0.074 to 0.060 and 0.075 to 0.053.

**Memory.** With the base models, four pairs have a direction larger than the speak share of a
4 GB phone (Spanish–German, Spanish–Slovak, German–Slovak, and Slovak–Ukrainian, which already had
one). Without point 4 those would load their translation models for every sentence; with it they
load a recognizer at a change of speaker instead (about 0.4 s on x86, unmeasured on ARM), as
Catalan–Ukrainian already did, and German–Catalan joins them. English–Spanish needs 525 MiB against
520, so it keeps one translation direction at a time, loaded while its speaker talks, as 29 of the
45 pairs now do (21 before), English–German among them.

## Alternatives considered

- **Beam search for the offline recognizers** (4 paths): −0.05 to −0.35 points in four languages,
  +0.04 and +0.06 in Italian and Russian, for 2.2 times the compute.
- **Beam search for the translation** (4 paths, tiny models): +0.0 to +0.6 chrF.
- **Float encoders**: up to 2.74 points better (Dutch), but 3.5 times the size; two do not fit a
  4 GB phone.
- **Only the matrix products quantized**: 0.43 points more for Dutch, not significant, for 41 MB
  more per language.
- **Base models for every direction that has a tiny one**: gains of −0.7 to +1.3 chrF outside
  the three chosen, for four times the size.
- **Committing whole words at the windows' seams**: a prototype gave more errors (English 9.51 %,
  Dutch 26.13 %).
- **Raising the standard tier's 520 MiB** so that English–Spanish keeps both directions (526 MiB
  would do): the figure was never measured on a phone
  ([open questions](../memory/open-questions.md)).

## Consequences

- Captions in English, French and Dutch have fewer word errors; Spanish → English and English ↔
  German translate 2.3 to 3.2 chrF points better.
- Downloads grow: English–Spanish from 389 to 531 MB (the base model, 112 MB more, and English as
  separate files, 29 MB more than the compressed archive), English–German from 376 to 609 MB; a
  phone that has the packs downloads the base models and the new encoders (131 to 138 MB each).
- Spanish → English and English ↔ German take 55 to 60 ms more per sentence on x86, 7 to 9 % more
  to the first spoken audio; on a 4 GB phone six pairs load a recognizer and 29 pairs a translation
  direction at a change of speaker.
- On a phone 16 times slower than the development machine, the final text of a long utterance
  comes 0.1 to 0.2 s later than before on average (simulated); up to 8 times slower it comes about
  as early as before, Catalan's much earlier.
- New releases `asr-4` and `models-4`, with their notices (`tool/licences/`).
- Nothing is measured on an ARM phone ([open questions](../memory/open-questions.md)).
