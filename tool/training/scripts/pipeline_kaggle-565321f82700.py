"""Runs the app's listening pipeline (tool/bench/final_latency.dart of the pushed branch) on whole FLEURS test sets on a Kaggle CPU.
VARIANTS: pack:silence, for example base:0,base:0.2,tuned:0. Every comparison is made inside one kernel. Written by the orchestrator."""
import json, os, shutil, subprocess, sys, tarfile, time, urllib.request
from pathlib import Path
L = os.environ["LANGUAGE_CODE"]; COUNT = os.environ.get("COUNT", "100000"); ROOM = os.environ.get("ROOM", "0.1:0")
VARIANTS = os.environ["VARIANTS"].split(","); OUT = Path("/kaggle/working"); W = Path("/tmp/w"); W.mkdir()
FLEURS = dict(nl="nl_nl", uk="uk_ua", ru="ru_ru", es="es_419", fr="fr_fr", en="en_us", de="de_de", it="it_it", ca="ca_es")[L]
PACK = dict(en="asr-en-2", es="asr-es-2", fr="asr-fr-2", de="asr-de-2", it="asr-it-2", nl="asr-nl-2", uk="asr-uk-2").get(L, f"asr-{L}")
started = time.time(); say = lambda *a: print(f"{(time.time() - started) / 60:.1f} min", *a, flush=True)
def sh(cmd, **k): return subprocess.run(["bash", "-ec", cmd], check=True, **k)
def voxpopuli():
    """400 clips of another kind of recording, with a test.tsv in FLEURS' layout: VoxPopuli, or Ukrainian dialects or television."""
    import io, pyarrow.parquet as pq, soundfile as sf
    url, field = {"voxpopuli": (f"facebook/voxpopuli/resolve/main/{L}/test-00000-of-00001.parquet", "normalized_text"),
                  "dialects": ("KSE-RESEARCH-Group/ukr-dialects-audio-dataset/resolve/main/data/test-00000-of-00002.parquet", "text"),
                  "television": ("Yehor/broadcast-speech-uk/resolve/main/data/train-00040-of-00071.parquet", "transcription")}[os.environ["SET"]]
    urllib.request.urlretrieve(f"https://huggingface.co/datasets/{url}", W / "v.parquet")
    d = W / "fleurs/test"; d.mkdir(parents=True); rows = []
    for b in pq.ParquetFile(W / "v.parquet").iter_batches(16, columns=["audio", field]):
        for x in b.to_pylist():
            a, rate = sf.read(io.BytesIO(x["audio"]["bytes"]), dtype="float32")  # float files: int16 would round them to silence
            if a.ndim > 1: a = a[:, 0]
            if rate != 16000 and len(rows) < int(os.environ.get("CLIPS", 400)):
                import torch, torchaudio
                a = torchaudio.functional.resample(torch.from_numpy(a.copy()), rate, 16000).numpy(); rate = 16000
            if len(rows) < int(os.environ.get("CLIPS", 400)) and x[field] and len(a) > rate // 2:
                n = f"{len(rows):04}.wav"; sf.write(d / n, a, rate, subtype="PCM_16"); rows.append(f"0\t{n}\t{' '.join(x[field].split())}\n")
    (OUT / "test.tsv").write_text("".join(rows))
    a, _ = sf.read(d / "0000.wav", dtype="float32"); assert abs(a).max() > 0.01, "silent clips"
def fleurs():
    if os.environ.get("SET"): return voxpopuli()
    u = f"https://huggingface.co/datasets/google/fleurs/resolve/main/data/{FLEURS}"
    with urllib.request.urlopen(f"{u}/audio/test.tar.gz") as r, tarfile.open(fileobj=r, mode="r|gz") as t: t.extractall(W / "fleurs", filter="data")
    urllib.request.urlretrieve(f"{u}/test.tsv", OUT / "test.tsv")
from concurrent.futures import ThreadPoolExecutor
with ThreadPoolExecutor(3) as p:
    jobs = [p.submit(fleurs), p.submit(sh, f"git clone -q --depth 1 --branch 3.50.2 https://github.com/flutter/flutter.git {W}/flutter"),
            p.submit(sh, f"git init -q {W}/app && cd {W}/app && git fetch -q --depth 1 https://github.com/tesfayecf/tradai.git {os.environ['COMMIT']} && git checkout -q FETCH_HEAD")]
    [j.result() for j in jobs]
say("downloaded")
env = {**os.environ, "PATH": f"{W}/flutter/bin:{os.environ['PATH']}", "PUB_CACHE": f"{W}/pub"}
app = W / "app"
sh("git log --oneline -1; flutter config --no-analytics >/dev/null; flutter pub get | tail -1", env=env, cwd=app)
sh(f"dart run tool/fetch_packs.dart {W}/packs vad-silero-v5 {PACK} | tail -3", env=env, cwd=app)
shutil.copytree(W / "packs", W / "packs-tuned")
if any(v.startswith("tuned") for v in VARIANTS):
    for f in ("encoder.int8.onnx", "decoder.int8.onnx", "joiner.int8.onnx", "tokens.txt"):
        shutil.copy(next(iter([*Path("/kaggle/input").rglob(f"{L}.{f}"), *Path("/kaggle/input").rglob(f)])), W / "packs-tuned" / PACK / f)
lib = str(next((W / "pub").glob("hosted/pub.dev/sherpa_onnx_linux-*/linux/x64")))
sh(f"dart compile exe tool/bench/final_latency.dart -o {W}/bench >/dev/null || true", env=env, cwd=app)
sh("grep -m1 'model name' /proc/cpuinfo; nproc"); say("ready")
def run(v):
    pack, silence = v.split(":"); out = OUT / f"{L}.{pack}.{silence}.tsv"
    packs = W / ("packs-tuned" if pack == "tuned" else "packs")
    program = [str(W / "bench")] if (W / "bench").exists() else ["dart", "run", "tool/bench/final_latency.dart"]
    r = subprocess.run([*program, str(packs), L, str(W / "fleurs/test"), COUNT, "-", "0.2", str(out), "1", ROOM], cwd=app, text=True, capture_output=True,
        env={**env, "TRADAI_SHERPA_LIB": lib, "LD_LIBRARY_PATH": lib, "TRADAI_DECODE_COST": "0.03", "TRADAI_EDGE_SILENCE": silence, "OMP_NUM_THREADS": "1"})
    say(v, (r.stdout.strip() or r.stderr[-1500:]))
    return r.returncode
with ThreadPoolExecutor(2) as p: codes = list(p.map(run, VARIANTS))
say("PIPELINE-DONE" if not any(codes) else "PIPELINE-FAILED"); sys.exit(any(codes))
