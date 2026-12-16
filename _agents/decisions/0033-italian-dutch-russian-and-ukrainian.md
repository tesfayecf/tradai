# 0033: Italian, Dutch, Russian and Ukrainian, tiny models for French and German, and direct pairs

- **Status:** Accepted; German's tiny models replaced by base models in [0035](0035-quality-over-speed-for-recognizers-and-translation.md)
- **Date:** 2026-12-12

## Context

The app offered six languages: English, Spanish, Catalan and Slovak, which must work reliably, and
French and German. On 2026-12-12 the project owner asked to extend what the app can do without
degrading its performance, and then, from a proposal, chose:

- a first wave of four languages: Italian, Dutch, Russian (which
  [decision 0013](0013-chinese-and-russian-are-no-longer-offered.md) had dropped) and Ukrainian;
- the tiny Opus-MT models for French and German, "if possible", instead of the Xenova base models
  that [decision 0015](0015-faster-translation.md) kept;
- direct translation between two languages "even if it has slightly poorer performance", when it is
  faster and smaller than the route through English;
- the whole interface in every language of the app, not only the hints of a speaker panel
  ([decision 0030](0030-the-interface-in-the-languages-of-the-app.md) wrote it in six).

The performance principles of the proposal were: a new language stays in the size class of French
(a recognizer of about 130 MB, a tiny translation model each way, a 60 MB voice), and a route
through English costs a second decode. This was added ahead of the gate of roadmap step 9 (more
languages after retention is proven), at the owner's request.

All measurements below were made on the development machine (x86-64), not on a phone. Translation
was scored with chrF (sacrebleu 2.6.0) on the first 200 sentences of FLORES-200 devtest, with our
own decoder (`tool/bench/mt_bench.dart`, which also gives the mean time per sentence after one
warm-up sentence). Recognition was scored with the word error rate on 100 utterances of the FLEURS
test split of each language (`tool/bench/`).

## Decision

1. **Four new languages**, each with its own packs:

   | Language | Recognizer | Translation, to and from English | Voices |
   | --- | --- | --- | --- |
   | Italian | `asr-it`: `nvidia/stt_it_fastconformer_hybrid_large_pc` | tiny `eng-ita`, `ita-eng` | female `voice-it` (`it_IT-paola-medium`) |
   | Dutch | `asr-nl`: `nvidia/stt_nl_fastconformer_hybrid_large_pc` | tiny `eng-nld`, `nld-eng` | female `voice-nl` (`nl_BE-nathalie-medium`), male `voice-nl-male` (`nl_NL-pim-medium`) |
   | Russian | `asr-ru`: `nvidia/stt_ru_fastconformer_hybrid_large_pc` | tiny `eng-rus`, `rus-eng` | male `voice-ru-male` (`ru_RU-denis-medium`) |
   | Ukrainian | `asr-uk`: `nvidia/stt_ua_fastconformer_hybrid_large_pc` | base `opus-mt-en-uk`, `opus-mt-uk-en` (no tiny model exists) | female `voice-uk` (`uk_UA-lada-medium`) |

   The recognizers are our own int8 exports (`tool/nemo/export_transducer.py`) in the new release
   `asr-3`, run like French's (`AsrModel.nemoTransducer`, decoded in windows of 8, 4 and 3 s,
   [decision 0021](0021-decode-long-english-utterances-in-windows.md)). The translation models are
   our own exports (`tool/opus_mt/export.py`) in the new release `models-3`; the voices are fp32
   exports of rhasspy/piper-voices in the new release `voices-2`. Every revision is in the
   `NOTICE.md` of its release.
2. **A language may have one voice.** `Language.femaleVoicePackId` became optional like
   `maleVoicePackId`; a language with one voice speaks with it whatever the voice setting says
   (`voicePackIdFor`, `speakerFor`). Italian and Ukrainian have a female voice only, Russian a male
   one (Slovak already had a female one only). This amends
   [decision 0023](0023-a-female-and-a-male-voice-for-each-language.md); the settings text says so
   in every language.
3. **French and German use the tiny Opus-MT models** (`opus-mt_tiny_{eng-fra,fra-eng,eng-deu,
   deu-eng}`, Apache-2.0), our own exports in `models-3`. Every translation model of the app is now
   our own export; the Xenova packs are gone. This supersedes point 4 of
   [decision 0015](0015-faster-translation.md).
4. **Direct pairs** (`Catalog.directPairs`): a pair whose two languages both have tiny models goes
   through English, because two tiny models are faster and smaller than one base model. Where one
   side has no tiny model (Slovak, Ukrainian), a direct base model replaces the route through
   English when it loses at most 2.5 chrF points on FLORES, is faster, and does not fail on
   everyday phrases. Kept: Slovak ↔ French, Ukrainian ↔ Spanish, Russian, German and Dutch, and
   Ukrainian → Italian (with Catalan ↔ Spanish and Slovak → Spanish from decision 0015). Not kept:
   Ukrainian ↔ French and Catalan, and Italian → Ukrainian.
5. **Nemotron** (the larger recognizer for phones with 6 GB, [decision 0017](0017-quality-pass-recognizers-voices-and-memory-plan.md))
   is offered for Italian, Dutch and Ukrainian, not for Russian.
6. **The interface is written in all ten languages** (`lib/ui/strings/it.dart`, `nl.dart`,
   `ru.dart`, `uk.dart`), and every language names the four new ones.
7. **Russian is offered again**, with a tiny single-target model each way; decision 0013 stands
   for Chinese.

## Rationale

The directions come from the owner (Context). The measurements below chose the models.

**Tiny models for French and German** (chrF, mean time per sentence; the Xenova times were taken
while other jobs loaded the machine, so the speed-up is an upper bound):

| Direction | Xenova base | Tiny |
| --- | --- | --- |
| en → fr | 67.9, 1016 ms | 66.7, 70 ms |
| fr → en | 65.1, 917 ms | 64.8, 62 ms |
| en → de | 62.8, 914 ms | 60.4, 34 ms |
| de → en | 66.3, 643 ms | 63.8, 28 ms |

The tiny models lose 0.3 to 2.5 points, the "slightly poorer" the owner accepted, are several times
faster and take a fraction of the memory. French–German, which reloaded a recognizer on a 4 GB
phone under [decision 0032](0032-nvidia-fastconformer-replaces-kroko.md), now fits.

**New translation directions** (chrF): en → it 57.3, it → en 57.7, en → nl 57.2, nl → en 57.3,
en → ru 53.8, ru → en 57.3, en → uk 47.6, uk → en 53.1. English → Ukrainian sometimes answers in
Russian: in 1 of the 200 FLORES lines, but more often on short phrases ("I don't understand." →
"Я не понимаю."); the model test records it.

**Direct pairs against the route through English** (chrF, mean time per sentence, measured on a
quiet machine one after the other):

| Direction | Direct | Through English | Kept |
| --- | --- | --- | --- |
| uk → es | 43.0, 75 ms | 44.1, 92 ms | yes |
| es → uk | 38.9, 77 ms | 38.8, 93 ms | yes |
| uk → ru | 52.0, 74 ms | 46.6, 88 ms | yes |
| ru → uk | 50.4, 77 ms | 44.3, 94 ms | yes |
| uk → de | 45.0, 77 ms | 47.3, 98 ms | yes |
| de → uk | 40.7, 76 ms | 43.1, 93 ms | yes |
| uk → it | 44.8, 78 ms | 45.7, 96 ms | yes |
| it → uk | 40.7, 75 ms | 41.6, 93 ms | no: repeats itself |
| uk → nl | 43.8, 72 ms | 45.7, 88 ms | yes |
| nl → uk | 38.8, 73 ms | 40.4, 91 ms | yes |
| sk → fr | 54.5, 81 ms | 56.1, 94 ms | yes |
| fr → sk | 48.6, 82 ms | 49.6, 105 ms | yes |
| uk → fr | 48.0, 81 ms | 50.6, 93 ms | no: 2.6 points |
| fr → uk | 39.7, 80 ms | 42.8, 99 ms | no: 3.1 points |
| uk → ca | 32.9, 72 ms | 48.4, 89 ms | no |
| ca → uk | 29.4, 73 ms | 42.7, 91 ms | no |

A direct model is one base model (about 145 MB to download) instead of a base and a tiny model
(about 145 and 37 MB), so it is also smaller. FLORES is news
text, so ten everyday phrases per language (a coffee, a ticket, the toilet, a doctor, paying by
card) were also translated both ways. The kept pairs translate them about as well as the route
through English, often better (Russian ↔ Ukrainian keeps the polite "ви"); Italian → Ukrainian
turned "Vorrei un caffè con latte, per favore." into "Будь ласка, будь", and the Python reference
repeats "Будь ласка" five times, so it goes through English. Between two languages with tiny
models, the route through English (two tiny models, about 35 ms each) is faster than any base
model.

**Recognizers** (word error rate, 100 FLEURS utterances; measured while other jobs loaded the
machine): Italian 10.5 % (Nemotron 6.4 %), Dutch 26.2 % (16.8 %), Russian 11.7 % (14.5 %),
Ukrainian 27.4 % (21.3 %). For comparison French's FastConformer has 11.4 % and Slovak's Zipformer
10.8 %. Nemotron makes more errors than the FastConformer on Russian, so Russian does not offer it,
as Slovak does not. The Dutch and Ukrainian errors are real (old Dutch spellings, misheard words);
the fine-tune `theodotus/stt_ua_fastconformer_hybrid_large_pc` scored 27.5 %, no better than
NVIDIA's, and `theodotus/stt_uk_squeezeformer_rnnt_ml` (BSD-3-Clause) could not be exported by our
script (NeMo cannot build its model class).

**Windows** (word error rate with and without windows of 8, 4 and 3 s, FLEURS test, all
first 200 utterances, `windowed_wer.py`), whole buffer → windows: Italian 10.33 → 8.70 %, Dutch
24.68 → 25.92 %, Russian 12.79 → 13.66 %, Ukrainian 25.43 → 25.96 %. The cost is larger than for
Spanish, French and German (0.13 to 0.27 points, decision 0032); Italian gains, and its
utterances are the longest (2984 s in all, against 1950 to 2221 s). The windows were kept: without
them the final decodes cover 1.4 to 2 times as much audio, the wait that decision 0021 removed.

**Voices** (word error rate of 25 FLORES sentences read by the voice and recognized by that
language's recognizer; French's `siwis` has 9.3 %, German's `kerstin` 15.2 %, Spanish's
`sharvard` 6.3 %): Italian `paola` 10.6 %; Dutch `nathalie` 21.0 %, `pim` 18.8 %, `ronnie`
23.9 %; Russian `denis` 23.0 %, `dmitri` 20.0 %; Ukrainian `lada` 40.5 %. All synthesize at about
a twentieth of real time. The app's pitch test measures `paola` at 197 Hz, `lada` 320 Hz, `denis`
145 to 153 Hz, `nathalie` 152 to 155 Hz and `pim` 139 to 141 Hz. `denis` was kept over `dmitri`,
whose quick pitch estimate (182 Hz, not measured by the app's test) put it closer to the female
voices; `pim` over `ronnie` for its lower error rate. The voices' licence chains were walked as
[decision 0026](0026-voices-whose-whole-licence-chain-allows-commercial-use.md) requires: `paola`
and `nathalie` (CC0 data) are fine-tuned from the `hifi_tts_92` base (CC BY 4.0), `pim` and
`denis` (CC0 data) from the `rdh` base (CC0), `lada` (Apache-2.0 data, `opentts-lada`) from
`hifi_tts_92`.

## Alternatives considered

- **Translating only the panel hints into the new languages.** The proposal suggested it to save
  work; the owner asked for the whole interface.
- **Italian's `serena` voice**, a second female: the export fails (a phoneme of its map is not one
  code point). No Italian male voice has a licence chain that can be walked.
- **Ukrainian's `mykyta`, `oleksa` and `tetiana` "high" voices**, and **`ukrainian_tts`**: the
  first three cannot be traced to their training data; the last needs text phonemes, which the
  app does not support.
- **Russian's `irina`** (licence "Unknown") and **`ruslan`** (CC BY-NC-SA): not usable.
- **Dutch's multi-speaker `mls` voice** for a higher female voice: it was trained from scratch on
  CC BY 4.0 data, and our export script accepts only voices fine-tuned from a reviewed base; not
  pursued in this change.
- **Direct base models between languages that have tiny models** (for example Italian ↔ Spanish):
  slower and larger than two tiny models.
- **Nemotron for Russian**: more errors than the FastConformer (14.5 % against 11.7 %).

## Consequences

- Ten languages, 45 pairs. On a 4 GB phone only Catalan–Ukrainian reloads a recognizer at a change
  of speaker; 22 pairs keep one translation direction loaded at a time and load the other at a change of
  speaker. The largest download is Slovak–Ukrainian, about 910 MB.
- Dutch and Ukrainian recognize speech less accurately than the other languages, and the Ukrainian
  voice is the hardest to understand; English → Ukrainian sometimes answers in Russian
  ([open questions](../memory/open-questions.md)).
- French and German translate faster and slightly worse. Their packs keep their ids; an old Xenova
  copy no longer matches the catalog's file sizes, so it counts as not installed and is replaced by
  the next download, which deletes the files the new pack does not have.
- New releases `models-3`, `asr-3` and `voices-2` with their licence files
  (`tool/upload_release_licences.sh`).
- Adding a language follows [the workflow](../workflows/add-a-language.md), which now says how to
  choose a direct pair.
