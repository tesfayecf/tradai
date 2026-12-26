# 0043: Spanish ↔ English trained further at the same size

- **Status:** Accepted
- **Date:** 2026-12-27

## Context

On 2026-12-26 the project owner put the Spanish–English translation models before everything else. [Decision 0042](0042-translation-models-trained-further.md)
had kept the base model of Spanish → English, because the smaller ones wrote "??" in names.

## Decision

1. **Spanish → English is Helsinki-NLP's base model trained further, with all its layers** (`tool/opus_mt/distill_kaggle.py`): on 4.4 million
   sentences translated by `opus-mt-tc-big-cat_oci_spa-en` (CC BY 4.0) and on people's translations from Tatoeba, twice each. The released
   weights are 0.3 of the published ones and 0.7 of the trained ones (`tool/opus_mt/blend.py`), chosen on 500 development sentences.
2. **English → Spanish is Helsinki-NLP's tiny model trained further** in the same way, on 2.7 million sentences translated by
   `opus-mt-tc-big-en-cat_oci_spa` (CC BY 4.0) and 111,526 translations people wrote on Tatoeba, twice each. The released weights are the
   trained ones alone.
3. **They are the packs `mt-es-en-2` and `mt-en-es-2`**, in the release `models-6`. All their large files have exactly the size of the old ones, and an update
   keeps files whose size did not change (`PackInstaller.install`): under the old id a phone would fetch the new `config.json`, keep the
   old weights and take the pack for up to date. **A model trained further at the same size always needs a new id.**
4. **The smaller Spanish → English models are given up**, after three rounds.

## Rationale

The request comes from the owner; the measurements chose the model. chrF in the app's own decoder with the 8-bit files, with the paired
bootstrap 95 % interval of the difference; the tests are those of decision 0042.

**Spanish → English:**

| | `models-5` | Now | Difference [95 %] |
| --- | --- | --- | --- |
| FLORES, 1,012 written sentences | 58.03 | 58.13 | +0.09 [−0.17, +0.38] |
| Tatoeba Challenge, 2,000 everyday sentences | 75.17 | 77.22 | +2.05 [+1.58, +2.56] |
| Newer than the published models, 1,200 everyday sentences held out | 70.79 | 72.04 | +1.25 [+0.69, +1.86] |
| Sentences with "??", of 4,712 | 0 | 0 | |
| Size | 103.7 MB | 103.7 MB | |

- **The room was small.** The teacher itself scores 59.7 on FLORES and 76.5 on Tatoeba.
- **People's translations help on everyday sentences**: with them the trained weights score 77.5 on Tatoeba, without them 76.7.
- **Time**, the two at the same moment on two cores each, then with the cores swapped (150 written and 300 everyday sentences, a server's
  processor): 153.6 and 150.5 ms a sentence before, 148.5 and 147.0 now.
- **The word lists of [decision 0040](0040-base-translation-models-without-the-words-they-never-use.md)** serve the new model: none of 4,712
  translations differs between the whole and the trimmed files.

**English → Spanish:**

| | `models-2` | Now | Difference [95 %] |
| --- | --- | --- | --- |
| FLORES, 1,012 written sentences | 53.87 | 54.46 | +0.59 [+0.25, +0.93] |
| Tatoeba Challenge, 2,000 everyday sentences | 70.23 | 72.09 | +1.86 [+1.31, +2.43] |
| Newer than the published models, 1,200 everyday sentences held out | 72.88 | 73.70 | +0.81 [−0.29, +1.80], not shown |
| Answers that start with a stray dash, of 3,700 | 15 | 5 | |
| Size | 37.1 MB | 37.1 MB | |

- **The mix was a near tie** on the 500 development sentences: 76.09 with the trained weights alone, 76.08 with half of them, 75.96 with 0.7.
- **Forms of address and regional words**, which the owner asked about, do not change: of 3,700 answers "vosotros" forms appear in 3 (4 before;
  32 where people translated), "ustedes" in 6 (6; 27), words of Spain 46 times (47) and of America 18 (15). The model says "tú" nearly always.
- **Time: no difference shown, on a busy server.** Eight runs side by side took 36.2 ms a sentence before and 38.2 now (means; single runs from 31 to
  42), and four alternate runs on the same cores 23.1 and 21.7 s of processor time (medians; from 17 to 41). The network is the same, and its answers
  are 1.4 % longer.

## Alternatives considered

- **English → Spanish with the Spanish → English pairs turned round** (3.3 million, so that the Spanish side is what people wrote): weaker
  everywhere, −0.10 [−0.45, +0.24] on FLORES and +0.90 [+0.36, +1.51] on Tatoeba.

- **3 of the 6 decoder layers** (90.5 MB, faster), third round, without the training pairs in which the teacher wrote "unknown": better on
  everyday sentences (+1.17 [+0.64, +1.75] and +1.26 [+0.58, +1.91]), but it loses on FLORES (−0.37 [−0.72, −0.03]) and still writes "??" in 7
  sentences, for letters of foreign names ("Chi ?? in ?? u"). The base model spells those with pieces of the Spanish list.
- **2 layers:** −0.49 [−0.88, −0.17] on FLORES, and the same "??".

## Consequences

- The release `models-6` must exist before an app version with this change is released. Its notice names the teacher and the training text.
- A phone with Spanish and English downloads 141 MB again, and the app offers to delete the old packs.
- Nothing is measured on a phone.
