# Notice: Tradai release `lang-2` (spoken language identifier, trained further)

The files of this release are an ONNX export of a spoken language identification model that was trained
further for the languages of the app. They are made by the Tradai project
(<https://github.com/tesfayecf/tradai>) and are licensed under the Apache
License, Version 2.0, as the original is. The full text is in `LICENSE-Apache-2.0.txt`, attached to
this release; it is also at <https://www.apache.org/licenses/LICENSE-2.0>.

## The original model

- **Model:** `speechbrain/lang-id-voxlingua107-ecapa`
- **Author:** SpeechBrain
- **Source:** <https://huggingface.co/speechbrain/lang-id-voxlingua107-ecapa>
- **Revision:** `0253049ae131d6a4be1c4f0d8b0ff483a0f8c8e9`
- **Licence of the original:** Apache-2.0
- **Used files:** `embedding_model.ckpt`, `classifier.ckpt` and `label_encoder.txt`.

## What Tradai changed

The weights were trained further with `tool/lid/train_kaggle.py`, and the files made from them with
`tool/lid/export.py`, both in the Tradai repository:

- the released weights are the mean of the original's and the trained ones;
- SpeechBrain's audio features (Fourier transform, mel filters, decibels, mean normalization) are part
  of the ONNX file, which takes raw 16 kHz audio;
- the weights of the network are quantized to 8 bits (dynamic quantization, signed weights), so they
  approximate the original;
- `labels.txt` holds the language codes of `label_encoder.txt`, one per line, in output order.

The assets are named `lang-id.model.int8.onnx` and `lang-id.labels.txt`. The export uses the Python
package versions pinned in `tool/lid/requirements.txt`.

## The recordings it was trained on

| Data set | Languages | Creator | Licence |
| --- | --- | --- | --- |
| [FLEURS](https://huggingface.co/datasets/google/fleurs), training sets | all ten of the app | Google | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) |
| Common Voice 17, training sets, as in [`fsicoli/common_voice_17_0`](https://huggingface.co/datasets/fsicoli/common_voice_17_0) | all but Slovak | Mozilla and its contributors | CC0 1.0 |
| [VoxPopuli](https://huggingface.co/datasets/facebook/voxpopuli), part of the training set | Slovak | Meta AI, from recordings of the European Parliament | CC0 1.0 |

No recording is part of the files.

## Warranty

The files are provided "AS IS", without warranties or conditions of any kind, as section 7 of the
Apache License says.
