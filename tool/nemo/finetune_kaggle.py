"""Fine-tunes NVIDIA's FastConformer of one language on a Kaggle GPU, for fewer word errors.

Trains on FLEURS (CC BY 4.0) and Common Voice 17 (CC0) with noise, other people talking behind and SpecAugment, and scores the
original, the trained model and mixes of their weights on the dev sets, then on the test sets.
Another kind of recording, never trained on here, tells whether a gain holds: VoxPopuli's test set, or
where it has none Yehor/broadcast-speech-uk (Ukrainian television, whose texts are subtitles that cover only
part of a clip) and bond005/podlodka_speech (Russian podcasts; about 100 long clips). Those two state no
licence, so they are only listened to. Ukrainian also has KSE's recordings of its dialects (CC BY 4.0). NVIDIA trained
its Dutch, Italian, French, Spanish and German models on VoxPopuli's training set, so a loss there may be
forgetting. The size and the speed of the model do not change. The tokenizer has no digits, so clips
whose text has any are not trained on, and the scores are given with and without them.

LANGUAGE_CODE takes one language or two (it,fr), which then go into a folder each. Pushed by tool/kaggle.sh.
Writes tuned-<weight>.nemo (the best mix on dev) and texts.json (what every
model wrote) to /kaggle/working.
"""
import csv
import json
import os
import re
import subprocess
import sys
import tarfile
import time
import urllib.request
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

LANGUAGE = os.environ.get("ONE_LANGUAGE") or os.environ.get("LANGUAGE_CODE", "nl")
HOURS = float(os.environ.get("HOURS", 3.5))
LIMIT = int(os.environ.get("LIMIT", 0))
# Only scores: "original" or "tuned" (a mounted tuned-*.nemo: SOURCE_RUN or DATASET in tool/kaggle.sh) on the test sets, or
# "mixes": the weights of the tuned model are worked out again, the mix is chosen on dev, and both are scored on test.
# SETS names the test sets it scores, so that several kernels can share the work.
EVALUATE = os.environ.get("EVALUATE", "")
SETS = os.environ.get("SETS", "other,unseen,dialects,books-dev,books,fleurs,cv").split(",")
if "ONE_LANGUAGE" not in os.environ:
    subprocess.run([sys.executable, "-m", "pip", "install", "-q", "nemo_toolkit[asr]==3.0.0", "soundfile"], check=True)
if "," in LANGUAGE:  # a kernel has two GPUs and costs the same: one language on each
    running = [subprocess.Popen([sys.executable, __file__], env={**os.environ, "ONE_LANGUAGE": code, "CUDA_VISIBLE_DEVICES": str(i)})
               for i, code in enumerate(LANGUAGE.split(","))]
    sys.exit(max(abs(p.wait()) for p in running))

import numpy as np  # noqa: E402
import soundfile as sf  # noqa: E402

RATE = 16000
OUT = Path("/kaggle/working") / os.environ.get("ONE_LANGUAGE", "")
DATA = Path("/tmp/data") / os.environ.get("ONE_LANGUAGE", "")
OUT.mkdir(parents=True, exist_ok=True)
MODEL = f"nvidia/stt_{'ua' if LANGUAGE == 'uk' else LANGUAGE}_fastconformer_hybrid_large_pc"
FLEURS = {"nl": "nl_nl", "uk": "uk_ua", "it": "it_it", "ru": "ru_ru", "fr": "fr_fr", "es": "es_419", "de": "de_de"}[LANGUAGE]
COUNTS = {"fleurs": {"train": 4000, "dev": 200, "test": 1000}, "cv": {"train": 16000, "dev": 300, "test": 800}}
WEIGHTS = [0.0, 0.3, 0.5, 0.7, 1.0]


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
    """The writing of the model's own training text: plain quotes and dashes, no brackets."""
    text = re.sub("[’‘`´ʼ]", "'", text)
    text = re.sub('[“”„«»"()\\[\\]…]', "", text)
    text = re.sub("[–—]", "-", text)
    return re.sub(r"\s+", " ", text).strip()


def kept(name, work, items):
    print(LANGUAGE, name, len(items), "of", len(work), "clips", round(sum(x["duration"] for x in items) / 3600, 2), "h", flush=True)
    if len(items) < 0.8 * len(work):  # write() skips a damaged clip; most of a corpus is not damaged
        raise RuntimeError(f"{name}: most clips could not be read")
    return items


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
            work.append((str(raw / file), clean(texts[file]), str(wav / (Path(file).stem + ".wav"))))
            if len(work) >= count:
                break
    return kept(f"{name} {split}", work, [x for x in pool.map(write, work, chunksize=32) if x and x["text"]])


PODCAST = "bond005/podlodka_speech:data"
DIALECTS = "KSE-RESEARCH-Group/ukr-dialects-audio-dataset:data"
# Recordings of another kind: files (data set:path), the column of the text, and how many clips to skip after each one used.
UNSEEN = {
    "uk": {"unseen": (["Yehor/broadcast-speech-uk:data/train-00040-of-00071.parquet"], "transcription", 0),
           "dialects": ([f"{DIALECTS}/test-0000{i}-of-00002.parquet" for i in range(2)], "text", 2)},
    "ru": {"unseen": ([f"{PODCAST}/{s}-00000-of-00001.parquet" for s in ("test", "validation", "train")], "transcription", 0)},
}.get(LANGUAGE, {"unseen": ([f"facebook/voxpopuli:{LANGUAGE}/test-00000-of-00001.parquet"], "normalized_text", 0)})


# Its development recordings help to choose the mix: one that hurts another kind of speech should not win on dev.
if "unseen" in UNSEEN and "voxpopuli" in UNSEEN["unseen"][0][0]:
    UNSEEN["other"] = ([f"facebook/voxpopuli:{LANGUAGE}/validation-00000-of-00001.parquet"], "normalized_text", 2)
# Read books (Multilingual LibriSpeech, CC BY 4.0), which NVIDIA trained its German and Spanish models on and this job does not.
if LANGUAGE in ("de", "es"):
    BOOKS = f"facebook/multilingual_librispeech:{'german' if LANGUAGE == 'de' else 'spanish'}"
    UNSEEN["books"] = ([f"{BOOKS}/test-00000-of-00001.parquet"], "transcript", 2)
    UNSEEN["books-dev"] = ([f"{BOOKS}/dev-00000-of-00001.parquet"], "transcript", 4)
DEVELOPMENT = ("other", "books-dev")
# REHEARSE=4000: that many clips of VoxPopuli's training set, with what the original model writes for them. German trained without
# them lost 2.7 points on that kind of speech, which NVIDIA had trained it on.
REHEARSE = int(os.environ.get("REHEARSE", 0))
UNSEEN["rehearsal"] = ([f"facebook/voxpopuli:{LANGUAGE}/train-{i:05}-of-{dict(de=16, es=10).get(LANGUAGE, 0):05}.parquet"
                        for i in (0, 1)], "normalized_text", 1)


def unseen(name, pool):
    import pyarrow.parquet as pq
    files, field, skip = UNSEEN[name]
    DATA.mkdir(parents=True, exist_ok=True)
    path = str(DATA / f"{name}.parquet")
    wav = DATA / f"{name}-test"; wav.mkdir(parents=True, exist_ok=True)
    work, row = [], 0
    most = LIMIT or (200 if name in DEVELOPMENT else REHEARSE if name == "rehearsal" else 600)
    for file in files:
        if len(work) >= most:
            break
        repo, _, inside = file.partition(":")
        urllib.request.urlretrieve(f"{hub('datasets/' + repo)}/{inside}", path)
        for batch in pq.ParquetFile(path).iter_batches(16, columns=["audio", field]):
            for item in batch.to_pylist():
                row += 1
                if (row - 1) % (skip + 1) == 0 and len(work) < most and item[field]:
                    raw = wav / f"{len(work)}.audio"  # soundfile refuses to read a header from a *.raw
                    raw.write_bytes(item["audio"]["bytes"])
                    work.append((str(raw), item[field], str(wav / f"{len(work)}.wav")))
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


def among_people(items, others, name):
    """The clips with people talking 10 dB below the speaker, who go on 1 s before and 2.5 s after, as in tool/bench/conditions_kaggle.py."""
    folder = DATA / name
    folder.mkdir(parents=True, exist_ok=True)
    made = []
    for i, x in enumerate(items):
        audio = sf.read(x["audio_filepath"], dtype="float32")[0]
        whole = np.concatenate([np.zeros(RATE, np.float32), audio, np.zeros(5 * RATE // 2, np.float32)])
        back = np.resize(sf.read(others[i % len(others)]["audio_filepath"], dtype="float32")[0], len(whole))
        back = back * np.sqrt((audio ** 2).mean() / max(1e-9, float((back ** 2).mean()))) / 10 ** 0.5
        path = str(folder / f"{i}.wav")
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


def main():
    import lightning.pytorch as pl
    import nemo.collections.asr as nemo_asr
    import torch
    from omegaconf import OmegaConf, open_dict

    gpu = torch.cuda.is_available()
    print(torch.cuda.get_device_name() if gpu else "no GPU", flush=True)
    with ProcessPoolExecutor(4) as pool:
        sets = {(n, "dev" if n in DEVELOPMENT else "test"): unseen(n, pool) for n in UNSEEN
                if n in SETS and (n not in DEVELOPMENT or not EVALUATE or EVALUATE == "mixes")}
        rehearsal = unseen("rehearsal", pool) if REHEARSE and not EVALUATE else []
        sets.update({(n, s): corpus(n, s, pool) for n in COUNTS if n in SETS
                     for s in (["dev", "test"] if EVALUATE == "mixes" else ["test"] if EVALUATE else COUNTS[n])})

    if ("fleurs", "dev") in sets:  # the first round made the recognizers write down the people behind; nobody had measured it
        for s in ("dev", "test"):
            voices = sets["cv", s] if ("cv", s) in sets else sets["fleurs", s]
            sets["people", s] = among_people(sets["fleurs", s][:200], talk(voices, f"others-{s}", 10 if LIMIT else 60, 11), f"people-{s}")

    if EVALUATE == "tuned":
        saved = sorted(Path("/kaggle/input").rglob("tuned-*.nemo"))[0]
        model = nemo_asr.models.ASRModel.restore_from(str(saved), map_location="cuda" if gpu else "cpu")
    else:
        from huggingface_hub import hf_hub_download
        original = hf_hub_download(MODEL, f"{MODEL.split('/')[1]}.nemo", revision=pinned(MODEL))
        model = nemo_asr.models.ASRModel.restore_from(original, map_location="cuda" if gpu else "cpu")
    model.change_decoding_strategy(decoder_type="rnnt")
    texts, by_set = {}, {}

    def score(label, split, keep=True):
        """The mean word error rate over the kinds of recording, in %."""
        model.eval()
        rates = []
        for (name, s), items in sets.items():
            if s != split:
                continue
            with torch.inference_mode(), torch.autocast("cuda", dtype=torch.float16, enabled=gpu):
                found = model.transcribe([x["audio_filepath"] for x in items], batch_size=32, verbose=False)
            if isinstance(found, tuple):
                found = found[0]
            found = [getattr(f, "text", f) for f in found]
            pairs = [(norm(x["text"]), norm(f)) for x, f in zip(items, found)]
            wrong = np.array([edits(a, b) for a, b in pairs]); words = np.array([len(a) for a, _ in pairs])
            plain = np.array([not re.search(r"\d", x["text"]) for x in items])
            rates.append(100 * wrong[plain].sum() / words[plain].sum())
            print(f"{LANGUAGE} {label:12} {split:5} {name:8} WER {100 * wrong.sum() / words.sum():6.2f}  without digits "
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
        saved = sorted([*files.rglob(f"{LANGUAGE}/tuned-*.nemo")] or files.rglob("tuned-*.nemo"))[0]
        print(LANGUAGE, "mixes of", saved, flush=True)
        w = float(saved.stem.removeprefix("tuned-"))
        mixed = nemo_asr.models.ASRModel.restore_from(str(saved), map_location="cpu").state_dict()
        tuned = {k: (v - (1 - w) * original[k]) / w if v.is_floating_point() else v for k, v in mixed.items()}
    else:
        known = set("".join(model.tokenizer.vocab).replace("▁", " ").replace("##", "")) | {" "}

        train = []
        for name, repeat in (("fleurs", 2), ("cv", 1)):
            good = [x for x in sets[name, "train"] if set(x["text"]) <= known and 1 <= x["duration"] <= 18]
            print(name, "train kept", len(good), "of", len(sets[name, "train"]), flush=True)
            train += good * repeat
        if rehearsal:
            with torch.inference_mode(), torch.autocast("cuda", dtype=torch.float16, enabled=gpu):
                wrote = model.transcribe([x["audio_filepath"] for x in rehearsal], batch_size=4 if LIMIT else 32, verbose=False)
            wrote = [getattr(f, "text", f) for f in (wrote[0] if isinstance(wrote, tuple) else wrote)]
            good = [{**x, "text": w} for x, w in zip(rehearsal, wrote) if 1 <= x["duration"] <= 18 and norm(x["text"])
                    and edits(norm(x["text"]), norm(w)) <= 0.15 * len(norm(x["text"])) and set(w) <= known]
            print(LANGUAGE, "rehearsal kept", len(good), "of", len(rehearsal), "for example", good[0]["text"][:90], flush=True)
            train += good
            model.train()
        behind = DATA / "behind.json"
        behind.write_text("".join(json.dumps(x) + "\n" for x in talk(sets["cv", "train"], "behind", 20 if LIMIT else 500, 3)))
        manifest = DATA / "train.json"
        manifest.write_text("".join(json.dumps(x, ensure_ascii=False) + "\n" for x in train))

        score("original", "dev")

        seconds = sum(x["duration"] for x in train)
        batch, accumulate = (4, 1) if LIMIT else (16, 2)
        with open_dict(model.cfg):
            model.cfg.train_ds = OmegaConf.create({
                "manifest_filepath": str(manifest), "sample_rate": RATE, "batch_size": batch, "shuffle": True,
                "num_workers": 4, "pin_memory": True, "max_duration": 18, "min_duration": 1, "use_start_end_token": False,
                "trim_silence": False,
                # In half of the clips the others also go on alone, before and after the speaker: then it must write nothing.
                "augmentor": {"silence": {"prob": 0.5, "min_start_silence_secs": 0, "max_start_silence_secs": 1,
                                          "min_end_silence_secs": 0, "max_end_silence_secs": 2.5},
                              "noise": {"prob": 0.4, "manifest_path": str(behind), "min_snr_db": 2, "max_snr_db": 20},
                              "white_noise": {"prob": 0.4, "min_level": -60, "max_level": -30},
                              "gain": {"prob": 0.5, "min_gain_dbfs": -15, "max_gain_dbfs": 5}}})
        steps = 6 if LIMIT else int(8 * len(train) / batch / accumulate)  # the clock ends it earlier
        print(f"{seconds / 3600:.1f} h an epoch, at most {steps} steps, {HOURS} h", flush=True)

        class Clock(pl.Callback):
            """Lowers the learning rate with the time that is left, so the run always ends annealed."""

            def __init__(self):
                self.start = time.time()
                self.told = 0

            def on_train_batch_start(self, trainer, module, *_):
                step = trainer.global_step
                done = max((time.time() - self.start) / 3600 / HOURS, step / max(steps, 1))
                rate = 5e-5 * min(1, (step + 1) / 300) * max(0.02, 0.5 * (1 + np.cos(np.pi * min(1, done))))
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
            model.cfg.optim = OmegaConf.create({"name": "adamw", "lr": 5e-5, "betas": [0.9, 0.98], "weight_decay": 1e-3})
        model.setup_optimization(model.cfg.optim)
        for module in model.modules():
            if isinstance(module, torch.nn.modules.batchnorm._BatchNorm):
                module.momentum = 0.01  # small batches: keep close to the original's statistics
        trainer.fit(model)
        with open_dict(model.cfg):
            model.cfg.update(lists)
        model.save_to(str(OUT / "trained.nemo"))  # before anything else can fail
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
    for w in WEIGHTS[1:]:
        mix(w)
        results[w] = score(f"w={w}", "dev")
    # Only a mix that loses on no kind of speech may be released (Italian's best mean lost on VoxPopuli); then the best mean.
    fair = [w for w in results if all(a <= b + 0.05 for a, b in zip(by_set[f"w={w}"], by_set["original"]))]
    print(LANGUAGE, "lose on no development set:", fair or "none, so the best mean is only for a look", flush=True)
    best = min(fair or results, key=results.get)
    (OUT / "trained.nemo").unlink(missing_ok=True)
    print(LANGUAGE, "best on dev", best, results, flush=True)
    model.save_to(str(OUT / f"tuned-{best}.nemo")) if best == WEIGHTS[-1] else (mix(best), model.save_to(str(OUT / f"tuned-{best}.nemo")))
    mix(0.0)
    score("original", "test")
    mix(best)
    score(f"w={best}", "test")
    save()
    print(LANGUAGE, "TRAINING-DONE", flush=True)


if __name__ == "__main__":
    main()
