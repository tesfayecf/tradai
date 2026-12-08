"""Exports the Romance punctuation, truecasing and sentence-boundary model for the app.

The model is `1-800-BAD-CODE/punctuation_fullstop_truecase_romance` (Apache-2.0): a Transformer
encoder over SentencePiece tokens that predicts, for each token, a punctuation mark before it, a
punctuation mark after it, whether each of its characters is upper case and whether a sentence ends
after it. The ONNX file has int64 and boolean outputs, which the app's ONNX Runtime binding cannot
read (it reads floats), so this script appends a Cast to float to each output and quantizes the
weights to 8 bits (dynamic quantization). It prints the file sizes as JSON.

    python -I tool/punct/export.py ORIGINAL_DIR OUT_DIR

ORIGINAL_DIR holds the repository's `model.onnx` and `sp.model`; OUT_DIR gets `model.onnx` (the
converted model) and `sp.model` (a copy).
"""

import json
import shutil
import sys
from pathlib import Path

import onnx
from onnx import TensorProto, helper
from onnxruntime.quantization import QuantType, quantize_dynamic


def main(source: str, target: str) -> None:
    src, dst = Path(source), Path(target)
    dst.mkdir(parents=True, exist_ok=True)
    model = onnx.load(src / "model.onnx")
    outputs = []
    for output in list(model.graph.output):
        cast = output.name + "_float"
        model.graph.node.append(
            helper.make_node("Cast", [output.name], [cast], to=TensorProto.FLOAT, name="cast_" + output.name)
        )
        dims = [d.dim_param or d.dim_value for d in output.type.tensor_type.shape.dim]
        outputs.append(helper.make_tensor_value_info(cast, TensorProto.FLOAT, dims))
    del model.graph.output[:]
    model.graph.output.extend(outputs)
    converted = dst / "converted.onnx"
    onnx.save(model, converted)
    quantize_dynamic(converted, dst / "model.onnx", weight_type=QuantType.QInt8)
    converted.unlink()
    shutil.copy(src / "sp.model", dst / "sp.model")
    print(json.dumps({p.name: p.stat().st_size for p in sorted(dst.iterdir())}))


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2])
