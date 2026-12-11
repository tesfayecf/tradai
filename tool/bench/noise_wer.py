"""Word errors of the Slovak recognizer on speech with noise, with and without a denoiser or a level
normalization in front (decision 0025).

    python -I tool/bench/noise_wer.py UTTERANCES

Needs FLEURS Slovak in models/fleurs-sk (see DEVELOP.md, "Benchmarks"), the Slovak recognizer in
models/tradai-packs/asr-sk and the denoisers of the sherpa-onnx `speech-enhancement-models` release
in models/denoise (gtcrn_simple.onnx, dpdfnet2.onnx). The noise is made at a fixed seed: "babble" is
three other utterances talking at once, "pink" is pink noise; the level is the signal-to-noise ratio
in decibels. Prints one table of word error rates (%).
"""
import csv, sys, time
from pathlib import Path
import numpy as np, soundfile as sf, sherpa_onnx
sys.path.insert(0, 'tool/bench')
from asr_bench import streaming, norm, edits

N = int(sys.argv[1])
fl = 'models/fleurs-sk'
rows = {r[1]: r for r in csv.reader(open(f'{fl}/test.tsv', encoding='utf8'), delimiter='\t', quoting=csv.QUOTE_NONE) if len(r) > 3}
wavs = sorted(p for p in Path(fl).rglob('*.wav') if p.name in rows)[:N + 60]
def load(p):
    a, sr = sf.read(p, dtype='float32')
    assert sr == 16000
    return a.mean(axis=1) if a.ndim > 1 else a
audio = [load(p) for p in wavs]
test = list(range(N))
rng = np.random.default_rng(7)

def rms(x): return float(np.sqrt(np.mean(x ** 2) + 1e-12))
def mix(clean, noise, snr_db):
    if len(noise) < len(clean): noise = np.tile(noise, len(clean) // len(noise) + 1)
    noise = noise[:len(clean)]
    noise = noise * rms(clean) / rms(noise) / (10 ** (snr_db / 20))
    out = clean + noise
    return out * min(1.0, 0.95 / np.max(np.abs(out)))  # never clip
def pink(n):
    f = np.fft.rfft(rng.standard_normal(n)); k = np.arange(len(f)); k[0] = 1
    x = np.fft.irfft(f / np.sqrt(k), n); return x.astype(np.float32)
def babble(i):
    others = [audio[N + (i * 3 + j) % 60] for j in range(3)]
    n = max(len(o) for o in others)
    return sum(np.pad(o, (0, n - len(o))) / max(rms(o), 1e-6) for o in others).astype(np.float32)

def gain(x, target=0.1):  # level normalization to a fixed RMS, limited to +/-30 dB
    g = np.clip(target / rms(x), 0.03, 30); y = x * g
    return y * min(1.0, 0.95 / np.max(np.abs(y)))
def denoiser(model, kind):
    cfg = sherpa_onnx.OfflineSpeechDenoiserConfig(model=sherpa_onnx.OfflineSpeechDenoiserModelConfig(
        **({'gtcrn': sherpa_onnx.OfflineSpeechDenoiserGtcrnModelConfig(model=model)} if kind == 'gtcrn' else
           {'dpdfnet': sherpa_onnx.OfflineSpeechDenoiserDpdfNetModelConfig(model=model)}), num_threads=2))
    d = sherpa_onnx.OfflineSpeechDenoiser(cfg)
    def run(x):
        t0 = time.perf_counter(); out = np.array(d.run(x.tolist(), 16000).samples, dtype=np.float32)
        run.secs += time.perf_counter() - t0; run.audio += len(x) / 16000; return out
    run.secs = run.audio = 0.0; return run

asr = streaming('models/tradai-packs/asr-sk', beam=True)
systems = {
    'raw': lambda x: x,
    'gain': gain,
    'gtcrn': (g := denoiser('models/denoise/gtcrn_simple.onnx', 'gtcrn')),
    'gtcrn+gain': None,
    'dpdfnet2': (d2 := denoiser('models/denoise/dpdfnet2.onnx', 'dpdfnet')),
}
systems['gtcrn+gain'] = lambda x: gain(g(x))
conds = {'clean': lambda i, c: c,
         'babble 10 dB': lambda i, c: mix(c, babble(i), 10),
         'babble 5 dB': lambda i, c: mix(c, babble(i), 5),
         'pink 5 dB': lambda i, c: mix(c, pink(len(c)), 5)}
print(f'{N} FLEURS Slovak utterances; WER %, streaming Zipformer with beam search')
print(f'{"":14s}' + ''.join(f'{k:>10s}' for k in systems))
for cname, cf in conds.items():
    noisy = [cf(i, audio[i]) for i in test]
    line = f'{cname:14s}'
    for sname, sf_ in systems.items():
        err = words = 0
        for i in test:
            ref = norm(rows[wavs[i].name][3])
            hyp = norm(asr(sf_(noisy[i]), 16000)[0])
            err += edits(ref, hyp); words += len(ref)
        line += f'{100 * err / words:10.1f}'
    print(line, flush=True)
for n, d in [('gtcrn', g), ('dpdfnet2', d2)]:
    print(f'{n}: {d.secs / d.audio:.3f} x real time on this computer, 2 threads')
