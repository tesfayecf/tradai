# Notice: Tradai release `models-4` (base translation models)

The files of this release are ONNX exports of three Opus-MT translation models published by
Helsinki-NLP. They are made by the Tradai project (<https://github.com/tesfayecf/tradai>) and are
licensed as the originals are, which differs by model:

- `opus-mt-es-en` and `opus-mt-de-en`: the Apache License, Version 2.0. The full text is in
  `LICENSE-Apache-2.0.txt`, attached to this release; it is also at
  <https://www.apache.org/licenses/LICENSE-2.0>.
- `opus-mt-en-de`: the Creative Commons Attribution 4.0 International licence (CC BY 4.0). The full
  legal code is in `LICENSE-CC-BY-4.0.txt`, attached to this release; it is also at
  <https://creativecommons.org/licenses/by/4.0/>.

## The original models

The revision is the commit of the model on Hugging Face when it was exported (2026-12-14).

| Asset prefix | Original model | Revision | Licence of the original |
| --- | --- | --- | --- |
| `opus-mt-es-en` | [`Helsinki-NLP/opus-mt-es-en`](https://huggingface.co/Helsinki-NLP/opus-mt-es-en) | `c96e2c5399ebfae4fc43d9669556b9afa74bb69d` | Apache-2.0 |
| `opus-mt-en-de` | [`Helsinki-NLP/opus-mt-en-de`](https://huggingface.co/Helsinki-NLP/opus-mt-en-de) | `6183067f769a302e3861815543b9f312c71b0ca4` | CC BY 4.0 |
| `opus-mt-de-en` | [`Helsinki-NLP/opus-mt-de-en`](https://huggingface.co/Helsinki-NLP/opus-mt-de-en) | `1a922f3b32a8e809e17a47d4b32142d8105924e5` | Apache-2.0 |

- **Author:** Helsinki-NLP (Opus-MT).
- **Licence of the originals:** as each model card states, in the table above.

## What Tradai changed (modified material)

The files were made with `tool/opus_mt/export.py` in the Tradai repository. The models were not
trained, fine-tuned or edited; only their format changed:

- the model is converted to ONNX (opset 14) and split into an encoder
  (`encoder_model_quantized.onnx`) and a decoder with a key/value cache
  (`decoder_model_merged_quantized.onnx`), in which the first decoding step and the steps with
  past key values are one graph chosen by an input (`use_cache_branch`);
- the weights of both are quantized to 8 bits (dynamic quantization, per channel, unsigned weights,
  reduced range), so they approximate the originals; the decoder keeps an untied 8-bit output
  projection;
- `config.json`, `vocab.json`, `source.spm` and `target.spm` are copies of the original's files.

The export uses the Python package versions pinned in `tool/opus_mt/requirements.txt`.

## Warranty

For the files under the Apache License, they are provided "AS IS", without warranties or conditions
of any kind, as section 7 of that licence says. For the files under CC BY 4.0, section 5 of that
licence disclaims warranties and limits liability; it applies to these files as it does to the
original.
