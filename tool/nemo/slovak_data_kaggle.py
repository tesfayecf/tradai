"""Gathers labelled Slovak speech on a Kaggle CPU for tool/nemo/slovak_train_kaggle.py, so that no GPU hour goes into downloads.

    CPU=1 tool/kaggle.sh sk-data tool/nemo/slovak_data_kaggle.py SHARDS=14

Training speech: TrePal, the Slovak parliament of 2024 to 2026 (CC BY 4.0, every fourth file by default), Common Voice 22 (CC0) and
FLEURS (CC BY 4.0). Development and test sets of each, and VoxPopuli's (CC0), which is never trained on: it tells whether a
gain holds for other speech. Clips with a digit in their text are left out of training: they are read as words.
Behind the speakers of the training go others: babble-*.flac, three to six people of the training clips at once.

Writes <set>.tar with the clips as FLAC, <set>.json (a NeMo manifest whose paths are inside the tar) and tokenizer.model, a
SentencePiece model of 1,024 pieces over the training texts, with vocab.txt as NeMo wants it.
"""
import csv
import io
import json
import os
import random
import re
import subprocess
import sys
import tarfile
import time
import urllib.request
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

RATE = 16000
HUB = "https://huggingface.co/datasets"
OUT = Path("/kaggle/working")
WORK = Path("/tmp/work")
SHARDS = int(os.environ.get("SHARDS", 14))
LIMIT = int(os.environ.get("LIMIT", 0))
COMMON_VOICE = f"{HUB}/fsicoli/common_voice_22_0/resolve/main"
started = time.time()


def say(*words):
    print(f"{(time.time() - started) / 60:.1f} min", *words, flush=True)


def clean(text):
    """The writing of the other recognizers' training text: plain quotes and dashes, no brackets."""
    text = re.sub("[’‘`´ʼ]", "'", text)
    text = re.sub('[“”„«»"()\\[\\]…]', "", text)
    text = re.sub("[–—]", "-", text)
    return re.sub(r"\s+", " ", text).strip()


def to_flac(job):
    """One clip as 16 kHz FLAC. None if it is damaged, silent, or too short or long."""
    import numpy as np
    import soundfile as sf
    data, text, path = job
    r = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", "-", "-ar", str(RATE), "-ac", "1", "-f", "f32le", "-"], input=data, capture_output=True)
    audio = np.frombuffer(r.stdout, np.float32)
    if not 0.8 * RATE < len(audio) < 20 * RATE or abs(audio).max() < 0.003 or not re.search(r"\w", text):
        return None
    sf.write(path, audio, RATE, subtype="PCM_16", format="FLAC")
    return {"audio_filepath": Path(path).name, "duration": round(len(audio) / RATE, 3), "text": text}


def from_parquet(files, field):
    import pyarrow.parquet as pq
    for file in files:
        urllib.request.urlretrieve(f"{HUB}/{file}", WORK / "now.parquet")
        for batch in pq.ParquetFile(WORK / "now.parquet").iter_batches(32, columns=["audio", field]):
            for x in batch.to_pylist():
                yield x["audio"]["bytes"], x[field] or ""


def from_tar(url, texts):
    with urllib.request.urlopen(url, timeout=300) as r, tarfile.open(fileobj=r, mode="r|*") as tar:
        for m in tar:
            name = m.name.split("/")[-1]
            if m.isfile() and texts.get(name):
                yield tar.extractfile(m).read(), texts[name]


def common_voice(split):
    table = urllib.request.urlopen(f"{COMMON_VOICE}/transcript/sk/{split}.tsv").read().decode()
    texts = {r["path"]: r["sentence"] for r in csv.DictReader(io.StringIO(table), delimiter="\t", quoting=csv.QUOTE_NONE)}
    return from_tar(f"{COMMON_VOICE}/audio/sk/{split}/sk_{split}_0.tar", texts)


def fleurs(split):
    base = f"{HUB}/google/fleurs/resolve/main/data/sk_sk"
    rows = [r.split("\t") for r in urllib.request.urlopen(f"{base}/{split}.tsv").read().decode().splitlines()]
    return from_tar(f"{base}/audio/{split}.tar.gz", {r[1]: r[2] for r in rows if len(r) > 2})


TREPAL = "streams-sro/trepal/resolve/main/data"
VOX = "facebook/voxpopuli/resolve/main/sk"
SETS = {  # name: clips, how many at most
    "fleurs-test": (lambda: fleurs("test"), 1000), "fleurs-dev": (lambda: fleurs("dev"), 200),
    "cv-test": (lambda: common_voice("test"), 800), "cv-dev": (lambda: common_voice("dev"), 200),
    "parliament-test": (lambda: from_parquet([f"{TREPAL}/test-00000-of-00001.parquet"], "text"), 600),
    "parliament-dev": (lambda: from_parquet([f"{TREPAL}/validation-00000-of-00001.parquet"], "text"), 200),
    "vox-test": (lambda: from_parquet([f"{VOX}/test-00000-of-00001.parquet"], "normalized_text"), 600),
    "vox-dev": (lambda: from_parquet([f"{VOX}/validation-00000-of-00001.parquet"], "normalized_text"), 200),
    "fleurs-train": (lambda: fleurs("train"), 10**6), "cv-train": (lambda: common_voice("train"), 10**6),
    **{f"parliament-train-{i:02}": ((lambda i=i: from_parquet([f"{TREPAL}/train-{i:05}-of-00058.parquet"], "text")), 10**6)
       for i in range(1, 58, max(1, 57 // SHARDS))[:SHARDS]},
}


def babble(clips, pool_rng, count):
    """[count] pieces of 20 s in which three to six people of the training talk at once."""
    import numpy as np
    import soundfile as sf
    folder = WORK / "babble"
    folder.mkdir()
    rows = []
    for i in range(count):
        total = np.zeros(20 * RATE, np.float32)
        for _ in range(pool_rng.randint(3, 6)):
            voice = np.concatenate([sf.read(c, dtype="float32")[0] for c in pool_rng.sample(clips, 5)])
            voice = np.resize(voice, len(total))
            total += voice * (0.05 * pool_rng.uniform(0.5, 1.2) / max(1e-4, float(np.sqrt((voice ** 2).mean()))))
        sf.write(folder / f"babble-{i:04}.flac", total / max(1, abs(total).max()), RATE, subtype="PCM_16", format="FLAC")
        rows.append({"audio_filepath": f"babble-{i:04}.flac", "duration": 20.0, "text": "-"})
    pack("babble", folder, rows)


def pack(name, folder, rows):
    (OUT / f"{name}.json").write_text("".join(json.dumps(x, ensure_ascii=False) + "\n" for x in rows))
    with tarfile.open(OUT / f"{name}.tar", "w") as tar:
        for x in rows:
            tar.add(folder / x["audio_filepath"], arcname=x["audio_filepath"])


def tokenizer(texts):
    import sentencepiece
    corpus = WORK / "texts.txt"
    corpus.write_text("\n".join(texts))
    sentencepiece.SentencePieceTrainer.train(
        input=str(corpus), model_prefix=str(OUT / "tokenizer"), vocab_size=256 if LIMIT else 1024, model_type="bpe",
        character_coverage=1.0, bos_id=-1, eos_id=-1, pad_id=-1, unk_id=0, shuffle_input_sentence=True)
    pieces = [line.split("\t")[0] for line in (OUT / "tokenizer.vocab").read_text().splitlines()]
    (OUT / "vocab.txt").write_text("\n".join((p[1:] if p.startswith("▁") else f"##{p}") for p in pieces if p != "<unk>") + "\n")


def main():
    subprocess.run([sys.executable, "-m", "pip", "install", "-q", "soundfile", "sentencepiece", "pyarrow"], check=True)
    WORK.mkdir()
    texts, voices, letters = [], [], {}
    with ProcessPoolExecutor(4) as pool:
        for name, (clips, most) in SETS.items():
            folder = WORK / name
            folder.mkdir()
            training = "train" in name
            jobs, rows, read = [], [], 0

            def flush():
                rows.extend(x for x in pool.map(to_flac, jobs, chunksize=8) if x)
                jobs.clear()

            for data, text in clips():
                read += 1
                text = clean(text)
                if training and re.search(r"\d", text):
                    continue
                jobs.append((data, text, str(folder / f"{name}-{read:06}.flac")))
                if len(jobs) >= 256:
                    flush()
                if len(rows) + len(jobs) >= (LIMIT or most):
                    break
            flush()
            if training:
                texts += [x["text"] for x in rows]
                for c in "".join(x["text"] for x in rows):
                    letters[c] = letters.get(c, 0) + 1
                voices += [folder / x["audio_filepath"] for x in random.Random(name).sample(rows, min(len(rows), 60))]
            pack(name, folder, rows)
            say(name, len(rows), "of", read, "clips", f"{sum(x['duration'] for x in rows) / 3600:.1f} h; for example", rows[0]["text"][:90])
            if len(rows) < 0.5 * min(read, LIMIT or most):
                raise SystemExit(f"{name}: most clips could not be used")
            if not training or name.startswith("parliament"):  # room on the disk; the babble needs only a few voices
                for x in rows:
                    if folder / x["audio_filepath"] not in voices[-60:]:
                        (folder / x["audio_filepath"]).unlink()
    babble(voices, random.Random(7), 20 if LIMIT else 600)
    rare = {c for c, n in letters.items() if n < 20}
    say("letters seen fewer than 20 times, left out of the tokenizer's texts:", "".join(sorted(rare)))
    tokenizer([t for t in texts if not rare & set(t)] if not LIMIT else texts)
    say("total", f"{sum(f.stat().st_size for f in OUT.glob('*.tar')) / 1e9:.1f} GB")
    say("DATA-DONE")


if __name__ == "__main__":
    main()
