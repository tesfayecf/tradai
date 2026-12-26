"""Mixes a published Opus-MT model with the one trained further from it: WEIGHT of the trained weights, the rest of the
published ones. Half of the trained weights kept what the published English -> Ukrainian model does well on everyday
sentences, and most of what the training taught (decision 0042).

    python tool/opus_mt/blend.py Helsinki-NLP/opus-mt-en-uk models/kaggle/mt-uk-3/base 0.5 OUT_DIR

TRAINED_DIR is what tool/opus_mt/distill_kaggle.py writes, with the layers of the published model. OUT_DIR is a folder
tool/opus_mt/export.py takes.
"""
import shutil
import sys
from pathlib import Path

import torch
from huggingface_hub import snapshot_download
from transformers import MarianMTModel


def main(published, trained, weight, out):
    folder = snapshot_download(published, ignore_patterns=["*.h5", "*.npz"])
    model = MarianMTModel.from_pretrained(folder, dtype=torch.float32)
    other = MarianMTModel.from_pretrained(trained, dtype=torch.float32).state_dict()
    model.load_state_dict({
        k: (1 - weight) * v + weight * other[k] if v.is_floating_point() else v for k, v in model.state_dict().items()
    })
    model.save_pretrained(out)
    for file in ("vocab.json", "source.spm", "target.spm"):
        shutil.copy(Path(trained) / file, out)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2], float(sys.argv[3]), sys.argv[4])
