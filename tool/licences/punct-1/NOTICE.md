# Notice: Tradai release `punct-1` (Catalan punctuation model)

The files of this release are an ONNX export of a punctuation, truecasing and sentence-boundary
model. They are made by the Tradai project (<https://github.com/tesfayecf/tradai>) and are licensed
under the Apache License, Version 2.0, as the original is. The full text is in
`LICENSE-Apache-2.0.txt`, attached to this release; it is also at
<https://www.apache.org/licenses/LICENSE-2.0>.

## The original model

- **Model:** `1-800-BAD-CODE/punctuation_fullstop_truecase_romance`
- **Author:** 1-800-BAD-CODE
- **Source:** <https://huggingface.co/1-800-BAD-CODE/punctuation_fullstop_truecase_romance>
- **Revision:** `1e8d395731a9e19471cee4b636f034e0cff7b405`
- **Licence of the original:** Apache-2.0, as the Tradai catalog records it.
- **Used files:** `model.onnx` and `sp.model`.

## What Tradai changed

The files were made with `tool/punct/export.py` in the Tradai repository. The model was not trained,
fine-tuned or edited in its logic; only its format changed:

- a `Cast` to float is appended to each of its outputs (they were integers and booleans, which the
  app's ONNX Runtime binding cannot read);
- the weights are quantized to 8 bits (dynamic quantization, signed weights), so they approximate
  the original;
- `sp.model` is a copy of the original's file.

The assets are named `punct-romance.model.onnx` (the converted model) and `punct-romance.sp.model`
(the copy). The export uses the Python package versions pinned in `tool/punct/requirements.txt`.

## Warranty

The files are provided "AS IS", without warranties or conditions of any kind, as section 7 of the
Apache License says.
