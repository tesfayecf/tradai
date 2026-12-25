# 0038: The language identifier, trained further on the app's languages

- **Status:** Proposed
- **Date:** 2026-12-25

## Context

The automatic mode ([decision 0037](0037-an-automatic-mode-that-finds-out-the-language.md)) is weakest on
utterances of a second or two. On 2026-12-25 the project owner asked for "a new iteration to see if the models
can be improved while preserving performance", with training on Kaggle.

## Decision

1. **The identifier is SpeechBrain's model trained further** by `tool/lid/train_kaggle.py` on pieces of 0.5 to
   5 s in the app's ten languages, from FLEURS (CC BY 4.0) and Common Voice 17 (CC0; for Slovak, which that copy
   lacks, part of VoxPopuli's training set, CC0), with noise, reverberation and cut bandwidth. The released
   weights are the mean of the original's and the trained ones.
2. **The new files are the pack `lang-id-2`** in the release `lang-2`. The app takes a pack as installed when its
   files have the sizes the catalog gives, and the new files have exactly the old ones, so with the old id no
   phone would download them.
3. **`LanguageGuess.minShare` goes from 0.1 to 0.2.** The other limits stay.

## Rationale

The request comes from the owner; the measurements chose the model. The weight of the mean (0.5 of 0.25, 0.5,
0.75 and 1) and the limit were chosen on development sets only, before the test sets were read: 0.75 and 1 gained
more on Common Voice, but cost Slovak 6 and 8 points on FLEURS after 1 s.

Percentage right among three languages, the mean over every set of three, on the test sets, with the paired
bootstrap 95 % interval of the difference. VoxPopuli (European Parliament; seven languages) and accented English
were not trained on, but for Slovak:

| Test set | 1 s | 2 s | 3 s | 5 s |
| --- | --- | --- | --- | --- |
| FLEURS | 90.6, +1.3 [+0.9, +1.7] | 96.4, +0.4 [+0.2, +0.7] | 98.4, +0.4 [+0.2, +0.6] | 99.2, +0.3 [+0.2, +0.4] |
| Common Voice | 86.2, +3.8 [+3.2, +4.3] | 94.6, +2.0 [+1.6, +2.4] | 96.0, +1.6 [+1.2, +2.0] | 96.9, +1.5 [+0.9, +2.2] |
| VoxPopuli | 89.2, +1.5 [+1.0, +2.0] | 94.2, +1.2 [+0.9, +1.6] | 95.8, +0.8 [+0.5, +1.1] | 96.8, +0.9 [+0.7, +1.2] |
| Accented English | 69.9, +6.7 [+5.3, +8.0] | 79.1, +5.3 [+4.1, +6.5] | 83.7, +4.5 [+3.4, +5.6] | 85.9, +4.8 [+3.7, +6.0] |

With white noise at 10 dB the gains after 1 and 2 s are 0.9 to 3.6 points, each interval above zero. The 8-bit
files, on fewer clips (60 a language, 300 accented), gain 1.7, 1.8 and 8.3 points after 1 s on FLEURS, VoxPopuli and
accented English, and everywhere but FLEURS after 3 s (+0.4 [−0.1, +0.8]) the interval is above zero.

**The limit.** Training spreads the probability over more languages. With 0.1 the new model refuses half as much of
the right speech as the old one, but also catches up to 8 points less of the speech in the app's other languages.
0.2 is the highest of the limits tried (0.1, 0.13, 0.16, 0.2, 0.25) that refuses no more right speech than before on
the development sets. On the test sets, right speech refused and other languages caught, in %:

| Test set | 1 s before | 1 s now | 3 s before | 3 s now |
| --- | --- | --- | --- | --- |
| FLEURS | 6.7 and 84.6 | 5.6 and 87.5 | 1.0 and 96.4 | 0.6 and 97.4 |
| Common Voice | 10.7 and 78.6 | 8.8 and 83.7 | 3.8 and 91.7 | 2.2 and 94.8 |
| VoxPopuli | 10.7 and 84.0 | 9.6 and 86.5 | 4.5 and 92.6 | 3.5 and 93.7 |
| Accented English | 25.1 and 64.6 | 21.8 and 70.6 | 16.0 and 74.9 | 11.1 and 80.8 |

**Size and time** do not change: 22.7 MB, and side by side on the same two threads 64.9 and 66.8 ms for 1 s of
speech, 306.0 and 306.1 ms for 5 s (a server's processor). In the whole listen isolate with real models
(`test/pipeline/automatic_model_test.dart`, 4 clips a language) 18 of 19 utterances were right.

## Alternatives considered

- **The trained weights alone, or 0.75 of them:** more on Common Voice, but large losses for Slovak and Ukrainian.
- **Keeping the limit of 0.1:** fewer refusals of the right speech, but less speech in other languages caught, which
  the owner called the most important part (decision 0037).
- **The old pack id:** phones would keep the old files (Decision, 2).

## Consequences

- The release `lang-2` must exist before an app version with this change is released.
- Phones download 22.7 MB again, and the app offers to delete `lang-id`.
- A single language can lose: after 1 s Slovak 1.5 points on FLEURS, and Ukrainian 3.3 with noise.
- Speech in a language the app lacks is still refused only half of the time (51 % before, 53 % now after 3 s, 14
  languages of FLEURS, 60 clips each; [open questions](../memory/open-questions.md)).
- Everything was measured on computers; nothing on a phone.
