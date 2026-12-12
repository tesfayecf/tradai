# Notice: Tradai release `models-2` (translation models)

The files of this release are ONNX exports of Opus-MT translation models published by Helsinki-NLP.
They are made by the Tradai project (<https://github.com/tesfayecf/tradai>) and are licensed under
the Apache License, Version 2.0, as the originals are. The full text is in
`LICENSE-Apache-2.0.txt`, attached to this release; it is also at
<https://www.apache.org/licenses/LICENSE-2.0>.

## The original models

| Asset prefix | Original model | Source |
| --- | --- | --- |
| `opus-mt-en-es` | `Helsinki-NLP/opus-mt_tiny_eng-spa` | <https://huggingface.co/Helsinki-NLP/opus-mt_tiny_eng-spa> |
| `opus-mt-es-en` | `Helsinki-NLP/opus-mt_tiny_spa-eng` | <https://huggingface.co/Helsinki-NLP/opus-mt_tiny_spa-eng> |
| `opus-mt-en-ca` | `Helsinki-NLP/opus-mt_tiny_eng-cat` | <https://huggingface.co/Helsinki-NLP/opus-mt_tiny_eng-cat> |
| `opus-mt-ca-en` | `Helsinki-NLP/opus-mt_tiny_cat-eng` | <https://huggingface.co/Helsinki-NLP/opus-mt_tiny_cat-eng> |
| `opus-mt-es-ca` | `Helsinki-NLP/opus-mt_tiny_spa-cat` | <https://huggingface.co/Helsinki-NLP/opus-mt_tiny_spa-cat> |
| `opus-mt-ca-es` | `Helsinki-NLP/opus-mt_tiny_cat-spa` | <https://huggingface.co/Helsinki-NLP/opus-mt_tiny_cat-spa> |
| `opus-mt-en-sk` | `Helsinki-NLP/opus-mt-en-sk` | <https://huggingface.co/Helsinki-NLP/opus-mt-en-sk> |
| `opus-mt-sk-en` | `Helsinki-NLP/opus-mt-sk-en` | <https://huggingface.co/Helsinki-NLP/opus-mt-sk-en> |
| `opus-mt-sk-es` | `Helsinki-NLP/opus-mt-sk-es` | <https://huggingface.co/Helsinki-NLP/opus-mt-sk-es> |

- **Author:** Helsinki-NLP (Opus-MT).
- **Licence of the originals:** Apache-2.0, as the Tradai catalog records it.
- **Revision of each original:** not recorded by the Tradai project; the export script takes the
  model's current files at the time it is run.

## What Tradai changed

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

The files are provided "AS IS", without warranties or conditions of any kind, as section 7 of the
Apache License says.
