# Notice: Tradai release `asr-3` (Italian, Dutch, Russian and Ukrainian speech recognizers)

The files of this release are ONNX exports of four speech recognition models. They are made by the
Tradai project (<https://github.com/tesfayecf/tradai>) and are licensed under the Creative Commons
Attribution 4.0 International licence (CC BY 4.0), as the originals are. The full legal code is in
`LICENSE-CC-BY-4.0.txt`, attached to this release; it is also at
<https://creativecommons.org/licenses/by/4.0/>.

## The original models

Each is a NeMo FastConformer Hybrid (Transducer and CTC) model with punctuation and capitals, by
NVIDIA, licensed CC BY 4.0. The revision is the commit of the model's `.nemo` file on Hugging Face.

| Asset prefix | Original model | Revision |
| --- | --- | --- |
| `asr-it` | [`nvidia/stt_it_fastconformer_hybrid_large_pc`](https://huggingface.co/nvidia/stt_it_fastconformer_hybrid_large_pc) | `10f1a5a3614bc70e9c89b183a8a460b29e1a2521` |
| `asr-nl` | [`nvidia/stt_nl_fastconformer_hybrid_large_pc`](https://huggingface.co/nvidia/stt_nl_fastconformer_hybrid_large_pc) | `609f83107265ae2357dd90645f5ac885179cb15c` |
| `asr-ru` | [`nvidia/stt_ru_fastconformer_hybrid_large_pc`](https://huggingface.co/nvidia/stt_ru_fastconformer_hybrid_large_pc) | `3508825018a834188b025fc89a9abe9ed77530ef` |
| `asr-uk` | [`nvidia/stt_ua_fastconformer_hybrid_large_pc`](https://huggingface.co/nvidia/stt_ua_fastconformer_hybrid_large_pc) | `da51f457db742cd24faa06002a815dfdce92a78b` |

## What Tradai changed (modified material)

The files were made with `tool/nemo/export_transducer.py` in the Tradai repository. The models were
not trained, fine-tuned or edited in their logic; only their format changed:

- only the transducer branch is exported; the CTC branch is left out;
- the encoder, the decoder and the joiner are exported to separate ONNX files, with metadata
  added to the encoder for sherpa-onnx;
- the weights of the three are quantized to 8 bits (dynamic quantization, unsigned weights), so
  they approximate the originals; the assets are `asr-<language>.encoder.int8.onnx`,
  `asr-<language>.decoder.int8.onnx` and `asr-<language>.joiner.int8.onnx`;
- `asr-<language>.tokens.txt` lists the model's vocabulary, one token and its index per line, with
  the blank token `<blk>` added last.

The export uses the Python package versions pinned in `tool/nemo/requirements.txt`.

## Warranty

Section 5 of the licence disclaims warranties and limits liability; it applies to these files as
it does to the originals.
