"""Measures large recognizers that could write down unlabelled speech for a small one, next to the app's own recognizer,
on the same test clips. Before any GPU hour is spent on what a teacher wrote, it must be clearly better than the pupil.

    CPU=1 tool/kaggle.sh teach-sk tool/nemo/teacher_kaggle.py LANGUAGE_CODE=sk MODELS=kinit/parakeet-tdt-0.6b-v3-sk,app

MODELS: NeMo models of Hugging Face, and "app": the files of the app's pack, decoded with sherpa-onnx; for Slovak they are
downloaded, for the others they come from a mounted run or data set (<language>.encoder.int8.onnx or encoder.int8.onnx).
Test sets, COUNT clips of each: FLEURS (CC BY 4.0), Common Voice (CC0), VoxPopuli (CC0), TrePal's Slovak parliament (CC BY 4.0),
KSE's Ukrainian dialects (CC BY 4.0) and Yehor/broadcast-speech-uk (no licence stated: only listened to).
Writes texts.json: {set: {"ref": [...], model: [...]}}. Pushed by tool/kaggle.sh.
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
from pathlib import Path

LANGUAGE = os.environ["LANGUAGE_CODE"]
MODELS = os.environ["MODELS"].split(",")
COUNT = int(os.environ.get("COUNT", 250))
RATE = 16000
FLEURS = dict(sk="sk_sk", nl="nl_nl", uk="uk_ua", ca="ca_es", es="es_419", en="en_us", de="de_de", fr="fr_fr", it="it_it", ru="ru_ru")[LANGUAGE]
WORK = Path("/tmp/work")
started = time.time()


def say(*words):
    print(f"{(time.time() - started) / 60:.1f} min", *words, flush=True)


subprocess.run([sys.executable, "-m", "pip", "install", "-q", "nemo_toolkit[asr]==3.0.0", "soundfile", "sherpa-onnx==2.0.3"], check=True)
import numpy as np  # noqa: E402
import soundfile as sf  # noqa: E402


def decoded(data):
    """16 kHz, one channel, whatever the file is."""
    r = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", "-", "-ar", str(RATE), "-ac", "1", "-f", "f32le", "-"], input=data, capture_output=True)
    return np.frombuffer(r.stdout, np.float32)


def usable(audio, text):
    return RATE // 2 < len(audio) < 30 * RATE and abs(audio).max() > 0.003 and bool(re.search(r"\w", text or ""))


def from_tar(url, texts):
    """The first clips of a tar in which [texts] names enough of them; a seeded choice of three times COUNT."""
    found = []
    with urllib.request.urlopen(url, timeout=300) as r, tarfile.open(fileobj=r, mode="r|*") as tar:
        for m in tar:
            name = m.name.split("/")[-1]
            if m.isfile() and name in texts:
                audio = decoded(tar.extractfile(m).read())
                if usable(audio, texts[name]):
                    found.append((audio, texts[name]))
                if len(found) >= 3 * COUNT:
                    break
    return found


def from_parquet(path, field):
    import pyarrow.parquet as pq
    file = WORK / "set.parquet"
    repo, _, inside = path.partition(":")
    urllib.request.urlretrieve(f"{hub('datasets/' + repo)}/{inside}", file)
    found = []
    for batch in pq.ParquetFile(file).iter_batches(32, columns=["audio", field]):
        for x in batch.to_pylist():
            audio = decoded(x["audio"]["bytes"])
            if usable(audio, x[field]):
                found.append((audio, x[field]))
        if len(found) >= 3 * COUNT:
            break
    return found


def sets():
    base = f"{hub('datasets/google/fleurs')}/data/{FLEURS}"
    rows = [r.split("\t") for r in urllib.request.urlopen(f"{base}/test.tsv").read().decode().splitlines()]
    yield "fleurs", from_tar(f"{base}/audio/test.tar.gz", {r[1]: r[2] for r in rows if len(r) > 2})
    base = hub(f"datasets/fsicoli/common_voice_{'22_0' if LANGUAGE == 'sk' else '17_0'}")
    table = urllib.request.urlopen(f"{base}/transcript/{LANGUAGE}/test.tsv").read().decode()
    texts = {r["path"]: r["sentence"] for r in csv.DictReader(io.StringIO(table), delimiter="\t", quoting=csv.QUOTE_NONE)}
    yield "cv", from_tar(f"{base}/audio/{LANGUAGE}/test/{LANGUAGE}_test_0.tar", texts)
    if LANGUAGE == "sk":
        yield "parliament", from_parquet("streams-sro/trepal:data/test-00000-of-00001.parquet", "text")
    if LANGUAGE == "uk":
        yield "television", from_parquet("Yehor/broadcast-speech-uk:data/train-00040-of-00071.parquet", "transcription")
        yield "dialects", from_parquet("KSE-RESEARCH-Group/ukr-dialects-audio-dataset:data/test-00000-of-00002.parquet", "text")
    else:
        yield "voxpopuli", from_parquet(f"facebook/voxpopuli:{LANGUAGE}/test-00000-of-00001.parquet", "normalized_text")


def nemo(name, folders):
    import torch
    from nemo.collections.asr.models import ASRModel
    from huggingface_hub import hf_hub_download
    file = hf_hub_download(name, f"{name.split('/')[1]}.nemo", revision=pinned(name))
    model = ASRModel.restore_from(file, map_location="cuda" if torch.cuda.is_available() else "cpu").eval()
    if torch.cuda.is_available():
        model = model.cuda()
    for label, files in folders.items():
        with torch.inference_mode():
            out = model.transcribe([str(f) for f in files], batch_size=32 if torch.cuda.is_available() else 4, verbose=False)
        yield label, [x if isinstance(x, str) else x.text for x in out]


def app(folders):
    import sherpa_onnx
    if LANGUAGE == "sk":  # as the app: a streaming zipformer with beam search and 1.5 s of silence at the end
        base = f"{hub('neurlang/zipformer2-66m-streaming-sk')}/sherpa-onnx"
        files = {}
        for f in ("tokens.txt", "encoder.int8.onnx", "decoder.int8.onnx", "joiner.int8.onnx"):
            files[f.split(".")[0]] = str(urllib.request.urlretrieve(f"{base}/{f}", WORK / f)[0])
        model = sherpa_onnx.OnlineRecognizer.from_transducer(**files, model_type="zipformer2", num_threads=4, decoding_method="modified_beam_search",
                                                             max_active_paths=8)
        for label, paths in folders.items():
            texts = []
            for path in paths:
                stream = model.create_stream()
                stream.accept_waveform(RATE, np.concatenate([sf.read(path, dtype="float32")[0], np.zeros(3 * RATE // 2, np.float32)]))
                stream.input_finished()
                while model.is_ready(stream):
                    model.decode_stream(stream)
                texts.append(model.get_result(stream))
            yield label, texts
        return
    find = lambda f: str([*Path("/kaggle/input").rglob(f"{LANGUAGE}.{f}"), *Path("/kaggle/input").rglob(f)][0])
    model = sherpa_onnx.OfflineRecognizer.from_transducer(
        encoder=find("encoder.int8.onnx"), decoder=find("decoder.int8.onnx"), joiner=find("joiner.int8.onnx"), tokens=find("tokens.txt"),
        model_type="nemo_transducer", num_threads=4)
    edge = np.zeros(RATE // 5, np.float32)  # decision 0039
    for label, paths in folders.items():
        texts = []
        for path in paths:
            stream = model.create_stream()
            stream.accept_waveform(RATE, np.concatenate([edge, sf.read(path, dtype="float32")[0], edge]))
            model.decode_stream(stream)
            texts.append(stream.result.text)
        yield label, texts


def norm(text):
    text = re.sub("[’‘`´ʼ']", "", text.lower())
    return re.sub(r"[^\w\s]", " ", text).split()


def edits(a, b):
    d = list(range(len(b) + 1))
    for i, x in enumerate(a, 1):
        prev, d[0] = d[0], i
        for j, y in enumerate(b, 1):
            prev, d[j] = d[j], min(d[j] + 1, d[j - 1] + 1, prev + (x != y))
    return d[len(b)]


def main():
    WORK.mkdir()
    texts, folders = {}, {}
    for label, clips in sets():
        random.Random(7).shuffle(clips)
        clips = clips[:COUNT]
        folder = WORK / label
        folder.mkdir()
        folders[label] = [folder / f"{i:04}.wav" for i in range(len(clips))]
        for path, (audio, _) in zip(folders[label], clips):
            sf.write(path, audio, RATE, subtype="PCM_16")
        texts[label] = {"ref": [t for _, t in clips]}
        say(label, len(clips), "clips", f"{sum(len(a) for a, _ in clips) / RATE / 60:.0f} min")
    for name in MODELS:
        for label, out in app(folders) if name == "app" else nemo(name, folders):
            texts[label][name] = out
            pairs = [(norm(r), norm(h)) for r, h in zip(texts[label]["ref"], out)]
            line = []
            for title, some in (("all", pairs), ("no digits in either", [(r, h) for r, h in pairs if not re.search(r"\d", " ".join(r + h))])):
                line.append(f"{title}: {100 * sum(edits(r, h) for r, h in some) / max(1, sum(len(r) for r, _ in some)):.2f} % of {len(some)} clips")
            say("WER", LANGUAGE, label, name, "|", " | ".join(line))
            Path("/kaggle/working/texts.json").write_text(json.dumps(texts, ensure_ascii=False))
    say("TEACHER-DONE")


main()
