"""Fine-tunes the spoken language identifier for the app's ten languages, on a Kaggle GPU.

SpeechBrain's lang-id-voxlingua107-ecapa, trained further on short pieces (0.5 to 5 s) of FLEURS
(CC BY 4.0) and Common Voice 17 (CC0) with noise, reverberation and cut bandwidth. The size and the
speed of the model do not change. VoxPopuli is never trained on: it tells whether a gain holds on
recordings of another kind. (Slovak is not in the Common Voice copy; a VoxPopuli training shard
stands in for it, so Slovak's VoxPopuli figures are not an unseen kind.)

Pushed by tool/kaggle.sh. Writes to /kaggle/working: tuned-<weight>.pt (the mean of the
original and the trained weights, <weight> of the trained), eval.npz (the scores of every model on
every test piece) and the figures in the log. Choices are made on the dev sets only.
"""
import io
import itertools
import math
import os
import subprocess
import sys
import tarfile
import time
import urllib.request
from concurrent.futures import ProcessPoolExecutor, ThreadPoolExecutor
from pathlib import Path

subprocess.run([sys.executable, "-m", "pip", "install", "-q", "speechbrain==1.1.2", "soundfile"], check=True)
import numpy as np  # noqa: E402
import soundfile as sf  # noqa: E402

RATE = 16000
CODES = "en es fr de ca sk it nl ru uk".split()
FLEURS = dict(en="en_us", es="es_419", fr="fr_fr", de="de_de", ca="ca_es", sk="sk_sk", it="it_it",
              nl="nl_nl", ru="ru_ru", uk="uk_ua")
HUB = "https://huggingface.co"
OUT = Path("/kaggle/working")
STEPS = int(os.environ.get("STEPS", 7000))
PER_LANGUAGE = {"train": 2500, "dev": 150, "test": 300}
SECONDS = [1, 2, 3, 5]
WEIGHTS = [0.0, 0.25, 0.5, 0.75, 1.0]


def speech(audio):
    """[audio] from 0.1 s before its first speech to just after its last; None without speech."""
    frames = audio[: len(audio) // 320 * 320].reshape(-1, 320)
    if len(frames) < 25:
        return None
    level = np.sqrt((frames ** 2).mean(1))
    loud = level > 0.1 * np.percentile(level, 95)
    on = np.flatnonzero(loud[:-2] & loud[1:-1] & loud[2:])
    return audio[max(0, on[0] * 320 - 1600): on[-1] * 320 + 3200] if len(on) else None


def decode(data):
    """16-bit 16 kHz mono speech of an audio file, at most 12 s of it."""
    try:
        audio, rate = sf.read(io.BytesIO(data), dtype="float32", always_2d=True)
        audio = audio[:, 0]
        if rate != RATE:
            import torch
            import torchaudio
            torch.set_num_threads(1)
            audio = torchaudio.functional.resample(torch.from_numpy(audio.copy()), rate, RATE).numpy()
        audio = speech(audio)
    except Exception:  # a damaged file of a corpus
        return None
    if audio is None or len(audio) < RATE * 0.8:
        return None
    return (np.clip(audio[: 12 * RATE], -1, 1) * 32767).astype("int16")


def members(url, count, skip=1):
    """The first [count] audio files of a tar on the web, without downloading the rest."""
    for attempt in range(4):
        found = []
        try:
            with urllib.request.urlopen(url, timeout=60) as r, tarfile.open(fileobj=r, mode="r|*") as tar:
                for i, m in enumerate(x for x in tar if x.isfile() and x.name.endswith((".wav", ".mp3"))):
                    if i % skip == 0:
                        found.append(tar.extractfile(m).read())
                    if len(found) >= count:
                        break
            return found
        except Exception as e:
            print("retry", url, e, flush=True)
            time.sleep(10 * (attempt + 1))
    raise RuntimeError(url)


def parquet(url, count):
    import pyarrow.parquet as pq
    path = f"/tmp/{abs(hash(url))}.parquet"
    urllib.request.urlretrieve(url, path)
    file = pq.ParquetFile(path)
    total = file.metadata.num_rows
    wanted = set(np.linspace(0, total - 1, min(count, total)).astype(int).tolist())
    found, row = [], 0
    for batch in file.iter_batches(64, columns=["audio"]):
        for item in batch.column("audio").to_pylist():
            if row in wanted:
                found.append(item["bytes"])
            row += 1
    os.remove(path)
    return found


def jobs():
    vox = f"{HUB}/datasets/facebook/voxpopuli/resolve/main"
    for code in CODES:
        for split, count in PER_LANGUAGE.items():
            yield ("fleurs", split, code), members, (
                f"{HUB}/datasets/google/fleurs/resolve/main/data/{FLEURS[code]}/audio/{split}.tar.gz", count)
            if code != "sk":
                yield ("cv", split, code), members, (
                    f"{HUB}/datasets/fsicoli/common_voice_17_0/resolve/main/audio/{code}/{split}/{code}_{split}_0.tar",
                    count, 3 if split == "train" else 1)
        if code in ("en", "de", "fr", "es", "it", "nl", "sk"):
            yield ("vox", "test", code), parquet, (f"{vox}/{code}/test-00000-of-00001.parquet", 300)
    yield ("cv", "train", "sk"), parquet, (f"{vox}/sk/train-00000-of-00002.parquet", 2500)
    yield ("accented", "test", "en"), parquet, (f"{vox}/en_accented/test-00000-of-00002.parquet", 600)


def load():
    """Every set as a list of clips that stay on the disk: together they do not fit in memory."""
    data, todo, waiting = {}, list(jobs()), []
    with ProcessPoolExecutor(4) as cpu, ThreadPoolExecutor(4) as net:
        while todo or waiting:
            while todo and len(waiting) < 4:
                key, get, args = todo.pop(0)
                waiting.append((key, net.submit(get, *args)))
            key, files = waiting.pop(0)
            clips = [a for a in cpu.map(decode, files.result(), chunksize=16) if a is not None]
            del files
            path = f"/tmp/{'-'.join(key)}.pcm"
            np.concatenate(clips).tofile(path)
            sound = np.memmap(path, "int16", "r")
            ends = np.cumsum([len(c) for c in clips])
            data[key] = [sound[e - len(c): e] for c, e in zip(clips, ends)]
            print(*key, len(clips), "clips", round(ends[-1] / RATE / 3600, 2), "h", flush=True)
    return data


def main():
    import torch
    from huggingface_hub import hf_hub_download
    from speechbrain.lobes.features import Fbank
    from speechbrain.lobes.models.ECAPA_TDNN import ECAPA_TDNN
    from speechbrain.lobes.models.Xvector import Classifier

    device = "cuda" if torch.cuda.is_available() else "cpu"
    print(device, torch.cuda.get_device_name() if device == "cuda" else "", flush=True)
    if device == "cuda":
        torch.backends.cuda.cufft_plan_cache[0].max_size = 32
    repo = "speechbrain/lang-id-voxlingua107-ecapa"
    revision = "0253049ae131d6a4be1c4f0d8b0ff483a0f8c8e9"

    def fetch(name):
        return hf_hub_download(repo, name, revision=revision)

    fbank = Fbank(n_mels=60).to(device).eval()
    embedding = ECAPA_TDNN(60, channels=[1024] * 4 + [3072], kernel_sizes=[5, 3, 3, 3, 1],
                           dilations=[1, 2, 3, 4, 1], attention_channels=128, lin_neurons=256)
    classifier = Classifier(input_shape=[None, None, 256], activation=torch.nn.LeakyReLU, lin_blocks=1,
                            lin_neurons=512, out_neurons=107)
    embedding.load_state_dict(torch.load(fetch("embedding_model.ckpt"), map_location="cpu", weights_only=True))
    classifier.load_state_dict(torch.load(fetch("classifier.ckpt"), map_location="cpu", weights_only=True))
    labels = {}
    for line in Path(fetch("label_encoder.txt")).read_text().splitlines():
        name, _, index = line.partition("=>")
        if index.strip().isdigit():
            labels[int(index)] = name.strip().strip("'").split(":")[0]
    app = torch.tensor([next(i for i, l in labels.items() if l == c) for c in CODES], device=device)
    model = torch.nn.ModuleDict(dict(embedding=embedding, classifier=classifier)).to(device)

    def forward(net, audio):
        with torch.autocast(device, enabled=False):
            features = fbank(audio.float())
            features = features - features.mean(1, keepdim=True)
        return net["classifier"](net["embedding"](features)).squeeze(1)

    data = load()
    rng = np.random.default_rng(0)
    gen = torch.Generator(device).manual_seed(0)
    train = {(d, c): clips for (d, s, c), clips in data.items() if s == "train"}

    def batch():
        """Pieces of one length, languages and corpora in equal parts, made worse in half the cases."""
        # In steps of 50 ms: cuFFT keeps a plan in GPU memory for every length it meets.
        n = round(20 * math.exp(rng.uniform(math.log(0.5), math.log(5)))) * RATE // 20
        size = min(120, int(180 * RATE / n) // len(CODES) * len(CODES))  # what fits in 16 GB
        x, y = np.zeros((size, n), "float32"), np.zeros(size, "int64")
        for i in range(size):
            y[i] = i % len(CODES)
            code = CODES[y[i]]
            clips = train["fleurs" if rng.random() < 0.35 else "cv", code]
            clip = clips[rng.integers(len(clips))]
            start = rng.integers(0, max(1, len(clip) - n + 1))
            piece = clip[start:start + n].astype("float32") / 32768
            x[i, : len(piece)] = piece
        x, y = torch.from_numpy(x).to(device), torch.from_numpy(y).to(device)
        level = x.pow(2).mean(1, keepdim=True).sqrt().clamp_min(1e-4)
        spectrum = torch.fft.rfft(x, 2 * n)
        hz = torch.fft.rfftfreq(2 * n, 1 / RATE).to(device)
        pick = torch.rand(size, 4, device=device, generator=gen)
        # A room: an exponentially decaying noise tail behind the direct sound.
        t = torch.arange(min(n, RATE // 2), device=device) / RATE
        decay = 0.05 + 0.35 * torch.rand(size, 1, device=device, generator=gen)
        tail = torch.randn(size, len(t), device=device, generator=gen) * torch.exp(-6.9 * t / decay)
        tail = tail / tail.norm(dim=1, keepdim=True) * 0.6 * torch.rand(size, 1, device=device, generator=gen)
        tail[:, 0] = 1
        room = torch.where(pick[:, :1] < 0.35, torch.fft.rfft(tail, 2 * n), torch.ones_like(spectrum))
        # A microphone or a call: a low-pass, and a tilt.
        cut = 3000 + 5000 * torch.rand(size, 1, device=device, generator=gen)
        low = torch.where(pick[:, 1:2] < 0.25, torch.sigmoid((cut - hz) / 150), torch.ones_like(hz)[None])
        tilt = (hz.clamp_min(100) / 1000) ** (0.6 * (torch.rand(size, 1, device=device, generator=gen) - 0.5))
        x = torch.fft.irfft(spectrum * room * low * tilt, 2 * n)[:, :n]
        # Noise, from hiss to rumble, or other people talking.
        noise = torch.fft.irfft(torch.fft.rfft(torch.randn(size, n, device=device, generator=gen))
                                / torch.fft.rfftfreq(n, 1 / RATE).to(device).clamp_min(50)
                                ** (1.2 * torch.rand(size, 1, device=device, generator=gen)), n)
        babble = sum(x[torch.randperm(size, device=device)] for _ in range(4))
        noise = torch.where(pick[:, 2:3] < 0.3, babble, noise)
        noise = noise / noise.pow(2).mean(1, keepdim=True).sqrt().clamp_min(1e-6)
        snr = 3 + 25 * torch.rand(size, 1, device=device, generator=gen)
        x = torch.where(pick[:, 3:] < 0.55, x + noise * level * 10 ** (-snr / 20), x)
        return x, y

    # Test pieces, as lid_bench.py cuts them, plus the same with noise at 10 dB.
    def pieces(split):
        for (domain, s, code), clips in data.items():
            if s != split:
                continue
            for i, clip in enumerate(clips):
                audio = clip.astype("float32") / 32768
                for sec in SECONDS:
                    if len(audio) >= 0.9 * sec * RATE:
                        yield domain, code, i, sec, audio[: sec * RATE]
                        if domain != "accented" and sec <= 2:
                            power = np.sqrt((audio[: sec * RATE] ** 2).mean() / 10)
                            hiss = np.random.default_rng(i).standard_normal(len(audio[: sec * RATE])) * power
                            yield domain + "+noise", code, i, sec, audio[: sec * RATE] + hiss.astype("float32")

    @torch.inference_mode()
    def score(net, items):
        net.eval()
        order = sorted(range(len(items)), key=lambda i: len(items[i][4]))
        out = np.zeros((len(items), 107), "float32")
        at = 0
        while at < len(order):
            n = len(items[order[at]][4])
            group = [i for i in order[at: at + 128] if len(items[i][4]) == n]
            x = torch.from_numpy(np.stack([items[i][4] for i in group])).to(device)
            with torch.autocast(device, dtype=torch.float16):
                out[group] = forward(net, x).float().cpu().numpy()
            at += len(group)
        return out

    def report(name, items, scores):
        domain = np.array([i[0] for i in items]); second = np.array([i[3] for i in items])
        truth = np.array([CODES.index(i[1]) for i in items]); s = scores[:, app.cpu().numpy()]
        mean = {}
        for d in dict.fromkeys(domain):
            cells = []
            for sec in SECONDS:
                rows = (domain == d) & (second == sec)
                have = sorted(set(truth[rows]))
                if not have:
                    continue
                groups = [g for g in itertools.combinations(range(len(CODES)), 3) if set(g) & set(have)]
                acc = []
                for g in groups:
                    r = rows & np.isin(truth, g)
                    right = np.array(g)[s[r][:, g].argmax(1)] == truth[r]
                    acc.append(100 * np.mean([right[truth[r] == c].mean() for c in g if c in have]))
                mean[d, sec] = np.mean(acc)
                cells.append(f"{sec}s {np.mean(acc):.2f} (worst {np.min(acc):.1f})")
            print(f"{name:10} {d:16} " + "  ".join(cells), flush=True)
        return mean

    dev, test = list(pieces("dev")), list(pieces("test"))
    print(len(dev), "dev pieces", len(test), "test pieces", flush=True)
    original = {k: v.detach().clone() for k, v in model.state_dict().items()}
    report("original", dev, score(model, dev))

    head = list(model["classifier"].parameters())
    body = list(model["embedding"].parameters())
    optimizer = torch.optim.AdamW([{"params": body, "lr": 1e-4}, {"params": head, "lr": 5e-4}], weight_decay=0.01)
    schedule = torch.optim.lr_scheduler.LambdaLR(optimizer, lambda i: min(
        (i + 1) / 300, 0.02 + 0.98 * 0.5 * (1 + math.cos(math.pi * i / STEPS))))
    scaler = torch.amp.GradScaler(device)
    started, total = time.time(), 0.0
    with ThreadPoolExecutor(1) as ahead:
        following = ahead.submit(batch)
        for step in range(STEPS):
            x, y = following.result()
            following = ahead.submit(batch)
            model.train()
            for module in model.modules():  # the original's statistics cover far more speakers
                if isinstance(module, torch.nn.modules.batchnorm._BatchNorm):
                    module.eval()
            with torch.autocast(device, dtype=torch.float16):
                logits = forward(model, x).float()[:, app]
            loss = torch.nn.functional.cross_entropy(logits, y, label_smoothing=0.05)
            optimizer.zero_grad(set_to_none=True)
            scaler.scale(loss).backward()
            scaler.unscale_(optimizer)
            torch.nn.utils.clip_grad_norm_(model.parameters(), 5.0)
            scaler.step(optimizer); scaler.update(); schedule.step()
            total += loss.item()
            if (step + 1) % 250 == 0:
                print(f"step {step + 1} loss {total / 250:.4f} {(time.time() - started) / 60:.1f} min", flush=True)
                total = 0.0
            if (step + 1) % 1750 == 0:
                report(f"step{step + 1}", dev, score(model, dev))

    tuned = {k: v.detach().clone() for k, v in model.state_dict().items()}
    results = {}
    for w in WEIGHTS:
        model.load_state_dict({k: (v if not v.is_floating_point() else (1 - w) * v + w * tuned[k])
                               for k, v in original.items()})
        results[f"dev-{w}"] = score(model, dev)
        report(f"dev w={w}", dev, results[f"dev-{w}"])
        results[f"test-{w}"] = score(model, test)
        report(f"test w={w}", test, results[f"test-{w}"])
        if w:
            torch.save({"embedding": model["embedding"].state_dict(),
                        "classifier": model["classifier"].state_dict()}, OUT / f"tuned-{w}.pt")
    for split, items in (("dev", dev), ("test", test)):
        for i, field in enumerate(("domain", "code", "clip", "seconds")):
            results[f"{split}-{field}"] = np.array([x[i] for x in items])
    np.savez_compressed(OUT / "eval.npz", app=app.cpu().numpy(), **results)
    print("TRAINING-DONE", flush=True)


if __name__ == "__main__":
    main()
