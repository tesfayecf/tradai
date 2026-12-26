# Notice: Tradai release `models-5` (base translation models without the words they never use)

The files of this release are ONNX exports of 19 Opus-MT translation models published by Helsinki-NLP. They are made by the
Tradai project (<https://github.com/tesfayecf/tradai>) and are licensed as the originals are, which differs by model:

- `opus-mt-en-de`: the Creative Commons Attribution 4.0 International licence (CC BY 4.0). The full legal code is in
  `LICENSE-CC-BY-4.0.txt`, attached to this release; it is also at <https://creativecommons.org/licenses/by/4.0/>.
- all the others: the Apache License, Version 2.0. The full text is in `LICENSE-Apache-2.0.txt`, attached to this release; it is
  also at <https://www.apache.org/licenses/LICENSE-2.0>.

## The original models

The files were cut out of this project's earlier exports, in the release named in the table, but for `opus-mt-en-uk`, which was trained
further (below) and exported again. The revision is the commit of the
original on Hugging Face when it was exported; the project did not record it for the exports of `models-2`.

| Asset prefix | Original model | Revision | Earlier export | Licence of the original |
| --- | --- | --- | --- | --- |
| `opus-mt-es-en` | [`Helsinki-NLP/opus-mt-es-en`](https://huggingface.co/Helsinki-NLP/opus-mt-es-en) | `c96e2c5399ebfae4fc43d9669556b9afa74bb69d` | `models-4` | Apache-2.0 |
| `opus-mt-en-de` | [`Helsinki-NLP/opus-mt-en-de`](https://huggingface.co/Helsinki-NLP/opus-mt-en-de) | `6183067f769a302e3861815543b9f312c71b0ca4` | `models-4` | CC BY 4.0 |
| `opus-mt-de-en` | [`Helsinki-NLP/opus-mt-de-en`](https://huggingface.co/Helsinki-NLP/opus-mt-de-en) | `1a922f3b32a8e809e17a47d4b32142d8105924e5` | `models-4` | Apache-2.0 |
| `opus-mt-en-sk` | [`Helsinki-NLP/opus-mt-en-sk`](https://huggingface.co/Helsinki-NLP/opus-mt-en-sk) | not recorded | `models-2` | Apache-2.0 |
| `opus-mt-sk-en` | [`Helsinki-NLP/opus-mt-sk-en`](https://huggingface.co/Helsinki-NLP/opus-mt-sk-en) | not recorded | `models-2` | Apache-2.0 |
| `opus-mt-sk-es` | [`Helsinki-NLP/opus-mt-sk-es`](https://huggingface.co/Helsinki-NLP/opus-mt-sk-es) | not recorded | `models-2` | Apache-2.0 |
| `opus-mt-en-uk` | [`Helsinki-NLP/opus-mt-en-uk`](https://huggingface.co/Helsinki-NLP/opus-mt-en-uk) | `634fdc4b28bf0c8a1d4359cbbcfb29190a09dc0e` | `models-3` | Apache-2.0 |
| `opus-mt-uk-en` | [`Helsinki-NLP/opus-mt-uk-en`](https://huggingface.co/Helsinki-NLP/opus-mt-uk-en) | `1b9a2a0d1aa2a329d8476d2be5c7b0b27d5397b0` | `models-3` | Apache-2.0 |
| `opus-mt-sk-fr` | [`Helsinki-NLP/opus-mt-sk-fr`](https://huggingface.co/Helsinki-NLP/opus-mt-sk-fr) | `b2a02275dc81357a7faf1c1d3a185b96c4d43a31` | `models-3` | Apache-2.0 |
| `opus-mt-fr-sk` | [`Helsinki-NLP/opus-mt-fr-sk`](https://huggingface.co/Helsinki-NLP/opus-mt-fr-sk) | `0bf043ac7f9b57a2672e1d047ce3a90504558f09` | `models-3` | Apache-2.0 |
| `opus-mt-uk-es` | [`Helsinki-NLP/opus-mt-uk-es`](https://huggingface.co/Helsinki-NLP/opus-mt-uk-es) | `b3b59a5c0f677f15905b6745999edfe1c0743d70` | `models-3` | Apache-2.0 |
| `opus-mt-es-uk` | [`Helsinki-NLP/opus-mt-es-uk`](https://huggingface.co/Helsinki-NLP/opus-mt-es-uk) | `bbfb340b17d14609665d9bf0b0c9eed303a7caea` | `models-3` | Apache-2.0 |
| `opus-mt-uk-ru` | [`Helsinki-NLP/opus-mt-uk-ru`](https://huggingface.co/Helsinki-NLP/opus-mt-uk-ru) | `d3571bdeda1b75badcc1c63def5d27a10e56f6a2` | `models-3` | Apache-2.0 |
| `opus-mt-ru-uk` | [`Helsinki-NLP/opus-mt-ru-uk`](https://huggingface.co/Helsinki-NLP/opus-mt-ru-uk) | `e1ed571755f7fd90287b6d02e5bac0adcabea484` | `models-3` | Apache-2.0 |
| `opus-mt-uk-de` | [`Helsinki-NLP/opus-mt-uk-de`](https://huggingface.co/Helsinki-NLP/opus-mt-uk-de) | `f72b164a363fafddadc342994c89406cba1c0f6c` | `models-3` | Apache-2.0 |
| `opus-mt-de-uk` | [`Helsinki-NLP/opus-mt-de-uk`](https://huggingface.co/Helsinki-NLP/opus-mt-de-uk) | `a8ddab4329046d95e695b0f8193964f70bb90c65` | `models-3` | Apache-2.0 |
| `opus-mt-uk-it` | [`Helsinki-NLP/opus-mt-uk-it`](https://huggingface.co/Helsinki-NLP/opus-mt-uk-it) | `a6a4230c294f9e81413885a1eaa9baaf378c5206` | `models-3` | Apache-2.0 |
| `opus-mt-uk-nl` | [`Helsinki-NLP/opus-mt-uk-nl`](https://huggingface.co/Helsinki-NLP/opus-mt-uk-nl) | `e2924abff4fe9ed2b188044d617bf0922eb00ba2` | `models-3` | Apache-2.0 |
| `opus-mt-nl-uk` | [`Helsinki-NLP/opus-mt-nl-uk`](https://huggingface.co/Helsinki-NLP/opus-mt-nl-uk) | `1742f20a59951f72c98b3a61cc85f056fc2f6b0b` | `models-3` | Apache-2.0 |

- **Author:** Helsinki-NLP (Opus-MT).
- **Licence of the originals:** as each model card states, in the table above.

## What Tradai changed (modified material)

- The model is converted to ONNX and its weights are quantized to 8 bits, as the notice of the earlier release describes
  (`tool/opus_mt/export.py`).
- The rows of the word tables that the two languages of the model never use are cut out of the encoder and the decoder
  (`tool/opus_mt/trim.py` and `tool/opus_mt/used_pieces.json`). The numbers of the rows that stay are not changed.
- `vocab.json` lists the words the encoder kept, and the new file `target_vocab.json` those the decoder kept; `config.json`
  has their new counts and numbers. `source.spm` and `target.spm` are copies of the original's files.

## The model trained further

`opus-mt-en-uk` was trained further with `tool/opus_mt/distill_kaggle.py`; its weights are half of the original's and half of the trained
ones (`tool/opus_mt/blend.py`). The other models were not trained or fine-tuned. The training pairs were:

| Text | Creator | Licence |
| --- | --- | --- |
| Translations written by the model [`Helsinki-NLP/opus-mt-tc-big-en-zle`](https://huggingface.co/Helsinki-NLP/opus-mt-tc-big-en-zle) | Helsinki-NLP | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) |
| Sentences and translations of [Tatoeba](https://tatoeba.org) | Tatoeba and its contributors | [CC BY 2.0 FR](https://creativecommons.org/licenses/by/2.0/fr/) |
| Sentences of Common Voice 17, as in [`fsicoli/common_voice_17_0`](https://huggingface.co/datasets/fsicoli/common_voice_17_0) | Mozilla and its contributors | CC0 1.0 |
| Sentences of [OpenAssistant 2](https://huggingface.co/datasets/OpenAssistant/oasst2) | OpenAssistant and its contributors | Apache-2.0 |
| Sentences of [FineWeb](https://huggingface.co/datasets/HuggingFaceFW/fineweb) | Hugging Face | [ODC-By 1.0](https://opendatacommons.org/licenses/by/1-0/) |

No training text is part of the files.

## Warranty

For the files under the Apache License, they are provided "AS IS", without warranties or conditions
of any kind, as section 7 of that licence says. For the files under CC BY 4.0, section 5 of that
licence disclaims warranties and limits liability; it applies to these files as it does to the
original.
