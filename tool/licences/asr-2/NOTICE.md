# Notice: Tradai release `asr-2` (French speech recognizer)

The files of this release are an ONNX export of a speech recognition model. They are made by the
Tradai project (<https://github.com/tesfayecf/tradai>) and are licensed under the Creative Commons
Attribution 4.0 International licence (CC BY 4.0), as the original is. The full legal code is in
`LICENSE-CC-BY-4.0.txt`, attached to this release; it is also at
<https://creativecommons.org/licenses/by/4.0/>.

## The original model

- **Model:** `nvidia/stt_fr_fastconformer_hybrid_large_pc`, a NeMo FastConformer Hybrid
  (Transducer and CTC) model for French, with punctuation and capitals.
- **Creator:** NVIDIA.
- **Source:** <https://huggingface.co/nvidia/stt_fr_fastconformer_hybrid_large_pc>
- **Revision:** `c33feae0b85396ede1545f8aac5b3e78fa4371f0` (the model's
  `stt_fr_fastconformer_hybrid_large_pc.nemo` file at that commit).
- **Licence of the original:** CC BY 4.0.

## What Tradai changed (modified material)

The files were made with `tool/nemo/export_transducer.py` in the Tradai repository. The model was not
trained, fine-tuned or edited in its logic; only its format changed:

- only the transducer branch is exported; the CTC branch is left out;
- the encoder, the decoder and the joiner are exported to separate ONNX files, with metadata
  added to the encoder for sherpa-onnx;
- the weights of the three are quantized to 8 bits (dynamic quantization, unsigned weights), so
  they approximate the original; the assets are `asr-fr.encoder.int8.onnx`,
  `asr-fr.decoder.int8.onnx` and `asr-fr.joiner.int8.onnx`;
- `asr-fr.tokens.txt` lists the model's vocabulary, one token and its index per line, with the
  blank token `<blk>` added last.

The export uses the Python package versions pinned in `tool/nemo/requirements.txt`.

## Warranty

Section 5 of the licence disclaims warranties and limits liability; it applies to these files as
it does to the original.
