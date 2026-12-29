# Notice: Tradai release `asr-7` (a German speech recognizer, trained with people talking behind the speaker)

The files of this release are an ONNX export of a speech recognition model that was trained further. They are licensed under the
Creative Commons Attribution 4.0 International licence (CC BY 4.0), as the original is. The full legal code is in
`LICENSE-CC-BY-4.0.txt`, attached to this release; it is also at <https://creativecommons.org/licenses/by/4.0/>.

## The original models

| Asset prefix | Original model | Creator | Revision |
| --- | --- | --- | --- |
| `asr-de` | [`nvidia/stt_de_fastconformer_hybrid_large_pc`](https://huggingface.co/nvidia/stt_de_fastconformer_hybrid_large_pc) | NVIDIA | `f4df00ef37d9b044cb19d824dde17cc65f68630e` |

It is licensed CC BY 4.0.

## What changed (modified material)

The Tradai project (<https://github.com/tesfayecf/tradai>) made these changes:

- the weights were trained further with `tool/nemo/finetune_kaggle.py`, with other people of the same recordings talking behind the speaker; the released ones are the trained ones;
- the transducer branch was exported to ONNX with metadata for sherpa-onnx (`tool/nemo/export_transducer.py`), as an encoder, a decoder
  and a joiner, with their weights quantized to 8 bits (dynamic quantization, unsigned weights), except the encoder's depthwise
  convolutions, which stay in 32-bit floating point; `tokens.txt` is the original's vocabulary.

The assets are named `asr-<language>.<file>`. The export uses the Python package versions pinned in `tool/nemo/requirements.txt`.

## The recordings they were trained on

| Data set | Creator | Licence |
| --- | --- | --- |
| [FLEURS](https://huggingface.co/datasets/google/fleurs), the training set of German | Google | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) |
| Common Voice 17, part of the training set of German, as in [`fsicoli/common_voice_17_0`](https://huggingface.co/datasets/fsicoli/common_voice_17_0) | Mozilla and its contributors | CC0 1.0 |
| [VoxPopuli](https://huggingface.co/datasets/facebook/voxpopuli), part of the training set of German, with what the original model writes for it | The European Parliament; Meta | CC0 1.0 |

No recording is part of the files.

## Warranty

Section 5 of the licence disclaims warranties and limits liability; it applies to these files as
it does to the originals.
