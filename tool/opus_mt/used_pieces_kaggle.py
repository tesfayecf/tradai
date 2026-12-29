"""Finds which pieces of the source language's word list the app's base Opus-MT models write, on Kaggle's GPUs.

tool/opus_mt/trim.py cuts the rows a model never uses. The encoder gets only pieces of source.spm, but the decoder also writes
some that target.spm lacks, above all to spell names ("Fernández", "Erdoğan"). This translates COUNT real sentences a pair
(FineWeb and FineWeb-2, ODC-By 1.0; Tatoeba, CC BY 2.0 FR) with the published model and counts them.

PAIRS=es-en,en-uk,... Pushed by tool/kaggle.sh. Writes used_pieces.json: {pair: {piece: count}}.
"""
import collections
import importlib.util
import json
import os
import subprocess
import sys
import time
from pathlib import Path

COUNT = int(os.environ.get("COUNT", 400_000))
PAIRS = os.environ["PAIRS"].split(",")
WEB = dict(en="", es="spa_Latn", de="deu_Latn", uk="ukr_Cyrl", sk="slk_Latn", fr="fra_Latn", ru="rus_Cyrl", nl="nld_Latn")
ISO = dict(en="eng", es="spa", de="deu", uk="ukr", sk="slk", fr="fra", ru="rus", nl="nld")


def main(distill):
    subprocess.run([sys.executable, "-m", "pip", "install", "-q", "ctranslate2>=4.6", "sentencepiece"], check=True)
    distill.load_cuda()
    import ctranslate2
    import sentencepiece
    from huggingface_hub import snapshot_download
    distill.ISO.update(ISO); distill.FLORES.update({k: v for k, v in WEB.items() if v})
    texts, used = {}, {}
    gpus = ctranslate2.get_cuda_device_count()
    for pair in PAIRS:
        started = time.time()
        source, _ = pair.split("-")
        distill.SRC = source
        if source not in texts:
            texts[source] = distill.tatoeba()[: COUNT // 4] + distill.web(COUNT - COUNT // 4)
        folder = snapshot_download(f"Helsinki-NLP/opus-mt-{pair}", revision=pinned(f"Helsinki-NLP/opus-mt-{pair}"), ignore_patterns=["*.h5", "*.npz"])
        out = f"/tmp/ct2-{pair}"
        subprocess.run(["ct2-transformers-converter", "--model", folder, "--output_dir", out, "--force"], check=True)
        translator = ctranslate2.Translator(out, device="cuda" if gpus else "cpu", device_index=list(range(gpus)) if gpus else 0,
                                            compute_type="int8_float16" if gpus else "int8")
        spm = [sentencepiece.SentencePieceProcessor(f"{folder}/{n}.spm") for n in ("source", "target")]
        own = {spm[1].id_to_piece(i) for i in range(len(spm[1]))}
        count = collections.Counter()
        found = translator.translate_batch([p[:250] + ["</s>"] for p in spm[0].encode(texts[source], out_type=str)], beam_size=1,
                                           max_batch_size=8192, batch_type="tokens", max_decoding_length=200)
        for r in found:
            count.update(set(r.hypotheses[0]) - own)
        used[pair] = dict(count.most_common())
        some = [spm[1].decode(r.hypotheses[0]) for r in found[:: len(found) // 3]][:3]
        print(pair, len(found), "sentences;", len(count), "pieces outside target.spm, in", sum(count.values()), "places;",
              f"{sum(1 for v in count.values() if v == 1)} seen once; {(time.time() - started) / 60:.1f} min", list(count)[:12], some, flush=True)
        Path("/kaggle/working/used_pieces.json").write_text(json.dumps(used, ensure_ascii=False))
        del translator
    print("USED-DONE", flush=True)


if __name__ == "__main__":
    folder = Path("/tmp/distill_kaggle.py")  # tool/kaggle.sh pushes one file: the shared parts come from the repository
    subprocess.run(["curl", "-fsSL", "-o", str(folder), "https://raw.githubusercontent.com/tesfayecf/tradai/"
                    + os.environ.get("BRANCH", os.environ.get("COMMIT", "master")) + "/tool/opus_mt/distill_kaggle.py"], check=True)
    spec = importlib.util.spec_from_file_location("distill", folder)
    module = importlib.util.module_from_spec(spec)
    module.pinned, module.hub, module.checked = pinned, hub, checked  # of tool/training/kaggle_prelude.py
    os.environ.setdefault("PAIR", "es-en")
    spec.loader.exec_module(module)
    main(module)
