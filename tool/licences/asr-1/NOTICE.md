# Notice: Tradai release `asr-1` (Catalan speech recognizer)

The files of this release are an ONNX export of a speech recognition model. They are made by the
Tradai project (<https://github.com/tesfayecf/tradai>) and are licensed under the Creative Commons
Attribution 4.0 International licence (CC BY 4.0), as the original is. The full legal code is in
`LICENSE-CC-BY-4.0.txt`, attached to this release; it is also at
<https://creativecommons.org/licenses/by/4.0/>.

## The original model

- **Model:** `projecte-aina/stt_ca-es_conformer_transducer_large`, a NeMo Conformer-Transducer
  for Catalan and Spanish.
- **Creator:** Barcelona Supercomputing Center.
- **Source:** <https://huggingface.co/projecte-aina/stt_ca-es_conformer_transducer_large>
- **Revision:** not recorded by the Tradai project (the export reads the model's
  `stt_ca-es_conformer_transducer_large.nemo` file).
- **Licence of the original:** CC BY 4.0.
- **Lineage:** according to the Tradai catalog, the Barcelona Supercomputing Center fine-tuned it
  from NVIDIA's `stt_es_conformer_transducer_large` (CC BY 4.0).

## What Tradai changed (modified material)

The files were made with `tool/nemo/export_transducer.py` in the Tradai repository. The model was not
trained, fine-tuned or edited in its logic; only its format changed:

- the encoder, the decoder and the joiner are exported to separate ONNX files, with metadata
  added to the encoder for sherpa-onnx;
- the weights of the three are quantized to 8 bits (dynamic quantization, unsigned weights), so
  they approximate the original; the assets are `asr-ca.encoder.int8.onnx`,
  `asr-ca.decoder.int8.onnx` and `asr-ca.joiner.int8.onnx`;
- `asr-ca.tokens.txt` lists the model's vocabulary, one token and its index per line, with the
  blank token `<blk>` added last.

The export uses the Python package versions pinned in `tool/nemo/requirements.txt`.

## Warranty

Section 5 of the licence disclaims warranties and limits liability; it applies to these files as
it does to the original.
