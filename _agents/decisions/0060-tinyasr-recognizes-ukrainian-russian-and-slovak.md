# 0060: TinyASR recognizes Ukrainian, Russian and Slovak

- **Status:** Accepted
- **Date:** 2026-12-31

## Context

The owner asked to try two recognizers published lately, [TinyASR](https://github.com/dkaraush/tinyasr) and
[Peel Listen 1](https://huggingface.co/BananaPeelLabs/peel-listen-1), against the app's, and then to do whatever improves the quality of the models
(2026-12-31). Ukrainian was the least accurate language, and Slovak and Ukrainian wrote down the people nearby
([open questions](../memory/open-questions.md)).

## Decision

1. **Ukrainian, Russian and Slovak use TinyASR** (Apache-2.0): the packs `asr-tiny-ru-uk`, one model for both languages, and `asr-tiny-sk`. They replace
   `asr-uk-3`, `asr-ru` and `asr-sk`. The model is told the language of each utterance.
2. **English keeps Parakeet and Dutch its FastConformer.** Peel Listen 1 and TinyASR's Dutch model win on most recordings, but each loses on some (below), which
   [decision 0044](0044-recognizers-trained-with-people-talking-behind.md) does not allow.
3. **The models are downloaded from TinyASR's repository** at the commit whose source we build ([decision 0061](0061-tinyasr-is-a-sixth-library.md)), as the `.gz`
   files it publishes. They are unpacked into memory when the model loads.
4. **Nemotron is no longer offered for Ukrainian** on phones with 6 GB of memory or more, as it already was not for Russian and Slovak.
5. **They are run like the FastConformers:** live captions, windows of 8, 4 and 3 s, and 0.2 s of silence around each decode.

## Rationale

Word errors in % through the app's detector, segmenter and recognizer (`tool/bench/final_latency.dart`), with the paired bootstrap 95 % interval of the difference.
100 clips a condition, 150 of VoxPopuli, dialects and television. The first five rows are FLEURS, as in `tool/bench/conditions_kaggle.py`:

| | Ukrainian, before | Now | Difference | Russian, before | Now | Difference | Slovak, before | Now | Difference |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Clean | 23.8 | **6.3** | [−21.2, −13.9] | 14.1 | **8.9** | [−7.3, −3.2] | 10.9 | **6.5** | [−5.8, −3.1] |
| People talking, −10 dB | 49.7 | **19.0** | [−35.6, −26.0] | 30.9 | **24.6** | [−10.1, −2.4] | 36.8 | **14.2** | [−26.5, −19.0] |
| People talking, −5 dB | 88.9 | **50.2** | [−44.8, −32.7] | 55.1 | **47.8** | [−11.6, −2.7] | 61.3 | **37.5** | [−27.8, −19.8] |
| Noise of a place, −10 dB | 33.8 | **10.1** | [−27.4, −20.3] | 17.4 | **10.8** | [−9.0, −4.2] | 13.6 | **6.7** | [−8.6, −5.2] |
| Quiet voice | 28.2 | **9.9** | [−22.2, −14.3] | 16.5 | **11.6** | [−7.8, −2.2] | 13.1 | **7.4** | [−7.1, −4.2] |
| Common Voice | 9.7 | 8.7 | [−4.9, +2.4] | 6.3 | 8.5 ¹ | [+1.0, +3.4] | 14.8 | **6.2** | [−11.5, −5.7] |
| Short (Common Voice, under 2 s of speech) | 8.4 | 6.0 | [−6.4, +1.5] | 6.3 | 10.4 ¹ | [+2.5, +5.8] | 19.3 | **11.5** | [−14.9, −1.5] |
| Parliament (VoxPopuli) | | | | | | | 6.9 | **6.1** | [−1.7, −0.1] |
| Dialects | 64.8 | **40.6** | [−28.1, −20.3] | | | | | | |
| Television | 74.6 | **53.1** | [−26.8, −16.7] | | | | | | |

¹ 400 clips each. **Most of this is spelling, not hearing:** TinyASR writes "ё" where the references, and the old recognizer, write "е", and figures where they write words. With "ё" read as "е", and
without the clips with figures, Common Voice is 6.1 → 6.0 [−1.2, +1.0] and short 5.8 → 6.9 [−0.3, +2.4]; clean FLEURS, counted the same way, is 8.6 → 6.0 [−4.4, −0.9]. "ё" does not change the
translation: 54.42 chrF with it, 54.41 without.

**What reaches the listener:** the texts of FLEURS translated into English by the app's models, scored with chrF against the English recordings' texts (98 to 100 clips; a perfect
transcript gets 54.1 in Ukrainian, 57.2 in Russian and 61.6 in Slovak):

| | Ukrainian | Russian | Slovak |
| --- | --- | --- | --- |
| Clean | 46.8 → **52.2** [+2.9, +7.8] | 53.4 → 54.4 [−0.1, +2.2] | 56.5 → **57.9** [+0.4, +2.5] |
| People talking, −10 dB | 39.3 → **48.8** [+7.2, +11.7] | 46.9 → **50.6** [+1.5, +6.0] | 50.1 → **57.0** [+5.2, +8.6] |
| Noise of a place, −10 dB | 43.4 → **51.9** [+6.5, +10.6] | 51.7 → **53.7** [+0.6, +3.3] | 54.0 → **58.0** [+2.7, +5.2] |

- **The test recordings are not known to be in the training.** TinyASR's authors name YODAS v3 as its main source and list neither FLEURS nor Common Voice; what else
  they used is not published.
- **Time** (a server's processor, two threads): compute per second of speech 0.135 → 0.253 in Ukrainian, 0.142 → 0.242 in Russian and 0.036 → 0.239 in Slovak, whose recognizer
  was a streaming one; mean wait for the final text 18 → 25, 9 → 7 and 65 → 1 ms.
- **Nemotron** makes 17.6 % word errors on clean Ukrainian, 38.3 among people at −10 dB and 28.3 on short speech, against 6.3, 19.0 and 6.0.
- **The texts above** come from a prototype in the same pipeline; the app's own code gives the same on clean speech: 6.3 % in Ukrainian, 9.0 in Russian and 6.8 in Slovak.
- **Size:** 35 MB to download instead of 136 (Slovak 34 instead of 72), and about 55 MB of memory instead of 136 (Slovak 72).

## Alternatives considered

- **Peel Listen 1 for English**, 71 MB, against Parakeet: far better among people (19.8 → 12.7 at −10 dB, 41.7 → 23.5 at −5 dB), in meetings (20.9 → 13.3) and on the telephone (42.7 → 37.8),
  equal on clean, quiet, noisy, short and parliament speech. But **with the foreign accents of VoxPopuli it makes 27.7 % instead of 14.4** [+11.4, +15.4]: it writes only
  82 to 86 % of the words said, dropping openings, repetitions and sometimes a clause, also when it hears the whole clip at once (29.3 %). Many people speak English to a stranger as a second
  language. Translated into Spanish, its texts of FLEURS were as good as Parakeet's (clean +0.4 chrF [−0.2, +1.0]).
- **TinyASR for Dutch:** better on clean (17.1 → 12.6), noisy (20.3 → 13.4), quiet (20.3 → 13.5) and short speech (12.9 → 8.0) and on Common Voice (8.8 → 6.5), and translated into English (clean +2.8 chrF
  [+1.5, +4.2]). But worse on parliament speech (14.5 → 17.0 [+0.9, +4.2]) and among loud people (52.5 → 58.2 [+1.2, +10.4]), where it left 18 of 100 clips empty.
- **TinyASR for Italian:** far better among people (24.0 → 17.0 at −10 dB, 68.9 → 35.1 at −5 dB), but worse on Common Voice (4.5 → 6.8 [+0.5, +3.9]) and short speech (16.9 → 26.1 [+4.5, +14.5]).
- **TinyASR for English, French and Spanish:** no significant difference on clean, noisy or crowded FLEURS. For German it makes 20.9 % among people, against 17.3 of today's `asr-de-3` ([decision 0055](0055-a-german-recognizer-that-rehearses-what-it-knew.md)).
- **Our own release for the files**, as for our exports: this project cannot publish without the owner. It would protect against the repository going away.

## Consequences

- A phone with Ukrainian, Russian or Slovak downloads 34 to 35 MB again, and the app offers to delete the old packs.
- If TinyASR's repository goes away, these languages cannot be downloaded until the files are published elsewhere.
- **TinyASR can answer with nothing** where the older recognizers wrote something, mostly wrong: 12 of 150 clips of dialects, 3 to 9 of 100 among loud people, and 10 of 400 short Russian ones, such as a lone "нет" (the old recognizer 1).
  The screen then says it did not catch that.
- Slovak captions come from a recognizer that writes the whole utterance again, like the other languages', and take more processor time than before.
- Nothing is measured on a phone.
