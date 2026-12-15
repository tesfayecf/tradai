# 0032: NVIDIA's FastConformer replaces Kroko for Spanish, French and German

- **Status:** Accepted; the split of a pair whose recognizers do not fit amended by [0035](0035-quality-over-speed-for-recognizers-and-translation.md)
- **Date:** 2026-12-12

## Context

The Kroko recognizers of Spanish, French and German were offered for non-commercial use only and
no licence was ever published for them
([decision 0027](0027-licences-of-the-models-and-native-libraries.md)). That blocked any
monetization (roadmap step 3a). The owner asked for a replacement: measure its speed and accuracy,
and do not replace Kroko if the replacement is not good enough (2026-12-12).

Candidates whose model card states a licence that allows commercial use, all in sherpa-onnx's
`asr-models` release or exportable with our own tool:

- **NVIDIA's monolingual FastConformer Hybrid Large PC models**, about 114 M parameters, CC BY 4.0:
  - `nvidia/stt_es_fastconformer_hybrid_large_pc`, trained on 1,424 h of Spanish;
  - `nvidia/stt_fr_fastconformer_hybrid_large_pc`;
  - `nvidia/stt_de_fastconformer_hybrid_large_pc`.

  They are the same architecture as English's Parakeet 110M and write punctuation and capitals.
  sherpa-onnx exports the Spanish and German ones; French exists only as a `.nemo` file.
- **NVIDIA's multilingual FastConformers:**
  - `stt_multilingual_fastconformer_hybrid_large_pc_blend_eu` (en, de, es, fr);
  - `stt_multilingual_fastconformer_hybrid_large_pc` (ten languages).

  They are published on NVIDIA's NGC catalog, not on Hugging Face.
- **`nvidia/canary-180m-flash`** (en, de, es, fr; CC BY 4.0), an encoder-decoder model.
- **`nvidia/parakeet-tdt-0.6b-v3`** (CC BY 4.0, 487 MB int8) and **Omnilingual 300M** (292 MB):
  more than the standard tier's listen share holds for one language. Omnilingual already lost to
  the Catalan Conformer by four times the errors
  ([decision 0016](0016-a-faster-recognizer-for-catalan.md)). Neither was measured again.

## Decision

1. **Spanish, French and German use NVIDIA's monolingual FastConformers** through the offline NeMo
   transducer path that English and Catalan use (`AsrModel.nemoTransducer`). Only the transducer
   branch of each hybrid model is used. The packs have new ids:
   - `asr-es-2`: sherpa-onnx's int8 archive
     `sherpa-onnx-nemo-fast-conformer-transducer-es-1424-int8`;
   - `asr-de-2`: sherpa-onnx's int8 archive
     `sherpa-onnx-nemo-transducer-stt_de_fastconformer_hybrid_large_pc-int8`;
   - `asr-fr-2`: our own export (`tool/nemo/export_transducer.py`, now able to export a hybrid
     model) of revision `c33feae0b85396ede1545f8aac5b3e78fa4371f0`, in the new release `asr-2`
     with its CC BY 4.0 text and `NOTICE.md`.

   Kroko is gone from the catalog.
2. **The three decode long utterances in windows**, with English's settings (8, 4 and 3 s,
   [decision 0021](0021-decode-long-english-utterances-in-windows.md)), and keep its caption share
   of a sixth.
3. **The memory plan keeps both recognizers before the speak isolate's second direction.** When a
   pair's recognizers do not fit in the listen share, `DeviceTier.budgetsFor` gives the listen
   isolate what they need, as long as the speak isolate keeps room for the larger of its two
   directions (`Catalog.directionNeed`: the route's translation models and the target's voice).
   Before, the speak isolate's whole need came first.

## Rationale

All measurements were made on the development machine (x86, sherpa-onnx 2.0.3, 2 threads), on the
FLEURS test sets. Word errors are counted in lower case without punctuation. Kroko runs as the app
ran it, with a beam of 8.

**First pass, 100 utterances per language.** Each line gives the word errors and the wait for the
final text in `asr_bench.py`, without anticipation. The three languages ran at the same time, so
compute is inflated alike for every model.

| Model | Spanish | French | German |
| --- | --- | --- | --- |
| Kroko (before) | 6.5 %, 59 ms | 12.5 %, 53 ms | 8.2 %, 40 ms |
| Monolingual FastConformer | 7.1 %, 210 ms | 11.4 %, 162 ms (our export) | 7.1 %, 250 ms |
| Multilingual blend_eu | 7.2 % | 11.2 % | 7.6 % |
| Multilingual, ten languages | 8.3 % | 14.4 % | 8.8 % |
| Canary 180M Flash | 6.6 %, 1019 ms | 9.5 %, 1071 ms | 7.0 %, 1141 ms |
| Catalan Conformer (`asr-ca`), on Spanish | 7.4 % (48 utterances, stopped) | | |

Canary is the most accurate, but it computes about 0.6 of real time, five times the
FastConformer, and takes a second to the final text. That is too slow for the timing the owner
asks to keep constant.

**Whole test sets** (Spanish 908 utterances, French 676, German 862). The ranges are bootstrap 95 %
intervals of the difference.

| | Kroko | FastConformer | Difference |
| --- | --- | --- | --- |
| Spanish word errors | 6.21 % | 6.90 % | +0.69 (+0.33 to +1.06) |
| French word errors | 11.42 % | 10.17 % | −1.24 (−1.80 to −0.72) |
| German word errors | 8.02 % | 7.57 % | −0.44 (−0.84 to −0.05) |

**Translation, which is what the person hears.** Each recognizer's text was translated to English
with the app's own translator (`punct_translate.dart`, plain). It was scored against FLEURS's
English sentences, which are the same sentences: chrF, then the difference with its interval.

| Source | Kroko | FastConformer | The reference transcript |
| --- | --- | --- | --- |
| Spanish → English | 52.45 | 52.32, −0.13 (−0.46 to +0.18) | 55.37 |
| French → English | 58.28 | 59.67, +1.38 (+0.80 to +1.97) | 65.09 |
| German → English | 61.95 | 62.15, +0.19 (−0.15 to +0.56) | 66.45 |

The Spanish model's extra word errors are mostly orthography. It often leaves out accents
("volveria", "reunion", "mas") and writes old contractions ("desta", "deste"). On 354 utterances,
removing accents from both texts brings it from 6.57 % to 6.11 % against Kroko's 5.64 %, and
"desta" → "de esta" brings it to 5.94 %. The translator does not mind: the translations are
equally good.

**Windows.** Measured with `windowed_wer.py` on 300 utterances, whole buffer → windows:

| Language | 8 / 4 / 3 s | 12 / 6 / 4 s |
| --- | --- | --- |
| Spanish | 6.73 → 6.98 % | 6.86 % |
| French | 10.72 → 10.85 % | 11.12 % |
| German | 7.65 → 7.92 % | 7.77 % |

Larger windows were not better on every language. With English's settings the cost is 0.13 to
0.27 points. French and German stay better than Kroko.

**The wait for the final text**, in the app's own pipeline (`final_latency.dart`). The sets are the
first 30 utterances ("sentences": 10.7 to 15 s on average) and the 30 shortest ("short turns": 4.5
to 6 s). Kroko ran from the commit before this change in a `git worktree`. Each cell is the mean in
ms with the p90 in brackets; ×8 multiplies every processing time, standing in for a slower device:

| | Kroko ×1 | FastConformer ×1 | Kroko ×8 | FastConformer ×8, whole | FastConformer ×8, windows |
| --- | --- | --- | --- | --- | --- |
| Spanish, sentences | 44 (75) | 0 (0) | 349 (589) | 192 (829) | **7 (34)** |
| Spanish, short turns | 42 (68) | 0 (0) | 340 (606) | 0 (0) | |
| French, sentences | 32 (58) | 9 (1) | 266 (419) | 284 (936) | **56 (185)** |
| French, short turns | 34 (35) | 0 (0) | 268 (301) | 16 (13) | |
| German, sentences | 37 (59) | 19 (1) | 295 (456) | 536 (1720) | **70 (309)** |
| German, short turns | 31 (52) | 0 (0) | 235 (396) | 0 (0) | |

Short turns do not reach the 8 s that starts the windows, so they are the same with them. The
offline models decode during the pause
([decision 0019](0019-final-text-without-waiting.md)). Their final text is ready when the detector
ends the utterance, and their first caption comes sooner: 145 to 490 ms against 830 to 880 ms.
Without windows a long sentence on a slow device does not fit in the pause, and German's p90
reached 1.7 s. With windows every mean and p90 is lower than Kroko's. They also compute more, 0.04
to 0.09 of real time against 0.02 to 0.03 at ×1, as English's Parakeet already does.

**Memory and download.** Each recognizer takes 136 MB in memory (Kroko: Spanish 156 MB, French and
German 71 MB). The downloads are 107 MB for Spanish and 108 MB for German, both archives, and
137 MB for French, as plain files like Catalan's. Loading one takes about 0.42 s, against 1.1 s
for Kroko's float files. Two of these recognizers take 272 MB against the standard tier's listen
share of 245 MB. With the old plan, the speak isolate's needs came first, so English–French and
English–German would have reloaded a recognizer every time the speaker changed. Those two pairs
needed 207 MB before.

The speak isolate already loads the next direction's models while its speaker talks
(`_preloadSpeech`). A recognizer, though, must be ready before the speech it hears. So the
recognizers now come first, as long as the larger direction still fits. Every pair then keeps
both recognizers loaded on the standard tier except French–German: its larger direction (French
→ English → German with its voice) takes 277 MB, which leaves 268 MB against 272.

**Round trips.** A synthesized sentence recognized again passed 3 times in 3 for each language
(new model tests for French and German): "Donde está la estación de tren.", "Où est la gare, s'il
vous plait?", "Wo ist der Bahnhof, bitte?".

## Alternatives considered

- **Keep Kroko:** not licensed for commercial use.
- **Canary 180M Flash:** the best word errors, but a second to the final text and five times the
  compute.
- **The multilingual blend_eu model for all three languages:** one 137 MB pack would serve a
  Spanish–French pair alone. It is equal on Spanish, 0.5 points worse on German, and its licence
  is stated only on NVIDIA's NGC catalog. Not used.
- **The Catalan–Spanish Conformer for Spanish:** 2.2 points more errors than Kroko (+1.1 to +3.6).
- **Parakeet 0.6B v3 and Omnilingual 300M:** too large for the standard tier.
- **Restoring Spanish accents** from the frequencies in the Spanish Opus-MT SentencePiece model
  (it knows "más" is far more common than "mas"): it covers common words but not rarer verb forms
  ("volvería"). It was not built, because the translations are equally good without it
  ([open questions](../memory/open-questions.md)).
- **Windows of 12 / 6 / 4 s:** less loss on Spanish and German, more on French, and a longer wait.
- **Raising the standard tier's budget** so that every pair fits: the 520 MB figure was never
  measured on a phone, and roadmap step 4 is where that happens.

## Consequences

- Spanish, French and German are licensed for any use (CC BY 4.0, credited on the licences page),
  which clears roadmap step 3a.
- French and German recognize better than before. Spanish makes 0.7 points more word errors,
  most of them missing accents that the captions show and the translation does not suffer from.
- The three show captions in steps of about 0.8 s, like English and Catalan, and the first one
  sooner. They use more compute while the person talks.
- Phones that had `asr-es`, `asr-fr` or `asr-de` download the new packs. The old ones are listed
  under "No longer used" ([decision 0029](0029-advice-before-large-downloads-and-removing-unused-packs.md)).
- Downloads grow for French (57 → 137 MB) and German (58 → 108 MB) and shrink for Spanish
  (124 → 107 MB). The largest pair, French–Slovak, is 842 MB.
- On the standard tier, a French–German conversation reloads a recognizer every time the speaker
  changes. In a pair that does not fit, the speak isolate reloads a translation model or a voice
  per turn while the person talks. Everything here is measured on x86 only; ARM is not.
