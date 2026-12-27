"""Distils a large Opus-MT model into a small one on Kaggle's two T4s, so that a small model translates as well as
the one the app uses now, or stops a mistake of it.

STAGE=collect (needs no GPU: CPU=1 in tool/kaggle.sh): sentences of openly licensed text, into sentences.tsv.gz.
STAGE=teach: a large model translates them, and the pairs go to pairs.tsv.gz. With CPU=1, HOURS=11 (Kaggle stops a kernel after 12,
and HOURS counts from its start), BEAM=1 and SHARD=0/3 it costs no GPU hours: the shards of a direction, runs mt-enca-pairs-1 to -3,
have the same MIX and number of shards, so that none repeats another, and a training that mounts them reads them all.
STAGE=teach+train does this and the next in one kernel. STAGE=train:
fine-tunes a student on them on each GPU and scores it, before and after, with chrF.

Each stage mounts the output of the one before it (SOURCE_RUN in tool/kaggle.sh).

No training sentence shares four words in a row (or, if shorter, the whole text) with a test sentence. Tests:
FLORES-200 devtest (written) and the Tatoeba Challenge test set (short, everyday; from Helsinki-NLP), on texts
no student was trained on. The published models were trained on other Tatoeba sentences too.

Pushed by tool/kaggle.sh. Writes students as folders Transformers reads, and texts.json (every translation of the
tests, for a paired comparison).
"""
import bz2
import gzip
import io
import json
import math
import os
import random
import re
import subprocess
import sys
import tarfile
import time
import urllib.request
import zipfile
from pathlib import Path

PAIR = os.environ.get("PAIR", "es-en")
ONLY = os.environ.get("ONLY_STAGE")  # set by teach+train for its first half: tool/kaggle.sh writes the others into this file
STAGE = ONLY or os.environ.get("STAGE", "teach")
LIMIT = int(os.environ.get("LIMIT", 0))
HOURS = 3 if ONLY else float(os.environ.get("HOURS", 2.5))
STEPS = int(os.environ.get("STEPS", 40))  # of a trial run with LIMIT
COUNT = int(os.environ.get("COUNT", 5_000_000))
REVERSED = os.environ.get("REVERSED")  # the run whose pairs are turned round, for students named with an r: tiny+2r
OUT = Path("/kaggle/working")
SRC, TGT = PAIR.split("-")
STARTED = time.time()

# The base model the app uses, the tiny one, and the teacher. Licences: Apache-2.0, but for the teachers, CC BY 4.0
# (attribution), and opus-mt-en-de, CC BY 4.0.
MODELS = {
    # The authors' own release of opus-mt-tc-big-cat_oci_spa-en: its Transformers copy no longer loads right and
    # writes nonsense (chrF 11 instead of 60).
    "es-en": ("opus-mt-es-en", "opus-mt_tiny_spa-eng", "https://object.pouta.csc.fi/Tatoeba-MT-models/"
              "cat%2Boci%2Bspa-eng/opusTCv20210807%2Bbt_transformer-big_2022-03-13.zip", ""),
    "de-en": ("opus-mt-de-en", "opus-mt_tiny_deu-eng", "opus-mt-tc-bible-big-gmw-en", ""),
    "en-de": ("opus-mt-en-de", "opus-mt_tiny_eng-deu", "opus-mt-tc-bible-big-deu_eng_fra_por_spa-gmw", ">>deu<< "),
    "en-uk": ("opus-mt-en-uk", None, "opus-mt-tc-big-en-zle", ">>ukr<< "),
    "en-es": ("opus-mt-en-es", "opus-mt_tiny_eng-spa", "opus-mt-tc-big-en-cat_oci_spa", ">>spa<< "),
    "en-ca": ("opus-mt-en-ca", "opus-mt_tiny_eng-cat", "opus-mt-tc-big-en-cat_oci_spa", ">>cat<< "),
    "ca-en": ("opus-mt-ca-en", "opus-mt_tiny_cat-eng", "https://object.pouta.csc.fi/Tatoeba-MT-models/"
              "cat%2Boci%2Bspa-eng/opusTCv20210807%2Bbt_transformer-big_2022-03-13.zip", ""),
    "es-ca": ("opus-mt-es-ca", "opus-mt_tiny_spa-cat", "opus-mt-tc-big-itc-itc", ">>cat<< "),
    "ca-es": ("opus-mt-ca-es", "opus-mt_tiny_cat-spa", "opus-mt-tc-big-itc-itc", ">>spa<< "),
    "sk-en": ("opus-mt-sk-en", None, "opus-mt-tc-big-ces_slk-en", ""),
}
ISO = dict(en="eng", es="spa", de="deu", uk="ukr", ca="cat", sk="slk")
# People wrote only about 2,500 translations from or to these on Tatoeba (Spanish - English: 111,000), so students also learn from the
# teacher's translations of its sentences, but for those of the newer test, which are left out when the teacher translates.
SCARCE = {"ca"}
FLORES = dict(en="eng_Latn", es="spa_Latn", de="deu_Latn", uk="ukr_Cyrl", ca="cat_Latn", sk="slk_Latn")


def install(*names):
    subprocess.run([sys.executable, "-m", "pip", "install", "-q", *names], check=True)


def get(url):
    with urllib.request.urlopen(url, timeout=120) as r:
        return checked(url, r.read())


def words(text):
    return re.sub(r"[^\w\s]", " ", text.lower()).split()


def flores(split):
    data = tarfile.open(fileobj=io.BytesIO(get("https://dl.fbaipublicfiles.com/nllb/flores200_dataset.tar.gz")))
    names = [f"flores200_dataset/{split}/{FLORES[c]}.{split}" for c in (SRC, TGT)]
    by = {m.name.lstrip("./"): m for m in data.getmembers()}
    return list(zip(*(data.extractfile(by[n]).read().decode().splitlines() for n in names)))


def tatoeba_tests():
    """The Tatoeba Challenge test set of the pair, from Helsinki-NLP: the first translation of each sentence."""
    data = tarfile.open(fileobj=io.BytesIO(get(
        "https://object.pouta.csc.fi/Tatoeba-Challenge-devtest/test-v2021-08-07.tar")))
    a, b = ISO[SRC], ISO[TGT]
    pairs = []
    for m in data.getmembers():
        if re.search(rf"/({a}-{b}|{b}-{a})/test\.txt$", m.name):
            for line in data.extractfile(m).read().decode().splitlines():
                parts = line.split("\t")
                if len(parts) >= 4:
                    one, two = (parts[2], parts[3]) if parts[0].startswith(a) else (parts[3], parts[2])
                    pairs.append((one, two))
    if not pairs:  # Slovak has none: translations added to Tatoeba since April 2022, which no published model has seen
        pairs = human(f"{SRC}-{TGT}", since="2022-04-01")
    seen, kept = set(), []
    for s, t in pairs:
        if s not in seen:
            seen.add(s)
            kept.append((s, t))
    random.Random(0).shuffle(kept)
    return kept


# ---- sentences of the source language ----

SPLIT = re.compile(r'(?<=[.!?…])["»”\')]*\s+(?=[¿¡"«“(\-–—]*[A-ZÁÉÍÓÚÑÜÄÖÅÀÈÇÒÏČĎĽŇŠŤŽÝÔА-ЯІЇЄҐ])')


def usable(s):
    n = len(s.split())
    letters = sum(c.isalpha() or c.isspace() for c in s)
    return (2 <= n <= 60 and 4 <= len(s) <= 400 and letters >= 0.8 * len(s) and s[-1] in ".!?…"
            and not re.search(r"https?:|www\.|@|[|{}<>\\_=]|\.\.\.\.", s) and (s[0].isupper() or s[0] in '¿¡"«“-—'))


def web(limit, short_share=0.45):
    """FineWeb-2 or FineWeb (ODC-By 1.0), read by range requests; short sentences are over-represented on purpose."""
    import pyarrow.parquet as pq
    from huggingface_hub import HfFileSystem
    fs = HfFileSystem()
    if SRC == "en":
        folder = f"datasets/HuggingFaceFW/fineweb@{pinned('datasets/HuggingFaceFW/fineweb')}/data/CC-MAIN-2024-10"
    else:
        folder = f"datasets/HuggingFaceFW/fineweb-2@{pinned('datasets/HuggingFaceFW/fineweb-2')}/data/{FLORES[SRC]}/train"
    short, long, seen = [], [], set()
    want_short = int(limit * short_share)
    for path in sorted(fs.ls(folder, detail=False)):
        with fs.open(path, block_size=16 << 20) as f:
            for batch in pq.ParquetFile(f).iter_batches(2000, columns=["text"]):
                for text in batch.column("text").to_pylist():
                    for line in text.split("\n"):
                        taken = 0
                        for s in SPLIT.split(line):
                            s = re.sub(r"\s+", " ", s).strip()
                            if s in seen or not usable(s):
                                continue
                            small = len(s.split()) <= 10
                            if small and len(short) >= want_short or not small and taken >= 6:
                                continue
                            taken += 1
                            seen.add(s)
                            (short if small else long).append(s)
                if len(short) + len(long) >= limit or len(long) >= limit * (1 - short_share) and len(short) >= want_short:
                    return short + long[: limit - len(short)]
    return short + long


def tatoeba():
    """Sentences people wrote for learners (CC BY 2.0 FR)."""
    code = ISO[SRC]
    raw = bz2.decompress(get(f"https://downloads.tatoeba.org/exports/per_language/{code}/{code}_sentences.tsv.bz2"))
    return [line.split("\t")[2] for line in raw.decode().splitlines() if line.count("\t") >= 2]


def common_voice():
    """The prompts of Common Voice 17 (CC0)."""
    found, base = set(), hub("datasets/fsicoli/common_voice_17_0")
    for split in ("train", "validated", "other"):
        try:
            table = get(f"{base}/transcript/{SRC}/{split}.tsv").decode()
        except Exception as e:
            print("common voice", split, e, flush=True)
            continue
        rows = [line.split("\t") for line in table.splitlines()]
        at = rows[0].index("sentence")
        found.update(r[at].strip() for r in rows[1:] if len(r) > at)
    return sorted(found)


def assistant():
    """What people wrote to and as an assistant: OpenAssistant 2 (Apache-2.0)."""
    raw = gzip.decompress(get(f"{hub('datasets/OpenAssistant/oasst2')}/2023-11-05_oasst2_all.messages.jsonl.gz"))
    found = []
    for line in raw.decode().splitlines():
        m = json.loads(line)
        if m.get("lang") == SRC:
            for part in m["text"].split("\n"):
                found += [re.sub(r"\s+", " ", s).strip() for s in SPLIT.split(part)]
    return found


def grams(text):
    w = words(text)
    return {tuple(w)} if len(w) < 4 else {tuple(w[i:i + 4]) for i in range(len(w) - 3)}


def lower_nouns(people):
    """Whether a German text writes a noun in lower case, as the teacher does for whole sentences in about 1 % of them. The
    nouns are the words [people] nearly always capitalize inside a sentence."""
    word = re.compile(r"[A-Za-zÄÖÜäöüß]+")
    upper, lower = {}, {}
    for text in people:
        for w in word.findall(text)[1:]:
            count = upper if w[0].isupper() else lower
            count[w.lower()] = count.get(w.lower(), 0) + 1
    nouns = {w for w, n in upper.items() if n >= 20 and lower.get(w, 0) <= 0.02 * n}
    return lambda text: any(w[0].islower() and w in nouns for w in word.findall(text)[1:])


def human(pair, before="2022-04-01", since=None):
    """Translations people wrote for each other's sentences on Tatoeba (CC BY 2.0 FR), without those of the tests and without
    any added since [before]: newer ones are a test that neither the published models nor the students have seen. With
    [since], only those whose two sentences were both added after it."""
    global SRC, TGT
    SRC, TGT = pair.split("-")
    a, b = ISO[SRC], ISO[TGT]
    base = "https://downloads.tatoeba.org/exports/per_language"
    read = lambda name: (line.split("\t") for line in bz2.decompress(get(f"{base}/{name}.tsv.bz2")).decode().splitlines())
    right = (lambda day: day >= since) if since else (lambda day: day < before)
    text = [{r[0]: r[2] for r in read(f"{c}/{c}_sentences_detailed") if len(r) > 4 and right(r[4][:10])} for c in (a, b)]
    if since:
        return [(text[0][x], text[1][y]) for x, y in read(f"{a}/{a}-{b}_links") if x in text[0] and y in text[1]]
    tests = [x for split in ("dev", "devtest") for x in flores(split)] + tatoeba_tests()
    banned = [set().union(*(grams(x[side]) for x in tests)) for side in (0, 1)]  # one sentence has many translations
    found = [(text[0][x], text[1][y]) for x, y in read(f"{a}/{a}-{b}_links") if x in text[0] and y in text[1]]
    kept = [(s, t) for s, t in found if not grams(s) & banned[0] and not grams(t) & banned[1]]
    print(pair, len(found), "human translations,", len(kept), "not like a test sentence", flush=True)
    return kept


def mounted(name):
    """Files of the mounted runs, and pairs.tsv.gz of this one, when it taught before it trains."""
    here = [OUT / name] if name == "pairs.tsv.gz" and (OUT / name).exists() else []
    return here + sorted(Path("/kaggle/input").rglob(name))


def backwards(pair):
    """Pairs of the opposite direction, REVERSED=mt-es-pairs for English -> Spanish, turned round: the target side is what
    people wrote and the source side the teacher's translation. Without Tatoeba, where the newest tests come from (but see SCARCE), and
    without any pair that shares four words in a row with a test sentence, on either side."""
    global SRC, TGT
    found = [p for p in mounted("pairs.tsv.gz") if REVERSED and REVERSED in str(p)]
    if not found:
        return []
    SRC, TGT = pair.split("-")
    tests = [x for split in ("dev", "devtest") for x in flores(split)] + tatoeba_tests()
    banned = [set().union(*(grams(x[side]) for x in tests)) for side in (0, 1)]
    kept, read = [], 0
    for path in found:
        with gzip.open(path, "rt", encoding="utf-8") as f:
            for line in f:
                kind, t, s = line.rstrip("\n").split("\t")
                read += 1
                if ((kind != "tatoeba" or SCARCE & {SRC, TGT}) and "⁇" not in line
                        and not grams(s) & banned[0] and not grams(t) & banned[1]):
                    kept.append((s, t))
                if LIMIT and len(kept) >= 20 * LIMIT:
                    break
    print(pair, read, "pairs turned round,", len(kept), "kept, for example", kept[:2], flush=True)
    return kept


def collect():
    install("huggingface_hub", "pyarrow")
    started = time.time()
    tests = [x for split in ("dev", "devtest") for x in flores(split)] + tatoeba_tests()[:5000]
    banned = set().union(*(grams(s) for s, _ in tests))
    limit = LIMIT or COUNT
    pool = {}
    for name, texts in (("tatoeba", tatoeba()), ("voice", common_voice()), ("assistant", assistant())):
        before = len(texts)
        for s in texts[: LIMIT or None]:
            if 1 <= len(s.split()) <= 60 and len(s) <= 400 and "\t" not in s and not grams(s) & banned:
                pool.setdefault(s, name)
        print(name, before, "sentences, in the pool now", len(pool), f"{(time.time() - started) / 60:.0f} min", flush=True)
    for s in web(300 if LIMIT else max(0, limit - len(pool))):
        if not grams(s) & banned:
            pool.setdefault(s, "web")
    items = list(pool.items())
    random.Random(1).shuffle(items)
    with gzip.open(OUT / "sentences.tsv.gz", "wt", encoding="utf-8", compresslevel=3) as f:
        f.writelines(f"{name}\t{s}\n" for s, name in items)
    for name in ("tatoeba", "voice", "assistant", "web"):
        some = [s for s, n in items if n == name]
        print(name, len(some), "sentences", round(sum(len(s.split()) for s in some) / max(1, len(some)), 1), "words", some[:6], flush=True)
    print("COLLECTING-DONE", len(items), f"{(time.time() - started) / 60:.0f} min", flush=True)


def load_cuda():
    """The CUDA 12 libraries CTranslate2 is built for, whatever the machine's PyTorch uses."""
    import ctypes
    try:
        ctypes.CDLL("libcublas.so.12")
    except OSError:
        install("nvidia-cublas-cu12", "nvidia-cudnn-cu12==9.*")
        import site
        for folder in site.getsitepackages():
            for lib in ("cublas/lib/libcublasLt.so.12", "cublas/lib/libcublas.so.12", "cudnn/lib/libcudnn.so.9"):
                if (Path(folder) / "nvidia" / lib).exists():
                    ctypes.CDLL(str(Path(folder) / "nvidia" / lib), mode=ctypes.RTLD_GLOBAL)


def teach():
    install("ctranslate2>=4.6", "sentencepiece", "sacrebleu==2.6.0")
    load_cuda()
    import ctranslate2
    import sentencepiece
    from huggingface_hub import snapshot_download
    _, _, teacher, tag = MODELS[PAIR]
    if teacher.endswith(".zip"):
        folder = "/tmp/marian"
        urllib.request.urlretrieve(teacher, "/tmp/teacher.zip")
        checked(teacher, Path("/tmp/teacher.zip"))
        zipfile.ZipFile("/tmp/teacher.zip").extractall(folder)
        convert = ["ct2-opus-mt-converter", "--model_dir", folder]
    else:
        folder = snapshot_download(f"Helsinki-NLP/{teacher}", revision=pinned(f"Helsinki-NLP/{teacher}"), ignore_patterns=["*.h5", "*.zip", "*.npz"])
        convert = ["ct2-transformers-converter", "--model", folder]
    subprocess.run([*convert, "--output_dir", "/tmp/teacher", "--force"], check=True)
    cuda = ctranslate2.get_cuda_device_count()
    print("CTranslate2 sees", cuda, "GPUs", flush=True)
    translator = ctranslate2.Translator(
        "/tmp/teacher", device="cuda" if cuda else "cpu", device_index=list(range(cuda)) if cuda else 0,
        compute_type="int8_float16" if cuda else "int8", **({} if cuda else {"inter_threads": os.cpu_count(), "intra_threads": 1}))
    spm = [sentencepiece.SentencePieceProcessor(f"{folder}/{n}.spm") for n in ("source", "target")]
    head = [tag.strip()] if tag else []
    chosen, tokens = int(os.environ.get("BEAM", 2)), 6144

    def translate(texts, beam):
        found = translator.translate_batch(
            [head + p + ["</s>"] for p in spm[0].encode(texts, out_type=str)], beam_size=beam, max_batch_size=tokens,
            batch_type="tokens", max_decoding_length=200,
            disable_unk=True)  # or it writes "unknown" where its pieces lack a sign, and the student learns to
        texts = [spm[1].decode(r.hypotheses[0]).strip() for r in found]
        if TGT == "ca":  # the teacher of English writes "instal.lació"
            texts = [re.sub(r"(?<=[lL])[.•‧](?=[lL])", "·", t.replace("’", "'")) for t in texts]
        return texts

    with gzip.open(mounted("sentences.tsv.gz")[0], "rt", encoding="utf-8") as f:
        items = [tuple(reversed(line.rstrip("\n").split("\t"))) for line in f]
    # MIX=voice:0.5,web:0.35 keeps that share of a kind of sentences, the same ones in every shard.
    mix = dict(x.split(":") for x in os.environ.get("MIX", "").split(",") if x)
    chance = random.Random(2)
    items = [x for x in items if chance.random() < float(mix.get(x[1], 1))]
    if not cuda:  # which size is fastest depends on the processor
        some, seconds = [s for s, _ in items[:1500]], {}
        for tokens in (6144, 2048, 1024, 512):
            at = time.time()
            translate(some, chosen)
            seconds[tokens] = time.time() - at
        tokens = min(seconds, key=seconds.get)
        print("sentences/s by batch size", {k: round(len(some) / v, 1) for k, v in seconds.items()}, flush=True)

    import sacrebleu
    texts = {}
    for name, pairs in (("flores", flores("devtest")), ("tatoeba", tatoeba_tests()[:2000])):
        for beam in (1, 2, 4) if "BEAM" not in os.environ else (chosen,):
            at = time.time()
            out = texts[f"teacher-{beam}|{name}"] = translate([s for s, _ in pairs[: LIMIT or None]], beam)
            score = sacrebleu.corpus_chrf(out, [[t for _, t in pairs[: LIMIT or None]]]).score
            print(f"teacher {name} beam {beam} chrF {score:.2f} {len(out) / (time.time() - at):.0f} sentences/s", flush=True)
            if score < 45:
                raise SystemExit("this teacher does not translate")
    (OUT / "texts-teacher.json").write_text(json.dumps(texts, ensure_ascii=False))

    # SHARD=0/2: every second sentence, so that kernels without a GPU, which have no weekly limit, can share the work.
    shard, shards = map(int, os.environ.get("SHARD", "0/1").split("/"))
    items = items[shard::shards][: LIMIT or None]
    # The sentences may have been collected for another pair, whose tests are others.
    tests = [x for split in ("dev", "devtest") for x in flores(split)] + tatoeba_tests()[:5000]
    if SCARCE & {SRC, TGT}:
        tests += human(PAIR, since="2022-04-01")
    banned = set().union(*(grams(s) for s, _ in tests))
    before = len(items)
    items = [x for x in items if not grams(x[0]) & banned]
    print(len(items), "sentences to translate,", before - len(items), "like a test sentence left out", flush=True)
    done, dropped, size = 0, 0, 50_000 if cuda else 5_000
    with gzip.open(OUT / "pairs.tsv.gz", "wt", encoding="utf-8", compresslevel=3) as f:
        for at in range(0, len(items), size):
            part = items[at: at + size]
            for (s, name), t in zip(part, translate([s for s, _ in part], chosen)):
                a, b = len(s), len(t)
                bad = (not t or b > 3 * a + 20 or a > 3 * b + 20 or "\t" in s + t or (s == t and a > 25)
                       or TGT == "uk" and re.search("[ыэёъ]", t.lower()))
                dropped += bool(bad)
                if not bad:
                    f.write(f"{name}\t{s}\t{t}\n")
            done += len(part)
            hours = (time.time() - STARTED) / 3600
            if at % (5 * size) == 0:
                print(f"{done} translated, {dropped} dropped, {hours * 60:.0f} min", flush=True)
            if hours > HOURS:
                break
    print("TEACHING-DONE", done, flush=True)


# ---- students ----

def encoded(job):
    """Token ids of a chunk of texts, as MarianTokenizer makes them."""
    import numpy as np
    import sentencepiece
    model, vocab, texts = job
    sp = sentencepiece.SentencePieceProcessor(model)
    known = json.loads(Path(vocab).read_text())
    unk, eos = known["<unk>"], known["</s>"]
    return [np.array([known.get(p, unk) for p in pieces][:127] + [eos], "int32") for pieces in sp.encode(texts, out_type=str)]


def translate_with(model, tokenizer, texts, device):
    import torch
    order = sorted(range(len(texts)), key=lambda i: len(texts[i]))
    out = [""] * len(texts)
    for at in range(0, len(order), 64):
        ids = order[at: at + 64]
        batch = tokenizer([texts[i] for i in ids], return_tensors="pt", padding=True, truncation=True, max_length=256).to(device)
        with torch.inference_mode(), torch.autocast(device.split(":")[0], dtype=torch.float16, enabled=device != "cpu"):
            found = model.generate(**batch, num_beams=1, do_sample=False, max_new_tokens=200)
        for i, t in zip(ids, tokenizer.batch_decode(found, skip_special_tokens=True)):
            out[i] = t
    return out


KEPT_LAYERS = {"short": [0, 5], "short3": [0, 2, 5]}


def student(name, device, tests, pair):
    """Fine-tunes one student on one GPU, in a process of its own. [name]: `tiny`, `base`, or `short` and `short3` for a base
    model that keeps two or three of its six decoder layers. A mounted folder <pair>-<name> or <name> of an earlier run is
    where it starts from, instead of the published model. `base+2` is `base` with HUMAN=2, whatever HUMAN says, in the folder
    base-human2, so that a kernel can try both; `base+2r` also gets the pairs of REVERSED, in base-human2-back."""
    from concurrent.futures import ProcessPoolExecutor

    import numpy as np
    import sacrebleu
    import torch
    from huggingface_hub import snapshot_download
    from transformers import MarianMTModel, MarianTokenizer

    torch.set_num_threads(1)
    base, tiny, _, _ = MODELS[pair]
    name, plus, extra = name.partition("+")
    turned = extra.endswith("r")
    repeat = int(extra.rstrip("r") or os.environ.get("HUMAN", 0))
    label = f"{name}-human{repeat}{'-back' if turned else ''}" if plus else name
    out = OUT / (label if pair == PAIR else f"{pair}-{label}")
    earlier = [p.parent for n in (f"{pair}-{name}", name) for p in mounted(f"{n}/model.safetensors")]
    published = f"Helsinki-NLP/{tiny if name == 'tiny' else base}"
    folder = str(earlier[0]) if earlier else snapshot_download(
        published, revision=pinned(published), ignore_patterns=["*.h5", "*.npz", "*.tflite"])
    print(pair, label, "starts from", folder, flush=True)
    tokenizer = MarianTokenizer.from_pretrained(folder)
    model = MarianMTModel.from_pretrained(folder, dtype=torch.float32)
    texts = {}

    def score(stage, kinds, count=None):
        model.eval()
        for kind in kinds:
            pairs = tests[kind][:count]
            out = translate_with(model, tokenizer, [s for s, _ in pairs], device)
            texts[f"{stage}|{kind}"] = out
            print(f"{pair} {label} {stage} {kind} chrF {sacrebleu.corpus_chrf(out, [[t for _, t in pairs]]).score:.2f}", flush=True)
        model.train()

    model.to(device)
    score("original", tests)
    if name in KEPT_LAYERS and not earlier:
        layers = model.model.decoder.layers
        model.model.decoder.layers = torch.nn.ModuleList([layers[i] for i in KEPT_LAYERS[name]])
        model.config.decoder_layers = len(KEPT_LAYERS[name])
        for i, layer in enumerate(model.model.decoder.layers):
            for attention in (layer.self_attn, layer.encoder_attn):
                if getattr(attention, "layer_idx", None) is not None:
                    attention.layer_idx = i

    paths = [p for p in mounted("pairs.tsv.gz") if f"mt-{pair.replace('-', '')}-pairs" in str(p)]  # every shard
    paths = paths or [p for p in mounted("pairs.tsv.gz") if REVERSED is None or REVERSED not in str(p)]
    print(pair, label, "reads", *paths, flush=True)
    back = backwards(pair) if turned else []
    if not paths and not back:
        raise SystemExit("no pairs.tsv.gz: mount the teaching kernel")
    sources, targets, kinds = [], [], []
    for path in paths:
        with gzip.open(path, "rt", encoding="utf-8") as f:
            for line in f:
                if "⁇" in line:  # the "unknown" of a teacher: the tokenizer makes two question marks of it
                    continue
                kind, s, t = line.rstrip("\n").split("\t")
                sources.append(s); targets.append(t); kinds.append(kind)
                if LIMIT and len(sources) >= 20 * LIMIT:
                    break
    # HUMAN=4: people's translations of everyday sentences, four times each, instead of the teacher's. A teacher can be
    # worse than the published model on those: English -> Ukrainian lost 2.8 chrF points on them.
    if repeat:
        extra = human(pair)[: 200 if LIMIT else None] * repeat
        scarce, known = bool(SCARCE & set(pair.split("-"))), {s for s, _ in extra}
        rest = [(s, t) for s, t, k in zip(sources, targets, kinds) if k != "tatoeba" or scarce and s not in known]
        if pair.endswith("-de"):
            wrong = lower_nouns([t for _, t in extra[: len(extra) // repeat]])
            before = len(rest)
            rest = [x for x in rest if not wrong(x[1])]
            print(pair, label, before - len(rest), "of", before, "pairs dropped for lower-case nouns", flush=True)
        sources, targets = map(list, zip(*rest, *extra))
    if back:
        sources += [s for s, _ in back]; targets += [t for _, t in back]
    with ProcessPoolExecutor(2) as pool:
        ids = []
        for spm, side in (("source.spm", sources), ("target.spm", targets)):
            chunks = [(f"{folder}/{spm}", f"{folder}/vocab.json", side[i: i + 20_000]) for i in range(0, len(side), 20_000)]
            ids.append([x for part in pool.map(encoded, chunks) for x in part])
    check = tokenizer(sources[:200], text_target=targets[:200])
    for k in range(len(check["labels"])):
        if len(check["input_ids"][k]) <= 128:
            assert check["input_ids"][k] == ids[0][k].tolist(), (sources[k], check["input_ids"][k], ids[0][k])
        if len(check["labels"][k]) <= 128:
            assert check["labels"][k] == ids[1][k].tolist(), targets[k]
    # A letter the target's pieces lack would teach the student to write "unknown" in names.
    unknown = json.loads(Path(f"{folder}/vocab.json").read_text())["<unk>"]
    known = [i for i, y in enumerate(ids[1]) if unknown not in y]
    ids = [[side[i] for i in known] for side in ids]
    print(pair, label, len(sources), "pairs read,", len(known), "used", flush=True)
    del sources, targets

    size = np.array([max(len(a), len(b)) for a, b in zip(*ids)])
    budget = int(os.environ.get("TOKENS", 12_000 if name == "tiny" else 6_000))
    accumulate = 1 if name == "tiny" else 2
    rng = np.random.default_rng(0)

    def batches():
        while True:
            order = rng.permutation(len(size))
            for block in np.array_split(order, max(1, len(order) // 50_000)):
                block = block[np.argsort(size[block], kind="stable")]
                groups, group, longest = [], [], 0
                for i in block:
                    longest = max(longest, size[i])
                    if group and longest * (len(group) + 1) > budget:
                        groups.append(group); group, longest = [], size[i]
                    group.append(i)
                groups.append(group)
                for g in rng.permutation(len(groups)):
                    yield groups[g]

    pad, first = model.config.pad_token_id, model.config.decoder_start_token_id
    for p in model.modules():
        if isinstance(p, torch.nn.Dropout):
            p.p = 0.0
    model.config.dropout = model.config.attention_dropout = model.config.activation_dropout = 0.0
    for layer in [*model.model.encoder.layers, *model.model.decoder.layers, model.model.encoder, model.model.decoder]:
        layer.dropout = 0.05
    model.train()
    peak = float(os.environ.get("RATE", 3e-4 if name == "tiny" else 1e-4))
    optimizer = torch.optim.AdamW([p for p in model.parameters() if p.requires_grad], lr=peak, betas=(0.9, 0.98), weight_decay=0.0)
    scaler = torch.amp.GradScaler("cuda", enabled=device != "cpu")
    average = {k: v.detach().clone() for k, v in model.state_dict().items()}
    began, step, micro, total, told = time.time(), 0, 0, 0.0, time.time()
    for group in batches():
        done = (time.time() - began) / 3600 / HOURS
        if done >= 1 or LIMIT and step >= STEPS:
            break
        width = [max(len(side[i]) for i in group) for side in ids]
        x = np.full((len(group), width[0]), pad); y = np.full((len(group), width[1]), pad)
        for r, i in enumerate(group):
            x[r, : len(ids[0][i])] = ids[0][i]; y[r, : len(ids[1][i])] = ids[1][i]
        x, y = torch.from_numpy(x).to(device), torch.from_numpy(y).to(device)
        start = torch.cat([torch.full_like(y[:, :1], first), y[:, :-1]], 1)
        # The start token is the padding token: the mask comes from the lengths, not from the ids.
        mask = torch.cat([torch.ones_like(y[:, :1]), (y[:, :-1] != pad).long()], 1)
        with torch.autocast(device.split(":")[0], dtype=torch.float16, enabled=device != "cpu"):
            logits = model(input_ids=x, attention_mask=(x != pad).long(), decoder_input_ids=start,
                           decoder_attention_mask=mask, use_cache=False).logits
        loss = torch.nn.functional.cross_entropy(logits.float().flatten(0, 1), y.flatten(), ignore_index=pad, label_smoothing=0.0)
        scaler.scale(loss / accumulate).backward()
        micro += 1; total += loss.item()
        if micro % accumulate:
            continue
        rate = peak * min(1, (step + 1) / (10 if LIMIT else 1000)) * max(0.02, 0.5 * (1 + math.cos(math.pi * min(1, done))))
        for g in optimizer.param_groups:
            g["lr"] = rate
        scaler.unscale_(optimizer)
        torch.nn.utils.clip_grad_norm_(model.parameters(), 1.0)
        scaler.step(optimizer); scaler.update(); optimizer.zero_grad(set_to_none=True)
        step += 1
        if step % 20 == 0:  # the mean of the last 10,000 steps or so
            keep = min(0.998, step / (step + 200))
            with torch.no_grad():
                for k, v in model.state_dict().items():
                    if v.is_floating_point():
                        average[k].mul_(keep).add_(v, alpha=1 - keep)
        if LIMIT and step % 50 == 0:
            print(f"{pair} {label} step {step} loss {total / micro:.4f}", flush=True)
            micro, total = 0, 0.0
        if time.time() - told > 900:
            told = time.time()
            print(f"{pair} {label} step {step} loss {total / micro:.4f} {(time.time() - began) / 60:.0f} min", flush=True)
            micro, total = 0, 0.0
            score("running", ["flores-dev", "tatoeba-dev"], 300)
    model.load_state_dict(average)
    print(pair, label, "steps", step, flush=True)
    score("tuned", tests)
    model.save_pretrained(out)
    for file in ("source.spm", "target.spm", "vocab.json", "tokenizer_config.json"):
        (out / file).write_bytes(Path(f"{folder}/{file}").read_bytes())
    (OUT / f"texts-{out.name}.json").write_text(json.dumps(texts, ensure_ascii=False))


def train():
    install("sentencepiece", "sacremoses", "sacrebleu==2.6.0")
    import multiprocessing

    import torch
    global SRC, TGT
    jobs = []
    for n in os.environ.get("STUDENTS", "tiny,short").split(","):  # tiny,short of PAIR, or de-en:short,en-de:short
        pair, _, name = n.rpartition(":")
        jobs.append((name, pair or PAIR))
    tests = {}
    for pair in {p for _, p in jobs}:
        SRC, TGT = pair.split("-")
        everyday = tatoeba_tests()
        cut = 2000 if len(everyday) >= 2500 else len(everyday) * 4 // 5  # Catalan has about 1,500
        tests[pair] = {"flores": flores("devtest"), "tatoeba": everyday[:cut], "flores-dev": flores("dev"),
                       "tatoeba-dev": everyday[cut: cut + 1000]}
        if LIMIT:
            tests[pair] = {k: v[:LIMIT] for k, v in tests[pair].items()}
        (OUT / f"tests-{pair}.json").write_text(json.dumps(tests[pair], ensure_ascii=False))
    gpus = torch.cuda.device_count()
    context = multiprocessing.get_context("spawn")
    running = [context.Process(target=student, args=(n, f"cuda:{i % gpus}" if gpus else "cpu", tests[p], p))
               for i, (n, p) in enumerate(jobs)]
    for p in running:
        p.start()
        if not gpus or len(running) > gpus:
            p.join()
    for p in running:
        p.join()
    if any(p.exitcode for p in running):
        raise SystemExit("a student failed")
    print("TRAINING-DONE", flush=True)


if __name__ == "__main__":
    if STAGE == "teach+train":  # one kernel, so that it waits for a GPU only once; the teacher's process frees its memory
        subprocess.run([sys.executable, __file__], env={**os.environ, "ONLY_STAGE": "teach"}, check=True)
        STAGE = "train"
    {"collect": collect, "teach": teach, "train": train}[STAGE]()
