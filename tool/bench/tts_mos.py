"""Predicted naturalness (UTMOS) of the WAV files in each folder.

    python -I tool/bench/tts_mos.py WAV_DIR [WAV_DIR ...]

Uses SpeechMOS `utmos22_strong` through torch.hub (downloads the model on first use), so it needs
torch and torchaudio, which are not in requirements.txt: install them into a separate environment.
Scores compare voices and settings with each other; they are not absolute quality.
"""

import glob
import sys

import numpy as np
import soundfile as sf
import torch


def main(folders: list[str]) -> None:
    torch.set_num_threads(4)
    model = torch.hub.load("tarepan/SpeechMOS:v1.2.0", "utmos22_strong", trust_repo=True, verbose=False)
    for folder in folders:
        scores = []
        for path in sorted(glob.glob(f"{folder}/*.wav")):
            audio, rate = sf.read(path, dtype="float32")
            with torch.no_grad():
                scores.append(float(model(torch.from_numpy(audio)[None], rate)))
        print(f"{folder}: UTMOS {np.mean(scores):.3f} (sd {np.std(scores):.2f}, n={len(scores)})")


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    main(sys.argv[1:])
