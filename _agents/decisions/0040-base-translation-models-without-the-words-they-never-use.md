# 0040: Base translation models without the words they never use

- **Status:** Proposed
- **Date:** 2026-12-25

## Context

[Decision 0035](0035-quality-over-speed-for-recognizers-and-translation.md) chose base Opus-MT models where they
translate clearly better than the tiny ones, for four times the size: 19 of the app's packs are base models of 139 to
150 MB. On 2026-12-25 the project owner asked to improve the models "while preserving performance", and for smaller
translation models that are as good.

A base Opus-MT model has one table for the word pieces of both its languages: 57,800 to 65,000 rows of 512 numbers. Its
ONNX export holds that table three times (the encoder's input, the decoder's input and the decoder's output): about
100 MB of each pack. But the encoder only gets pieces of the source language and the decoder only writes those of the
target, about 32,000 each.

## Decision

1. **Every base translation model loses the rows its two languages do not use**, cut out of the 8-bit files by
   `tool/opus_mt/trim.py`. Every other number stays as it is.
2. **What stays**, besides the pieces of `source.spm` in the encoder and of `target.spm` in the decoder:
   - in the encoder, the entries made only of characters `source.spm` cannot spell ("ğ", "€"): the app looks those up as
     they are written;
   - in the decoder, every single Latin or Cyrillic letter, and every piece each model was seen to write although
     `target.spm` lacks it, in 400,000 sentences a pair (`tool/opus_mt/used_pieces_kaggle.py`, `used_pieces.json`).
3. **A pack then has a word list for each language**, `vocab.json` and `target_vocab.json`, which `MarianTranslator`
   already read. The packs keep their ids; the new files, in the release `models-5`, have other sizes, so a phone that
   has a pack downloads it again.

## Rationale

The request comes from the owner; the measurements chose what stays. All 19 packs were run through the app's own decoder
(`mt_bench.dart`) next to the shipped ones on the 1,012 sentences of FLORES-200 devtest:

| | Shipped | Trimmed |
| --- | --- | --- |
| Translations that differ | | **0 of 1,012, in each of the 19 packs** |
| Size of a pack | 139 to 150 MB | 99 to 104 MB |
| All 19 | 2,733 MB | 1,896 MB |
| Mean time a sentence, the two side by side on two cores each, mean over the packs | 186.8 ms | 177.4 ms (−5 %; from −12 to +2 % by pack) |

The time was measured with the first cut, which kept up to 9,000 fewer rows in the encoder; the later ones only add rows
to it, which cost no time.

**What stays was found by checking every sentence, not the score.** Cut to the two lists alone, Spanish → English kept its
chrF (−0.02 [−0.16, +0.13]) but changed 26 of 3,012 translations, most of them names: "Fernández" became "Fernandes" and
"Erdoğan" became "Erdoan". The base model writes pieces of the *Spanish* list to spell them. In 400,000 sentences it did so
in 14,714 places (120 pieces), Slovak → Spanish in 1,612, and the other 17 models in 0 to 142.

**Memory on a 4 GB phone** (520 MiB for the models of a pair). Of the 45 pairs, 18 now keep everything loaded instead of 16,
English–Spanish among them (481 MiB instead of 525), and none loads a recognizer at a change of speaker any more (six did).
English–Spanish downloads 484 MB instead of 531, Slovak–Ukrainian 734 instead of 912.

## Alternatives considered

- **Exporting the trimmed model again from its original weights:** the 8-bit rounding shifts slightly; the same chrF, but
  other translations.
- **Cutting to the two word lists only:** names lose letters (above).
- **The tiny models:** 37 MB, but 3.1 (FLORES) and 4.3 chrF points (Tatoeba) worse for Spanish → English.
- **A pack that counts as installed in either version**, so that nobody downloads the same translations again: more code
  for few people, as the app is not on Google Play yet ([roadmap](../../ROADMAP.md), step 6).

## Consequences

- The release `models-5` must exist before an app version with this change is released.
- 37 to 48 MB less to download, store and hold in memory for each direction with a base model.
- The token numbers of these models changed: `sentencepiece_test.dart` records the new ones, for the same pieces.
- A new base model needs its count of borrowed pieces before it is trimmed ([DEVELOP.md](../../DEVELOP.md)).
- Nothing is measured on a phone.
