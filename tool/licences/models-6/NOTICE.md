# Notice: Tradai release `models-6` (four translation models trained further)

The files of this release are ONNX exports of four Opus-MT translation models published by Helsinki-NLP and trained further by the
Tradai project (<https://github.com/tesfayecf/tradai>). They are licensed as the originals are, which differs by model:

- `opus-mt-en-de`: the Creative Commons Attribution 4.0 International licence (CC BY 4.0). The full legal code is in
  `LICENSE-CC-BY-4.0.txt`, attached to this release; it is also at <https://creativecommons.org/licenses/by/4.0/>.
- the others: the Apache License, Version 2.0. The full text is in `LICENSE-Apache-2.0.txt`, attached to this release; it is also at
  <https://www.apache.org/licenses/LICENSE-2.0>.

## The original models

| Asset prefix | Original model | Revision | Licence of the original |
| --- | --- | --- | --- |
| `opus-mt-es-en` | [`Helsinki-NLP/opus-mt-es-en`](https://huggingface.co/Helsinki-NLP/opus-mt-es-en) | `c96e2c5399ebfae4fc43d9669556b9afa74bb69d` | Apache-2.0 |
| `opus-mt-en-es` | [`Helsinki-NLP/opus-mt_tiny_eng-spa`](https://huggingface.co/Helsinki-NLP/opus-mt_tiny_eng-spa) | `691fd47381a57d0de256a0e0b201bd83d1f48ba0` | Apache-2.0 |
| `opus-mt-en-de` | [`Helsinki-NLP/opus-mt-en-de`](https://huggingface.co/Helsinki-NLP/opus-mt-en-de) | `6183067f769a302e3861815543b9f312c71b0ca4` | CC BY 4.0 |
| `opus-mt-de-en` | [`Helsinki-NLP/opus-mt-de-en`](https://huggingface.co/Helsinki-NLP/opus-mt-de-en) | `1a922f3b32a8e809e17a47d4b32142d8105924e5` | Apache-2.0 |

- **Author:** Helsinki-NLP (Opus-MT).

## What Tradai changed (modified material)

- The models were trained further with `tool/opus_mt/distill_kaggle.py`. The weights of `opus-mt-es-en` are 0.3 of the original's and 0.7 of the
  trained ones (`tool/opus_mt/blend.py`); those of the others are the trained ones.
- `opus-mt-en-de` and `opus-mt-de-en` keep three of the original's six decoder layers: the first, the third and the last.
- They are converted to ONNX, split into an encoder and a decoder with a key/value cache, and their weights are quantized to 8 bits
  (`tool/opus_mt/export.py`).
- In all but `opus-mt-en-es` the rows of the word tables that the two languages never use are cut out (`tool/opus_mt/trim.py`). `vocab.json` and
  `target_vocab.json` list the words that stayed, and `config.json` has their counts; `source.spm` and `target.spm` are copies of the
  original's files.

## The text they were trained on

| Text | Creator | Licence |
| --- | --- | --- |
| For `opus-mt-en-es`: translations written by the model [`opus-mt-tc-big-en-cat_oci_spa`](https://huggingface.co/Helsinki-NLP/opus-mt-tc-big-en-cat_oci_spa) | Helsinki-NLP | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) |
| For `opus-mt-en-de`: translations written by the model [`opus-mt-tc-bible-big-deu_eng_fra_por_spa-gmw`](https://huggingface.co/Helsinki-NLP/opus-mt-tc-bible-big-deu_eng_fra_por_spa-gmw) | Helsinki-NLP | Apache-2.0 |
| For `opus-mt-de-en`: translations written by the model [`opus-mt-tc-bible-big-gmw-en`](https://huggingface.co/Helsinki-NLP/opus-mt-tc-bible-big-gmw-en) | Helsinki-NLP | Apache-2.0 |
| For `opus-mt-es-en`: translations written by the model [`opus-mt-tc-big-cat_oci_spa-en`](https://huggingface.co/Helsinki-NLP/opus-mt-tc-big-cat_oci_spa-en), in its authors' own release (`opusTCv20210807+bt_transformer-big_2022-03-13`) | Helsinki-NLP | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) |
| Sentences and translations of [Tatoeba](https://tatoeba.org) | Tatoeba and its contributors | [CC BY 2.0 FR](https://creativecommons.org/licenses/by/2.0/fr/) |
| Sentences of Common Voice 17, as in [`fsicoli/common_voice_17_0`](https://huggingface.co/datasets/fsicoli/common_voice_17_0) | Mozilla and its contributors | CC0 1.0 |
| Sentences of [OpenAssistant 2](https://huggingface.co/datasets/OpenAssistant/oasst2) | OpenAssistant and its contributors | Apache-2.0 |
| Sentences of [FineWeb](https://huggingface.co/datasets/HuggingFaceFW/fineweb) and [FineWeb-2](https://huggingface.co/datasets/HuggingFaceFW/fineweb-2) | Hugging Face | [ODC-By 1.0](https://opendatacommons.org/licenses/by/1-0/) |

No training text is part of the files.

## Warranty

For the files under the Apache License, they are provided "AS IS", without warranties or conditions of any kind, as section 7 of that
licence says. For the files under CC BY 4.0, section 5 of that licence disclaims warranties and limits liability; it applies to these files as
it does to the original.
