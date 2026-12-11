"""Prepares the texts of the Slovak punctuation experiment (decision 0025): the recognizer's text
(hyp), the FLEURS transcript in lower case (glow) and as written (graw), and the English FLEURS
sentences of the same ids (ref_en), one per line.

    python -I tool/bench/sk_punct_prep.py UTTERANCES OUT_DIR

Needs FLEURS Slovak in models/fleurs-sk and the FLEURS English `test.tsv` in models/fleurs-en (both
from the Hugging Face dataset google/fleurs, see DEVELOP.md), and the Slovak recognizer pack. Then,
for every text file T and mode in plain, punct:
`dart run tool/bench/punct_translate.dart models/tradai-packs mt-sk-en MODE T OUT`, and compare with ref_en.
"""
import csv
import sys
from pathlib import Path
import soundfile as sf
sys.path.insert(0, 'tool/bench')
from asr_bench import streaming, norm
fl = 'models/fleurs-sk'
rows = {r[1]: r for r in csv.reader(open(f'{fl}/test.tsv', encoding='utf8'), delimiter='\t', quoting=csv.QUOTE_NONE) if len(r) > 3}
en = {r[0]: r[2] for r in csv.reader(open('models/fleurs-en/test.tsv', encoding='utf8'), delimiter='\t', quoting=csv.QUOTE_NONE) if len(r) > 3}
wavs = sorted(p for p in Path(fl).rglob('*.wav') if p.name in rows and rows[p.name][0] in en)[:int(sys.argv[1])]
run = streaming('models/tradai-packs/asr-sk', beam=True)
hyp, glow, graw, ref = [], [], [], []
for p in wavs:
    audio, sr = sf.read(p, dtype='float32')
    if audio.ndim > 1: audio = audio.mean(axis=1)
    text = run(audio, sr)[0]
    r = rows[p.name]
    hyp.append(' '.join(norm(text)).replace('\n',' '))
    glow.append(r[3].strip()); graw.append(r[2].strip()); ref.append(en[r[0]].strip())
out = Path(sys.argv[2]); out.mkdir(parents=True, exist_ok=True)
for name, data in [('hyp', hyp), ('glow', glow), ('graw', graw), ('ref_en', ref)]:
    (out / f'{name}.txt').write_text('\n'.join(data) + '\n', encoding='utf8')
print(len(wavs), 'utterances')
print('HYP ', hyp[0]); print('GLOW', glow[0]); print('GRAW', graw[0])
