"""Prints the greedy translations the app must reproduce: the reference of the translator tests.

Tokenizes with transformers' MarianTokenizer and decodes greedily through ONNX Runtime with the
pack's merged decoder and its key/value cache, step by step like `MarianTranslator`.

    python -I tool/opus_mt/reference.py PACK_DIR "Sentence one." "Sentence two."
"""

import json
import os
import sys

import numpy as np
import onnxruntime as ort
from transformers import MarianTokenizer


def session(path: str) -> ort.InferenceSession:
    return ort.InferenceSession(path, providers=["CPUExecutionProvider"])


def main(pack: str, sentences: list[str]) -> None:
    config = json.load(open(f"{pack}/config.json"))
    heads = config["decoder_attention_heads"]
    head_size = config["d_model"] // heads
    layers = config["decoder_layers"]
    pad, eos = config["pad_token_id"], config["eos_token_id"]
    # A trimmed pack (trim.py) has a word list of its own for the target language.
    tokenizer = MarianTokenizer.from_pretrained(
        pack, separate_vocabs=os.path.exists(f"{pack}/target_vocab.json")
    )
    encoder = session(f"{pack}/encoder_model_quantized.onnx")
    decoder = session(f"{pack}/decoder_model_merged_quantized.onnx")
    outputs = [o.name for o in decoder.get_outputs()]
    for text in sentences:
        ids = tokenizer(text, truncation=True, max_length=256)["input_ids"]
        mask = np.ones((1, len(ids)), dtype=np.int64)
        (hidden,) = encoder.run(
            ["last_hidden_state"],
            {"input_ids": np.array([ids], dtype=np.int64), "attention_mask": mask},
        )
        empty = np.zeros((1, heads, 0, head_size), dtype=np.float32)
        past = {
            f"past_key_values.{layer}.{kind}.{part}": empty
            for layer in range(layers)
            for kind in ("decoder", "encoder")
            for part in ("key", "value")
        }
        generated = [config["decoder_start_token_id"]]
        for step in range(min(256, 2 * len(ids) + 16)):
            result = dict(
                zip(
                    outputs,
                    decoder.run(
                        outputs,
                        {
                            "input_ids": np.array([[generated[-1]]], dtype=np.int64),
                            "encoder_attention_mask": mask,
                            "encoder_hidden_states": hidden,
                            "use_cache_branch": np.array([step > 0]),
                            **past,
                        },
                    ),
                )
            )
            for name, value in result.items():
                # The cross-attention entries are computed once, at the first step.
                if name.startswith("present") and (step == 0 or ".decoder." in name):
                    past[name.replace("present", "past_key_values")] = value
            logits = result["logits"][0, -1].copy()
            logits[pad] = -np.inf
            generated.append(int(logits.argmax()))
            if generated[-1] == eos:
                break
        translation = tokenizer.decode(generated, skip_special_tokens=True)
        print(json.dumps({"source": text, "translation": translation}, ensure_ascii=False))


if __name__ == "__main__":
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2:])
