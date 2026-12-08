"""Word errors of an offline NeMo transducer when a long utterance is decoded in windows.

A prototype of `OfflineBufferedRecognizer(windowed: ...)` over the same sherpa-onnx decoder, to try
settings on a FLEURS test set before they go into the app (decision 0020). Audio arrives as the live
captions need it, a decode every 0.5 s of new audio; once the window is longer than TRIGGER seconds
the tokens with MARGIN seconds of audio after them are committed and the window starts CONTEXT seconds
before the first token that is not. The text is the committed tokens plus the last window's tokens,
joined where the window repeats the last committed tokens at the same moment. It prints the word
error rate of that and of decoding the whole utterance at once, and how much audio the final decode
covered in each case. See DEVELOP.md, "Benchmarks".

    python -I tool/bench/windowed_wer.py FLEURS_DIR LIMIT NEMO_PACK_DIR [TRIGGER MARGIN CONTEXT]

FLEURS_DIR is as for asr_bench.py; LIMIT uses the first LIMIT utterances in file name order; the
defaults are the app's: 8, 4 and 3 seconds.
"""
import csv
import sys
from pathlib import Path

import numpy as np
import sherpa_onnx
import soundfile as sf

sys.path.insert(0, str(Path(__file__).resolve().parent))
from asr_bench import edits, norm  # noqa: E402

RATE = 16000
STEP = 0.5            # seconds of new audio between caption decodes
TAIL_MATCH = 0.4      # seconds within which the committed tail must reappear
TAIL_TOKENS = (3, 2, 1)


def decoder(pack):
    r = sherpa_onnx.OfflineRecognizer.from_transducer(
        encoder=f"{pack}/encoder.int8.onnx", decoder=f"{pack}/decoder.int8.onnx",
        joiner=f"{pack}/joiner.int8.onnx", tokens=f"{pack}/tokens.txt", num_threads=2,
        model_type="nemo_transducer")

    def decode(samples):
        s = r.create_stream()
        s.accept_waveform(RATE, samples)
        r.decode_stream(s)
        return s.result.tokens, s.result.timestamps

    return decode


def seam(tokens, times, committed, last, until):
    """Index in `tokens` after the committed ones: the closest reappearance of the committed tail,
    else the first token at or after the committed time."""
    for k in TAIL_TOKENS:
        if len(committed) < k:
            continue
        tail, best = committed[-k:], None
        for i in range(len(tokens) - k + 1):
            if tokens[i:i + k] == tail:
                gap = abs(times[i + k - 1] - last)
                if gap <= TAIL_MATCH and (best is None or gap < best[0]):
                    best = (gap, i + k)
        if best:
            return best[1], True
    return next((i for i, t in enumerate(times) if t >= until - 0.04), len(tokens)), False


def windowed(decode, audio, trigger, margin, context):
    """The final text, the seconds the final decode covered, the seams and those without a match."""
    duration = len(audio) / RATE
    committed, last, until, start = [], 0.0, 0.0, 0.0
    seams = misses = 0
    for heard in list(np.arange(0.6, duration, STEP)) + [duration]:
        tokens, stamps = decode(audio[int(start * RATE):int(heard * RATE)])
        times = [start + t for t in stamps]
        first = 0
        if committed:
            first, matched = seam(tokens, times, committed, last, until)
            seams += 1
            misses += not matched
        if heard == duration:  # the final decode never commits
            return "".join(committed + tokens[first:]).strip(), (heard - start), seams, misses
        if heard - start > trigger:
            end = first
            while end < len(tokens) and times[end] < heard - margin:
                end += 1
            if end > first:
                committed += tokens[first:end]
                last = times[end - 1]
                until = times[end] if end < len(times) else heard - margin
                start = max(0.0, until - context)
    raise AssertionError("unreachable")


def main():
    fleurs, limit, pack, *settings = sys.argv[1:]
    trigger, margin, context = (float(x) for x in settings) if settings else (8.0, 4.0, 3.0)
    refs = {row[1]: row[3] for row in csv.reader(open(f"{fleurs}/test.tsv", encoding="utf-8"), delimiter="\t", quoting=csv.QUOTE_NONE)}
    wavs = sorted(p for p in Path(fleurs).rglob("*.wav") if p.name in refs)[:int(limit)]
    decode = decoder(pack)
    errors = {"whole": 0, "windowed": 0}
    words = covered_whole = covered_windows = seams = misses = 0
    for p in wavs:
        audio, rate = sf.read(p, dtype="float32")
        assert rate == RATE, f"{p} is not 16 kHz"
        ref = norm(refs[p.name])
        tokens, _ = decode(audio)
        errors["whole"] += edits(ref, norm("".join(tokens)))
        text, covered, n, m = windowed(decode, audio, trigger, margin, context)
        errors["windowed"] += edits(ref, norm(text))
        words += len(ref)
        covered_whole += len(audio) / RATE
        covered_windows += covered
        seams += n
        misses += m
    print(f"{len(wavs)} utterances, {words} words: whole {100 * errors['whole'] / words:.2f} % word errors, "
          f"windowed ({trigger:g} s / {margin:g} s / {context:g} s) {100 * errors['windowed'] / words:.2f} %; "
          f"{seams} seams, {misses} without a tail match; the final decodes covered "
          f"{covered_whole:.0f} s whole, {covered_windows:.0f} s windowed")


if __name__ == "__main__":
    main()
