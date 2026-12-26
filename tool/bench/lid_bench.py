"""Measures the spoken language identifier on FLEURS among the languages of the app.

Each clip is cut 1, 2, 3 and 5 s after its speech begins (and scored whole, up to 8 s), and the
language is chosen among every set of two and of three languages, as the automatic mode does. It
prints the mean and the worst accuracy, hard pairs, how the share of the probability inside the set
separates languages of the set from others, and the time per clip.

    python -I tool/bench/lid_bench.py score MODEL.onnx MODELS_DIR CODES OUT.npz [CLIPS] [SNR_DB]
    python -I tool/bench/lid_bench.py report MODELS_DIR OUT.npz...

MODELS_DIR holds the `fleurs-*` folders; CODES is a comma-separated list, so several processes can
score different languages at once. labels.txt sits next to MODEL.onnx. SNR_DB adds white noise.
"""
import itertools
import sys
import time
from pathlib import Path

import numpy as np

FOLDERS = dict(en="en", es="es_419", fr="fr_fr", de="de_de", ca="ca", sk="sk", it="it_it",
               nl="nl_nl", ru="ru_ru", uk="uk_ua")
CODES = list(FOLDERS)
SECONDS = [1, 2, 3, 5, 8]
HARD = ["ca-es", "ru-uk", "sk-uk", "de-nl", "es-it", "en-es", "en-de"]


def speech(audio):
    """[audio] from 0.1 s before its first speech to just after its last."""
    frames = audio[: len(audio) // 320 * 320].reshape(-1, 320)
    level = np.sqrt((frames ** 2).mean(1))
    loud = level > 0.1 * np.percentile(level, 95)
    on = np.flatnonzero(loud[:-2] & loud[1:-1] & loud[2:])
    return audio[max(0, on[0] * 320 - 1600): on[-1] * 320 + 3200]


def score(model, root, codes, out, clips=60, snr=None):
    import onnxruntime as ort
    import soundfile as sf
    options = ort.SessionOptions()
    options.intra_op_num_threads = 2
    session = ort.InferenceSession(model, options)
    random = np.random.default_rng(0)
    scores, truth, took = [], [], {s: [] for s in SECONDS}
    for code in codes.split(","):
        folder = Path(root) / f"fleurs-{FOLDERS[code]}"
        if (folder / "test").is_dir():  # the identifier was trained on the training set (decision 0038)
            folder = folder / "test"
        files = sorted(folder.rglob("*.wav"))
        for i in np.linspace(0, len(files) - 1, int(clips)):
            audio, rate = sf.read(files[int(i)], dtype="float32", always_2d=True)
            assert rate == 16000
            audio = speech(audio[:, 0])
            if snr is not None:
                noise = np.sqrt((audio ** 2).mean() / 10 ** (float(snr) / 10))
                audio = audio + (random.standard_normal(len(audio)) * noise).astype("float32")
            row = []
            for s in SECONDS:
                start = time.perf_counter()
                row.append(session.run(None, {"audio": audio[None, : s * rate]})[0][0])
                took[s].append(time.perf_counter() - start)
            scores.append(row)
            truth.append(CODES.index(code))
    np.savez(out, scores=scores, truth=truth, labels=(Path(model).parent / "labels.txt").read_text().split())
    print(codes, "median ms per length:", {s: round(1000 * float(np.median(t))) for s, t in took.items()})


def report(files):
    data = [np.load(f) for f in files]
    everything = np.concatenate([d["scores"] for d in data])
    truth = np.concatenate([d["truth"] for d in data])
    labels = list(data[0]["labels"])
    scores = everything[:, :, [labels.index(c) for c in CODES]]
    print(f"{len(truth)} clips; accuracy in % at {SECONDS} s")

    def accuracy(group):
        rows = np.isin(truth, group)
        return 100 * (np.array(group)[scores[rows][:, :, group].argmax(-1)] == truth[rows, None]).mean(0)

    for size in (2, 3):
        groups = [list(g) for g in itertools.combinations(range(len(CODES)), size)]
        table = np.array([accuracy(g) for g in groups])
        worst = "-".join(CODES[i] for i in groups[table[:, 2].argmin()])
        print(f"sets of {size}: mean {table.mean(0).round(1)} worst {table.min(0).round(1)} (at 3 s: {worst})")
    for pair in HARD:
        print(f"  {pair}: {accuracy([CODES.index(c) for c in pair.split('-')]).round(1)}")

    # Speech in a language outside the set: how much of the probability falls in the set, of that
    # of all 107 languages or of that of the languages of the app only.
    probability = np.exp(scores.astype("float64"))
    shares = {"all": probability, "app": probability / probability.sum(-1, keepdims=True)}
    for name, limit in itertools.product(shares, (0.05, 0.1, 0.2, 0.3, 0.5)):
        inside, outside = [], []
        for group in itertools.combinations(range(len(CODES)), 3):
            share = shares[name][:, :, list(group)].sum(-1)
            rows = np.isin(truth, group)
            inside.append((share[rows] < limit).mean(0))
            outside.append((share[~rows] < limit).mean(0))
        print(f"share of {name} < {limit}: set refused {(100 * np.mean(inside, 0)).round(1)}"
              f" others refused {(100 * np.mean(outside, 0)).round(1)}")


if __name__ == "__main__":
    if len(sys.argv) > 5 and sys.argv[1] == "score":
        score(*sys.argv[2:])
    elif len(sys.argv) > 3 and sys.argv[1] == "report":
        report(sys.argv[3:])
    else:
        sys.exit(__doc__)
