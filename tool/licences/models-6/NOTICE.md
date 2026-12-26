# Notice: Tradai release `models-6` (a translation model trained further)

The files of this release are an ONNX export of an Opus-MT translation model published by Helsinki-NLP and trained further by the
Tradai project (<https://github.com/tesfayecf/tradai>). It is licensed as the original is, under the Apache License, Version 2.0. The
full text is in `LICENSE-Apache-2.0.txt`, attached to this release; it is also at <https://www.apache.org/licenses/LICENSE-2.0>.

## The original model

| Asset prefix | Original model | Revision | Licence of the original |
| --- | --- | --- | --- |
| `opus-mt-es-en` | [`Helsinki-NLP/opus-mt-es-en`](https://huggingface.co/Helsinki-NLP/opus-mt-es-en) | `c96e2c5399ebfae4fc43d9669556b9afa74bb69d` | Apache-2.0 |

- **Author:** Helsinki-NLP (Opus-MT).

## What Tradai changed (modified material)

- The model was trained further with `tool/opus_mt/distill_kaggle.py`; its weights are 0.3 of the original's and 0.7 of the trained ones
  (`tool/opus_mt/blend.py`).
- It is converted to ONNX, split into an encoder and a decoder with a key/value cache, and its weights are quantized to 8 bits
  (`tool/opus_mt/export.py`).
- The rows of the word tables that the two languages never use are cut out (`tool/opus_mt/trim.py`). `vocab.json` and
  `target_vocab.json` list the words that stayed, and `config.json` has their counts; `source.spm` and `target.spm` are copies of the
  original's files.

## The text it was trained on

| Text | Creator | Licence |
| --- | --- | --- |
| Translations written by the model [`opus-mt-tc-big-cat_oci_spa-en`](https://huggingface.co/Helsinki-NLP/opus-mt-tc-big-cat_oci_spa-en), in its authors' own release (`opusTCv20210807+bt_transformer-big_2022-03-13`) | Helsinki-NLP | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) |
| Sentences and translations of [Tatoeba](https://tatoeba.org) | Tatoeba and its contributors | [CC BY 2.0 FR](https://creativecommons.org/licenses/by/2.0/fr/) |
| Sentences of Common Voice 17, as in [`fsicoli/common_voice_17_0`](https://huggingface.co/datasets/fsicoli/common_voice_17_0) | Mozilla and its contributors | CC0 1.0 |
| Sentences of [OpenAssistant 2](https://huggingface.co/datasets/OpenAssistant/oasst2) | OpenAssistant and its contributors | Apache-2.0 |
| Sentences of [FineWeb-2](https://huggingface.co/datasets/HuggingFaceFW/fineweb-2) | Hugging Face | [ODC-By 1.0](https://opendatacommons.org/licenses/by/1-0/) |

No training text is part of the files.

## Warranty

The files are provided "AS IS", without warranties or conditions of any kind, as section 7 of the licence says.
