"""Scores the texts final_latency.dart wrote, and compares them with a first run on the same clips.

    python -I tool/bench/score_tsv.py FLEURS_DIR BASE.tsv [OTHER.tsv ...]

Word errors in % (lower case, without punctuation). For every other run it prints the difference and its
95 % interval from 2,000 paired resamplings of the clips: an interval that holds 0 shows no difference.
"""
import csv
import re
import sys
from pathlib import Path

import numpy as np


def norm(text):
    return re.sub(r"[^\w\s]", " ", text.lower()).split()


def edits(a, b):
    d = list(range(len(b) + 1))
    for i, x in enumerate(a, 1):
        prev, d[0] = d[0], i
        for j, y in enumerate(b, 1):
            prev, d[j] = d[j], min(d[j] + 1, d[j - 1] + 1, prev + (x != y))
    return d[len(b)]


def read(path):
    rows = (line.rstrip("\n").split("\t") for line in open(path, encoding="utf-8"))
    return {row[0]: row[1] for row in rows}


def main(fleurs, *files):
    with open(Path(fleurs) / "test.tsv", encoding="utf-8") as f:
        truth = {row[1]: norm(row[2]) for row in csv.reader(f, delimiter="\t", quoting=csv.QUOTE_NONE)}
    runs = [read(f) for f in files]
    names = sorted(set.intersection(*(set(r) for r in runs)) & set(truth))
    words = np.array([len(truth[n]) for n in names])
    wrong = np.array([[edits(truth[n], norm(r[n])) for n in names] for r in runs])
    picks = np.random.default_rng(0).integers(0, len(names), (2000, len(names)))
    for i, file in enumerate(files):
        line = f"{Path(file).name}: {100 * wrong[i].sum() / words.sum():.2f} % of {words.sum()} words, {len(names)} clips"
        if i:
            change = wrong[i] - wrong[0]
            low, high = np.percentile(100 * change[picks].sum(1) / words[picks].sum(1), [2.5, 97.5])
            line += f"; {100 * change.sum() / words.sum():+.2f} [{low:+.2f}, {high:+.2f}]"
        print(line)


if __name__ == "__main__":
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    main(*sys.argv[1:])
