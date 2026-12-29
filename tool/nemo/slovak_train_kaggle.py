"""Teaches one of NVIDIA's small FastConformers Slovak on a Kaggle GPU: a recognizer that hears the whole utterance, at the size
and speed of the app's Dutch or Ukrainian one, instead of the streaming one the app uses for Slovak.

    SOURCE_RUN=sk-data tool/kaggle.sh asr-sk-1 tool/nemo/slovak_train_kaggle.py PUPILS=pl,hr HOURS=6

Starts from the encoder of another Slavic language (PUPILS: pl and hr, CC BY 4.0), one on each GPU, with new Slovak word pieces,
which tool/nemo/slovak_data_kaggle.py made with the training speech. In four clips of ten other people talk 2 to 20 dB below the
speaker, since people nearby cost the app's recognizers most. START_RUN goes on from the <pupil>.nemo of a mounted run.

Writes <pupil>.nemo and <pupil>-texts.json: what it wrote for every development and test clip, FLEURS also with people talking
10 dB below. VoxPopuli is never trained on. Pushed by tool/kaggle.sh.
"""
import json
import os
import re
import subprocess
import sys
import tarfile
import time
from pathlib import Path

PUPIL = os.environ.get("ONE_PUPIL")
HOURS = float(os.environ.get("HOURS", 6))
RATE_PEAK = float(os.environ.get("RATE", 3e-4))
LIMIT = int(os.environ.get("LIMIT", 0))
MODEL = "nvidia/stt_{}_fastconformer_hybrid_large_pc"
OUT = Path("/kaggle/working")
DATA = Path("/tmp/data")
REPEAT = {"fleurs-train": 3}  # an epoch hears these more often: the parliament's speech is ten times as long


def prepare():
    subprocess.run([sys.executable, "-m", "pip", "install", "-q", "nemo_toolkit[asr]==3.0.0", "soundfile"], check=True)
    DATA.mkdir()
    for file in sorted(Path("/kaggle/input").rglob("*.tar")):
        folder = DATA / file.stem
        folder.mkdir()
        with tarfile.open(file) as tar:
            tar.extractall(folder, filter="data")
        rows = [json.loads(x) for x in file.with_suffix(".json").read_text().splitlines()]
        (DATA / f"{file.stem}.json").write_text("".join(
            json.dumps({**x, "audio_filepath": str(folder / x["audio_filepath"])}, ensure_ascii=False) + "\n" for x in rows))
        print(file.stem, len(rows), "clips", round(sum(x["duration"] for x in rows) / 3600, 1), "h", flush=True)
    words = DATA / "words"
    words.mkdir()
    for name in ("tokenizer.model", "tokenizer.vocab", "vocab.txt"):
        (words / name).write_bytes(next(Path("/kaggle/input").rglob(name)).read_bytes())


def read(name):
    return [json.loads(x) for x in (DATA / f"{name}.json").read_text().splitlines()]


def norm(text):
    return re.sub(r"[^\w\s]", " ", re.sub("[’‘`´ʼ']", "", text.lower())).split()


def edits(a, b):
    d = list(range(len(b) + 1))
    for i, x in enumerate(a, 1):
        prev, d[0] = d[0], i
        for j, y in enumerate(b, 1):
            prev, d[j] = d[j], min(d[j] + 1, d[j - 1] + 1, prev + (x != y))
    return d[len(b)]


def among_people(items, others):
    """The clips with people talking 10 dB below the speaker, whom the training did not hear."""
    import numpy as np
    import soundfile as sf
    folder = DATA / f"among-{PUPIL}"
    folder.mkdir()
    made = []
    for i, x in enumerate(items):
        audio, rate = sf.read(x["audio_filepath"], dtype="float32")
        back = np.resize(sf.read(others[i % len(others)]["audio_filepath"], dtype="float32")[0], len(audio))
        back *= np.sqrt((audio ** 2).mean() / max(1e-9, (back ** 2).mean())) / 10 ** 0.5
        path = str(folder / Path(x["audio_filepath"]).name)
        sf.write(path, np.clip(audio + back, -1, 1), rate, subtype="PCM_16", format="FLAC")
        made.append({**x, "audio_filepath": path})
    return made


def main():
    import lightning.pytorch as pl
    import nemo.collections.asr as nemo_asr
    import numpy as np
    import torch
    from omegaconf import OmegaConf, open_dict

    gpu = torch.cuda.is_available()
    print(PUPIL, torch.cuda.get_device_name() if gpu else "no GPU", flush=True)
    started = sorted(Path("/kaggle/input").rglob(f"{PUPIL}.nemo"))
    if started:
        model = nemo_asr.models.ASRModel.restore_from(str(started[0]), map_location="cuda" if gpu else "cpu")
        print(PUPIL, "goes on from", started[0], flush=True)
    else:
        from huggingface_hub import hf_hub_download
        name = MODEL.format(PUPIL)
        original = hf_hub_download(name, f"{name.split('/')[1]}.nemo", revision=pinned(name))
        model = nemo_asr.models.ASRModel.restore_from(original, map_location="cuda" if gpu else "cpu")
        model.change_vocabulary(new_tokenizer_dir=str(DATA / "words"), new_tokenizer_type="bpe")
    model.change_decoding_strategy(decoder_type="rnnt")

    babble = read("babble")
    heard, unheard = babble[: -max(5, len(babble) // 10)], babble[-max(5, len(babble) // 10):]
    pieces = [x.split("\t")[0] for x in (DATA / "words" / "tokenizer.vocab").read_text().splitlines()]
    known = set("".join(p for p in pieces if p != "<unk>").replace("▁", "")) | {" "}
    train = []
    for file in sorted(DATA.glob("*train*.json")):
        rows = read(file.stem)
        good = [x for x in rows if set(x["text"]) <= known]  # a letter the pieces lack would teach it to write "unknown"
        print(PUPIL, file.stem, len(rows) - len(good), "of", len(rows), "clips left out for a letter without a piece", flush=True)
        train += good * REPEAT.get(file.stem, 1)
    manifest, noise = DATA / f"train-{PUPIL}.manifest", DATA / f"noise-{PUPIL}.manifest"
    manifest.write_text("".join(json.dumps(x, ensure_ascii=False) + "\n" for x in train))
    noise.write_text("".join(json.dumps(x) + "\n" for x in heard))

    # The parliament's clips are long and dense: 16 at once ran out of a T4's memory in the first minute. The joint network,
    # which needs most of it, works on four clips at a time.
    batch, accumulate = (4, 1) if LIMIT else (8, 4)
    model.joint.set_fused_batch_size(4)
    seconds = sum(x["duration"] for x in train)
    print(PUPIL, len(train), "clips,", f"{seconds / 3600:.1f} h an epoch, {HOURS} h of training", flush=True)
    with open_dict(model.cfg):
        model.cfg.train_ds = OmegaConf.create({
            "manifest_filepath": str(manifest), "sample_rate": 16000, "batch_size": batch, "shuffle": True, "num_workers": 2,
            "pin_memory": True, "max_duration": 20, "min_duration": 0.8, "use_start_end_token": False, "trim_silence": False,
            # In half of the clips the others also go on alone, before and after the speaker: then it must write nothing.
            "augmentor": {"silence": {"prob": 0.5, "min_start_silence_secs": 0, "max_start_silence_secs": 1,
                                      "min_end_silence_secs": 0, "max_end_silence_secs": 2.5},
                          "noise": {"prob": 0.4, "manifest_path": str(noise), "min_snr_db": 2, "max_snr_db": 20},
                          "white_noise": {"prob": 0.2, "min_level": -60, "max_level": -35},
                          "gain": {"prob": 0.5, "min_gain_dbfs": -15, "max_gain_dbfs": 5}}})

    class Clock(pl.Callback):
        """Lowers the learning rate with the time that is left, so the run always ends annealed."""

        def __init__(self):
            self.start, self.told, self.sum, self.count = time.time(), 0, 0.0, 0

        def on_train_batch_start(self, trainer, module, *_):
            step = trainer.global_step
            done = step / LIMIT if LIMIT else (time.time() - self.start) / 3600 / HOURS
            rate = RATE_PEAK * min(1, (step + 1) / (5 if LIMIT else 1000)) * max(0.02, 0.5 * (1 + np.cos(np.pi * min(1, done))))
            for group in trainer.optimizers[0].param_groups:
                group["lr"] = rate
            if done >= 1:
                trainer.should_stop = True

        def on_train_batch_end(self, trainer, module, outputs, *_):
            loss = outputs["loss"] if isinstance(outputs, dict) else outputs
            self.sum += float(loss); self.count += 1
            if trainer.global_step >= self.told + (5 if LIMIT else 500):
                self.told = trainer.global_step
                print(f"{PUPIL} step {trainer.global_step} loss {self.sum / self.count:.3f} {(time.time() - self.start) / 60:.0f} min", flush=True)
                self.sum, self.count = 0.0, 0

    trainer = pl.Trainer(devices=1, accelerator="gpu" if gpu else "cpu", precision="16-mixed" if gpu else 32, max_epochs=-1,
                         max_steps=LIMIT or 1_000_000, accumulate_grad_batches=accumulate, gradient_clip_val=1.0, logger=False,
                         enable_checkpointing=False, enable_progress_bar=False, callbacks=[Clock()], limit_val_batches=0,
                         num_sanity_val_steps=0)
    lists = {k: model.cfg[k] for k in ("validation_ds", "test_ds") if k in model.cfg}
    with open_dict(model.cfg):  # NVIDIA's own lists are not here; transcribe() reads these settings, so they come back
        model.cfg.update({k: None for k in lists})
    model.set_trainer(trainer)
    model.setup_training_data(model.cfg.train_ds)
    with open_dict(model.cfg):
        model.cfg.optim = OmegaConf.create({"name": "adamw", "lr": RATE_PEAK, "betas": [0.9, 0.98], "weight_decay": 1e-3})
    model.setup_optimization(model.cfg.optim)
    trainer.fit(model)
    with open_dict(model.cfg):
        model.cfg.update(lists)
    broken = [k for k, v in model.state_dict().items() if v.is_floating_point() and not torch.isfinite(v).all()]
    if broken:
        raise SystemExit(f"{PUPIL}: invalid numbers in {broken[:5]}")
    model.save_to(str(OUT / f"{PUPIL}.nemo"))  # before anything else can fail
    if gpu:
        model.to("cuda")

    model.eval()
    texts = {}
    sets = {name: read(name) for s in ("dev", "test") for name in (f"fleurs-{s}", f"cv-{s}", f"parliament-{s}", f"vox-{s}")}
    sets["fleurs-dev-among-people"] = among_people(sets["fleurs-dev"], unheard)
    for name, items in sets.items():
        items = items[: 8 if LIMIT else None]
        with torch.inference_mode(), torch.autocast("cuda", dtype=torch.float16, enabled=gpu):
            found = model.transcribe([x["audio_filepath"] for x in items], batch_size=4 if LIMIT else 32, verbose=False)
        found = [getattr(f, "text", f) for f in (found[0] if isinstance(found, tuple) else found)]
        texts[name] = [[Path(x["audio_filepath"]).name, x["text"], f] for x, f in zip(items, found)]
        plain = [(norm(x["text"]), norm(f)) for x, f in zip(items, found) if not re.search(r"\d", x["text"])]
        wrong, count = sum(edits(a, b) for a, b in plain), sum(len(a) for a, _ in plain)
        print(f"{PUPIL} {name:24} WER {100 * wrong / max(1, count):6.2f} % without digits, {len(plain)} clips; {found[0][:80]}", flush=True)
        (OUT / f"{PUPIL}-texts.json").write_text(json.dumps(texts, ensure_ascii=False))
    print(PUPIL, "TRAINING-DONE", flush=True)


if __name__ == "__main__":
    if PUPIL:
        main()
    else:
        prepare()
        running = [subprocess.Popen([sys.executable, __file__], env={**os.environ, "ONE_PUPIL": p, "CUDA_VISIBLE_DEVICES": str(i),
                                                                       "PYTORCH_CUDA_ALLOC_CONF": "expandable_segments:True"})
                   for i, p in enumerate(os.environ.get("PUPILS", "pl,hr").split(","))]
        sys.exit(max(abs(p.wait()) for p in running))
