"""Lets a large recognizer write down everyday Slovak speech on a free Kaggle CPU, as training speech for a small one: the first
attempt at a Slovak recognizer of our own (tool/nemo/slovak_train_kaggle.py) had 88 h, of which the parliament was 74.

    CPU=1 tool/kaggle.sh sk-talk-0 tool/nemo/label_kaggle.py SHARD=0 HOURS=11

Speech: the Slovak part of YODAS v3 (614 h of 2,202 YouTube videos that their authors put under CC BY 3.0: vlogs, podcasts, local
television, series, politics), its files 0 to 3 (150 h each) and 4 to 5 (19 h, mostly with subtitles people wrote). At most MINUTES of a
video, spread over it, so that no council meeting outweighs the rest.

A voice detector (Silero, MIT) cuts pieces of 2 to 18 s at pauses, and MODEL writes them down. A piece is kept only if YouTube's
captions, which another recognizer wrote, roughly agree: at most LIMIT_WER of the words differ. In the trial of 230 pieces NVIDIA's
own model differed from the teacher in 12 % of the words where the captions agreed fully, in 24 % at 0.15 to 0.2 and in 35 % and more
beyond, and beyond 0.2 the texts read wrong. Pieces with digits, Czech letters or a sign the model does not know are left out as well.

Writes talk-train-<SHARD>.tar with the clips as FLAC, talk-train-<SHARD>.json (a NeMo manifest whose paths are inside the tar, with
"wer", the share of differing words, for a stricter choice) and pieces-<SHARD>.tsv, every piece with both texts. SECOND names a
further recognizer that writes the same pieces down, to choose LIMIT_WER with. Pushed by tool/kaggle.sh.
"""
import json
import os
import queue
import random
import re
import subprocess
import sys
import tarfile
import threading
import time
from pathlib import Path

STARTED = time.time()
RATE = 16000
OUT, WORK = Path("/kaggle/working"), Path("/tmp/work")
SHARD = os.environ["SHARD"]
MODEL = os.environ.get("MODEL", "kinit/parakeet-tdt-0.6b-v3-sk")
SECOND = os.environ.get("SECOND")
HOURS = float(os.environ.get("HOURS", 11))  # Kaggle stops a kernel after 12
MINUTES = float(os.environ.get("MINUTES", 15))
LIMIT_WER = float(os.environ.get("LIMIT_WER", 0.2))
LIMIT = int(os.environ.get("LIMIT", 0))  # videos, for a trial
DATA = "datasets/espnet/yodas3.1"


def say(*words):
    print(f"{(time.time() - STARTED) / 60:.1f} min", *words, flush=True)


def clean(text):
    """As in tool/nemo/slovak_data_kaggle.py."""
    text = re.sub("[’‘`´ʼ]", "'", text)
    text = re.sub('[“”„«»"()\\[\\]…]', "", text)
    text = re.sub("[–—]", "-", text)
    return re.sub(r"\s+", " ", text).strip()


def sentences(text):
    """The teacher often starts a sentence with a small letter. How a piece starts stays: it may be the middle of a sentence."""
    return re.sub(r"(?<=[.?!] )[^\W\d_]", lambda m: m[0].upper(), text)


def norm(text):
    return re.sub(r"[^\w\s]", " ", re.sub("[’‘`´ʼ']", "", text.lower())).split()


def caption_words(captions):
    """[(seconds, word)] of a video. Subtitles people wrote have no times for their words: they are spread over the line."""
    found = []
    for line in captions:
        words = line.get("words") or []
        if words:
            timed = [(line["start"] + w["t"], w["w"]) for w in words]
        else:
            words = line["text"].split()
            timed = [(line["start"] + line["duration"] * i / len(words), w) for i, w in enumerate(words)]
        for at, word in timed:
            if not re.search(r"^\s*[\[>]|\]\s*$", word):  # [Hudba], >>
                found += [(at / 1000, w) for w in norm(word)]
    return found


def videos():
    """{id: its caption words}, of the videos whose captions look like Slovak speech."""
    import pyarrow.parquet as pq
    from huggingface_hub import hf_hub_download
    found = {}
    file = hf_hub_download(DATA.split("/", 1)[1], f"data/sk/metadata/{int(SHARD):04}.parquet", repo_type="dataset",
                           revision=pinned(DATA), local_dir=WORK)
    for x in pq.read_table(file, columns=["id", "length", "transcript"]).to_pylist():
        words = caption_words(json.loads(x["transcript"])) if x["transcript"] else []
        slovak = sum(bool(re.search("[ľĺŕôäčšžťďňýáíéúó]", w)) for _, w in words) / max(1, len(words))
        if x["length"] > 20 and len(words) > 0.8 * x["length"] and slovak > 0.2:
            found[x["id"]] = words
    say(len(found), "videos with Slovak captions")
    return found


def pieces(audio, detector, rng):
    """[(start, end)] in samples: 2 to 18 s, cut where nobody speaks, at most MINUTES of them. Of a long recording, blocks of
    five minutes from everywhere in it."""
    import torch
    from silero_vad import get_speech_timestamps
    block, found = 300 * RATE, []
    blocks = range(0, len(audio), block)
    for at in sorted(rng.sample(blocks, min(len(blocks), max(1, int(2 * MINUTES / 5))))):
        part = audio[at: at + block]
        speech = get_speech_timestamps(torch.from_numpy(part.copy()), detector, sampling_rate=RATE, max_speech_duration_s=17,
                                       min_silence_duration_ms=250, speech_pad_ms=120)
        now, wanted, made = None, 0, []
        for s in speech:
            if now and s["start"] - now[1] < RATE and s["end"] - now[0] < 18 * RATE and now[1] - now[0] < wanted:
                now[1] = s["end"]
            elif s["start"] > 0 and s["end"] < len(part):  # not a word that the block cuts in two
                now, wanted = [s["start"], s["end"]], rng.uniform(2, 15) * RATE  # clips of every length
                made.append(now)
        found += [(at + a, at + b) for a, b in made if b < len(part)]
    found = [x for x in found if 2 * RATE <= x[1] - x[0] <= 18 * RATE]
    rng.shuffle(found)
    total, kept = 0, []
    for x in found:
        if total < MINUTES * 60 * RATE:
            total += x[1] - x[0]
            kept.append(x)
    return sorted(kept)


def produce(chosen, ready, stop):
    """Puts (video, audio, pieces) into [ready], two videos ahead of the recognizer."""
    import numpy as np
    from huggingface_hub import hf_hub_download
    from silero_vad import load_silero_vad
    try:
        file = hf_hub_download(DATA.split("/", 1)[1], f"data/sk/audio/{int(SHARD):04}.tar", repo_type="dataset",
                               revision=pinned(DATA), local_dir=WORK)
        say("downloaded", f"{Path(file).stat().st_size / 1e9:.1f} GB")
        detector = load_silero_vad()
        with tarfile.open(file) as tar:
            for m in tar:
                name = Path(m.name).stem
                if stop.is_set():
                    return
                if not m.isfile() or not m.name.endswith(".webm") or name not in chosen:
                    continue
                r = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", "-", "-ar", str(RATE), "-ac", "1", "-f", "s16le", "-"],
                                   input=tar.extractfile(m).read(), capture_output=True)
                audio = np.frombuffer(r.stdout, np.int16).astype(np.float32) / 32768
                if len(audio) > 20 * RATE:
                    ready.put((name, audio, pieces(audio, detector, random.Random(name))))
    except BaseException as e:  # the recognizer's thread must hear of it
        ready.put(e)
        raise
    ready.put(None)


def differing(text, words, start, end):
    """The share of the words of [text] that differ from the captions between [start] and [end] seconds. The captions' times are
    rough, so their words near the edges may be missing in [text]."""
    ours = norm(text)
    theirs = [(w, start + 0.4 <= at <= end - 0.6) for at, w in words if start - 1 <= at <= end + 0.5]
    if not ours or not theirs:
        return 1.0
    row = [0.0]
    for _, inside in theirs:
        row.append(row[-1] + inside)
    for i, x in enumerate(ours, 1):
        last, row = row, [float(i)]
        for j, (y, inside) in enumerate(theirs, 1):
            row.append(min(row[-1] + inside, last[j] + 1, last[j - 1] + (x != y)))
    return round(row[-1] / len(ours), 3)


def main():
    subprocess.run([sys.executable, "-m", "pip", "install", "-q", "nemo_toolkit[asr]==3.0.0", "soundfile", "silero-vad==6.2.1"], check=True)
    import soundfile as sf
    import torch
    from huggingface_hub import hf_hub_download
    from nemo.collections.asr.models import ASRModel
    WORK.mkdir(parents=True)
    models = {}
    for name in filter(None, (MODEL, SECOND)):
        file = hf_hub_download(name, f"{name.split('/')[1]}.nemo", revision=pinned(name))
        models[name] = ASRModel.restore_from(file, map_location="cpu").eval()
    chosen, ready, stop = videos(), queue.Queue(2), threading.Event()
    threading.Thread(target=produce, args=(chosen, ready, stop), daemon=True).start()
    label = f"talk-train-{SHARD}"
    rows, waiting, seen, heard, kept, told = [], [], 0, 0.0, 0.0, 0
    notes = open(OUT / f"pieces-{SHARD}.tsv", "w", encoding="utf-8")
    notes.write("\t".join(["clip", "video", "start", "seconds", "wer", "why not", "text", "captions", *(["second"] if SECOND else [])]) + "\n")
    tar = tarfile.open(OUT / f"{label}.tar", "w")

    def write_down():
        nonlocal heard, kept
        waiting.sort(key=lambda x: x[3])
        texts = {}
        for name, model in models.items():
            with torch.inference_mode():
                out = model.transcribe([str(x[0]) for x in waiting], batch_size=8, verbose=False)
            texts[name] = [x if isinstance(x, str) else x.text for x in out]
        for i, (path, video, start, seconds) in enumerate(waiting):
            text, words = clean(texts[MODEL][i]), chosen[video]
            wer = differing(text, words, start, start + seconds)
            why = ("sign" if "⁇" in text or "<unk>" in text else "digit" if re.search(r"\d", text) else "Czech" if re.search("[ěřů]", text.lower())
                   else "short" if len(norm(text)) < 2 else "differs" if wer > LIMIT_WER else "")
            heard += seconds
            if not why:
                kept += seconds
                tar.add(path, arcname=path.name)
                rows.append({"audio_filepath": path.name, "duration": round(seconds, 3), "text": sentences(text), "wer": wer})
            path.unlink()
            captions = " ".join(w for at, w in words if start - 0.3 <= at <= start + seconds)
            notes.write("\t".join([path.name, video, f"{start:.1f}", f"{seconds:.1f}", str(wer), why, text, captions,
                                   *([clean(texts[SECOND][i])] if SECOND else [])]) + "\n")
        waiting.clear()

    while (item := ready.get()) is not None:
        if isinstance(item, BaseException):
            raise item
        video, audio, cuts = item
        seen += 1
        for a, b in cuts:
            path = WORK / f"talk-{SHARD}-{video[:10]}-{a // 1600:06}.flac"
            sf.write(path, audio[a:b], RATE, subtype="PCM_16", format="FLAC")
            waiting.append((path, video, a / RATE, (b - a) / RATE))
        if len(waiting) >= 200:
            write_down()
        if time.time() - told > 900 or LIMIT:
            told = time.time()
            say(seen, "videos,", f"{heard / 3600:.1f} h written down, {kept / 3600:.1f} h kept")
        if seen == LIMIT or time.time() - STARTED > HOURS * 3600:
            stop.set()
            break
    if waiting:
        write_down()
    tar.close()
    notes.close()
    (OUT / f"{label}.json").write_text("".join(json.dumps(x, ensure_ascii=False) + "\n" for x in rows))
    print(label, len(rows), "clips", f"{kept / 3600:.1f} h of {heard / 3600:.1f} h; {seen} videos", flush=True)
    say("LABELS-DONE")


if __name__ == "__main__":
    main()
