"""Compares speech recognizers on a FLEURS test set, the way the app runs them.

A streaming model gets the audio in 100 ms chunks and 1.5 s of silence padding at the end (greedy
search, or a beam of 8 hypotheses for `streaming-beam`, which the app uses); an
offline model (Omnilingual CTC, NeMo transducer, NeMo Canary) re-decodes the buffered audio every 1.2 s of new
audio for the live caption and once more at the end, like OfflineBufferedRecognizer. All use 2
threads. It prints the word error rate (lower case, punctuation removed), the compute per second of
audio and the wait for the final text after the end of speech. See DEVELOP.md, "Benchmarks".

    python -I tool/bench/asr_bench.py FLEURS_DIR [LIMIT] KIND=PACK_DIR ...

KIND is `streaming` or `streaming-beam` (a streaming transducer; `streaming:sk=DIR` sets the
`language` option of a multilingual model such as Nemotron), `omnilingual`, `nemo` (an offline
NeMo transducer in the sherpa-onnx layout) or `canary:es=DIR` (an offline NeMo Canary model; the
option is the language it hears and writes). FLEURS_DIR holds a FLEURS test.tsv and the .wav files of its audio archive (any
subfolder); LIMIT, a number, uses only the first LIMIT utterances in file name order.
"""
import csv
import re
import sys
import time
from pathlib import Path

import numpy as np
import sherpa_onnx
import soundfile as sf

CHUNK = 0.1          # seconds of audio per microphone callback
PAD = 1.5            # silence the app appends after the end of speech
CAPTION_EVERY = 1.2  # the app re-decodes the Omnilingual buffer at most once per 1.2 s


def norm(text):
    text = re.sub(r"[^\w\s]", " ", text.lower())
    return text.split()


def edits(a, b):
    d = list(range(len(b) + 1))
    for i, x in enumerate(a, 1):
        prev, d[0] = d[0], i
        for j, y in enumerate(b, 1):
            prev, d[j] = d[j], min(d[j] + 1, d[j - 1] + 1, prev + (x != y))
    return d[len(b)]


def onnx(model_dir, name):
    """The int8 file of [name] if the pack has one (most do), else the plain one (Kroko)."""
    int8 = Path(model_dir) / f"{name}.int8.onnx"
    return str(int8 if int8.exists() else Path(model_dir) / f"{name}.onnx")


def streaming(model_dir, language=None, beam=False):
    r = sherpa_onnx.OnlineRecognizer.from_transducer(
        tokens=f"{model_dir}/tokens.txt", encoder=onnx(model_dir, "encoder"),
        decoder=onnx(model_dir, "decoder"), joiner=onnx(model_dir, "joiner"),
        num_threads=2, decoding_method="modified_beam_search" if beam else "greedy_search",
        max_active_paths=8, enable_endpoint_detection=False)

    def run(audio, sr):
        s = r.create_stream()
        if language:
            s.set_option("language", language)
        step = int(CHUNK * sr)
        busy = 0.0
        for i in range(0, len(audio), step):
            t0 = time.perf_counter()
            s.accept_waveform(sr, audio[i:i + step])
            while r.is_ready(s):
                r.decode_stream(s)
            busy += time.perf_counter() - t0
        t0 = time.perf_counter()  # end of speech: pad, finish, final text
        s.accept_waveform(sr, np.zeros(int(PAD * sr), dtype=np.float32))
        s.input_finished()
        while r.is_ready(s):
            r.decode_stream(s)
        text = r.get_result(s)
        final = time.perf_counter() - t0
        return text, busy + final, final

    return run


def offline(r):

    def decode(samples, sr):
        s = r.create_stream()
        s.accept_waveform(sr, samples)
        r.decode_stream(s)
        return s.result.text

    def run(audio, sr):
        busy = 0.0
        last = 0
        step = int(CHUNK * sr)
        for end in range(step, len(audio) + 1, step):  # live captions
            if end - last >= CAPTION_EVERY * sr:
                t0 = time.perf_counter()
                decode(audio[:end], sr)
                busy += time.perf_counter() - t0
                last = end
        t0 = time.perf_counter()
        text = decode(audio, sr)
        final = time.perf_counter() - t0
        return text, busy + final, final

    return run


def omnilingual(model_dir):
    return offline(sherpa_onnx.OfflineRecognizer.from_omnilingual_asr_ctc(
        model=f"{model_dir}/model.int8.onnx", tokens=f"{model_dir}/tokens.txt", num_threads=2))


def canary(model_dir, language):
    return offline(sherpa_onnx.OfflineRecognizer.from_nemo_canary(
        encoder=onnx(model_dir, "encoder"), decoder=onnx(model_dir, "decoder"),
        tokens=f"{model_dir}/tokens.txt", src_lang=language, tgt_lang=language, num_threads=2))


def nemo(model_dir):
    return offline(sherpa_onnx.OfflineRecognizer.from_transducer(
        encoder=f"{model_dir}/encoder.int8.onnx", decoder=f"{model_dir}/decoder.int8.onnx",
        joiner=f"{model_dir}/joiner.int8.onnx", tokens=f"{model_dir}/tokens.txt", num_threads=2,
        model_type="nemo_transducer", decoding_method="greedy_search"))


def system(spec):
    kind, model_dir = spec.split("=", 1)
    kind, _, language = kind.partition(":")
    factory = {"streaming": lambda d: streaming(d, language or None),
               "streaming-beam": lambda d: streaming(d, language or None, beam=True),
               "canary": lambda d: canary(d, language),
               "omnilingual": omnilingual, "nemo": nemo}[kind]
    return f"{kind} {Path(model_dir).name}", factory(model_dir)


def main():
    fleurs, *specs = sys.argv[1:]
    limit = int(specs.pop(0)) if specs and specs[0].isdigit() else None
    refs = {row[1]: row[3] for row in csv.reader(open(f"{fleurs}/test.tsv", encoding="utf-8"), delimiter="\t", quoting=csv.QUOTE_NONE)}
    wavs = sorted(p for p in Path(fleurs).rglob("*.wav") if p.name in refs)[:limit]
    systems = dict(system(spec) for spec in specs)
    audio_total = 0.0
    stats = {k: {"err": 0, "words": 0, "busy": 0.0, "final": []} for k in systems}
    samples = []
    for p in wavs:
        audio, sr = sf.read(p, dtype="float32")
        if audio.ndim > 1:
            audio = audio.mean(axis=1)
        audio_total += len(audio) / sr
        ref = norm(refs[p.name])
        row = [refs[p.name]]
        for name, run in systems.items():
            text, busy, final = run(audio, sr)
            hyp = norm(text)
            st = stats[name]
            st["err"] += edits(ref, hyp)
            st["words"] += len(ref)
            st["busy"] += busy
            st["final"].append(final)
            row.append(" ".join(hyp))
        samples.append(row)
    print(f"{len(wavs)} FLEURS test utterances, {audio_total:.0f} s of audio, {audio_total / len(wavs):.1f} s on average, 2 threads")
    for name, st in stats.items():
        f = np.array(st["final"]) * 1000
        print(f"{name:34s} WER {100 * st['err'] / st['words']:5.1f}%  compute {st['busy'] / audio_total:5.3f}× real time  "
              f"wait after speech ends: mean {f.mean():6.0f} ms, p90 {np.percentile(f, 90):6.0f} ms")
    for row in samples[:5]:
        print("REF ", row[0])
        for name, hyp in zip(systems, row[1:]):
            print(f"  {name:34s} {hyp}")


if __name__ == "__main__":
    main()
