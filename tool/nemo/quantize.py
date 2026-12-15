"""Quantizes a float NeMo transducer model to 8 bits, keeping its depthwise convolutions in float.

ONNX Runtime's dynamic quantization gives each weight tensor one scale. The depthwise convolutions
of a Conformer's convolution modules (one kernel per channel, a few hundred weights each, very
different ranges from channel to channel) lose the most from it: keeping them in float made NVIDIA's
Dutch FastConformer go from 24.68 % to 23.03 % word errors on 200 FLEURS utterances, for 0.2 MB more
than quantizing everything (decision 0035). Every other operator is quantized as before (unsigned
8-bit weights, one scale per tensor), so a model without depthwise convolutions (the decoder, the
joiner) comes out as it did.

    python -I tool/nemo/quantize.py encoder.onnx encoder.int8.onnx

`export_transducer.py` uses it for its three files. Used alone, it quantizes the float encoder of
a sherpa-onnx archive (see DEVELOP.md, "Exporting the recognizers").
"""
import sys

import onnx
from onnxruntime.quantization import QuantType, quantize_dynamic


def depthwise_convolutions(path: str) -> list[str]:
    """The names of the Conv nodes of the convolution modules' depthwise convolutions."""
    model = onnx.load(path, load_external_data=False)
    return [n.name for n in model.graph.node if n.op_type == "Conv" and "depthwise" in n.name]


def quantize(source: str, target: str) -> list[str]:
    """Writes the 8-bit [target] from the float [source]; returns the nodes kept in float."""
    keep = depthwise_convolutions(source)
    quantize_dynamic(model_input=source, model_output=target, weight_type=QuantType.QUInt8,
                     nodes_to_exclude=keep)
    return keep


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    kept = quantize(sys.argv[1], sys.argv[2])
    print(f"{len(kept)} depthwise convolutions kept in float")
