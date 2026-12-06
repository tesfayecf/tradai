"""Exports a Helsinki-NLP Opus-MT model to the ONNX layout the app reads.

The layout matches the Xenova/opus-mt-* exports the catalog uses for the other
languages: encoder_model_quantized.onnx and decoder_model_quantized.onnx (first-step
decoder, no past inputs, opset 14), dynamically quantized to 8 bits, plus config.json,
vocab.json, source.spm and target.spm. See DEVELOP.md, "Exporting translation models".

    python -I tool/opus_mt/export.py en-ca OUT_DIR
"""

import json
import shutil
import sys
import tempfile
from pathlib import Path

from huggingface_hub import hf_hub_download
from onnxruntime.quantization import QuantType, quantize_dynamic
from optimum.exporters.onnx import main_export

FILES = ["config.json", "vocab.json", "source.spm", "target.spm"]


def export(pair: str, out: Path) -> None:
    repo = f"Helsinki-NLP/opus-mt-{pair}"
    out.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        main_export(
            repo,
            output=tmp,
            task="text2text-generation-with-past",
            opset=14,
            device="cpu",
            monolith=False,
            no_post_process=True,
        )
        for part in ["encoder_model", "decoder_model"]:
            quantize_dynamic(
                model_input=f"{tmp}/{part}.onnx",
                model_output=out / f"{part}_quantized.onnx",
                per_channel=True,
                reduce_range=True,
                weight_type=QuantType.QUInt8,
                extra_options={"EnableSubgraph": True},
            )
    for name in FILES:
        shutil.copy(hf_hub_download(repo, name), out / name)
    sizes = {p.name: p.stat().st_size for p in sorted(out.iterdir())}
    print(json.dumps({"pair": pair, "sizes": sizes}))


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    export(sys.argv[1], Path(sys.argv[2]))
