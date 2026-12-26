# 0042: Translation models trained further with a larger teacher

- **Status:** Accepted
- **Date:** 2026-12-26

## Context

English → Ukrainian sometimes answered in Russian on short phrases ("I don't understand." → "Я не понимаю.",
[decision 0033](0033-italian-dutch-russian-and-ukrainian.md)), and Spanish → English and English ↔ German need base models of about
150 MB because the tiny ones translate clearly worse ([decision 0035](0035-quality-over-speed-for-recognizers-and-translation.md)). The
project owner asked on 2026-12-25 to retrain models on Kaggle "to improve the performance", without losing speed.

## Decision

1. **English → Ukrainian is Helsinki-NLP's base model trained further** (`tool/opus_mt/distill_kaggle.py`) on 2.4 million sentences that
   a larger model, `opus-mt-tc-big-en-zle` (CC BY 4.0), translated, and on 101,004 translations people wrote on Tatoeba, four times
   each. The released weights are half of the published ones and half of the trained ones (`tool/opus_mt/blend.py`).
2. **Spanish → English and English ↔ German keep their base models** ([decision 0040](0040-base-translation-models-without-the-words-they-never-use.md)): no
   smaller model has passed yet (Alternatives).

## Rationale

The request comes from the owner; the measurements chose the models. chrF (0 to 100, more is better) in the app's own decoder with the
8-bit files, with the paired bootstrap 95 % interval of the difference. **FLORES** is written text (FLORES-200 devtest, 1,012 sentences).
**Fair everyday** is short sentences added to Tatoeba since April 2022, which neither the published models nor the training have seen.

**English → Ukrainian.** The published model was trained on part of the Tatoeba Challenge test: of 193 of its sentences of eight words or
more it writes 38 word for word as the reference, and its much better teacher 7. So that test does not decide.

| | Published | Now | Difference [95 %] |
| --- | --- | --- | --- |
| FLORES | 47.13 | 54.98 | +7.85 [+7.18, +8.54] |
| Fair everyday, 892 sentences | 62.70 | 64.60 | +1.90 [+0.84, +2.90] |
| Tatoeba Challenge, 2,000 sentences | 70.14 | 70.64 | +0.51 [−0.25, +1.20] |
| Answers a detector flags as Russian, of 1,292 everyday sentences | 48 | 2, both false alarms | |
| Size | 98.9 MB | 98.9 MB | |

- **Half of the weights, not all.** All of them gain 9.9 points on FLORES but lose 1.9 on Tatoeba: the model then speaks as its teacher
  does, which is worse than the published model on everyday sentences. The half was chosen on 400 other sentences of the fair set.
- **Three rounds.** The first lost 2.8 points on the fair everyday set, so the second added people's translations. The second wrote "??" in
  10 of 1,012 written sentences: the teacher's sign for "unknown", which the tokenizer turns into question marks. The third left those
  pairs out. **"??" is left in 2 of 1,012 written sentences** and in none of 3,292 everyday ones; the published model never writes it.
  The fair everyday set was looked at after each round, so its gain may be slightly flattered.
- **Time**, the two at the same moment on two cores each, then with the cores swapped (150 written and 300 everyday sentences, a server's
  processor): 98.7 and 90.6 ms a sentence before, 94.4 and 94.3 now.

- **The word lists of [decision 0040](0040-base-translation-models-without-the-words-they-never-use.md)** were counted on the published
  model. They serve the new one too: none of 4,304 translations differs between the whole and the trimmed files.

## Alternatives considered

- **English → Ukrainian with 2 of the 6 decoder layers** (81 MB, and faster): +8.7 on FLORES, but −4.0 [−5.0, −2.9] on
  Tatoeba and no gain on the fair everyday set (−0.8 [−2.2, +0.5]).
- **A tiny Spanish → English model** (38 MB): trained the same way it goes from 54.9 to 56.0 on FLORES and from 70.9 to 73.1 on Tatoeba, still
  2.1 and 2.0 points below the base model.
- **Spanish → English with 3 of the 6 decoder layers** (90.5 instead of 98.6 MB), second round: better on everyday sentences (+1.10 [+0.54, +1.67]
  on Tatoeba, +1.02 [+0.50, +1.56] on the fair set) and about level on FLORES (−0.31 [−0.63, +0.00]), but it writes "??" for letters and signs in names
  and prices ("Erdo ?? an", "£") in 7 of 1,012 written sentences, which the base model never does. Not taken; a third round without those
  training pairs is the next step. With 2 layers it loses on FLORES (−0.53 [−0.90, −0.19]).

## Consequences

- The files are in the release `models-5` ([decision 0040](0040-base-translation-models-without-the-words-they-never-use.md)), which must
  exist before an app version with this change is released. Its notice names the teachers and the training text.
- The training text: Tatoeba (CC BY 2.0 FR), Common Voice's sentences (CC0), OpenAssistant 2 (Apache-2.0) and FineWeb (ODC-By 1.0). No
  sentence that shares four words in a row with a test sentence was trained on.
- Nothing is measured on a phone.
