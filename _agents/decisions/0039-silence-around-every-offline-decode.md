# 0039: Silence around every offline decode

- **Status:** Proposed
- **Date:** 2026-12-25

## Context

[Decision 0036](0036-a-second-of-audio-before-speech-measured-on-whole-test-sets.md) found that at a speaking
level, with room tone up to both edges of the audio, the NeMo recognizers lose first and last words, and that on one
clip 0.2 s of digital silence at both ends brought them back. Measuring it was left open. On 2026-12-25 the project
owner asked for "a new iteration to see if the models can be improved while preserving performance".

## Decision

**Every offline recognizer decodes its audio with 0.2 s of digital silence before and after it**
(`SilencePaddedDecoder`, one setting for all languages). The token times still count from the start of the audio. The
streaming recognizers (Slovak, Nemotron) do not change.

## Rationale

The request comes from the owner; the measurements chose the change. Word errors through the whole pipeline
(`final_latency.dart` with `0.1:0`: each clip at a speaking level with its own room tone; `TRADAI_DECODE_COST=0.03`),
every clip of each FLEURS test set, with the paired bootstrap 95 % interval of the difference:

| Language | Utterances | Without | With 0.2 s | Difference [95 %] | Relative |
| --- | --- | --- | --- | --- | --- |
| Italian | 865 | 8.99 % | 6.64 % | −2.35 [−2.73, −1.97] | −26.2 % |
| Dutch | 364 | 24.34 | 22.71 | −1.63 [−2.61, −0.64] | −6.7 % |
| German | 862 | 8.15 | 7.41 | −0.74 [−1.06, −0.42] | −9.0 % |
| Spanish | 908 | 7.08 | 6.53 | −0.55 [−0.86, −0.23] | −7.8 % |
| Catalan | 940 | 6.21 | 5.86 | −0.35 [−0.49, −0.21] | −5.7 % |
| English | 647 | 9.13 | 9.00 | −0.12 [−0.42, +0.15] | −1.4 % |
| French | 676 | 10.40 | 10.31 | −0.09 [−0.48, +0.32] | −0.9 % |
| Russian | 775 | 13.29 | 13.36 | +0.07 [−0.23, +0.37] | +0.5 % |
| Ukrainian | 750 | 25.19 | 25.38 | +0.19 [−0.33, +0.70] | +0.7 % |
| All words | 157 944 | 11.06 | 10.43 | | −5.6 % |

- **Long utterances, decoded in windows, gain more than short ones**: over the nine languages 11.06 → 10.13 % on the clips
  longer than 12 s and 10.99 → 10.71 % on those up to 10 s; no language loses on either. The windows' text agrees a little
  less with a decode of the whole utterance (2 to 4 of 80 words in `model_pipeline_test.dart`), not with what was said.
- **As recorded**, on the first 150 clips of each language, Dutch (−2.67), Italian (−2.37), German (−0.94) and Spanish
  (−0.72) gain, with intervals below zero, and the other five show no difference.
- **A small sample misleads here.** On 150 clips Russian seemed to lose (+0.69 [+0.04, +1.35]); on all 775 it does not.
- **0.5 s** was measured on the 150 clips of each language only: over the nine languages 11.72 % at a speaking level and
  11.69 as recorded, against 11.60 and 11.53 with 0.2 s and 12.16 and 12.29 without; and it decodes more audio.
- **The cost.** Two runs at the same moment on two cores each, then with the cores swapped (60 clips, a server's
  processor): the compute per second of speech went from 0.176 and 0.176 to 0.183 and 0.183 in English and from 0.178 and
  0.179 to 0.180 and 0.181 in Italian; the mean wait for the final text from 25 and 26 ms to 26 and 26, and from 19 and 17
  to 18 and 20.
- **A recognizer trained further with noise** does not need it: the retrained Dutch model showed no difference (+0.57
  [−0.16, +1.26]), nor did the retrained Ukrainian and French ones. It does no measurable harm there either, so one setting
  serves all.

## Alternatives considered

- **A setting for each model:** not needed while no language loses; one more thing to measure for each new model.
- **0.5 s:** above.
- **Only retraining the recognizers:** it would have to be done for each language, and a phone downloads 137 MB again for
  each; this change needs no download.

## Consequences

- Italian makes a quarter fewer word errors, and German, Spanish, Dutch and Catalan 6 to 9 % fewer, with the packs a
  phone already has.
- Each decode covers 0.4 s more audio: 1 to 4 % more compute, and no measurable change in the wait on x86.
- `TRADAI_EDGE_SILENCE` of `final_latency.dart` now overrides the app's silence instead of adding one: `0` measures
  without it.
- Nothing is measured on a phone.
