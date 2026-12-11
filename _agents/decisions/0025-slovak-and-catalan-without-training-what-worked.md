# 0025: Improving Slovak without training: text for the voice, yes; punctuation and denoising, no

- **Status:** Accepted
- **Date:** 2026-12-11

## Context

The project owner asked for ways to improve Catalan and Slovak accuracy without training a model, and
to try three of them in order: text normalization before speech, punctuation for Slovak text, and an
audio front end. The Slovak voice is the weakest part of the app (round-trip word error rate above
20 %, [open questions](../memory/open-questions.md)). All numbers are from an x86 computer.

## Decision

- **Adopted:** `normalizeForSpeech` (`lib/pipeline/speech_text.dart`) writes out, for Slovak only,
  what espeak-ng reads wrongly, before the text goes to the voice: numbers written with groups of
  thousands or from ten thousand (`12 345`, `1000000`), whole numbers with a unit (`5 km`, `2 min`,
  with the right form: jeden kilometer, dva kilometre, päť kilometrov, dve minúty), decimals
  (`2,5` → dva celé päť) and abbreviations (`napr.`, `atď.`, `resp.`, `tj.`, `č.`, `Dr.`, `Ing.`, ...).
  The text shown on screen is not changed.
- **Not adopted:** punctuation restoration for Slovak with the Romance model, a denoiser (GTCRN,
  DPDFNet) in front of the recognizer, and level normalization in front of it.

## Rationale

**Normalization.** What espeak-ng's Slovak voice does, read from its phonemes (2026-12-11): it reads
`2024`, `15 eur`, `5 €`, `50 %`, `10:30` and `+421 900` correctly; it spells abbreviations letter by
letter (`napr.` → "en a pe er", `Dr.`, `tj.`, `č.`), drops "jeden" from `1000000`, reads the groups
of `12 345` without "tisíc", and says `km`, `kg` as letters. Round trip on 20 Slovak sentences with
numbers, units and abbreviations (synthesized, recognized with the Slovak recognizer, word errors
against the sentence as it should be read; 116 words): as written **47.4 %**, normalized **36.2 %**,
the same sentences written entirely in words **31.0 %** (the floor of this voice and recognizer). So
the normalization closes about two thirds of the gap. It changes nothing for sentences without these
items.

**Punctuation.** 150 FLEURS Slovak utterances, chrF of the English translation against the English
FLEURS sentence (`tool/bench/punct_translate.dart`, translation `mt-sk-en`):

| Text going into translation | as it is | with the Romance punctuation model |
| --- | --- | --- |
| the recognizer's text | **52.2** | 31.5 |
| the FLEURS transcript, lower case, no punctuation | 56.2 | 33.0 |
| the FLEURS text as written (punctuated, with capitals) | 60.5 | 34.0 |

The model was not trained on Slovak (nor is any model of the same author: the 47-language models
list Croatian, Polish and Serbian but not Slovak or Czech). It cuts words at the accented letters and
capitalizes at random, which halves the translation quality. Perfect punctuation would be worth about
4 chrF on the transcript (56.2 → 60.5), so a Slovak punctuation model is still the biggest text-side
gain, but it needs a model that knows Slovak.

**Audio front end.** 100 FLEURS Slovak utterances, word error rate (%) of the Slovak recognizer
(`tool/bench/noise_wer.py`; "babble" is three other utterances talking at once, the signal-to-noise
ratio is 10 or 5 dB; "gain" scales each utterance to a fixed level):

| Audio | raw | gain | GTCRN | GTCRN + gain | DPDFNet2 |
| --- | --- | --- | --- | --- | --- |
| clean | 9.7 | 9.7 | 10.7 | 10.2 | 10.5 |
| babble 10 dB | 29.3 | 30.2 | 34.9 | 34.7 | 31.5 |
| babble 5 dB | 49.7 | 48.3 | 60.5 | 58.4 | 55.1 |
| pink noise 5 dB | 32.7 | 27.1 | 30.4 | 30.4 | **24.3** |

The denoisers help only with steady noise (DPDFNet2 on pink noise: 32.7 → 24.3) and make the
recognition worse on clean speech and on other people talking, the case this app is for (a room, a
table). They also cost compute for every second of audio (GTCRN 0.027 and DPDFNet2 0.082 of real
time on this computer, 2 threads, before the recognizer). Level normalization gave mixed results, and
the per-utterance version tested cannot run on a stream; the gain it showed on pink noise may come
from how the test mixes the noise. None is worth the added risk.

## Alternatives considered

- **Hotwords, a language model for rescoring, a larger translation model for Catalan, int8 against
  float on the Slovak and Catalan models:** not tried; they are the next candidates
  ([open questions](../memory/open-questions.md)).
- **Pause-based or rule-based sentence splitting for Slovak:** not tried.
- **Other Slovak voices:** not tried; a better voice is the largest remaining gap.

## Consequences

- The speak worker passes the translation through `normalizeForSpeech` for every language; only
  Slovak has rules. The Slovak rules are for forms I could confirm (`dvadsaťdva kilogramov`, as
  `tridsaťtri rokov`); a native speaker should read `speech_text.dart` once.
- Round-trip scoring now has a recipe for text with numbers: score against the sentence as it should
  be read, not as it is written.
- The experiments' tools stay in `tool/bench/`: `punct_translate.dart`, `sk_punct_prep.py`,
  `noise_wer.py`.
