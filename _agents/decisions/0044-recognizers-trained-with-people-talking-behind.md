# 0044: Recognizers trained with people talking behind the speaker

- **Status:** Accepted
- **Date:** 2026-12-27

## Context

[Decision 0041](0041-dutch-ukrainian-and-italian-recognizers-trained-further.md) trained the Dutch, Ukrainian and Italian recognizers further and
released them in `asr-5`, with app 0.6.0. Its tests had no other people talking. Measured the next day with four people 10 dB below the
speaker (`tool/bench/conditions_kaggle.py`), **the released Dutch recognizer was much worse than the one it replaced: 69.65 against 52.28 % word
errors** (+17.36 [+14.57, +20.26]); the Italian one slightly (82.14 against 76.74), and the Ukrainian one was as bad as before (107 %: it wrote more
wrong words than were said). Having learned to hear quieter speech, they wrote down the neighbours.

## Decision

1. **The Dutch, Ukrainian and Italian recognizers are trained again** from NVIDIA's originals with `tool/nemo/finetune_kaggle.py`, on the same recordings,
   but with three to six people talking 2 to 20 dB below the speaker in four clips of ten, and in half of the clips up to 1 s before and
   2.5 s after the speaker, in which only the others may be heard: there the model must write nothing. The released weights are 0.3 of the original's
   and 0.7 of the trained ones.
2. **A mix may only be released if it loses on no development set**, and people talking behind the speaker are one of them.
3. **They are the packs `asr-nl-3`, `asr-uk-3` and `asr-it-3`**, in the release `asr-6`. Every file has exactly the size of the one in `asr-5`, so they need
   new ids ([decision 0043](0043-spanish-and-english-trained-further.md)).

## Rationale

The request comes from the owner; the measurements chose the models. Word errors in % through the app's pipeline with the 8-bit packs, 200
FLEURS clips a condition (short: Common Voice clips with less than 2 s of speech), with the paired bootstrap 95 % interval of the
difference to `asr-5`:

| | Dutch, `asr-5` | Now | Difference | Ukrainian, `asr-5` | Now | Difference |
| --- | --- | --- | --- | --- | --- | --- |
| People talking, −10 dB | 69.65 | **28.97** | −40.68 [−44.84, −36.70] | 107.16 | **51.66** | −55.50 [−59.17, −52.07] |
| People talking, −5 dB | 94.52 | **50.86** | −43.67 [−47.23, −40.06] | 124.36 | **88.82** | −35.54 [−38.89, −32.23] |
| Clean | 15.83 | 16.22 | +0.39 [−0.32, +1.11] | 24.31 | 24.72 | +0.41 [−0.36, +1.19] |
| Noise of a place, −10 dB | 18.64 | 19.10 | +0.45 [−0.24, +1.12] | 34.98 | 34.60 | −0.38 [−1.52, +0.69] |
| Noise of a place, −5 dB | 23.12 | 22.49 | −0.63 [−1.43, +0.18] | 48.59 | 48.31 | −0.28 [−1.66, +1.01] |
| Quiet voice | 18.03 | 18.66 | +0.63 [−0.04, +1.28] | 28.25 | 29.86 | **+1.61 [+0.76, +2.52]** |
| Short | 16.58 | 16.84 | +0.26 [−0.96, +1.38] | 5.33 | 4.29 | −1.04 [−4.82, +1.28] |

| | Italian, `asr-5` | Now | Difference |
| --- | --- | --- | --- |
| People talking, −10 dB | 82.14 | **25.00** | −57.14 [−61.23, −53.07] |
| People talking, −5 dB | 114.38 | **65.96** | −48.43 [−51.73, −45.53] |
| Clean | 5.98 | 6.02 | +0.04 [−0.31, +0.42] |
| Noise of a place, −10 dB | 7.06 | 6.73 | −0.33 [−0.69, 0.00] |
| Noise of a place, −5 dB | 10.02 | 8.92 | −1.10 [−2.02, −0.38] |
| Quiet voice | 5.98 | 5.92 | −0.06 [−0.40, +0.29] |
| Short | 19.15 | 18.84 | −0.30 [−1.72, +1.08] |

On recordings of a kind never trained on, 400 clips each: Dutch parliament speech +0.09 [−0.29, +0.51], Italian parliament speech −0.26 [−0.53, +0.02],
Ukrainian dialects −0.41 [−1.47, +0.67], Ukrainian television −3.05 [−4.42, −1.69].

- **Dutch is now also far better among people than the original** (28.97 against 52.28 %).
- **Ukrainian loses 1.6 points on quiet speech** against `asr-5`; against the original (35.82) it still gains 6.
- **On Common Voice Ukrainian still loses** against the original, 2.15 → 2.91 % (whole clips, full precision), a little less than `asr-5` (3.08).
- **Size:** the same, to the byte. **Time**, both at the same moment on two cores each, then with the cores swapped (60 clips, a server's
  processor): compute per second of speech in Dutch 0.171 and 0.167 before, 0.170 and 0.166 now, in Ukrainian 0.183 and 0.186 before, 0.185 and 0.186
  now; mean wait for the final text 1 and 1 → 1 and 1 ms, 14 and 17 → 14 and 15 ms. Italian: 0.175 and 0.172 before, 0.175 and 0.173 now; 17 and 15 → 17 and 16 ms.

## Alternatives considered

- **Telling the others apart by loudness in the segmenter**, without training: two rounds on development clips. It ended the turn after 1 to 1.5 s
  below a quarter of the speaker's level. Slovak gained 6 to 8 points among people but lost 2 on clean speech; Spanish lost up to 7.5 among people,
  because a recognizer left alone with the others writes them down.
- **Going back to the older Dutch files:** worse in nearly every other condition.
- **German, trained in the same way, is not released.** Among people it falls from 36.4 to 11.9 % (whole clips, full precision), but on parliament
  speech it loses, 9.62 → 12.27 %, with every mix. NVIDIA trained its model on such recordings and this training had none; the next one
  rehearses them (`REHEARSE` in `tool/nemo/finetune_kaggle.py`).

## Consequences

- The release `asr-6` must exist before an app version with this change is released.
- A phone with Dutch, Ukrainian or Italian downloads 136 MB again, and the app offers to delete the old pack.
- Among people Italian still makes 25 %, Dutch 29 % and Ukrainian 52 % word errors: better, not good. The other recognizers have not had this training yet
  ([open questions](../memory/open-questions.md)).
- Nothing is measured on a phone.
