# 0015: Faster translation: a key/value cache, tiny models and direct pairs

- **Status:** Accepted; the Xenova models of point 4 superseded by [0033](0033-italian-dutch-russian-and-ukrainian.md), Spanish → English's tiny model replaced by a base model in [0035](0035-quality-over-speed-for-recognizers-and-translation.md)
- **Date:** 2026-12-07

## Context

On 2026-12-07 the project owner made Catalan, Spanish, English and Slovak the languages that must
work reliably, and asked to make the models faster
([decision 0013](0013-chinese-and-russian-are-no-longer-offered.md)). Translation was the slowest
step after Catalan and Slovak recognition, for three reasons:

- **No key/value cache.** The decoder had no past inputs
  ([decision 0006](0006-opus-mt-onnx-through-our-own-ffi.md)), so every new token re-ran the
  decoder over the whole prefix: the cost of a sentence grew with the square of its length.
- **Large models.** Every direction used a base Opus-MT model (about 74 M parameters, 113–139 MB in
  int8). The Xenova exports tie the output projection to the int8 embedding, which ONNX Runtime
  dequantizes and multiplies in floating point at every step.
- **Pivoting.** Catalan ↔ Spanish went through English: two models per direction, the errors of
  both, and four translation models in memory for one conversation.

Helsinki-NLP publishes tiny Opus-MT models (`opus-mt_tiny_*`: 6 encoder and 2 decoder layers,
d_model 256, Apache-2.0) for eng↔spa, eng↔cat and spa↔cat, in the same Marian format. There is no
tiny model with Slovak; `opus-mt-sk-es` (base, Apache-2.0) translates Slovak → Spanish directly,
and nothing small translates Spanish → Slovak.

Measured on the development machine with ONNX Runtime 1.32, 2 threads, greedy decoding as in the
app, int8 models (scratch benchmark in Python; chrF and BLEU with sacrebleu). Tatoeba test sets
(`Helsinki-NLP/Tatoeba-Challenge`, 300 random sentences and 40 of 15 words or more; 33 for en→ca)
for the first five rows, FLORES-200 devtest for Slovak → Spanish (200 random sentences, and 60 of
15 words or more):

| Direction | Before: mean ms short / long | chrF short / long | After | chrF short / long |
| --- | --- | --- | --- | --- |
| en → es | 215 / 1060 (Xenova base) | 75.7 / 73.7 | 6 / 19 (tiny) | 72.6 / 71.4 |
| es → en | 212 / 579 (Xenova base) | 75.4 / 71.4 | 6 / 14 (tiny) | 71.4 / 66.1 |
| en → ca | 35 / 138 (own base) | 62.6 / 61.9 | 5 / 15 (tiny) | 64.7 / 66.6 |
| ca → en | 33 / 103 (own base) | 64.5 / 61.5 | 5 / 11 (tiny) | 69.1 / 71.4 |
| es → ca | 229 / 654 (via English) | 67.3 / 66.8 | 6 / 16 (tiny, direct) | 80.8 / 85.6 |
| ca → es | 194 / 678 (via English) | 71.5 / 69.4 | 5 / 13 (tiny, direct) | 85.2 / 88.2 |
| sk → es | 78 / 93 (via English, cached) | 48.6 / 46.9 | 65 / 78 (base, direct) | 48.4 / 46.1 |

The key/value cache alone, on our base export of en → es (the architecture and export of the Slovak
models): 48 / 317 ms without, 26 / 83 ms with it, the same translations within rounding (chrF
76.5 / 73.2 and 76.7 / 73.6; dynamic int8 quantization of the activations makes the two paths differ
slightly). A merged decoder gave the same outputs as separate first-step and cached decoders, at the
same speed.

## Decision

1. **Cached greedy decoding.** Translation packs carry `decoder_model_merged_quantized.onnx`
   instead of `decoder_model_quantized.onnx`. `MarianTranslator` runs the first step without past
   key values (`use_cache_branch` false, empty past tensors) and every later step with only the
   newest token and the previous step's `present.*` outputs; the cross-attention entries come from
   the first step. The ONNX Runtime binding gained boolean inputs and empty tensors for this.
2. **Tiny models** for en ↔ es, en ↔ ca and the new direct es ↔ ca, exported by us.
3. **Direct Slovak → Spanish** with `opus-mt-sk-es`, exported by us. Spanish → Slovak still goes
   through English. en ↔ sk keep the base models, exported again with the merged decoder.
4. **French and German** keep the Xenova base exports, now their merged decoders, at fixed
   revisions.
5. **Exports and hosting.** `tool/opus_mt/export.py` takes a Hugging Face model id and writes the
   encoder and the merged decoder (opset 14, int8, untied output projection);
   `tool/opus_mt/reference.py` is the Python reference of the translation tests. Our exports are
   assets of a new GitHub release, `models-2`; `models-1` stays untouched for version 0.1.2 and
   earlier.
6. **Updating installed packs.** A pack counts as installed only when its `.installed` marker
   exists and every single-file source has the size the catalog gives. An older translation pack
   is therefore offered for download again after the update; only the changed files are
   downloaded, files the new version does not have are deleted, and the marker is removed first so
   an interrupted update does not count as installed.

## Rationale

- Speed: between English, Spanish and Catalan a sentence now translates in 5–20 ms on the
  development machine instead of 33–1060 ms, 7 to 56 times faster, before counting model loading;
  Slovak directions gain the cache (about 2–4 times).
- Quality: the tiny models are better than the base ones for Catalan, and direct Catalan ↔ Spanish
  is much better than the pivot (chrF +13 to +19). English → Spanish loses about 2–3 chrF points
  and Spanish → English 4–5; the owner chose the tiny model for English ↔ Spanish (shown the
  English → Spanish numbers) over our base re-export (chrF +1, 3–5 times slower, 147 MB per
  direction).
- Memory: the translation models of a conversation, against the 286 MB speak budget of a 4 GB
  phone (which also holds two voices): en–es 225 → 69 MB, en–ca 262 → 69 MB, ca–es 488 → 69 MB,
  sk–es 503 → 310 MB, ca–sk 540 → 347 MB, en–sk unchanged at 278 MB. Catalan–Spanish and
  Slovak–Spanish no longer reload four models on every turn.
- Slovak → Spanish direct: the same quality on FLORES as the route through English, 16 % faster,
  one model instead of two, and it no longer depends on English for this direction.
- The pinned Python versions in `tool/opus_mt/requirements.txt` produced every export.

## Alternatives considered

- **Cache only, keep the models:** the smallest change, but en ↔ es stayed at 140 / 460 ms with
  Xenova's tied output projection, and the memory of Catalan–Spanish did not change.
- **Our base re-export for en ↔ es:** the best English ↔ Spanish quality, 3–5 times slower than
  tiny and 147 MB per direction; the owner chose tiny.
- **Separate first-step and cached decoders:** the same speed, but two files and two sessions per
  direction.
- **Large multi-target models (`opus-mt-tc-bible-big-*-sla`) for Spanish → Slovak:** several times
  the size of a base model, and multi-target models need a target token the app no longer supports
  (decision 0013).
- **Beam search:** better translations at several times the cost; left open
  (`open-questions.md`).

## Consequences

- Translation packs change: phones update them on the next conversation that needs them (35 MB
  per tiny direction, 137–139 MB per Slovak one).
- The tiny models were trained largely on subtitles: they sometimes start a line with a dialogue
  dash (1 of 1,200 test sentences) and prefer short colloquial forms.
- Slovak–Spanish and Catalan–Slovak still exceed the speak budget of a 4 GB phone; tiny Slovak
  models, distilled from the `opus-mt-tc-big` Slovak models, would fix that but take days of
  computing on this machine.
- Every new export needs its reference outputs from `tool/opus_mt/reference.py` in the translator
  tests and its token ids in the tokenizer tests.
