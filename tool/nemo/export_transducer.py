"""Exports a NeMo RNNT .nemo model to the sherpa-onnx offline NeMo transducer layout.

The model is a Conformer-Transducer or the transducer branch of a hybrid (transducer and CTC)
FastConformer. Writes encoder.int8.onnx, decoder.int8.onnx, joiner.int8.onnx and tokens.txt (and the
float models, which the app does not use) into OUT_DIR; the depthwise convolutions stay in float
(quantize.py). SOURCE_URL, the model's page, goes into the
encoder's metadata. Adapted from sherpa-onnx
scripts/nemo/fast-conformer-hybrid-transducer-ctc/export-onnx-transducer-non-streaming.py. See
DEVELOP.md, "Exporting the recognizers".

    python -I tool/nemo/export_transducer.py stt_ca-es_conformer_transducer_large.nemo OUT_DIR \
        https://huggingface.co/projecte-aina/stt_ca-es_conformer_transducer_large
"""
import os
import sys
from pathlib import Path

import nemo.collections.asr as nemo_asr
import onnx
import torch

sys.path.insert(0, str(Path(__file__).resolve().parent))
from quantize import quantize  # noqa: E402


def add_meta_data(filename, meta_data):
    model = onnx.load(filename)
    while len(model.metadata_props):
        model.metadata_props.pop()
    for key, value in meta_data.items():
        meta = model.metadata_props.add()
        meta.key = key
        meta.value = str(value)
    onnx.save(model, filename)


@torch.no_grad()
def main(nemo_file, out, url):
    os.makedirs(out, exist_ok=True)
    os.chdir(out)
    model = nemo_asr.models.ASRModel.restore_from(nemo_file, map_location="cpu")
    hybrid = isinstance(model, nemo_asr.models.EncDecHybridRNNTCTCBPEModel)
    if hybrid:  # export only the transducer branch
        model.change_decoding_strategy(decoder_type="rnnt")
        model.set_export_config({"decoder_type": "rnnt"})
    model.eval()
    with open("tokens.txt", "w", encoding="utf-8") as f:
        for i, s in enumerate(model.joint.vocabulary):
            f.write(f"{s} {i}\n")
        f.write(f"<blk> {i + 1}\n")
    model.encoder.export("encoder.onnx")
    model.decoder.export("decoder.onnx")
    model.joint.export("joiner.onnx")
    cfg = model.cfg
    normalize_type = cfg.preprocessor.normalize
    if normalize_type == "NA":
        normalize_type = ""
    meta_data = {
        "vocab_size": model.decoder.vocab_size,
        "normalize_type": normalize_type,
        "pred_rnn_layers": model.decoder.pred_rnn_layers,
        "pred_hidden": model.decoder.pred_hidden,
        "subsampling_factor": cfg.encoder.subsampling_factor,
        "feat_dim": cfg.preprocessor.features,
        "model_type": "EncDecHybridRNNTCTCBPEModel" if hybrid else "EncDecRNNTBPEModel",
        "version": "1",
        "model_author": "NeMo",
        "url": url,
        "comment": "Exported with tool/nemo/export_transducer.py"
        + (", transducer branch only" if hybrid else ""),
    }
    add_meta_data("encoder.onnx", meta_data)
    for m in ["encoder", "decoder", "joiner"]:
        quantize(f"{m}.onnx", f"{m}.int8.onnx")
    print(meta_data)
    for name in sorted(os.listdir(".")):
        print(os.path.getsize(name), name)


if __name__ == "__main__":
    main(os.path.abspath(sys.argv[1]), sys.argv[2], sys.argv[3])
