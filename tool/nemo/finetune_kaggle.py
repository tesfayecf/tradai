"""Fine-tunes the recognizer of one language on a Kaggle GPU, for fewer word errors: NVIDIA's FastConformer, its Parakeet for
English, or the Conformer of the Barcelona Supercomputing Center for Catalan.

Trains on FLEURS (CC BY 4.0) and Common Voice 17 (CC0) with noise and other people talking behind, and scores the
original, the trained model and mixes of their weights on the dev sets, then on the test sets.
Another kind of recording, never trained on here, tells whether a gain holds: VoxPopuli's test set, or
where it has none Yehor/broadcast-speech-uk (Ukrainian television, whose texts are subtitles that cover only
part of a clip) and bond005/podlodka_speech (Russian podcasts; about 100 long clips). Those two state no
licence, so they are only listened to. Ukrainian also has KSE's recordings of its dialects (CC BY 4.0). NVIDIA trained
its Dutch, Italian, French, Spanish and German models on VoxPopuli's training set, so a loss there may be
forgetting. The size and the speed of the model do not change. The tokenizer has no digits, so clips
whose text has any are not trained on, and the scores are given with and without them.

LANGUAGE_CODE takes one language or two (it,fr), which then go into a folder each. Pushed by tool/kaggle.sh.
STAGE=data only gathers the speech, on a CPU, so that no GPU hour goes into it; the training then mounts that run:

    CPU=1 tool/kaggle.sh enca-data tool/nemo/finetune_kaggle.py STAGE=data LANGUAGE_CODE=en,ca REHEARSE=9000
    SOURCE_RUN=enca-data tool/kaggle.sh asr-enca-1 tool/nemo/finetune_kaggle.py LANGUAGE_CODE=en,ca HOURS=1.95 MOST_HOURS=2.3

Writes tuned-<weight>.nemo (the best mix on dev), trained.nemo (all of the training) and texts.json (what every
model wrote) to /kaggle/working.
"""
import csv
import io
import json
import os
import re
import subprocess
import sys
import tarfile
import time
import unicodedata
import urllib.request
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

LANGUAGE = os.environ.get("ONE_LANGUAGE") or os.environ.get("LANGUAGE_CODE", "nl")
HOURS = float(os.environ.get("HOURS", 3.5))
# The trained weights are saved first. When the whole run has taken this long, it stops scoring and ends: Kaggle keeps nothing of a run
# that it stops itself. What is missing is scored on a CPU then (EVALUATE=mixes).
MOST_HOURS = float(os.environ.get("MOST_HOURS", 11))
STARTED = float(os.environ.setdefault("STARTED", str(time.time())))
LIMIT = int(os.environ.get("LIMIT", 0))
STAGE = os.environ.get("STAGE", "")


def setting(name, default):
    """A number that may differ by language: CV_CLIPS=22000, or CV_CLIPS=en:22000,ca:14000."""
    text = os.environ.get(name, str(default))
    return int(dict(x.split(":") for x in text.split(","))[LANGUAGE] if ":" in text else text)


RATE_PEAK = float(os.environ.get("RATE", 5e-5))
# CV_LABELS=original: Common Voice also gets what the original model writes for the clean clip, where that is about what was said, so that the
# noise is all there is to learn. German and Spanish, which hardly err on it, lost there with the texts of the people who read them.
CV_LABELS = os.environ.get("CV_LABELS", "")
# How many clips of ten have people talking behind, and how far below the speaker, in dB.
PEOPLE = [float(x) for x in os.environ.get("PEOPLE", "0.4,2,20").split(",")]
# Only scores: "original" or "tuned" (a mounted tuned-*.nemo: SOURCE_RUN or DATASET in tool/kaggle.sh) on the test sets, or
# "mixes": the weights of the tuned model are worked out again, the mix is chosen on dev, and both are scored on test.
# SETS names the test sets it scores, so that several kernels can share the work.
EVALUATE = os.environ.get("EVALUATE", "")
SETS = os.environ.get("SETS", "other,unseen,dialects,parliament-dev,parliament,books-dev,books,meetings-dev,meetings,fleurs,cv").split(",")
if "ONE_LANGUAGE" not in os.environ:
    subprocess.run([sys.executable, "-m", "pip", "install", "-q", "nemo_toolkit[asr]==3.0.0", "soundfile"], check=True)
if "," in LANGUAGE:  # a kernel has two GPUs and costs the same: one language on each
    running = [subprocess.Popen([sys.executable, __file__], env={**os.environ, "ONE_LANGUAGE": code, "CUDA_VISIBLE_DEVICES": str(i),
                                                                       "PYTORCH_CUDA_ALLOC_CONF": "expandable_segments:True"})
               for i, code in enumerate(LANGUAGE.split(","))]
    sys.exit(max(abs(p.wait()) for p in running))

import numpy as np  # noqa: E402
import soundfile as sf  # noqa: E402

RATE = 16000
OUT = Path("/kaggle/working") / os.environ.get("ONE_LANGUAGE", "")
DATA = Path("/tmp/data") / os.environ.get("ONE_LANGUAGE", "")
OUT.mkdir(parents=True, exist_ok=True)
MODEL = {"en": "nvidia/parakeet-tdt_ctc-110m", "ca": "projecte-aina/stt_ca-es_conformer_transducer_large"}.get(
    LANGUAGE, f"nvidia/stt_{'ua' if LANGUAGE == 'uk' else LANGUAGE}_fastconformer_hybrid_large_pc")
FLEURS = {"nl": "nl_nl", "uk": "uk_ua", "it": "it_it", "ru": "ru_ru", "fr": "fr_fr", "es": "es_419", "de": "de_de", "en": "en_us", "ca": "ca_es"}[LANGUAGE]
COUNTS = {"fleurs": {"train": 4000, "dev": 400, "test": 1000}, "cv": {"train": setting("CV_CLIPS", 16000), "dev": 600, "test": 800}}
WEIGHTS = [0.0, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 1.0]
# Clips in a batch, and batches in a step. Catalan's Conformer keeps twice the frames of a FastConformer, so it needs twice the memory.
BATCH = {"ca": (8, 4)}.get(LANGUAGE, (16, 2))


def rows(url):
    with urllib.request.urlopen(url, timeout=120) as r:
        text = r.read().decode("utf-8")
    return [line.split("\t") for line in text.splitlines()]


def write(job):
    """A clip as 16 kHz WAV and its manifest line, or None."""
    path, text, target = job
    try:
        audio, rate = sf.read(path, dtype="float32", always_2d=True)
        audio = audio[:, 0]
        if rate != RATE:
            import torch
            import torchaudio
            torch.set_num_threads(1)
            audio = torchaudio.functional.resample(torch.from_numpy(audio.copy()), rate, RATE).numpy()
        if len(audio) < RATE // 2:
            return None
        sf.write(target, audio, RATE, subtype="PCM_16")
        Path(path).unlink()
    except Exception:  # a damaged file of a corpus
        return None
    return {"audio_filepath": str(target), "duration": len(audio) / RATE, "text": text}


def clean(text):
    """The writing of the model's own training text: plain quotes and dashes, no brackets. English has no hyphens or accents, and
    Catalan is all in lower case, without punctuation."""
    text = re.sub("[’‘`´ʼ]", "'", text)
    if LANGUAGE == "ca":
        text = re.sub("[‧•∙]", "·", text.lower())
        text = re.sub(r"(?<!\w)['·-]+|['·-]+(?!\w)|[^\w\s'·-]", " ", re.sub("[–—]", " ", text))
    if LANGUAGE == "en":
        text = "".join(c for c in unicodedata.normalize("NFKD", text) if not unicodedata.combining(c))
        text = re.sub("[;:]", ",", re.sub("[–—-]", " ", text))
    text = re.sub('[“”„«»"()\\[\\]…]', "", text)
    text = re.sub("[–—]", "-", text)
    return re.sub(r"\s+", " ", text).strip()


def kept(name, work, items):
    print(LANGUAGE, name, len(items), "of", len(work), "clips", round(sum(x["duration"] for x in items) / 3600, 2), "h", flush=True)
    if len(items) < 0.8 * len(work):  # write() skips a damaged clip; most of a corpus is not damaged
        raise RuntimeError(f"{name}: most clips could not be read")
    return items


def patient(collect):
    """[collect], which downloads a set, again if the connection breaks."""
    def again(*args):
        for wait in (20, 60, None):
            try:
                return collect(*args)
            except (OSError, EOFError, tarfile.TarError) as e:
                if wait is None:
                    raise
                print(LANGUAGE, args[0], "again after", repr(e)[:200], flush=True)
                time.sleep(wait)
    return again


@patient
def corpus(name, split, pool):
    count = LIMIT or COUNTS[name][split]
    if name == "fleurs":
        base = f"{hub('datasets/google/fleurs')}/data/{FLEURS}"
        texts = {r[1]: r[2] for r in rows(f"{base}/{split}.tsv") if len(r) > 2}
        url = f"{base}/audio/{split}.tar.gz"
    else:
        base = hub("datasets/fsicoli/common_voice_17_0")
        table = rows(f"{base}/transcript/{LANGUAGE}/{split}.tsv")
        path, sentence = table[0].index("path"), table[0].index("sentence")
        texts = {r[path]: r[sentence] for r in table[1:] if len(r) > sentence}
        url = f"{base}/audio/{LANGUAGE}/{split}/{LANGUAGE}_{split}_0.tar"
    raw, wav = DATA / f"raw-{name}-{split}", DATA / f"{name}-{split}"
    raw.mkdir(parents=True, exist_ok=True); wav.mkdir(parents=True, exist_ok=True)
    work = []
    with urllib.request.urlopen(url, timeout=120) as r, tarfile.open(fileobj=r, mode="r|*") as tar:
        for m in tar:
            file = Path(m.name).name
            if not m.isfile() or file not in texts:
                continue
            (raw / file).write_bytes(tar.extractfile(m).read())
            work.append((str(raw / file), clean(texts[file]), str(wav / (Path(file).stem + ".flac"))))
            if len(work) >= count:
                break
    return kept(f"{name} {split}", work, [x for x in pool.map(write, work, chunksize=32) if x and x["text"]])


PODCAST = "bond005/podlodka_speech:data"
DIALECTS = "KSE-RESEARCH-Group/ukr-dialects-audio-dataset:data"
CALLS = "distil-whisper/earnings22:chunked/test-000"
YOUTUBE = "BSC-LT/distilled-catalan-youtube-speech:corpus"
PARLAMENT = "projecte-aina/parlament_parla_v3:corpus"
AMI = "edinburghcstr/ami:ihm"
READ = "openslr/librispeech_asr:all"


def parlament(name, number=1):
    return f"{PARLAMENT}/speech/{name}_short/{name}_short_{number}.tar.gz|files/{name}_parlament_short.csv"


# REHEARSE=4000: that many clips, in all, of the kinds of speech the original model was trained on and this job is not, with what the
# original model writes for them. German trained without them lost 2.7 points on parliament speech.
REHEARSE = setting("REHEARSE", 0)
# Recordings of another kind: files (data set:path, for an archive also |its table), the column of the text, and how many clips to skip
# after each one used. The development sets (other, and names with -dev) help to choose the mix: one that hurts another kind of speech
# should not win on dev.
UNSEEN = {
    "uk": {"unseen": (["Yehor/broadcast-speech-uk:data/train-00040-of-00071.parquet"], "transcription", 0),
           "dialects": ([f"{DIALECTS}/test-0000{i}-of-00002.parquet" for i in range(2)], "text", 2)},
    "ru": {"unseen": ([f"{PODCAST}/{s}-00000-of-00001.parquet" for s in ("test", "validation", "train")], "transcription", 0)},
    # Unseen: companies' calls with investors, in many accents. NVIDIA trained Parakeet on the parliament and on read books, and on
    # telephone conversations nobody may use freely: the meetings of AMI, where the others are often heard, stand in for them.
    "en": {"unseen": ([f"{CALLS}{x}.parquet" for x in ("10-of-00038-060854d670222f19", "24-of-00038-57dd4daa0c527c77", "31-of-00038-184730ebddc9b6ad",
                                                       "34-of-00038-4dd1ba7370c3337f")], "transcription", 1),
           "other": ([f"{CALLS}{x}.parquet" for x in ("11-of-00038-5f74967252b3d47d", "21-of-00038-4c72d611d5734832")], "transcription", 1),
           "parliament": (["facebook/voxpopuli:en/test-00000-of-00001.parquet"], "normalized_text", 1),
           "parliament-dev": (["facebook/voxpopuli:en/validation-00000-of-00001.parquet"], "normalized_text", 2),
           "books": ([f"{READ}/test.other/0000.parquet"], "text", 3),
           "books-dev": ([f"{READ}/validation.other/0000.parquet"], "text", 5),
           "meetings": ([f"{AMI}/test-0000{i}-of-00004.parquet" for i in range(4)], "text", 3),
           "meetings-dev": ([f"{AMI}/validation-0000{i}-of-00005.parquet" for i in range(5)], "text", 5),
           "rehearsal-train-parliament": ([f"facebook/voxpopuli:en/train-000{i}-of-00030.parquet" for i in ("07", "21")], "normalized_text", 2),
           "rehearsal-train-books": ([f"{READ}/train.{x}.parquet" for x in ("clean.100/0005", "clean.360/0010", "other.500/0003", "other.500/0040")],
                                     "text", 1),
           "rehearsal-train-meetings": ([f"{AMI}/train-000{i}-of-00042.parquet" for i in ("02", "09", "16", "23", "30", "37")], "text", 1)},
    # Unseen: spontaneous speech of YouTube, which people wrote down for its test set.
    "ca": {"unseen": ([f"{YOUTUBE}/speech/test.tar.gz|files/metadata_test.tsv"], "normalized_text", 0),
           "other": ([f"{YOUTUBE}/speech/dev.tar.gz|files/metadata_dev.tsv"], "normalized_text", 1),
           "parliament": ([parlament("clean_test")], "text", 1), "parliament-dev": ([parlament("clean_dev")], "text", 1),
           "rehearsal-train-parliament": ([parlament("clean_train", 3), parlament("other_train", 9), parlament("clean_train", 25),
                                           parlament("other_train", 40)], "text", 1)},
}.get(LANGUAGE, {"unseen": ([f"facebook/voxpopuli:{LANGUAGE}/test-00000-of-00001.parquet"], "normalized_text", 0),
                 "other": ([f"facebook/voxpopuli:{LANGUAGE}/validation-00000-of-00001.parquet"], "normalized_text", 2)})
if LANGUAGE in ("de", "es"):
    UNSEEN["rehearsal-train-parliament"] = ([f"facebook/voxpopuli:{LANGUAGE}/train-{i:05}-of-{dict(de=16, es=10)[LANGUAGE]:05}.parquet"
                                             for i in (0, 1)], "normalized_text", 1)
    # Read books (Multilingual LibriSpeech, CC BY 4.0), which NVIDIA trained its German and Spanish models on and this job does not.
    BOOKS = f"facebook/multilingual_librispeech:{'german' if LANGUAGE == 'de' else 'spanish'}"
    UNSEEN["books"] = ([f"{BOOKS}/test-00000-of-00001.parquet"], "transcript", 2)
    UNSEEN["books-dev"] = ([f"{BOOKS}/dev-00000-of-00001.parquet"], "transcript", 4)
REHEARSALS = [n for n in UNSEEN if n.startswith("rehearsal")]


def development(name):
    return name == "other" or name.endswith("-dev")


SHORT = {"edinburghcstr/ami": 1.5, "distil-whisper/earnings22": 1.0}  # half of the meetings is "yeah" and "mm"


def recordings(file, field):
    """The audio files of one file of a data set, in memory, with their texts."""
    repo, _, inside = file.partition(":")
    if "|" in inside:  # an archive, and a table with the name of every clip
        inside, _, table = inside.partition("|")
        folder = inside.split("/")[0]
        with urllib.request.urlopen(f"{hub('datasets/' + repo)}/{folder}/{table}", timeout=300) as r:
            found = csv.DictReader(io.TextIOWrapper(r, "utf-8"), delimiter="\t" if table.endswith("tsv") else ",",
                                   quoting=csv.QUOTE_NONE if table.endswith("tsv") else csv.QUOTE_MINIMAL)
            texts = {x.get("identifier") or x.get("audio_id"): x[field] for x in found}
        with urllib.request.urlopen(f"{hub('datasets/' + repo)}/{inside}", timeout=300) as r, tarfile.open(fileobj=r, mode="r|*") as tar:
            for m in tar:
                if m.isfile() and (text := texts.get(Path(m.name).stem)):
                    yield tar.extractfile(m).read(), text
        return
    import pyarrow.parquet as pq
    path = str(DATA / "now.parquet")
    urllib.request.urlretrieve(f"{hub('datasets/' + repo)}/{inside}", path)
    for batch in pq.ParquetFile(path).iter_batches(16, columns=["audio", field]):
        for item in batch.to_pylist():
            data = item["audio"]["bytes"]
            if repo in SHORT and sf.info(io.BytesIO(data)).duration < SHORT[repo]:
                continue
            if item[field] and not re.search("[<\\[]", item[field]):  # <inaudible>
                yield data, item[field]


@patient
def unseen(name, pool):
    files, field, skip = UNSEEN[name]
    wav = DATA / f"{name}-test"; wav.mkdir(parents=True, exist_ok=True)
    work = []
    most = LIMIT or (400 if development(name) else REHEARSE // len(REHEARSALS) if name in REHEARSALS else 800)
    for i, file in enumerate(files):
        share = len(work) + -(-(most - len(work)) // (len(files) - i))  # the same from every file
        for row, (data, text) in enumerate(recordings(file, field)):
            if len(work) >= share:
                break
            if row % (skip + 1) == 0:
                raw = wav / f"{len(work)}.audio"  # soundfile refuses to read a header from a *.raw
                raw.write_bytes(data)
                work.append((str(raw), text, str(wav / f"{len(work)}.flac")))
    (DATA / "now.parquet").unlink(missing_ok=True)
    return kept(name, work, [x for x in pool.map(write, work, chunksize=32) if x])


def talk(clips, name, count, seed):
    """[count] pieces of 20 s in which three to six people of [clips] talk at once, as a manifest."""
    folder = DATA / name
    folder.mkdir(parents=True, exist_ok=True)
    rng, made = np.random.default_rng(seed), []
    for i in range(count):
        total = np.zeros(20 * RATE, np.float32)
        for _ in range(rng.integers(3, 7)):
            voice = np.concatenate([sf.read(clips[k]["audio_filepath"], dtype="float32")[0] for k in rng.integers(0, len(clips), 4)])
            total += np.resize(voice, len(total)) * (0.05 * rng.uniform(0.5, 1.2) / max(1e-4, float(np.sqrt((voice ** 2).mean()))))
        path = str(folder / f"{i}.wav")
        sf.write(path, total / max(1, abs(total).max()), RATE)
        made.append({"audio_filepath": path, "duration": 20.0, "text": "-"})
    return made


def among_people(items, others, name, below=10):
    """The clips with people talking [below] dB below the speaker, who go on 1 s before and 2.5 s after, as in tool/bench/conditions_kaggle.py."""
    folder = DATA / name
    folder.mkdir(parents=True, exist_ok=True)
    made = []
    for i, x in enumerate(items):
        audio = sf.read(x["audio_filepath"], dtype="float32")[0]
        whole = np.concatenate([np.zeros(RATE, np.float32), audio, np.zeros(5 * RATE // 2, np.float32)])
        back = np.resize(sf.read(others[i % len(others)]["audio_filepath"], dtype="float32")[0], len(whole))
        back = back * np.sqrt((audio ** 2).mean() / max(1e-9, float((back ** 2).mean()))) / 10 ** (below / 20)
        path = str(folder / f"{i}.flac")
        sf.write(path, np.clip(whole + back, -1, 1), RATE)
        made.append({**x, "audio_filepath": path, "duration": len(whole) / RATE})
    return made


def norm(text):
    return re.sub(r"[^\w\s]", " ", clean(text).lower().replace("'", "")).split()


def edits(a, b):
    d = list(range(len(b) + 1))
    for i, x in enumerate(a, 1):
        prev, d[0] = d[0], i
        for j, y in enumerate(b, 1):
            prev, d[j] = d[j], min(d[j] + 1, d[j - 1] + 1, prev + (x != y))
    return d[len(b)]


def gather():
    """The speech: all sets, the clips to rehearse, and the people behind."""
    with ProcessPoolExecutor(4) as pool:
        sets = {(n, "dev" if development(n) else "test"): unseen(n, pool) for n in UNSEEN
                if n in SETS and (not development(n) or not EVALUATE or EVALUATE == "mixes")}
        rehearsal = [x for n in REHEARSALS for x in unseen(n, pool)] if REHEARSE and not EVALUATE else []
        sets.update({(n, s): corpus(n, s, pool) for n in COUNTS if n in SETS
                     for s in (["dev", "test"] if EVALUATE == "mixes" else ["test"] if EVALUATE else COUNTS[n])})
    if ("fleurs", "dev") in sets:  # the first round made the recognizers write down the people behind; nobody had measured it
        for s in ("dev", "test"):
            others = talk(sets["cv", s] if ("cv", s) in sets else sets["fleurs", s], f"others-{s}", 10 if LIMIT else 60, 11)
            sets["people", s] = among_people(sets["fleurs", s][:300 if s == "dev" else 200], others, f"people-{s}")
        sets["people5", "test"] = among_people(sets["fleurs", "test"][:200], others, "people5-test", below=5)
    behind = talk(sets["cv", "train"], "behind", 20 if LIMIT else 800, 3) if ("cv", "train") in sets else []
    return sets, rehearsal, behind


def pack(sets, rehearsal, behind):
    lists = {"rehearsal": rehearsal, "behind": behind, **{"|".join(k): v for k, v in sets.items()}}
    (OUT / f"{LANGUAGE}-speech.json").write_text(json.dumps(lists, ensure_ascii=False))
    with tarfile.open(OUT / f"{LANGUAGE}-speech.tar", "w") as tar:
        for path in dict.fromkeys(x["audio_filepath"] for items in lists.values() for x in items):
            tar.add(path, arcname=str(Path(path).relative_to(DATA)))
    print(LANGUAGE, "DATA-DONE", round((OUT / f"{LANGUAGE}-speech.tar").stat().st_size / 1e9, 1), "GB", flush=True)


def unpack(file):
    with tarfile.open(file) as tar:
        tar.extractall(DATA, filter="data")
    lists = {k: v[:LIMIT or None] for k, v in json.loads(file.with_suffix(".json").read_text()).items()}
    for k, v in lists.items():
        print(LANGUAGE, k.replace("|", " "), len(v), "of", len(v), "clips", round(sum(x["duration"] for x in v) / 3600, 2), "h", flush=True)
    return {tuple(k.split("|")): v for k, v in lists.items() if "|" in k}, lists["rehearsal"], lists["behind"]


def rehearsed(model, clips, known, gpu):
    """The clips with what the original model writes for them, where that is about what was said."""
    import torch
    clips = sorted((x for x in clips if 1 <= x["duration"] <= 18 and norm(x["text"])), key=lambda x: x["duration"])
    with torch.inference_mode(), torch.autocast("cuda", dtype=torch.float16, enabled=gpu):
        wrote = model.transcribe([x["audio_filepath"] for x in clips], batch_size=32 if gpu else 8, verbose=False)
    wrote = [clean(getattr(f, "text", f)) for f in (wrote[0] if isinstance(wrote, tuple) else wrote)]  # Catalan's writes ’ here and ' there
    good = [{**x, "text": w} for x, w in zip(clips, wrote)
            if edits(norm(x["text"]), norm(w)) <= 0.15 * len(norm(x["text"])) and set(w) <= known and not re.search(r"\d", w)]
    kinds = {}
    for x in good:
        kinds.setdefault(Path(x["audio_filepath"]).parent.name, []).append(x["text"])
    print(LANGUAGE, "with the original's texts kept", len(good), "of", len(clips), {k: (len(v), v[len(v) // 2][:90]) for k, v in kinds.items()}, flush=True)
    return good


def tdt_loss(acts, labels, act_lens, label_lens, durations, sigma):
    """The loss of Parakeet's transducer, which writes a word piece and how many frames it lasts (arXiv 2304.06795): minus the log of the
    summed probability of every way to write the text. NeMo computes it only on a GPU, so this one lets a run be tried on a CPU, and takes
    over if NeMo's does not work there. acts is [clip, frame, pieces written, pieces + blank + durations]."""
    import torch
    from torch.nn.functional import pad
    never = -1e5
    pieces, spans = acts[..., :-len(durations)].float().log_softmax(-1) - sigma, acts[..., -len(durations):].float().log_softmax(-1)
    blank = pieces[..., -1]
    index = pad(labels, (0, 1))[:, None, :, None].expand(*pieces.shape[:3], 1)
    piece = pieces.gather(-1, index)[..., 0]  # the next piece of the text; none is left in the last column
    rows = []
    for t in range(acts.shape[1]):
        if t == 0:
            here = torch.full_like(blank[:, 0], never)
            here[:, 0] = 0
        else:
            before = [(rows[t - d], t - d, n) for n, d in enumerate(durations) if 0 < d <= t]
            here = torch.stack([a + blank[:, s] + spans[:, s, :, n] for a, s, n in before]
                               + [pad((a + piece[:, s] + spans[:, s, :, n])[:, :-1], (1, 0), value=never) for a, s, n in before]).logsumexp(0)
        # Pieces that last no frame follow each other within this one: a running sum along the text.
        step = pad((piece[:, t] + spans[:, t, :, durations.index(0)])[:, :-1], (1, 0)).double().cumsum(1)
        rows.append(torch.logcumsumexp(here.double() - step, 1) + step)
    lost = []
    for b, (frames, count) in enumerate(zip(act_lens.tolist(), label_lens.tolist())):
        lost.append(-torch.stack([rows[frames - d][b, count] + blank[b, frames - d, count] + spans[b, frames - d, count, n]
                                  for n, d in enumerate(durations) if 0 < d <= frames]).logsumexp(0))
    return torch.stack(lost).to(acts.dtype if acts.dtype == torch.float64 else torch.float32)


def prepare_loss(model, gpu):
    """Parakeet's loss: NeMo's on a GPU, if it gives what tdt_loss() gives."""
    import torch
    kwargs = model.cfg.loss.tdt_kwargs

    class Ours(torch.nn.Module):
        reduction = None

        def forward(self, acts, labels, act_lens, label_lens):
            return tdt_loss(acts, labels, act_lens, label_lens, list(kwargs.durations), kwargs.sigma)

    ours, theirs = Ours(), model.loss._loss
    if gpu:
        try:
            torch.manual_seed(1)
            acts = torch.randn(4, 90, 21, theirs.blank + 1 + len(kwargs.durations), device="cuda")
            given = torch.randint(0, 1000, (4, 20), device="cuda"), torch.tensor([90, 80, 70, 60], device="cuda"), torch.tensor([20, 15, 9, 1], device="cuda")
            omega, theirs.omega = theirs.omega, 0.0  # it takes the loss without durations for some batches, by chance
            found = []
            for loss in (theirs, ours):
                a = acts.clone().requires_grad_()
                value = loss(a, *given)
                value.sum().backward()
                found.append((value.detach(), a.grad))
            theirs.omega = omega
            print(LANGUAGE, "loss of NeMo", found[0][0].tolist(), "ours", found[1][0].tolist(), "largest difference of a gradient",
                  float((found[0][1] - found[1][1]).abs().max()), "of", float(found[1][1].abs().max()), flush=True)
            if torch.allclose(found[0][0], found[1][0], rtol=0.01):
                return
        except Exception as e:  # whatever it is, the run goes on with the other loss
            print(LANGUAGE, "NeMo's loss failed:", repr(e)[:300], flush=True)
    print(LANGUAGE, "trains with our own loss", flush=True)
    model.loss._loss = ours


def trains(model):
    """The networks learn; the rest stays as transcribe() leaves it. So no part of the spectrogram is hidden (SpecAugment), as in every
    run so far."""
    model.eval()
    for part in ("encoder", "decoder", "joint", "ctc_decoder"):
        if hasattr(model, part):
            getattr(model, part).train()


def fits(model, train, batch, hybrid):
    """Whether a batch of the longest clips, with the longest texts and the silence of the augmentation, fits in the GPU's memory."""
    import torch
    ids = [model.tokenizer.text_to_ids(x["text"]) for x in sorted(train, key=lambda x: -len(x["text"]))[:batch]]
    gpu = torch.cuda.is_available()
    device = "cuda" if gpu else "cpu"
    count = torch.tensor([len(x) for x in ids], device=device)
    words = torch.zeros(batch, int(count.max()), dtype=torch.long, device=device)
    for row, x in zip(words, ids):
        row[: len(x)] = torch.tensor(x)
    trains(model)
    if gpu:
        torch.cuda.reset_peak_memory_stats()
    try:
        with torch.autocast("cuda", dtype=torch.float16, enabled=gpu):
            audio = 0.05 * torch.randn(batch, int(21.5 * RATE), device=device)
            heard, frames = model.forward(input_signal=audio, input_signal_length=torch.full((batch,), audio.shape[1], device=device))
            written, _, _ = model.decoder(targets=words, target_length=count)
            loss = model.joint(encoder_outputs=heard, decoder_outputs=written, encoder_lengths=frames, transcripts=words,
                               transcript_lengths=count, compute_wer=False)[0]
            if hybrid:
                loss = loss + model.ctc_loss(log_probs=model.ctc_decoder(encoder_output=heard), targets=words, input_lengths=frames, target_lengths=count)
        loss.backward()
        # The optimizer will keep two more numbers for every weight.
        need = (torch.cuda.max_memory_allocated() if gpu else 0) + 8 * sum(p.numel() for p in model.parameters())
    except Exception as e:  # too little memory above all; whatever else it is, a smaller batch is the safer one
        print(LANGUAGE, "the longest", batch, "clips:", repr(e)[:200], flush=True)
        need = float("inf")
    model.zero_grad(set_to_none=True)
    torch.cuda.empty_cache()
    most = torch.cuda.get_device_properties(0).total_memory if gpu else 2**34
    print(LANGUAGE, f"the longest {batch} clips need {need / 2**30:.1f} of {most / 2**30:.1f} GB, {int(count.max())} pieces, "
          f"{int(frames.max()) if need < float('inf') else 0} frames", flush=True)
    return need < 0.93 * most


def main():
    import lightning.pytorch as pl
    import nemo.collections.asr as nemo_asr
    import torch
    from omegaconf import OmegaConf, open_dict

    gpu = torch.cuda.is_available()
    print(torch.cuda.get_device_name() if gpu else "no GPU", flush=True)
    mounted = sorted(Path("/kaggle/input").rglob(f"{LANGUAGE}-speech.tar"))
    sets, rehearsal, behind = unpack(mounted[0]) if mounted else gather()
    if STAGE == "data":
        pack(sets, rehearsal, behind)
        return

    if EVALUATE == "tuned":
        saved = sorted(Path("/kaggle/input").rglob("tuned-*.nemo"))[0]
        model = nemo_asr.models.ASRModel.restore_from(str(saved), map_location="cuda" if gpu else "cpu")
    else:
        from huggingface_hub import hf_hub_download
        original = hf_hub_download(MODEL, f"{MODEL.split('/')[1]}.nemo", revision=pinned(MODEL))
        model = nemo_asr.models.ASRModel.restore_from(original, map_location="cuda" if gpu else "cpu")
    hybrid = hasattr(model, "ctc_decoder")
    model.change_decoding_strategy(**({"decoder_type": "rnnt"} if hybrid else {"decoding_cfg": None}))
    texts, by_set = {}, {}
    # What the model can write. A letter it lacks would teach it to write "unknown", and numbers are said as words.
    known = set("abcdefghijklmnopqrstuvwxyzàèéíïòóúüçñ'·-") if LANGUAGE == "ca" else set("".join(model.tokenizer.vocab).replace("▁", " ").replace("##", ""))
    known |= {" "}

    def score(label, split, keep=True):
        """The mean word error rate over the kinds of recording, in %."""
        model.eval()
        rates = []
        for (name, s), items in sets.items():
            if s != split:
                continue
            if time.time() - STARTED > MOST_HOURS * 3600:
                raise TimeoutError
            with torch.inference_mode(), torch.autocast("cuda", dtype=torch.float16, enabled=gpu):
                found = model.transcribe([x["audio_filepath"] for x in items], batch_size=32, verbose=False)
            if isinstance(found, tuple):
                found = found[0]
            found = [getattr(f, "text", f) for f in found]
            pairs = [(norm(x["text"]), norm(f)) for x, f in zip(items, found)]
            wrong = np.array([edits(a, b) for a, b in pairs]); words = np.array([len(a) for a, _ in pairs])
            plain = np.array([not re.search(r"\d", x["text"]) for x in items])
            rates.append(100 * wrong[plain].sum() / max(1, words[plain].sum()))
            print(f"{LANGUAGE} {label:12} {split:5} {name:14} WER {100 * wrong.sum() / words.sum():6.2f}  without digits "
                  f"{rates[-1]:6.2f}  ({len(items)} clips)", flush=True)
            if keep:
                texts[f"{label}|{split}|{name}"] = [[Path(x["audio_filepath"]).name, x["text"], f]
                                                    for x, f in zip(items, found)]
        by_set[label] = rates
        return float(np.mean(rates))

    def save():
        (OUT / "texts.json").write_text(json.dumps(texts, ensure_ascii=False))

    if EVALUATE and EVALUATE != "mixes":
        score("original" if EVALUATE == "original" else f"w={saved.stem.removeprefix('tuned-')}", "test")
        save()
        print(LANGUAGE, "EVALUATION-DONE", flush=True)
        return
    original = {k: v.detach().cpu().clone() for k, v in model.state_dict().items()}
    if EVALUATE == "mixes":
        score("original", "dev")
        files = Path("/kaggle/input")
        saved = next(f for f in (f"{LANGUAGE}/trained.nemo", f"{LANGUAGE}/tuned-*.nemo", "tuned-*.nemo") for f in sorted(files.rglob(f)))
        print(LANGUAGE, "mixes of", saved, flush=True)
        w = 1.0 if saved.stem == "trained" else float(saved.stem.removeprefix("tuned-"))
        mixed = nemo_asr.models.ASRModel.restore_from(str(saved), map_location="cpu").state_dict()
        tuned = {k: (v - (1 - w) * original[k]) / w if v.is_floating_point() else v for k, v in mixed.items()}
    else:
        if CV_LABELS:
            sets["cv", "train"] = rehearsed(model, sets["cv", "train"], known, gpu)
        train = []
        for name, repeat in (("fleurs", 2), ("cv", 1)):
            good = [x for x in sets[name, "train"] if set(x["text"]) <= known and not re.search(r"\d", x["text"]) and 1 <= x["duration"] <= 18]
            print(LANGUAGE, name, "train kept", len(good), "of", len(sets[name, "train"]), "for example", good[0]["text"][:90], flush=True)
            train += good * repeat
        train += rehearsed(model, rehearsal, known, gpu) if rehearsal else []
        others = DATA / "behind.json"
        others.write_text("".join(json.dumps(x) + "\n" for x in behind))
        manifest = DATA / "train.json"
        manifest.write_text("".join(json.dumps(x, ensure_ascii=False) + "\n" for x in train))

        score("original", "dev")

        seconds = sum(x["duration"] for x in train)
        if "tdt_kwargs" in model.cfg.loss:
            prepare_loss(model, gpu)
        model._skip_nan_grad = False  # it would hide an overflow from the scaler of half precision, which then never lowers its factor
        model.joint.set_fused_batch_size(4)  # the joint network needs most of the memory, so it works on four clips at a time
        batch, accumulate = (4, 1) if LIMIT else BATCH
        while not fits(model, train, batch, hybrid) and batch > 4:
            batch, accumulate = batch // 2, accumulate * 2
        model.load_state_dict(original)  # the trial has moved the statistics of the batch normalization
        with open_dict(model.cfg):
            model.cfg.train_ds = OmegaConf.create({
                "manifest_filepath": str(manifest), "sample_rate": RATE, "batch_size": batch, "shuffle": True,
                "num_workers": 4, "pin_memory": True, "max_duration": 18, "min_duration": 1, "use_start_end_token": False,
                "drop_last": False, "use_semi_sorted_batching": True, "randomization_factor": 0.2,  # clips of about the same length: less padding, twice as fast
                "trim_silence": False,
                # In half of the clips the others also go on alone, before and after the speaker: then it must write nothing.
                "augmentor": {"silence": {"prob": 0.5, "min_start_silence_secs": 0, "max_start_silence_secs": 1,
                                          "min_end_silence_secs": 0, "max_end_silence_secs": 2.5},
                              "noise": {"prob": PEOPLE[0], "manifest_path": str(others), "min_snr_db": PEOPLE[1], "max_snr_db": PEOPLE[2]},
                              "white_noise": {"prob": 0.4, "min_level": -60, "max_level": -30},
                              "gain": {"prob": 0.5, "min_gain_dbfs": -15, "max_gain_dbfs": 5}}})
        steps = 6 if LIMIT else int(8 * len(train) / batch / accumulate)  # the clock ends it earlier
        hours = min(HOURS, MOST_HOURS - (time.time() - STARTED) / 3600 - 0.25)  # a quarter of an hour to save and score
        print(f"{LANGUAGE} {len(train)} clips, {seconds / 3600:.1f} h an epoch, batches of {batch}, at most {steps} steps, {hours:.2f} h", flush=True)

        class Clock(pl.Callback):
            """Lowers the learning rate with the time that is left, so the run always ends annealed."""

            def __init__(self):
                self.start = time.time()
                self.told = 0

            def on_train_batch_start(self, trainer, module, *_):
                step = trainer.global_step
                done = max((time.time() - self.start) / 3600 / hours, step / max(steps, 1))
                rate = RATE_PEAK * min(1, (step + 1) / 300) * max(0.02, 0.5 * (1 + np.cos(np.pi * min(1, done))))
                for group in trainer.optimizers[0].param_groups:
                    group["lr"] = rate
                if done >= 1:
                    trainer.should_stop = True

            def on_train_batch_end(self, trainer, module, outputs, *_):
                if trainer.global_step >= self.told + (20 if LIMIT else 200):
                    self.told = trainer.global_step
                    loss = outputs["loss"] if isinstance(outputs, dict) else outputs
                    print(f"{LANGUAGE} step {trainer.global_step} loss {float(loss):.3f} {(time.time() - self.start) / 60:.0f} min", flush=True)

        trainer = pl.Trainer(devices=1, accelerator="gpu" if gpu else "cpu", precision="16-mixed" if gpu else 32, max_steps=steps, max_epochs=-1,
                             accumulate_grad_batches=accumulate, gradient_clip_val=1.0, logger=False,
                             enable_checkpointing=False, enable_progress_bar=False, callbacks=[Clock()],
                             limit_val_batches=0, num_sanity_val_steps=0)
        # Without NVIDIA's own lists while it trains: Italian's are on a server of theirs, and end the run. transcribe()
        # reads these settings, so they come back afterwards.
        lists = {k: model.cfg[k] for k in ("validation_ds", "test_ds")}
        with open_dict(model.cfg):
            model.cfg.update({k: None for k in lists})
        model.set_trainer(trainer)
        model.setup_training_data(model.cfg.train_ds)
        with open_dict(model.cfg):
            model.cfg.optim = OmegaConf.create({"name": "adamw", "lr": RATE_PEAK, "betas": [0.9, 0.98], "weight_decay": 1e-3})
        model.setup_optimization(model.cfg.optim)
        for module in model.modules():
            if isinstance(module, torch.nn.modules.batchnorm._BatchNorm):
                module.momentum = 0.01  # small batches: keep close to the original's statistics
        trains(model)
        trainer.fit(model)
        with open_dict(model.cfg):
            model.cfg.update(lists)
        model.save_to(str(OUT / "trained.nemo"))  # before anything else can fail
        print(f"{LANGUAGE} trained in {trainer.global_step} steps; {(time.time() - STARTED) / 3600:.2f} h since the start", flush=True)
        if gpu:
            model.to("cuda")

        tuned = {k: v.detach().cpu().clone() for k, v in model.state_dict().items()}
    # One overflow in half precision leaves the statistics of the batch normalization invalid for ever (Russian, once);
    # training hardly moves them, so the original's do.
    for k, v in tuned.items():
        if v.is_floating_point() and not torch.isfinite(v).all():
            assert k.endswith(("running_mean", "running_var")), k
            print(LANGUAGE, k, "had invalid numbers; the original's are used", flush=True)
            tuned[k] = original[k].clone()

    def mix(w):
        model.load_state_dict({k: ((1 - w) * v + w * tuned[k]) if v.is_floating_point() else v
                               for k, v in original.items()})

    results = {}
    try:
        for w in WEIGHTS[1:]:
            mix(w)
            results[w] = score(f"w={w}", "dev")
            save()
        # Only a mix that loses on no kind of speech may be released (Italian's best mean lost on VoxPopuli); then the best mean.
        fair = [w for w in results if all(a <= b + 0.05 for a, b in zip(by_set[f"w={w}"], by_set["original"]))]
        print(LANGUAGE, "lose on no development set:", fair or "none, so the best mean is only for a look", flush=True)
        best = min(fair or results, key=results.get)
        print(LANGUAGE, "best on dev", best, results, flush=True)
        mix(best)
        model.save_to(str(OUT / f"tuned-{best}.nemo"))
        (OUT / "trained.nemo").unlink(missing_ok=True)
        score(f"w={best}", "test")
        mix(0.0)
        score("original", "test")
    except TimeoutError:
        print(LANGUAGE, "OUT OF TIME: score the rest with EVALUATE=mixes on a CPU", flush=True)
    save()
    print(LANGUAGE, "TRAINING-DONE", flush=True)


if __name__ == "__main__":
    main()
