"""Turns a recognizer trained by tool/nemo/finetune_kaggle.py or slovak_train_kaggle.py into the 8-bit files the app loads, on a Kaggle CPU.

    CPU=1 SOURCE_RUN=asr-itde-2 tool/kaggle.sh asr-it-2-export tool/nemo/export_kaggle.py LANGUAGE_CODE=it COMMIT=<sha>

Runs tool/nemo/export_transducer.py of COMMIT, a pushed commit of this repository, in the environment of its requirements.txt. MODEL_FILE=hr.nemo
names the file, when it is not the tuned-<weight>.nemo of the language; MODEL_FILE=original downloads the published model, to compare its export with the
pack in the app. Writes encoder, decoder and joiner (.onnx and .int8.onnx) and tokens.txt.
"""
import os
import subprocess
import sys
import urllib.request
from pathlib import Path

LANGUAGE = os.environ["LANGUAGE_CODE"]
COMMIT = os.environ["COMMIT"]
WORK = Path("/tmp/export")
MODEL = {"en": "nvidia/parakeet-tdt_ctc-110m", "ca": "projecte-aina/stt_ca-es_conformer_transducer_large"}.get(
    LANGUAGE, f"nvidia/stt_{'ua' if LANGUAGE == 'uk' else LANGUAGE}_fastconformer_hybrid_large_pc")


def run(*command, **options):
    subprocess.run(command, check=True, **options)


def model_file():
    """The file of the language: a run that trained two has a folder for each."""
    mounted = Path("/kaggle/input")
    if os.environ.get("MODEL_FILE") == "original":
        file = WORK / f"{MODEL.split('/')[1]}.nemo"
        urllib.request.urlretrieve(f"{hub(MODEL)}/{file.name}", file)
        return file
    if name := os.environ.get("MODEL_FILE"):
        found = sorted(mounted.rglob(name))
    else:
        found = sorted(mounted.rglob(f"{LANGUAGE}/tuned-*.nemo")) or sorted(mounted.rglob("tuned-*.nemo"))
    if len(found) != 1:
        raise SystemExit(f"expected one model, found {[str(f) for f in found]}")
    return found[0]


def main():
    WORK.mkdir()
    run("git", "init", "-q", str(WORK))
    run("git", "-C", str(WORK), "fetch", "-q", "--depth", "1", "https://github.com/tesfayecf/tradai.git", COMMIT)
    run("git", "-C", str(WORK), "checkout", "-q", "FETCH_HEAD")
    nemo = WORK / "tool/nemo"
    run(sys.executable, "-m", "pip", "install", "-q", "uv")
    run("uv", "venv", "-q", "--python", "3.12", "/tmp/venv")
    python = "/tmp/venv/bin/python"
    clean = {k: v for k, v in os.environ.items() if not k.startswith("UV_")}
    run("uv", "pip", "install", "-q", "--python", python, "--index-strategy", "unsafe-best-match", "-r", str(nemo / "requirements.txt"), env=clean)
    model = model_file()
    print("exporting", model, flush=True)
    run(python, "-I", str(nemo / "export_transducer.py"), str(model), "/kaggle/working", f"https://huggingface.co/{MODEL}")
    print("EXPORT-DONE", model.name, flush=True)


if __name__ == "__main__":
    main()
