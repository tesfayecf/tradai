# 0045: German ↔ English with three of the six decoder layers

- **Status:** Accepted
- **Date:** 2026-12-27

## Context

English ↔ German needs base models because the tiny ones translate clearly worse ([decision 0035](0035-quality-over-speed-for-recognizers-and-translation.md)).
The project owner asked for better models without losing speed. For Spanish → English a smaller base model had failed
([decision 0043](0043-spanish-and-english-trained-further.md)): it wrote "??" in names.

## Decision

1. **English → German and German → English are Helsinki-NLP's base models with three of their six decoder layers** (the first, third and last),
   trained for four hours (`tool/opus_mt/distill_kaggle.py`) on 3.1 and 3.8 million pairs: translations by `opus-mt-tc-bible-big-deu_eng_fra_por_spa-gmw` and
   `opus-mt-tc-bible-big-gmw-en` (Apache-2.0), and about 204,000 translations people wrote on Tatoeba, twice each. The weights are the trained ones alone.
2. **They are the packs `mt-en-de-2` and `mt-de-en-2`**, in the release `models-6`. The encoder of English → German has exactly the size of the old one, and an
   update keeps files whose size did not change: under the old id a phone would have used the old encoder with the new decoder.
3. **German pairs in which a noun is in lower case are left out** (14,810 of 2.7 million): the teacher does that now and then.

## Rationale

The request comes from the owner; the measurements chose the models. chrF in the app's own decoder with the 8-bit files, with the paired bootstrap
95 % interval of the difference; the tests are those of [decision 0042](0042-translation-models-trained-further.md):

| | English → German, `models-5` | Now | Difference | German → English, `models-5` | Now | Difference |
| --- | --- | --- | --- | --- | --- | --- |
| FLORES, 1,012 written sentences | 62.54 | 63.70 | +1.16 [+0.68, +1.67] | 66.14 | 66.66 | +0.52 [+0.14, +0.90] |
| Tatoeba Challenge, 2,000 everyday sentences | 63.43 | 64.89 | +1.46 [+0.81, +2.06] | 67.82 | 68.60 | +0.79 [+0.14, +1.34] |
| Newer than the published models, 1,200 everyday sentences | 62.31 | 63.53 | +1.22 [+0.43, +2.01] | 68.34 | 70.65 | +2.31 [+1.54, +3.09] |
| Size | 101.2 MB | 88.1 MB | | 102.0 MB | 88.9 MB | |

- **Time**, both at the same moment on two cores each, then with the cores swapped (150 written and 300 everyday sentences, a server's processor): English → German 93.5 and
  93.5 ms a sentence before, 70.6 and 73.2 now (−23 %); German → English 88.6 and 98.8 before, 62.9 and 64.3 now (−32 %).
- **No "??" for a letter or a sign**: the only one in 9,424 answers doubles the question mark of a question. German spells the foreign names of these tests with
  letters its word pieces have.
- **The word lists of [decision 0040](0040-base-translation-models-without-the-words-they-never-use.md)** serve the new models:
  none of the 9,424 translations differs between the whole and the trimmed files.

## Alternatives considered

- **Two decoder layers:** smaller and faster still, and weaker than three in Spanish. Not trained, to save GPU hours.
- **All six layers, trained further:** the way of Spanish → English. Not needed: three layers are better than today's six on every test.

## Consequences

- The release `models-6` must exist before an app version with this change is released. It now also needs the licence text of CC BY 4.0, which `opus-mt-en-de` has.
- A phone with German downloads 177 MB again, and the app offers to delete the old packs. Memory use falls by 26 MB for the two directions.
- Nothing is measured on a phone.
