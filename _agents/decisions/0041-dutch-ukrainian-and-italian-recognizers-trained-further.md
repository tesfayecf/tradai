# 0041: Dutch, Ukrainian and Italian recognizers trained further

- **Status:** Accepted
- **Date:** 2026-12-26

## Context

Dutch and Ukrainian made about twice the word errors of the other languages
([decision 0033](0033-italian-dutch-russian-and-ukrainian.md)). On 2026-12-25 the project owner asked to "retrain some of the
models in kaggle to improve the performance", without losing speed. Italian was tried once the first two had gained on speech unlike the training data.

## Decision

1. **The Dutch, Ukrainian and Italian recognizers are NVIDIA's FastConformers trained further** by `tool/nemo/finetune_kaggle.py`, about
   an hour on a free Kaggle GPU, on FLEURS (CC BY 4.0) and Common Voice 17 (CC0), with noise. The released weights are 0.3 of
   the original's and 0.7 of the trained ones, chosen on development sets.
2. **They are the packs `asr-nl-2`, `asr-uk-2` and `asr-it-2`**, in the release `asr-5`. The files of the new Dutch pack have exactly the
   sizes of the old one, so with the old id no phone would download them.
3. **French and Russian keep their recognizers** (Alternatives).

The owner decided on 2026-12-25 to include the Ukrainian recognizer knowing its loss on Common Voice (below).

## Rationale

The request comes from the owner; the measurements chose the models. Word errors in %, with the paired bootstrap 95 % interval of
the difference. VoxPopuli (European Parliament), television and dialects are of a kind the training did not use.

**In the app's pipeline** (`final_latency.dart`, 8-bit packs; FLEURS at a speaking level, whole test sets; 400 clips of the others as
recorded; without the silence of [decision 0039](0039-silence-around-every-offline-decode.md)):

| Language | Test set | Before | Now | Difference [95 %] |
| --- | --- | --- | --- | --- |
| Dutch | FLEURS | 24.34 | 17.13 | −7.22 [−8.02, −6.40] |
| | VoxPopuli | 14.96 | 14.46 | −0.49 [−0.93, −0.07] |
| Ukrainian | FLEURS | 25.19 | 22.09 | −3.10 [−3.59, −2.60] |
| | Dialects | 65.33 | 63.14 | −2.19 [−3.27, −1.06] |
| | Television | 77.58 | 75.76 | −1.81 [−3.20, −0.33] |

With the silence, FLEURS goes from 22.71 to 17.70 % in Dutch (−5.01 [−5.89, −4.13]) and from 25.38 to 22.25 % in Ukrainian.
**Italian**, whole test sets, both with the silence:

| Test set | Before | Now | Difference [95 %] |
| --- | --- | --- | --- |
| FLEURS (865 clips) | 6.64 | 5.68 | −0.96 [−1.19, −0.75] |
| VoxPopuli (1177 clips) | 18.34 | 18.13 | −0.22 [−0.39, −0.05] |

With only the trained weights (whole clips, full precision) it wins on FLEURS (7.77 → 3.73 %) and **loses on VoxPopuli** (16.77 → 17.32 %, +0.55 [+0.26,
+0.88]), so that mix was rejected. The mean over the development sets had chosen it, because FLEURS outweighs the rest. The mix is
now the best of those that lose on no development set: 0.7. The table above is its only test, but the second look at VoxPopuli's Italian test set.

The dialects are hard for both models, and the television texts are subtitles that cover only part of a clip: those two sets
show a direction, not a quality.

**On Common Voice** (whole clips, full precision) Dutch gains, 14.59 → 13.38 % (−1.21 [−1.74, −0.67]), and **Ukrainian loses, 2.20 → 3.08 %
(+0.89 [+0.46, +1.28])**. NVIDIA's Ukrainian model has seen that corpus: it makes 0.05 % errors on its development set, and 2.2 % on
the test set where its own card reports 5.7. Part of the loss is probably recordings it knew by heart; all the test's clips are older than
the release NVIDIA used, so this could not be proved.

**The gain is smaller on other kinds of speech** than on FLEURS, whose recordings and spelling the training knows. Everyday
conversation is not measured.

**Size and time.** Dutch 136.7 MB as before; Ukrainian and Italian 136.0 instead of 135.8, because the export now keeps the depthwise convolutions in
float ([decision 0035](0035-quality-over-speed-for-recognizers-and-translation.md)). Both packs at the same moment on two cores each,
then with the cores swapped (60 clips, a server's processor): compute per second of speech 0.155 and 0.160 → 0.158 and 0.163 in Dutch,
0.187 and 0.188 → 0.178 and 0.178 in Ukrainian, 0.182 and 0.183 → 0.178 and 0.179 in Italian (both with the silence); mean wait for the
final text 1 and 1 → 0 and 1 ms, 15 and 18 → 15 and 15 ms, 20 and 21 → 16 and 19 ms.

## Alternatives considered

The same recipe for two more languages:

- **French:** FLEURS 10.40 → 9.98 % in the pipeline (−0.42 [−0.70, −0.15]), but nothing on VoxPopuli (−0.04 [−0.33, +0.23]). Not worth a
  download of 137 MB.
- **Russian:** no difference on FLEURS, Common Voice or podcasts, and worse with more of the new weights. NVIDIA trained it on 1,840 hours.
- **Spanish, German, English and Catalan** were not tried: their errors are at the level of French and Russian or below, where
  the recipe gained little or nothing.

## Consequences

- The release `asr-5` must exist before an app version with this change is released.
- A phone with Dutch, Ukrainian or Italian downloads 136 MB again, and the app offers to delete the old pack.
- The training data are named in the licence of the packs and in the notice of the release.
- Nothing is measured on a phone.
