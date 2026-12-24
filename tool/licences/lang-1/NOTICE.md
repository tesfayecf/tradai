# Notice: Tradai release `lang-1` (spoken language identifier)

The files of this release are an ONNX export of a spoken language identification model. They are made
by the Tradai project (<https://github.com/tesfayecf/tradai>) and are licensed under the Apache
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

The files were made with `tool/lid/export.py` in the Tradai repository. The model was not trained or
fine-tuned; only its format changed:

- SpeechBrain's audio features (Fourier transform, mel filters, decibels, mean normalization) are part
  of the ONNX file, which takes raw 16 kHz audio;
- the weights of the network are quantized to 8 bits (dynamic quantization, signed weights), so they
  approximate the original;
- `labels.txt` holds the language codes of `label_encoder.txt`, one per line, in output order.

The assets are named `lang-id.model.int8.onnx` and `lang-id.labels.txt`. The export uses the Python
package versions pinned in `tool/lid/requirements.txt`.

## Warranty

The files are provided "AS IS", without warranties or conditions of any kind, as section 7 of the
Apache License says.
