"""Word errors of the app's listening pipeline when the person speaks in a real place, on a Kaggle CPU: the same FLEURS
sentences as they are, with four people talking behind the speaker, with the noise of a real place, and spoken quietly;
and short answers.

    CPU=1 SOURCE_RUN=bench-noise tool/kaggle.sh real-sk tool/bench/conditions_kaggle.py LANGUAGE_CODE=sk COMMIT=<sha>

STAGE=noise, which runs first and once, keeps one channel of six places of DEMAND (CC BY 4.0) for the others to mount.
COMMIT is a pushed commit of this repository: its final_latency.dart runs, with the recognizer its catalog downloads. PACKS=base,tuned
also runs with the files of a mounted run or data set (encoder.int8.onnx, ... or <language>.encoder.int8.onnx, ...).

Conditions, 200 clips each, the same clips in all but the last, every one at a speaking level (its loudest 100 ms have an
RMS of 0.1) with 1 s before and 2.5 s after the speech in which the background goes on:
  clean      FLEURS test, with the clip's own room tone before and after
  babble10   and four people talking in the same language, 10 dB below the speech; babble5: 5 dB below
  noise10    and a cafeteria, a street, a square, a station, a bus or a metro, 10 dB below; noise5: 5 dB below
  quiet      a tenth of the level, with the noise of a microphone
  short      Common Voice test clips with less than 2 s of speech
CONDITIONS may also name recordings of another kind, twice COUNT clips each, as they were recorded: voxpopuli (European Parliament, CC0), books
(Multilingual LibriSpeech, CC BY 4.0, German and Spanish), dialects (KSE's Ukrainian ones, CC BY 4.0), television (Yehor/broadcast-speech-uk, no
licence stated: only listened to), calls (Earnings-22, companies' calls in English, CC BY-SA 4.0), meetings (AMI, CC BY 4.0, English, where the others
are often heard) and youtube (spontaneous Catalan of CC BY videos).
Writes <condition>.<pack>.tsv, what final_latency.dart writes, and ref.<condition>/test.tsv, for tool/bench/score_tsv.py.
"""
import csv
import io
import os
import random
import re
import shutil
import subprocess
import sys
import tarfile
import time
import urllib.request
import zipfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np
import soundfile as sf

RATE = 16000
OUT = Path("/kaggle/working")
WORK = Path("/tmp/work")
PLACES = ["PCAFETER", "STRAFFIC", "SPSQUARE", "PSTATION", "TBUS", "TMETRO"]
LANGUAGE = os.environ.get("LANGUAGE_CODE", "")
COUNT = int(os.environ.get("COUNT", 200))
FLEURS = dict(en="en_us", es="es_419", ca="ca_es", sk="sk_sk", fr="fr_fr", de="de_de", it="it_it", nl="nl_nl", ru="ru_ru", uk="uk_ua")
PACK = dict(en="asr-en-2", es="asr-es-3", fr="asr-fr-2", de="asr-de-3", it="asr-it-3", nl="asr-nl-3", ru="asr-tiny-ru-uk", sk="asr-tiny-sk",
            uk="asr-tiny-ru-uk")
CONDITIONS = os.environ.get("CONDITIONS", "clean,babble10,babble5,noise10,noise5,quiet,short").split(",")
# Recordings of another kind: repository, file (an archive has a table), the column of the text, and one clip of how many is used.
OTHERS = {
    "voxpopuli": ("datasets/facebook/voxpopuli", f"{LANGUAGE}/test-00000-of-00001.parquet", "normalized_text"),
    "books": ("datasets/facebook/multilingual_librispeech", f"{dict(de='german', es='spanish').get(LANGUAGE)}/test-00000-of-00001.parquet", "transcript"),
    "dialects": ("datasets/KSE-RESEARCH-Group/ukr-dialects-audio-dataset", "data/test-00000-of-00002.parquet", "text"),
    "television": ("datasets/Yehor/broadcast-speech-uk", "data/train-00040-of-00071.parquet", "transcription"),
    "calls": ("datasets/distil-whisper/earnings22", "chunked/test-00034-of-00038-4dd1ba7370c3337f.parquet", "transcription", 2),
    "meetings": ("datasets/edinburghcstr/ami", "ihm/test-00001-of-00004.parquet", "text", 3),
    "youtube": ("datasets/BSC-LT/distilled-catalan-youtube-speech", "corpus/speech/test.tar.gz|corpus/files/metadata_test.tsv", "normalized_text"),
}
started = time.time()


def say(*words):
    print(f"{(time.time() - started) / 60:.1f} min", *words, flush=True)


def noise():
    for place in PLACES:
        url = f"https://zenodo.org/records/1227121/files/{place}_16k.zip?download=1"
        with urllib.request.urlopen(url, timeout=300) as r:
            archive = zipfile.ZipFile(io.BytesIO(checked(url, r.read())))
        name = next(n for n in archive.namelist() if n.endswith("ch01.wav"))
        audio, rate = sf.read(io.BytesIO(archive.read(name)), dtype="float32")
        assert rate == RATE and audio.ndim == 1, (name, rate, audio.shape)
        sf.write(OUT / f"{place}.wav", audio, RATE, subtype="PCM_16")
        say(place, f"{len(audio) / RATE:.0f} s, RMS {np.sqrt((audio ** 2).mean()):.4f}")
    say("NOISE-DONE")


def fetched(url, name):
    """The whole file, on the disk. A stream that is read slowly, clip by clip, was cut off by the server after some minutes, twice."""
    path = WORK / name
    for attempt in (1, 2, 3):
        try:
            urllib.request.urlretrieve(url, path)
            return path
        except OSError as e:  # ContentTooShortError too
            say(name, "attempt", attempt, "failed:", e)
    raise SystemExit(f"{name} could not be downloaded")


def frames(audio, size=RATE // 10):
    whole = audio[: len(audio) // size * size].reshape(-1, size)
    return np.sqrt((whole ** 2).mean(1))


def levelled(audio, peak=0.1):
    return audio * (peak / max(frames(audio).max(), 1e-6))


def speech_level(audio):
    """The RMS of the frames in which somebody speaks: those up to 25 dB below the loudest."""
    f = frames(audio)
    return np.sqrt((f[f > f.max() * 10 ** (-25 / 20)] ** 2).mean())


def speech_seconds(audio):
    f = frames(audio, RATE // 50)
    loud = np.flatnonzero(f > f.max() * 10 ** (-30 / 20))
    return (loud[-1] - loud[0] + 1) / 50


def padded(audio):
    """With 1 s before and 2.5 s after it of its own quietest half second."""
    half = RATE // 2
    tone = min((audio[i: i + half] for i in range(0, max(1, len(audio) - half), RATE // 10)), key=lambda x: (x ** 2).mean())
    loop = np.concatenate([tone, tone[::-1]])  # back and forth: no click where it repeats
    fill = lambda n: np.tile(loop, n // len(loop) + 1)[:n]
    return np.concatenate([fill(RATE), audio, fill(5 * RATE // 2)])


def piece(audio, n, rng):
    at = rng.randrange(max(1, len(audio) - n))
    return np.resize(audio[at: at + n], n)


def common_voice():
    release = "22_0" if LANGUAGE == "sk" else "17_0"  # 17 has no Slovak
    base = hub(f"datasets/fsicoli/common_voice_{release}")
    table = urllib.request.urlopen(f"{base}/transcript/{LANGUAGE}/test.tsv").read().decode()
    texts = {r["path"]: r["sentence"] for r in csv.DictReader(io.StringIO(table), delimiter="\t", quoting=csv.QUOTE_NONE)}
    found = []
    with tarfile.open(fetched(f"{base}/audio/{LANGUAGE}/test/{LANGUAGE}_test_0.tar", "short.tar")) as tar:
        for member in tar:
            name = member.name.split("/")[-1]
            if name not in texts or member.size > 40_000:  # an mp3 of 48 kbit/s or so: up to about 6 s
                continue
            data = tar.extractfile(member).read()
            wav = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", "-", "-ar", str(RATE), "-ac", "1", "-f", "f32le", "-"],
                                 input=data, capture_output=True).stdout
            audio = np.frombuffer(wav, np.float32)
            if len(audio) > RATE // 2 and frames(audio).max() > 1e-3 and speech_seconds(audio) < 2 and re.search(r"\w", texts[name]):
                found.append((audio, texts[name]))
            if len(found) >= 5 * COUNT:
                break
    return found


def fleurs():
    base = f"{hub('datasets/google/fleurs')}/data/{FLEURS[LANGUAGE]}"
    with tarfile.open(fetched(f"{base}/audio/test.tar.gz", "speech.tar.gz")) as tar:
        clips = {m.name.split("/")[-1]: sf.read(io.BytesIO(tar.extractfile(m).read()), dtype="float32")[0]
                 for m in tar if m.name.endswith(".wav")}
    rows = urllib.request.urlopen(f"{base}/test.tsv").read().decode().splitlines()
    texts = {r.split("\t")[1]: r.split("\t")[2] for r in rows}
    return [(n, clips[n], texts[n]) for n in sorted(clips) if n in texts and frames(clips[n]).max() > 1e-3]


def recordings(repo, path, field):
    if "|" in path:
        archive, _, table = path.partition("|")
        rows = urllib.request.urlopen(f"{hub(repo)}/{table}").read().decode()
        texts = {r["audio_id"]: r[field] for r in csv.DictReader(io.StringIO(rows), delimiter="\t", quoting=csv.QUOTE_NONE)}
        with urllib.request.urlopen(f"{hub(repo)}/{archive}") as r, tarfile.open(fileobj=r, mode="r|gz") as tar:
            for m in tar:
                if m.isfile() and Path(m.name).stem in texts:
                    yield tar.extractfile(m).read(), texts[Path(m.name).stem]
        return
    import pyarrow.parquet as pq
    file = WORK / Path(path).name
    urllib.request.urlretrieve(f"{hub(repo)}/{path}", file)
    for batch in pq.ParquetFile(file).iter_batches(16, columns=["audio", field]):
        for x in batch.to_pylist():
            yield x["audio"]["bytes"], x[field]


def others(name):
    repo, path, field, *step = OTHERS[name]
    found, seen = [], 0
    for data, text in recordings(repo, path, field):
        if not text or "<" in text:  # <inaudible>
            continue
        wav = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", "-", "-ar", str(RATE), "-ac", "1", "-f", "f32le", "-"],
                             input=data, capture_output=True).stdout
        audio = np.frombuffer(wav, np.float32)
        if len(audio) < RATE * (1.5 if name == "meetings" else 0.5) or frames(audio).max() < 1e-3:
            continue
        seen += 1
        if seen % (step[0] if step else 1) == 0:
            found.append((audio, text))
        if len(found) >= 2 * COUNT:
            break
    return found


def write(condition, clips):
    folder = WORK / condition
    folder.mkdir()
    ref = OUT / f"ref.{condition}"
    ref.mkdir()
    with open(ref / "test.tsv", "w") as table:
        for i, (audio, text) in enumerate(clips):
            sf.write(folder / f"{i:04}.wav", np.clip(audio, -1, 1), RATE, subtype="PCM_16")
            table.write(f"0\t{i:04}.wav\t{' '.join(text.split())}\n")
    say(condition, len(clips), "clips", f"{sum(len(a) for a, _ in clips) / RATE / 60:.0f} min")


def prepare():
    rng = random.Random(7)
    clips = fleurs()
    rng.shuffle(clips)
    spoken, voices = clips[:COUNT], [levelled(a) for _, a, _ in clips[COUNT:]]
    voices = [a * (0.05 / speech_level(a)) for a in voices]
    places = [sf.read(next(Path("/kaggle/input").rglob(f"{p}.wav")), dtype="float32")[0] for p in PLACES]
    white = np.random.default_rng(7)
    made = {c: [] for c in CONDITIONS if c != "short" and c not in OTHERS}
    for i, (_, audio, text) in enumerate(spoken):
        audio = levelled(audio)
        whole, level = padded(audio), speech_level(audio)
        talk = sum(piece(np.concatenate(rng.sample(voices, 4)), len(whole), rng) for _ in range(4))
        place = piece(places[i % len(places)], len(whole), rng)
        for c in made:
            if c.startswith(("babble", "noise")):
                back = talk if c.startswith("babble") else place
                back = back * (level / np.sqrt((back ** 2).mean()) / 10 ** (int(re.sub(r"\D", "", c)) / 20))
                made[c].append((whole + back, text))
            elif c == "quiet":
                made[c].append((whole * 0.1 + white.normal(0, 0.0003, len(whole)).astype(np.float32), text))
            else:
                made[c].append((whole, text))
    for c, x in made.items():
        write(c, x)
    for c in CONDITIONS:
        if c in OTHERS:
            write(c, others(c))
    if "short" in CONDITIONS:
        found = common_voice()
        rng.shuffle(found)
        say("short clips found:", len(found))
        write("short", [(padded(levelled(a)), t) for a, t in found[:COUNT]])


def sh(command, **options):
    subprocess.run(["bash", "-ec", command], check=True, **options)


def main():
    WORK.mkdir()
    app, packs, pack = WORK / "app", WORK / "packs", PACK.get(LANGUAGE, f"asr-{LANGUAGE}")
    with ThreadPoolExecutor(3) as pool:
        jobs = [
            pool.submit(prepare),
            pool.submit(sh, f"git clone -q --depth 1 --branch 3.50.2 https://github.com/flutter/flutter.git {WORK}/flutter"),
            pool.submit(sh, f"git init -q {app} && cd {app} && git fetch -q --depth 1 https://github.com/tesfayecf/tradai.git "
                            f"{os.environ['COMMIT']} && git checkout -q FETCH_HEAD"),
        ]
        for job in jobs:
            job.result()
    env = {**os.environ, "PATH": f"{WORK}/flutter/bin:{os.environ['PATH']}", "PUB_CACHE": f"{WORK}/pub"}
    sh("flutter config --no-analytics > /dev/null; flutter pub get | tail -1", env=env, cwd=app)
    sh(f"dart run tool/fetch_packs.dart {packs} vad-silero-v5 {pack} | tail -1", env=env, cwd=app)
    which = os.environ.get("PACKS", "base").split(",")
    if "tuned" in which:
        shutil.copytree(packs, WORK / "packs-tuned")
        for f in ("encoder.int8.onnx", "decoder.int8.onnx", "joiner.int8.onnx", "tokens.txt"):
            mounted = [x for name in (f"{LANGUAGE}.{f}", f"{LANGUAGE}/{f}", f) for x in Path("/kaggle/input").rglob(name)]
            shutil.copy(mounted[0], WORK / "packs-tuned" / pack / f)
    lib = str(next((WORK / "pub").glob("hosted/pub.dev/sherpa_onnx_linux-*/linux/x64")))
    if "tiny" in pack:
        sh("tool/tinyasr/build.sh --linux", cwd=app)
        env["TRADAI_TINYASR_LIB"] = f"{app}/.sdk/tinyasr/libtinyasr.so"
    sh(f"dart compile exe tool/bench/final_latency.dart -o {WORK}/bench > /dev/null", env=env, cwd=app)
    say("ready")

    def run(job):
        condition, name = job
        r = subprocess.run(
            [f"{WORK}/bench", str(packs if name == "base" else WORK / "packs-tuned"), LANGUAGE, str(WORK / condition), "100000", "-",
             "0.2", str(OUT / f"{condition}.{name}.tsv"), "1", "-"], cwd=app, text=True, capture_output=True,
            env={**env, "TRADAI_SHERPA_LIB": lib, "LD_LIBRARY_PATH": lib, "TRADAI_DECODE_COST": "0.03",
                 "TRADAI_EDGE_SILENCE": "0.2", "OMP_NUM_THREADS": "1"})
        say(condition, name, r.stdout.strip() or r.stderr[-1500:])
        return r.returncode

    with ThreadPoolExecutor(2) as pool:
        codes = list(pool.map(run, [(c, n) for c in CONDITIONS for n in which]))
    say("CONDITIONS-DONE" if not any(codes) else "CONDITIONS-FAILED")
    sys.exit(any(codes))


if __name__ == "__main__":
    noise() if os.environ.get("STAGE") == "noise" else main()
