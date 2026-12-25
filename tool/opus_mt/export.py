"""Exports a Helsinki-NLP Opus-MT model to the ONNX layout the app reads.

The layout: encoder_model_quantized.onnx and decoder_model_merged_quantized.onnx (opset 14,
dynamically quantized to 8 bits), plus config.json, vocab.json, source.spm and target.spm. The merged
decoder holds the first step and the steps with past key values in one file, chosen by its
`use_cache_branch` input. See DEVELOP.md, "Exporting translation models".

    python -I tool/opus_mt/export.py Helsinki-NLP/opus-mt-en-sk OUT_DIR
    python -I tool/opus_mt/export.py Helsinki-NLP/opus-mt_tiny_eng-cat OUT_DIR
    python -I tool/opus_mt/export.py models/kaggle/mt-es-1/short OUT_DIR    # a model of distill_kaggle.py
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


def export(repo: str, out: Path) -> None:
    out.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        main_export(
            repo,
            output=tmp,
            task="text2text-generation-with-past",
            opset=14,
            device="cpu",
            monolith=False,
            # Post-processing merges decoder_model and decoder_with_past_model.
            no_post_process=False,
        )
        for part in ["encoder_model", "decoder_model_merged"]:
            quantize_dynamic(
                model_input=f"{tmp}/{part}.onnx",
                model_output=out / f"{part}_quantized.onnx",
                per_channel=True,
                reduce_range=True,
                weight_type=QuantType.QUInt8,
                extra_options={"EnableSubgraph": True},
            )
    for name in FILES:
        local = Path(repo) / name
        shutil.copy(local if local.exists() else hf_hub_download(repo, name), out / name)
    sizes = {p.name: p.stat().st_size for p in sorted(out.iterdir())}
    print(json.dumps({"repo": repo, "sizes": sizes}))


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    export(sys.argv[1], Path(sys.argv[2]))
