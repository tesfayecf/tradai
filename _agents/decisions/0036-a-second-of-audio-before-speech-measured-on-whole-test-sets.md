# 0036: A second of audio before speech, measured on whole test sets

- **Status:** Accepted
- **Date:** 2026-12-16

## Context

After [decision 0035](0035-quality-over-speed-for-recognizers-and-translation.md) the project owner
asked, on 2026-12-15, for more improvement, for tests with more resolution, and for more ways to
improve the models' quality without sacrificing much latency, aiming at a 10 % improvement.

Decision 0035 scored the first 200 utterances of each FLEURS test set. That cannot separate
differences of a few tenths of a point, and its pipeline figures had two flaws. An offline
recognizer's captions and windows follow how long its decodes take, so on a busy computer the
texts of long clips changed from run to run (50 of 200 German clips in one test). A clip that the
detector split at a pause was also scored by its first utterance only.

Through the whole pipeline (detector, segmenter, windows), English still had 1.5 points more word
errors than the same audio decoded whole: 10.09 against 8.54 % on 200 utterances. Most of the extra
errors were at the start: the first words were lost.

Everything below was measured on the x86 development machine; **nothing on an ARM phone**.

## Decision

1. **The recognizer gets 1.0 s of audio from before the detector reports speech**, instead of 0.6 s
   (`ListenConfig.preRollSeconds`, `ListenConfig.defaultPreRollSeconds`).
2. **Benchmarks score the whole test sets** (364 to 940 utterances per language, 1012 FLORES-200
   devtest sentences) with paired bootstrap intervals. `final_latency.dart` now:
   - scores a clip's whole text, every utterance joined, while its wait and captions remain those
     of the first utterance;
   - takes the pre-roll as an argument;
   - with `TRADAI_DECODE_COST`, counts each decode as a fixed cost per second of audio, so that two
     runs give the same texts however busy the computer is.

   The figures of decision 0035's "Through the whole pipeline" paragraph come from the older method
   and do not compare with the ones below.
3. Nothing else changes; what was tried and why it was not adopted is listed below.

## Rationale

The request comes from the owner (Context); the measurements chose the change. Word errors through
the whole pipeline: every clip of each FLEURS test set, with 0.5 s of digital silence before and
2 s after it, ×1, `TRADAI_DECODE_COST=0.03`, lower case without punctuation. Each row gives the
difference and its paired bootstrap 95 % interval:

| Language | Utterances | Pre-roll 0.6 s | 1.0 s | Difference [95 %] |
| --- | --- | --- | --- | --- |
| English | 647 | 10.18 % | 9.67 % | −0.51 [−0.79, −0.24] |
| French | 676 | 10.33 | 10.09 | −0.24 [−0.53, +0.03] |
| Dutch | 364 | 22.76 | 23.13 | +0.37 [−0.23, +0.99] |
| Catalan | 940 | 6.14 | 5.98 | −0.16 [−0.26, −0.06] |
| Spanish | 908 | 7.35 | 7.18 | −0.16 [−0.36, +0.03] |
| German | 862 | 8.21 | 8.05 | −0.16 [−0.39, +0.06] |
| Italian | 865 | 9.85 | 9.46 | −0.39 [−0.68, −0.10] |
| Russian | 775 | 13.46 | 13.40 | −0.06 [−0.31, +0.17] |
| Ukrainian | 750 | 27.78 | 27.33 | −0.45 [−0.82, −0.07] |
| Slovak | 792 | 10.33 | 10.23 | −0.10 [−0.47, +0.26] |
| All words | 173 188 | 11.37 | 11.16 | −1.8 % relative |

1.4 s gave no further gain: on 200 utterances, before the fixed decode cost, it scored −0.14
(English), +0.12 (French) and +0.07 points (German) against 1.0 s.

**Dutch.** Dutch is the only language worse with 1.0 s, and not significantly. FLEURS records
English and Dutch far more quietly than the other languages. The median RMS of a clip's loudest
100 ms is 0.003 for English and 0.008 for Dutch, against 0.04 to 0.18 for the rest, and 70 % of
English and 72 % of Dutch clips stay below 0.01. A phone held by someone speaking hears more than
that. With each clip scaled so that its loudest 100 ms has an RMS of 0.1, and the clip's own room
tone around it instead of digital silence (`final_latency.dart` `0.1:0`), 1.0 s is better for
Dutch too:

| At a speaking level | 0.6 s | 1.0 s | Difference [95 %] |
| --- | --- | --- | --- |
| Dutch | 25.44 % | 24.34 % | −1.10 [−1.83, −0.38] |
| English | 8.96 | 9.14 | +0.18 [−0.03, +0.39] |
| Slovak | 10.26 | 10.00 | −0.26 [−0.63, +0.09] |

Dutch at a speaking level has 2.68 more points of word errors than as recorded (25.44 against
22.76 %, [+1.85, +3.51], 0.6 s). In the clips checked, the detector found speech at the same times,
but the recognizer lost first and last words. One clip, decoded alone from the slice the pipeline
gave it, read whole as recorded. Scaled 16 times, it lost both ends ("vielen de gallierden met
operatie dragon"). Scaled 16 times with 0.2 s of digital silence added at both ends, it read whole
again. A NeMo model normalizes its features over the whole buffer, and room tone around the
speech, unlike near silence, seems to upset that. Padding every decode with silence was being
measured when this decision was taken
([open questions](../memory/open-questions.md)).

**Both decisions together.** Master (0.6 s, the encoders before decision 0035) against this
change (1.0 s, the encoders of decision 0035), the same method:

| Language | Master | Now | Difference [95 %] | Relative |
| --- | --- | --- | --- | --- |
| English | 10.30 % | 9.67 % | −0.63 [−0.94, −0.34] | −6.1 % |
| French | 11.32 | 10.09 | −1.23 [−1.60, −0.89] | −10.9 % |
| Dutch | 24.57 | 23.13 | −1.44 [−2.17, −0.70] | −5.9 % |
| Catalan | 6.15 | 5.98 | −0.16 [−0.28, −0.05] | −2.6 % |
| Italian | 9.85 | 9.46 | −0.39 [−0.68, −0.10] | −4.0 % |
| Spanish, German, Russian, Ukrainian, Slovak | | | the pre-roll's, above | −0.4 to −2.2 % |
| All words | 11.57 | 11.16 | | −3.6 % |

The 10 % aim is reached for French only.

**The wait.** The final text of an utterance (time after the end of the utterance, ms, mean with
p90 in brackets, 100 English FLEURS utterances, real decode times), 0.6 s against 1.0 s. Both ran
at the same time, each pinned to three of the six performance cores, then again with the cores
swapped; the two runs are given in order:

| Device | 0.6 s | 1.0 s |
| --- | --- | --- |
| This computer (×1) | 30 (168), 23 (103) | 27 (161), 20 (87) |
| 8 times slower (×8, simulated) | 173 (654), 203 (791) | 194 (710), 180 (668) |

The same setting differed between its two runs by up to 30 ms on the mean and 137 ms on the p90,
more than the two settings differ: the wait does not measurably change. The compute per second of
speech went from 0.139 and 0.130 to 0.139 and 0.105 at ×1, and from 0.295 and 0.304 to 0.314 and
0.310 at ×8 (3 to 6 % more). The first caption comes earlier: 71 ms after the detector reports
speech instead of 142 and 139 at ×1, 77 and 78 instead of 238 and 241 at ×8.

## Alternatives considered

- **1.4 s of pre-roll:** no further gain (Rationale).
- **1.5 s of silence to end an utterance instead of 0.8:** English 10.09 → 9.88 % on 200
  utterances, but every turn would wait 0.7 s longer for its final text.
- **A blank penalty in the transducer search** (0.5, 1 and 2): English word errors rose by 0.23,
  0.65 and 0.93 points; Dutch did not change.
- **Decoding the end of an utterance again when its caption is stale:** no fewer word errors, and
  a longer wait (mean 6–25 → 29–59 ms, p90 up to 160–195 ms).
- **Cutting a long utterance at a pause near the 20 s limit:** German +0.09 [+0.01, +0.18] worse;
  the limit itself costs 0.06 points (−0.06 [−0.10, −0.02] without it).
- **Block-quantized matrix products** (`MatMulNBits`, 8 bits, blocks of 32 to 128), with the
  depthwise convolutions in float: Dutch 21.86–22.06 % against 22.37 % (float 21.94; blocks of 64
  with the pointwise convolutions rewritten as matrix products −0.50 [−0.93, −0.07]). The encoder
  took 1.5 to 2 times as long per second of audio (blocks of 64: 0.045 and 0.050 against 0.021 and
  0.030, two runs on dedicated cores).
- **Signed 8-bit weights** with the depthwise convolutions in float: Dutch +0.32 [−0.12, +0.74],
  Ukrainian +0.26 [−0.11, +0.62].
- **The depthwise convolutions in float for the other languages** (whole utterances, full sets):
  Spanish −0.03, German +0.04, Russian +0.03 and Ukrainian −0.05 points, not significant. Italian
  gained 0.17 [−0.29, −0.06]: its check through the pipeline was not finished
  ([open questions](../memory/open-questions.md)).
- **More base translation models**, on the whole FLORES devtest, base against tiny: en → es +0.8
  chrF, en → fr +1.3, fr → en +0.8, en → it −0.1, it → en +1.3, en → nl −0.2, nl → en +1.3, en → ru
  −0.2. None reaches the 2 points of decision 0035. Russian → English, the Catalan directions, and
  direct models against the route through English were not finished.
- **Larger models** (Parakeet-TDT 0.6B for every language, Opus-MT `tc-big`): several times the
  size and compute of the models they would replace. Phones with 6 GB already have Nemotron
  (0.6B).
- **Text rules for Dutch** (its old spellings, such as "menschen" and "zooals"): about 3 % of
  Dutch's errors.
- **Digital silence before the speech** (leading zeros) for English: +0.07, not significant.

## Consequences

- First words are lost less often in every language but Dutch as recorded by FLEURS, and in Dutch
  too at a speaking level. Across the ten languages, the pipeline makes 3.6 % fewer word errors
  than master, 10.9 % fewer in French.
- Each utterance decodes 0.4 s more audio: up to 6 % more compute, with no measurable change in
  the wait for its final text on x86, up to 8 times slower simulated; the first caption comes
  earlier.
- Pipeline benchmarks are deterministic and cover whole test sets. FLEURS English and Dutch are
  quiet recordings, so their pipeline figures can differ from a phone's; `final_latency.dart`
  `peak:noise` measures at a speaking level.
- Nothing is measured on an ARM phone ([open questions](../memory/open-questions.md)).
