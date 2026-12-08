"""Prints the sentences the app's `Punctuator` must reproduce: the reference of its model test.

Runs the exported model through ONNX Runtime and the `sentencepiece` package and applies the
predictions the way the model's authors' `punctuators` package does (the app ports that code).

    python -I tool/punct/reference.py PACK_DIR "text without punctuation" ...
"""

import json
import sys

import numpy as np
import onnxruntime as ort
import sentencepiece as spm

PRE = [None, "¿"]
POST = [None, "<ACRONYM>", ".", ",", "?"]


def restore(session, sp, text: str) -> list[str]:
    ids = sp.encode(text.lower())[:254]
    if not ids:
        return []
    batch = np.array([[sp.bos_id()] + ids + [sp.eos_id()]], dtype=np.int64)
    pre, post, cap, seg = (np.rint(x).astype(np.int64) for x in session.run(None, {"input_ids": batch}))
    pre, post, cap, seg = pre[0, 1:-1], post[0, 1:-1], cap[0, 1:-1], seg[0, 1:-1]
    sentences, current = [], []
    for i, piece_id in enumerate(ids):
        piece = sp.id_to_piece(piece_id)
        if piece.startswith("▁") and current:
            current.append(" ")
        start = 1 if piece.startswith("▁") else 0
        for j in range(start, len(piece)):
            char = piece[j]
            if j == start and PRE[pre[i]] is not None:
                current.append(PRE[pre[i]])
            current.append(char.upper() if cap[i][j] else char)
            label = POST[post[i]]
            if label == "<ACRONYM>":
                current.append(".")
            elif j == len(piece) - 1 and label is not None:
                current.append(label)
            if j == len(piece) - 1 and seg[i]:
                sentences.append("".join(current))
                current = []
    if current:
        sentences.append("".join(current))
    return sentences


def main(pack: str, texts: list[str]) -> None:
    session = ort.InferenceSession(f"{pack}/model.onnx", providers=["CPUExecutionProvider"])
    sp = spm.SentencePieceProcessor(model_file=f"{pack}/sp.model")
    for text in texts:
        print(json.dumps({"source": text, "sentences": restore(session, sp, text)}, ensure_ascii=False))


if __name__ == "__main__":
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2:])
