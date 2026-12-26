# 0043: Spanish → English trained further at the same size

- **Status:** Accepted
- **Date:** 2026-12-26

## Context

On 2026-12-26 the project owner put the Spanish–English translation models before everything else. [Decision 0042](0042-translation-models-trained-further.md)
had kept the base model of Spanish → English, because the smaller ones wrote "??" in names.

## Decision

1. **Spanish → English is Helsinki-NLP's base model trained further, with all its layers** (`tool/opus_mt/distill_kaggle.py`): on 4.4 million
   sentences translated by `opus-mt-tc-big-cat_oci_spa-en` (CC BY 4.0) and on people's translations from Tatoeba, twice each. The released
   weights are 0.3 of the published ones and 0.7 of the trained ones (`tool/opus_mt/blend.py`), chosen on 500 development sentences.
2. **It is the pack `mt-es-en-2`**, in the release `models-6`. All its large files have exactly the size of the old ones, and an update
   keeps files whose size did not change (`PackInstaller.install`): under the old id a phone would fetch the new `config.json`, keep the
   old weights and take the pack for up to date. **A model trained further at the same size always needs a new id.**
3. **The smaller Spanish → English models are given up**, after three rounds.

## Rationale

The request comes from the owner; the measurements chose the model. chrF in the app's own decoder with the 8-bit files, with the paired
bootstrap 95 % interval of the difference; the tests are those of decision 0042:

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

## Alternatives considered

- **3 of the 6 decoder layers** (90.5 MB, faster), third round, without the training pairs in which the teacher wrote "unknown": better on
  everyday sentences (+1.17 [+0.64, +1.75] and +1.26 [+0.58, +1.91]), but it loses on FLORES (−0.37 [−0.72, −0.03]) and still writes "??" in 7
  sentences, for letters of foreign names ("Chi ?? in ?? u"). The base model spells those with pieces of the Spanish list.
- **2 layers:** −0.49 [−0.88, −0.17] on FLORES, and the same "??".

## Consequences

- The release `models-6` must exist before an app version with this change is released. Its notice names the teacher and the training text.
- A phone with Spanish and English downloads 104 MB again, and the app offers to delete the old pack.
- Nothing is measured on a phone.
