# 0055: A German recognizer that rehearses what it knew

- **Status:** Accepted
- **Date:** 2026-12-29

## Context

With people talking behind the speaker the German recognizer made 49.5 % word errors, with NVIDIA's model as sherpa-onnx converted it ([open
questions](../memory/open-questions.md)). Trained like Dutch, Ukrainian and Italian ([decision 0044](0044-recognizers-trained-with-people-talking-behind.md)), it lost 2.7 points on
parliament speech, which NVIDIA had trained it on and our training lacked.

## Decision

1. **The German recognizer is NVIDIA's trained further as in decision 0044, and rehearses VoxPopuli** (CC0): the original model wrote down 4,000 clips
   of its training set, and the 3,134 where it agreed with the reference within 15 % of the words joined the training (`REHEARSE` in `tool/nemo/finetune_kaggle.py`).
   The weights are the trained ones alone.
2. **It is the pack `asr-de-3`**, in the release `asr-7`. Two of its four files have exactly the size of the ones in `asr-de-2`, so it needs a new id
   ([decision 0043](0043-spanish-and-english-trained-further.md)).
3. **It is released although whole clips show small losses at full precision** (below), because the app's own pipeline shows none.

## Rationale

The request comes from the owner; the measurements chose the model. Word errors in % through the app's pipeline with the 8-bit packs, 200 FLEURS clips a condition,
400 of VoxPopuli (parliament) and of Multilingual LibriSpeech (books), with the paired bootstrap 95 % interval of the difference:

| | `asr-de-2` | Now | Difference |
| --- | --- | --- | --- |
| People talking, −10 dB | 49.49 | **17.26** | −32.23 [−37.33, −27.39] |
| People talking, −5 dB | 85.78 | **33.97** | −51.81 [−56.76, −47.06] |
| Noise of a place, −10 dB | 11.95 | 10.16 | −1.79 [−2.90, −0.78] |
| Noise of a place, −5 dB | 19.14 | 17.05 | −2.09 [−3.25, −0.97] |
| Clean | 7.89 | 7.96 | +0.07 [−0.52, +0.62] |
| Quiet voice | 9.47 | 9.74 | +0.28 [−0.38, +0.93] |
| Short | 7.79 | 7.33 | −0.46 [−2.14, +1.12] |
| Parliament | 11.98 | 11.60 | −0.38 [−0.98, +0.22] |
| Books | 5.18 | 5.50 | +0.32 [−0.01, +0.64] |

- **Whole clips at full precision** (600 to 862 clips, words without digits): books 3.34 → 4.03 %, Common Voice 5.84 → 6.38, parliament 9.65 → 9.96, FLEURS 4.81 → 4.38. No mix of the
  weights lost on none of the development sets, which decision 0044 asks for. Half a point there against 32 and 52 points among people is why it is released all the same; the owner approves
  the release.
- **Time**, both at the same moment on two cores each, then with the cores swapped (60 clips, a server's processor): compute per second of speech 0.168 and 0.171 before, 0.163 and 0.165 now;
  mean wait for the final text 23 and 20 → 19 and 20 ms. **Size:** 136.7 MB instead of 136.5.

## Alternatives considered

- **Without the rehearsal:** 12.27 % on parliament speech, against 9.62 before.
- **Less of the new weights:** 0.3 of them loses almost nothing, but leaves 31 % among people on the development clips, against 12.9.

## Consequences

- The release `asr-7` must exist before an app version with this change is released.
- A phone with German downloads 137 MB again, and the app offers to delete the old pack.
- Nothing is measured on a phone.
