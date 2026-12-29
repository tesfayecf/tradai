# 0056: A Spanish recognizer from the version under CC BY 4.0

- **Status:** Proposed: it waits for the owner's approval
- **Date:** 2026-12-29

## Context

**The Spanish recognizer in the app since 0.4.0 (`asr-es-2`, [decision 0032](0032-nvidia-fastconformer-replaces-kroko.md)) is not the model the app credits.** NVIDIA published two
versions of `stt_es_fastconformer_hybrid_large_pc`:

| | Where | Licence stated there |
| --- | --- | --- |
| 1.18.0, May 2023 | Hugging Face (revision `d3fcff82`), and NGC | Hugging Face: CC BY 4.0 |
| 1.21.0, July 2023 | NGC only | "License to use this model is covered by the NGC TERMS OF USE unless another License/Terms Of Use/EULA is clearly specified" |

`asr-es-2` is sherpa-onnx's conversion of **1.21.0**: five tensors that quantization leaves alone are bit for bit those of the file on NGC, and differ from those of 1.18.0. The catalog and the licences
page credit the Hugging Face page. NGC's terms lead to NVIDIA's Technology Access Terms of Use (updated 20 August 2026, read 29 December 2026): "a limited, revocable, nonexclusive,
nontransferable license, without the right to sublicense, to use the NVIDIA Content ... for your use only" (section 4), and, unless expressly authorized in a Product Agreement, not to "sell,
distribute ... the Technology ... including ... in any publicly accessible software repositories" (section 5). sherpa-onnx states no licence for its archive. This record says what the pages say; it is no legal advice.

German (`asr-de-2`) and English (`asr-en-2`) come from versions under CC BY 4.0, and the recognizers this project exported come from Hugging Face.

## Decision

1. **Spanish uses NVIDIA's version 1.18.0 (CC BY 4.0), trained further by us** as in [decision 0055](0055-a-german-recognizer-that-rehearses-what-it-knew.md), with 3,244 clips of VoxPopuli that the original model wrote down.
   The weights are 0.7 of the original's and 0.3 of the trained ones, the only mix that lost on no development set.
2. **It is the pack `asr-es-3`**, in the release `asr-7`.
3. **Before a model is taken from somebody else's conversion, its weights are compared with the version whose licence is credited.**

## Rationale

Word errors in % through the app's pipeline with the 8-bit packs, 200 FLEURS clips a condition, 400 of VoxPopuli and of Multilingual LibriSpeech, with the paired bootstrap 95 % interval
of the difference:

| | `asr-es-2` (1.21.0) | Now (1.18.0, trained further) | Difference |
| --- | --- | --- | --- |
| People talking, −10 dB | 18.02 | **14.17** | −3.85 [−5.49, −2.34] |
| People talking, −5 dB | 45.10 | **32.95** | −12.15 [−14.08, −10.11] |
| Parliament | 8.43 | 7.97 | −0.46 [−0.80, −0.13] |
| Noise of a place, −10 dB | 7.05 | 7.78 | **+0.73 [+0.17, +1.28], a loss** |
| Noise of a place, −5 dB | 8.74 | 9.24 | +0.50 [−0.22, +1.11] |
| Clean | 6.44 | 6.63 | +0.19 [−0.35, +0.74] |
| Quiet voice | 6.94 | 7.51 | +0.58 [−0.02, +1.14] |
| Books | 4.25 | 4.47 | +0.22 [−0.13, +0.54] |
| Short | 9.53 | 9.41 | −0.12 [−2.09, +1.72] |

The version under CC BY 4.0 is the weaker one: untrained, it makes 0.65 to 1.11 points more errors than `asr-es-2` in these conditions. The training gains 0.35 to 0.54 of that back, and far more among people.

**Time**, both at the same moment on two cores each, then with the cores swapped (60 clips, a server's processor): compute per second of speech 0.176 and 0.183 before, 0.171 and 0.175 now; mean
wait for the final text 1 ms in all four runs. **Size:** 136.7 MB instead of 136.5.

The loss in noise is not our conversion's: our export of the German original equals sherpa-onnx's but for the depthwise convolutions, which we keep in float ([decision 0035](0035-quality-over-speed-for-recognizers-and-translation.md)),
and rounding by one step in at most 0.0011 % of the other weights.

## Alternatives considered

- **Keep `asr-es-2`:** needs NVIDIA's permission, which the owner can ask for.
- **Train version 1.21.0 further:** the same terms exclude derivative works without an agreement.
- **Go back to the recognizer before it (Kroko):** worse in every measure of decision 0032.

## Consequences

- The release `asr-7` must exist before an app version with this change is released.
- A phone with Spanish downloads 137 MB again, and the app offers to delete the old pack. Versions 0.4.0 to 0.6.0 go on downloading sherpa-onnx's archive from its own release.
- Nothing is measured on a phone.
