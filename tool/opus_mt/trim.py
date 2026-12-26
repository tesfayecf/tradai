"""Drops the rows of a translation pack's word table that its language pair does not use.

A base Opus-MT model keeps the pieces of both languages in one table (about 65,000 rows of 512 numbers), and its export
holds that table three times: the encoder's input, the decoder's input and the decoder's output. The encoder only ever gets
the pieces of source.spm, about 32,000, and the characters those cannot spell. The decoder writes those of target.spm, also about 32,000, and a few others: names
and signs that target.spm lacks ("Erdoğan", "€"). USED.json (tool/opus_mt/used_pieces_kaggle.py) names the ones each
model was seen to write; every single Latin or Cyrillic letter stays too. Without them, 26 of 3,012 sentences changed. This cuts the other rows out of the 8-bit files,
with their scales and zero points, and leaves every other number as it is, in the same order.

    python -I tool/opus_mt/trim.py PACK_DIR OUT_DIR USED.json es-en

PACK_DIR is what tool/opus_mt/export.py writes. OUT_DIR gets the same files, and target_vocab.json next to vocab.json, which
the app reads as the words of the target language. A tiny model, whose languages share one table, is refused.
"""
import json
import shutil
import sys
import unicodedata
from pathlib import Path

import numpy as np
import onnx
from onnx import numpy_helper
from sentencepiece import SentencePieceProcessor

ENCODER, DECODER = "encoder_model_quantized.onnx", "decoder_model_merged_quantized.onnx"


def graphs(graph):
    yield graph
    for node in graph.node:
        for attribute in node.attribute:
            if attribute.type == onnx.AttributeProto.GRAPH:
                yield from graphs(attribute.g)


def cut(path, out, size, rows):
    """Keeps [rows] of every weight that has [size] of them, on whichever axis."""
    model = onnx.load(path)
    found = 0
    for graph in graphs(model.graph):
        for tensor in graph.initializer:
            if size in tensor.dims:
                value = numpy_helper.to_array(tensor)
                assert list(tensor.dims).count(size) == 1, tensor.name
                tensor.CopyFrom(numpy_helper.from_array(np.take(value, rows, list(tensor.dims).index(size)), tensor.name))
                found += value.size > 10 * size
        for node in graph.node:  # a table or a shape written into the graph would be missed
            for attribute in node.attribute:
                assert not (attribute.type == onnx.AttributeProto.TENSOR and size in attribute.t.dims), node.name
        for info in [*graph.input, *graph.output, *graph.value_info]:
            for dim in info.type.tensor_type.shape.dim:
                if dim.dim_value == size:
                    dim.dim_value = len(rows)
    onnx.save(model, out)
    return found


def main(pack, out, used, pair):
    pack, out = Path(pack), Path(out)
    out.mkdir(parents=True, exist_ok=True)
    config = json.loads((pack / "config.json").read_text())
    vocab = json.loads((pack / "vocab.json").read_text())
    size, eos, pad = config["vocab_size"], config["eos_token_id"], config["pad_token_id"]
    if (pack / "target_vocab.json").exists():
        sys.exit("this pack has a word list for each side already")
    kept = {}
    for side in ("source", "target"):
        spm = SentencePieceProcessor(str(pack / f"{side}.spm"))
        pieces = {vocab[p] for p in map(spm.id_to_piece, range(len(spm))) if p in vocab}
        if side == "source":  # what source.spm cannot spell comes out as it is written, and may have a row: "ğ", "€"
            spelled = {spm.id_to_piece(i) for i in range(len(spm))}
            pieces |= {i for p, i in vocab.items() if p not in spelled and not any(c in spelled for c in p)}
        else:
            letters = [p for p in vocab if len(p) == 1 and unicodedata.name(p, "").startswith(("LATIN", "CYRILLIC"))]
            borrowed = {vocab[p] for p in [*json.loads(Path(used).read_text())[pair], *letters] if p in vocab} - pieces
            pieces |= borrowed
        kept[side] = np.array(sorted(pieces | {eos, pad, vocab["<unk>"], config["decoder_start_token_id"]}))
        shutil.copy(pack / f"{side}.spm", out)
    if len(kept["source"]) > 0.9 * size:
        sys.exit("nothing to cut: the languages of this model share their table")
    tables = [cut(pack / ENCODER, out / ENCODER, size, kept["source"]), cut(pack / DECODER, out / DECODER, size, kept["target"])]
    assert tables == [1, 2], tables
    words = {i: w for w, i in vocab.items()}
    new = {side: {int(old): i for i, old in enumerate(rows)} for side, rows in kept.items()}
    assert new["source"][eos] == new["target"][eos] == eos  # the encoder's input ends with it too
    for side, name in (("source", "vocab.json"), ("target", "target_vocab.json")):
        (out / name).write_text(json.dumps({words[old]: i for old, i in new[side].items()}, ensure_ascii=False))
    config.update(
        vocab_size=len(kept["source"]), decoder_vocab_size=len(kept["target"]), pad_token_id=new["target"][pad],
        decoder_start_token_id=new["target"][config["decoder_start_token_id"]], share_encoder_decoder_embeddings=False)
    if config.get("bad_words_ids"):
        config["bad_words_ids"] = [[new["target"][pad]]]
    (out / "config.json").write_text(json.dumps(config, indent=2) + "\n")
    before, after = (sum(f.stat().st_size for f in p.iterdir() if f.name != ".installed") for p in (pack, out))
    print(json.dumps({"pack": pack.name, "rows": [size, *(len(k) for k in kept.values())], "borrowed": len(borrowed), "MB": [round(b / 1e6, 1) for b in (before, after)]}))


if __name__ == "__main__":
    if len(sys.argv) != 5:
        sys.exit(__doc__)
    main(*sys.argv[1:])
