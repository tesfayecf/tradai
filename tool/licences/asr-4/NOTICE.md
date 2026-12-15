# Notice: Tradai release `asr-4` (English, French, Dutch and Catalan speech recognizers, quantized again)

The files of this release are ONNX exports of four speech recognition models. They are licensed under
the Creative Commons Attribution 4.0 International licence (CC BY 4.0), as the originals are. The
full legal code is in `LICENSE-CC-BY-4.0.txt`, attached to this release; it is also at
<https://creativecommons.org/licenses/by/4.0/>.

## The original models

| Asset prefix | Original model | Creator | Revision |
| --- | --- | --- | --- |
| `asr-en` | [`nvidia/parakeet-tdt_ctc-110m`](https://huggingface.co/nvidia/parakeet-tdt_ctc-110m), Parakeet-TDT 110M | NVIDIA | as converted to ONNX by the sherpa-onnx project in its archives `sherpa-onnx-nemo-parakeet_tdt_transducer_110m-en-36000` (float) and `sherpa-onnx-nemo-parakeet_tdt_transducer_110m-en-36000-int8` (8 bits), release `asr-models` of <https://github.com/k2-fsa/sherpa-onnx> |
| `asr-fr` | [`nvidia/stt_fr_fastconformer_hybrid_large_pc`](https://huggingface.co/nvidia/stt_fr_fastconformer_hybrid_large_pc) | NVIDIA | `c33feae0b85396ede1545f8aac5b3e78fa4371f0`, as in release `asr-2` |
| `asr-nl` | [`nvidia/stt_nl_fastconformer_hybrid_large_pc`](https://huggingface.co/nvidia/stt_nl_fastconformer_hybrid_large_pc) | NVIDIA | `609f83107265ae2357dd90645f5ac885179cb15c`, as in release `asr-3` |
| `asr-ca` | [`projecte-aina/stt_ca-es_conformer_transducer_large`](https://huggingface.co/projecte-aina/stt_ca-es_conformer_transducer_large) | Barcelona Supercomputing Center | `1443963569fb64b5f24b758a6106b9279f9d4aed` (its `stt_ca-es_conformer_transducer_large.nemo` file, SHA-256 `cd1067521a5b33d5175dc26692a706c5825bdd23f5d301f888500887c808edf1`), unchanged since 2026-10-26 and so very probably the file of release `asr-1`, whose revision was not recorded |

All four are licensed CC BY 4.0. The Catalan model was fine-tuned by the Barcelona Supercomputing
Center from NVIDIA's `stt_es_conformer_transducer_large` (CC BY 4.0).

## What changed (modified material)

The models were not trained, fine-tuned or edited in their logic; only their format changed.

- `asr-<language>.encoder.int8.onnx` is the model's encoder in ONNX with its weights quantized to
  8 bits (dynamic quantization, unsigned weights), except the depthwise convolutions, which stay in
  32-bit floating point. The Tradai project (<https://github.com/tesfayecf/tradai>) quantized them
  with `tool/nemo/quantize.py`: from its own float exports for French, Dutch and Catalan
  (`tool/nemo/export_transducer.py`; only the transducer branch, with metadata added for
  sherpa-onnx), and from the float encoder of the sherpa-onnx archive for English.
- `asr-en.decoder.int8.onnx`, `asr-en.joiner.int8.onnx` and `asr-en.tokens.txt` are copies, unchanged,
  of the files of the same names in the sherpa-onnx archive
  `sherpa-onnx-nemo-parakeet_tdt_transducer_110m-en-36000-int8`, made by the sherpa-onnx project: the
  decoder and the joiner in ONNX with their weights quantized to 8 bits, and the vocabulary.
- The decoders, joiners and vocabularies of French, Dutch and Catalan are not in this release; they
  are those of releases `asr-2`, `asr-3` and `asr-1`.

The export and the quantization use the Python package versions pinned in
`tool/nemo/requirements.txt`.

## Warranty

Section 5 of the licence disclaims warranties and limits liability; it applies to these files as
it does to the originals.
