# Training log

Every run that trained, measured or prepared a model of this project on Kaggle: with which code, settings and data, and what came
of it. **`tool/training/runs.py` writes this file from [`runs/`](runs/); do not edit it.** Why it works this way:
[decision 0046](../../_agents/decisions/0046-every-training-run-is-recorded.md); how to record a run: [`DEVELOP.md`](../../DEVELOP.md#training-runs).

- A run's name leads to its record: all settings, the runs it builds on, the exact version of each source, and the SHA-256 of the weights
  and texts it made. Those files are not in the repository: they are in `models/kaggle/RUN` of the machine that ran it.
- The number of a run is not that of a pack: the pack `asr-nl-3` comes from the run `asr-nluk-2`.
- **Code** is the commit whose script ran, or a copy of the script when it was not committed.
- **Hours** are those on Kaggle's machine, without the wait for it. Two T4s work side by side and count once.

## Packs made from these runs

| Pack | Release | Model | Trained on | Run | Decision |
| --- | --- | --- | --- | --- | --- |
| `mt-en-de-2` | models-6 | English ↔ German (Helsinki-NLP's base models with 3 of 6 decoder layers) | 3.1 and 3.8 million pairs translated by opus-mt-tc-bible-big-deu_eng_fra_por_spa-gmw and opus-mt-tc-bible-big-gmw-en, and about 204,000 translations by people (Tatoeba), twice each | [`mt-de-2`](runs/mt-de-2.json) | [0045](../../_agents/decisions/0045-german-and-english-with-three-decoder-layers.md) |
| `mt-de-en-2` | models-6 | English ↔ German (Helsinki-NLP's base models with 3 of 6 decoder layers) | 3.1 and 3.8 million pairs translated by opus-mt-tc-bible-big-deu_eng_fra_por_spa-gmw and opus-mt-tc-bible-big-gmw-en, and about 204,000 translations by people (Tatoeba), twice each | [`mt-de-2`](runs/mt-de-2.json) | [0045](../../_agents/decisions/0045-german-and-english-with-three-decoder-layers.md) |
| `asr-it-3` | asr-6 | Italian and German recognizers (NVIDIA's FastConformers) | Italian 9.0 h of FLEURS and 25.0 h of Common Voice 17; German 9.0 h and 25.5 h; with noise, and three to six people talking behind in four clips of ten | [`asr-itde-2`](runs/asr-itde-2.json) | [0044](../../_agents/decisions/0044-recognizers-trained-with-people-talking-behind.md) |
| `asr-nl-3` | asr-6 | Dutch and Ukrainian recognizers (NVIDIA's FastConformers) | Dutch 7.7 h of FLEURS and 19.7 h of Common Voice 17; Ukrainian 9.0 h and 19.6 h; with noise, and three to six people talking behind in four clips of ten | [`asr-nluk-2`](runs/asr-nluk-2.json) | [0044](../../_agents/decisions/0044-recognizers-trained-with-people-talking-behind.md) |
| `asr-uk-3` | asr-6 | Dutch and Ukrainian recognizers (NVIDIA's FastConformers) | Dutch 7.7 h of FLEURS and 19.7 h of Common Voice 17; Ukrainian 9.0 h and 19.6 h; with noise, and three to six people talking behind in four clips of ten | [`asr-nluk-2`](runs/asr-nluk-2.json) | [0044](../../_agents/decisions/0044-recognizers-trained-with-people-talking-behind.md) |
| `mt-en-es-2` | models-6 | English → Spanish (Helsinki-NLP's tiny model) | 2.7 million sentences translated by opus-mt-tc-big-en-cat_oci_spa, and 111,526 translations by people (Tatoeba), twice each | [`mt-enes-1`](runs/mt-enes-1.json) | [0043](../../_agents/decisions/0043-spanish-and-english-trained-further.md) |
| `mt-es-en-2` | models-6 | Spanish → English (Helsinki-NLP's base model) | 4.4 million sentences translated by opus-mt-tc-big-cat_oci_spa-en, and 111,621 translations by people (Tatoeba), twice each | [`mt-es-base`](runs/mt-es-base.json) | [0043](../../_agents/decisions/0043-spanish-and-english-trained-further.md) |
| `mt-en-uk` | models-5 | English → Ukrainian (Helsinki-NLP's base model) | 2.4 million sentences translated by opus-mt-tc-big-en-zle, without the pairs in which it wrote "unknown", and 101,004 translations by people (Tatoeba), four times each. Went on from mt-uk-2 | [`mt-uk-3`](runs/mt-uk-3.json) | [0042](../../_agents/decisions/0042-translation-models-trained-further.md) |
| `asr-it-2` | asr-5 | Italian and Russian recognizers (NVIDIA's FastConformers) | Italian 9.0 h of FLEURS and 25.0 h of Common Voice 17; Russian 8.1 h and 24.2 h; with noise | [`asr-ru-it-2`](runs/asr-ru-it-2.json) | [0041](../../_agents/decisions/0041-dutch-ukrainian-and-italian-recognizers-trained-further.md) |
| `lang-id-2` | lang-2 | Language identifier (SpeechBrain's ECAPA), ten languages | 57 h of FLEURS, 29 h of Common Voice 17 and, for Slovak, 6 h of VoxPopuli; pieces of 0.5 to 5 s with noise, reverberation and cut bandwidth | [`lid-3`](runs/lid-3.json) | [0038](../../_agents/decisions/0038-the-language-identifier-trained-further.md) |
| `asr-uk-2` | asr-5 | Ukrainian recognizer (NVIDIA's FastConformer) | 9.0 h of FLEURS and 19.6 h of Common Voice 17, with noise | [`asr-uk-1`](runs/asr-uk-1.json) | [0041](../../_agents/decisions/0041-dutch-ukrainian-and-italian-recognizers-trained-further.md) |
| `asr-nl-2` | asr-5 | Dutch recognizer (NVIDIA's FastConformer) | 7.7 h of FLEURS and 19.7 h of Common Voice 17, with noise | [`asr-nl-1`](runs/asr-nl-1.json) | [0041](../../_agents/decisions/0041-dutch-ukrainian-and-italian-recognizers-trained-further.md) |

## Training runs

| Run | Pushed | Hours | Settings | Model | Trained on | What came of it | Decision | Code |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [`asr-dees-3`](runs/asr-dees-3.json) | 2026-12-27 | 2.7 GPU | `LANGUAGE_CODE=de,es HOURS=3 REHEARSE=4000` | German and Spanish recognizers (NVIDIA's FastConformers) | FLEURS and Common Voice 17, as asr-itde-2, with noise and three to six people talking behind in four clips of ten; and 3,134 German and 3,244 Spanish clips of VoxPopuli with what the original model writes for them | Spanish, 0.3 of the new weights, loses on no development set: test clips among people 8.06 to 6.38 %, FLEURS 4.76 to 4.28, the rest level; in the app's pipeline next. German loses a little with every mix (all new weights: read books 3.34 to 4.03 %, Common Voice 5.84 to 6.38, VoxPopuli 9.65 to 9.96), against 36.38 to 11.86 among people: not released, a question for the owner | [0044](../../_agents/decisions/0044-recognizers-trained-with-people-talking-behind.md) | `494e0da` |
| [`mt-de-2`](runs/mt-de-2.json) | 2026-12-27 | 4.1 GPU | `STAGE=train PAIR=en-de STUDENTS=en-de:short3,de-en:short3 HUMAN=2 HOURS=4` | English ↔ German (Helsinki-NLP's base models with 3 of 6 decoder layers) | 3.1 and 3.8 million pairs translated by opus-mt-tc-bible-big-deu_eng_fra_por_spa-gmw and opus-mt-tc-bible-big-gmw-en, and about 204,000 translations by people (Tatoeba), twice each | In `models-6` with the trained weights alone: better on every test, 13 % smaller, 23 and 32 % faster | [0045](../../_agents/decisions/0045-german-and-english-with-three-decoder-layers.md) | `08a570b` |
| [`asr-sk-1`](runs/asr-sk-1.json) | 2026-12-27 | 6.1 GPU | `PUPILS=pl,hr HOURS=6` | Slovak recognizer from NVIDIA's Polish and Croatian FastConformers | 88 h: 74 h of TrePal (parliament), 9 h of Common Voice 22, 4.5 h of FLEURS; with people talking behind | Not released: about twice the errors of today's recognizer (FLEURS 19.9 against 10.2 %). The loss was still falling; hr.nemo is kept to go on from |  | `3efa0a9` |
| [`asr-itde-2`](runs/asr-itde-2.json) | 2026-12-27 | 1.9 GPU | `LANGUAGE_CODE=it,de HOURS=3` | Italian and German recognizers (NVIDIA's FastConformers) | Italian 9.0 h of FLEURS and 25.0 h of Common Voice 17; German 9.0 h and 25.5 h; with noise, and three to six people talking behind in four clips of ten | Italian is in `asr-6` with 0.7 of the trained weights: errors with people talking nearby 82.1 → 25.0 % against asr-5. German not released: VoxPopuli 9.6 → 12.3 % | [0044](../../_agents/decisions/0044-recognizers-trained-with-people-talking-behind.md) | `14856c7` |
| [`asr-nluk-2`](runs/asr-nluk-2.json) | 2026-12-26 | 1.6 GPU | `LANGUAGE_CODE=nl,uk HOURS=3` | Dutch and Ukrainian recognizers (NVIDIA's FastConformers) | Dutch 7.7 h of FLEURS and 19.7 h of Common Voice 17; Ukrainian 9.0 h and 19.6 h; with noise, and three to six people talking behind in four clips of ten | In `asr-6` with 0.7 of the trained weights: errors with people talking nearby 69.7 → 29.0 % (Dutch) and 107 → 51.7 % (Ukrainian) against asr-5 | [0044](../../_agents/decisions/0044-recognizers-trained-with-people-talking-behind.md) | `14856c7` |
| [`mt-enes-1`](runs/mt-enes-1.json) | 2026-12-26 | 4.2 GPU | `STAGE=teach+train PAIR=en-es STUDENTS=tiny+2r,tiny+2 REVERSED=mt-es-pairs HOURS=3` | English → Spanish (Helsinki-NLP's tiny model) | 2.7 million sentences translated by opus-mt-tc-big-en-cat_oci_spa, and 111,526 translations by people (Tatoeba), twice each | In `models-6` with the trained weights alone: Tatoeba 70.2 → 72.1 chrF, FLORES 53.9 → 54.5. With the pairs of mt-es-pairs turned round it was weaker | [0043](../../_agents/decisions/0043-spanish-and-english-trained-further.md) | `08a570b` |
| [`mt-es-3`](runs/mt-es-3.json) | 2026-12-26 | 1.6 GPU | `STAGE=train PAIR=es-en STUDENTS=short,short3 HOURS=1.5 RATE=5e-5` | Spanish → English, the base model with 2 or 3 of 6 decoder layers | As mt-es-2, without the pairs in which the teacher wrote "unknown". Went on from it | Not released: a loss on written text and still "??" in names. Smaller Spanish → English models are given up | [0043](../../_agents/decisions/0043-spanish-and-english-trained-further.md) | `80c883e` |
| [`mt-es-base`](runs/mt-es-base.json) | 2026-12-26 | 3.1 GPU | `STAGE=train PAIR=es-en STUDENTS=base+0,base+2 HOURS=3` | Spanish → English (Helsinki-NLP's base model) | 4.4 million sentences translated by opus-mt-tc-big-cat_oci_spa-en, and 111,621 translations by people (Tatoeba), twice each | In `models-6` with 0.7 of the trained weights: Tatoeba 75.2 → 77.2 chrF, written text level. Without people's translations it was weaker | [0043](../../_agents/decisions/0043-spanish-and-english-trained-further.md) | `838cb73` |
| [`mt-de-1`](runs/mt-de-1.json) | 2026-12-26 | GPU | `STAGE=train PAIR=en-de STUDENTS=en-de:short,de-en:short HUMAN=2 HOURS=4` | English ↔ German, the base models with 2 of 6 decoder layers | As mt-de-2 | Never started: deleted from Kaggle's queue in favour of mt-de-2 | [0045](../../_agents/decisions/0045-german-and-english-with-three-decoder-layers.md) | `f15976f` |
| [`mt-uk-3`](runs/mt-uk-3.json) | 2026-12-26 | 1.6 GPU | `STAGE=train PAIR=en-uk STUDENTS=base,short HUMAN=4 HOURS=1.5 RATE=5e-5` | English → Ukrainian (Helsinki-NLP's base model) | 2.4 million sentences translated by opus-mt-tc-big-en-zle, without the pairs in which it wrote "unknown", and 101,004 translations by people (Tatoeba), four times each. Went on from mt-uk-2 | In `models-5` with half of the trained weights: FLORES 47.1 → 55.0 chrF, everyday 62.7 → 64.6, no more answers in Russian. The 2-layer model is not released | [0042](../../_agents/decisions/0042-translation-models-trained-further.md) | `f15976f` |
| [`mt-es-2`](runs/mt-es-2.json) | 2026-12-25 | 4.1 GPU | `STAGE=train PAIR=es-en STUDENTS=short,short3 HOURS=4` | Spanish → English, the base model with 2 or 3 of 6 decoder layers | As mt-es-1; the 2-layer model went on from it | Not released: better on everyday sentences, but "??" in names and prices | [0042](../../_agents/decisions/0042-translation-models-trained-further.md) | `e518ea1` |
| [`mt-uk-2`](runs/mt-uk-2.json) | 2026-12-25 | 2.6 GPU | `STAGE=train PAIR=en-uk STUDENTS=base,short HUMAN=4 HOURS=2.5` | English → Ukrainian, the base model and one with 2 of 6 decoder layers | 3.9 million sentences translated by opus-mt-tc-big-en-zle, and 101,004 translations by people (Tatoeba), four times each | Not released: "??" in 10 of 1,012 written sentences. mt-uk-3 went on from it | [0042](../../_agents/decisions/0042-translation-models-trained-further.md) | `86e42a2` |
| [`asr-ru-it-2`](runs/asr-ru-it-2.json) | 2026-12-25 | 1.7 GPU | `LANGUAGE_CODE=ru,it HOURS=3` | Italian and Russian recognizers (NVIDIA's FastConformers) | Italian 9.0 h of FLEURS and 25.0 h of Common Voice 17; Russian 8.1 h and 24.2 h; with noise | Italian is in `asr-5` with 0.7 of the trained weights (chosen again in asr-it-mix): FLEURS 6.6 → 5.7 % errors; replaced by asr-itde-2. Russian not released: no gain | [0041](../../_agents/decisions/0041-dutch-ukrainian-and-italian-recognizers-trained-further.md) | `e5d1057` |
| [`mt-uk-1`](runs/mt-uk-1.json) | 2026-12-25 | 2.6 GPU | `STAGE=train PAIR=en-uk STUDENTS=base,short HOURS=2.5` | English → Ukrainian, the base model and one with 2 of 6 decoder layers | 3.9 million sentences translated by opus-mt-tc-big-en-zle | Not released: better on written text, worse on everyday sentences; people's translations were added next | [0042](../../_agents/decisions/0042-translation-models-trained-further.md) | [copy](scripts/distill_kaggle-b57189cc4f21.py) |
| [`asr-ru-it-1`](runs/asr-ru-it-1.json) | 2026-12-25 | 1.6 GPU | `LANGUAGE_CODE=ru,it HOURS=3` | Russian and Italian recognizers | As asr-ru-it-2 | Stopped by an error before the models were kept; run again as asr-ru-it-2 |  | `3bcadf6` |
| [`mt-es-1`](runs/mt-es-1.json) | 2026-12-25 | 2.6 GPU | `STAGE=train PAIR=es-en STUDENTS=tiny,short HOURS=2.5` | Spanish → English, a tiny model and the base model with 2 of 6 decoder layers | 4.4 million sentences translated by opus-mt-tc-big-cat_oci_spa-en | Neither released: the tiny one stays 2 points behind the base model, the other loses on written text; both write "??" in names | [0042](../../_agents/decisions/0042-translation-models-trained-further.md) | [copy](scripts/distill_kaggle-b57189cc4f21.py) |
| [`asr-it-fr-1`](runs/asr-it-fr-1.json) | 2026-12-25 | 1.8 GPU | `LANGUAGE_CODE=it,fr HOURS=3` | Italian and French recognizers | Italian 9.0 h of FLEURS and 25.0 h of Common Voice 17; French 10.3 h and 23.2 h; with noise | French not released: a gain on FLEURS only (10.40 → 9.98 %). Italian stopped by an error | [0041](../../_agents/decisions/0041-dutch-ukrainian-and-italian-recognizers-trained-further.md) | `87a9368` |
| [`lid-3`](runs/lid-3.json) | 2026-12-25 | 1.0 GPU | `STEPS=7000` | Language identifier (SpeechBrain's ECAPA), ten languages | 57 h of FLEURS, 29 h of Common Voice 17 and, for Slovak, 6 h of VoxPopuli; pieces of 0.5 to 5 s with noise, reverberation and cut bandwidth | In `lang-2` with half of the trained weights: right after 1 s on Common Voice 86.2 → 90.0 %, on accented English 69.9 → 76.5 % | [0038](../../_agents/decisions/0038-the-language-identifier-trained-further.md) | `ea09db9` |
| [`lid-2`](runs/lid-2.json) | 2026-12-25 | 0.2 GPU | `STEPS=8000` | Language identifier, ten languages | As lid-1 | Stopped by an error: the GPU was full of cuFFT plans |  | `469888d` |
| [`asr-uk-1`](runs/asr-uk-1.json) | 2026-12-25 | 1.3 GPU | `LANGUAGE_CODE=uk HOURS=3` | Ukrainian recognizer (NVIDIA's FastConformer) | 9.0 h of FLEURS and 19.6 h of Common Voice 17, with noise | In `asr-5` with 0.7 of the trained weights: FLEURS 25.2 → 22.1 % errors, Common Voice 2.2 → 3.1 %; replaced by asr-nluk-2. The run stopped on a test clip after it had kept its model | [0041](../../_agents/decisions/0041-dutch-ukrainian-and-italian-recognizers-trained-further.md) | `469888d` |
| [`asr-nl-1`](runs/asr-nl-1.json) | 2026-12-25 | 1.4 GPU | `LANGUAGE_CODE=nl HOURS=3` | Dutch recognizer (NVIDIA's FastConformer) | 7.7 h of FLEURS and 19.7 h of Common Voice 17, with noise | In `asr-5` with 0.7 of the trained weights: FLEURS 24.3 → 17.1 % errors; found worse than the original when others talk nearby, replaced by asr-nluk-2. The run stopped on a test clip after it had kept its model | [0041](../../_agents/decisions/0041-dutch-ukrainian-and-italian-recognizers-trained-further.md) | [copy](scripts/finetune_kaggle-2870bb22a2c7.py) |
| [`lid-1`](runs/lid-1.json) | 2026-12-25 | 0.1 GPU | `STEPS=7000` | Language identifier, ten languages | 57 h of FLEURS and 29 h of Common Voice 17 | Stopped by an error after 8 minutes |  | `74c39b6` |

## Runs that made training data

| Run | Pushed | Hours | Settings | What it made | Code |
| --- | --- | --- | --- | --- | --- |
| [`mt-caes-pairs-3`](runs/mt-caes-pairs-3.json) | 2026-12-29 | 8.9 CPU | `STAGE=teach HOURS=11 BEAM=1 SHARD=2/3 PAIR=ca-es MIX=web:0.3` | complete | `b1b58e3` |
| [`mt-esca-pairs-3`](runs/mt-esca-pairs-3.json) | 2026-12-29 | 9.2 CPU | `STAGE=teach HOURS=11 BEAM=1 SHARD=2/3 PAIR=es-ca MIX=voice:0.4,web:0.3` | complete | `b1b58e3` |
| [`sk-talk-4`](runs/sk-talk-4.json) | 2026-12-29 | 1.2 CPU | `SHARD=4 HOURS=11` | complete | `edbd55a` |
| [`sk-talk-3`](runs/sk-talk-3.json) | 2026-12-28 | 7.7 CPU | `SHARD=3 HOURS=11` | complete | `edbd55a` |
| [`mt-caes-pairs-2`](runs/mt-caes-pairs-2.json) | 2026-12-28 | 9.5 CPU | `STAGE=teach HOURS=11 BEAM=1 SHARD=1/3 PAIR=ca-es MIX=web:0.3` | complete | `b1b58e3` |
| [`mt-esca-pairs-2`](runs/mt-esca-pairs-2.json) | 2026-12-28 | 9.5 CPU | `STAGE=teach HOURS=11 BEAM=1 SHARD=1/3 PAIR=es-ca MIX=voice:0.4,web:0.3` | complete | `b1b58e3` |
| [`sk-talk-2`](runs/sk-talk-2.json) | 2026-12-28 | 8.3 CPU | `SHARD=2 HOURS=11` | complete | `edbd55a` |
| [`mt-caen-pairs-3`](runs/mt-caen-pairs-3.json) | 2026-12-28 | 10.2 CPU | `STAGE=teach HOURS=11 BEAM=1 SHARD=2/3 PAIR=ca-en MIX=web:0.3` | complete | `b1b58e3` |
| [`sk-talk-1`](runs/sk-talk-1.json) | 2026-12-28 | 10.5 CPU | `SHARD=1 HOURS=11` | complete | `edbd55a` |
| [`mt-caen-pairs-2`](runs/mt-caen-pairs-2.json) | 2026-12-27 | 10.0 CPU | `STAGE=teach HOURS=11 BEAM=1 SHARD=1/3 PAIR=ca-en MIX=web:0.3` | complete | `b1b58e3` |
| [`sk-talk-0`](runs/sk-talk-0.json) | 2026-12-27 | 8.8 CPU | `SHARD=0 HOURS=11` | complete | `edbd55a` |
| [`mt-caes-pairs-1`](runs/mt-caes-pairs-1.json) | 2026-12-27 | 9.6 CPU | `STAGE=teach HOURS=11 BEAM=1 SHARD=0/3 PAIR=ca-es MIX=web:0.3` | complete | `b1b58e3` |
| [`enca-data`](runs/enca-data.json) | 2026-12-27 | 0.3 CPU | `STAGE=data LANGUAGE_CODE=en,ca REHEARSE=en:9000,ca:7000 CV_CLIPS=en:22000,ca:14000` | complete | `e5d7653` |
| [`mt-esca-pairs-1`](runs/mt-esca-pairs-1.json) | 2026-12-27 | 11.0 CPU | `STAGE=teach HOURS=11 BEAM=1 SHARD=0/3 PAIR=es-ca MIX=voice:0.4,web:0.3` | complete | `b1b58e3` |
| [`mt-caen-pairs-1`](runs/mt-caen-pairs-1.json) | 2026-12-27 | 8.8 CPU | `STAGE=teach HOURS=11 BEAM=1 SHARD=0/3 PAIR=ca-en MIX=web:0.3` | complete | `b1b58e3` |
| [`mt-enca-pairs-1`](runs/mt-enca-pairs-1.json) | 2026-12-27 | 11.0 CPU | `STAGE=teach HOURS=11 BEAM=1 SHARD=0/3 PAIR=en-ca` | complete | `b1b58e3` |
| [`mt-sk-sentences`](runs/mt-sk-sentences.json) | 2026-12-26 | 0.1 CPU | `STAGE=collect PAIR=sk-en COUNT=4000000` | 3,956,754 Slovak sentences | `08a570b` |
| [`mt-ca-sentences`](runs/mt-ca-sentences.json) | 2026-12-26 | 0.1 CPU | `STAGE=collect PAIR=ca-en COUNT=4000000` | 3,569,126 Catalan sentences | `08a570b` |
| [`sk-data`](runs/sk-data.json) | 2026-12-26 | 0.7 CPU | `SHARDS=14` | 88 h of Slovak speech, test sets, and people talking at once as noise | `baca3cd` |
| [`mt-deen-pairs`](runs/mt-deen-pairs.json) | 2026-12-26 | 1.4 GPU | `STAGE=teach PAIR=de-en HOURS=2.5 BEAM=2` | The sentences of mt-deen-sentences translated into English by opus-mt-tc-bible-big-gmw-en | `e518ea1` |
| [`mt-ende-pairs`](runs/mt-ende-pairs.json) | 2026-12-25 | 1.2 GPU | `STAGE=teach PAIR=en-de HOURS=2.5 BEAM=2` | The sentences of mt-ende-sentences translated into German by opus-mt-tc-bible-big-deu_eng_fra_por_spa-gmw | `86e42a2` |
| [`mt-used`](runs/mt-used.json) | 2026-12-25 | 1.2 GPU | `PAIRS=es-en,en-de,de-en,en-sk,sk-en,en-uk,uk-en,sk-es,es-uk,uk-es,sk-fr,fr-sk,uk-ru,ru-uk,uk-de,de-uk,uk-it,uk-nl,nl-uk COUNT=400000 BRANCH=feat/model-iteration` | The word pieces each of the 19 base translation models writes, in tool/opus_mt/used_pieces.json (decision 0040) | `a58159f` |
| [`mt-try-used`](runs/mt-try-used.json) | 2026-12-25 | 0.1 CPU | `PAIRS=es-en,nl-uk COUNT=400 BRANCH=feat/model-iteration` | complete | `a58159f` |
| [`mt-ende-sentences`](runs/mt-ende-sentences.json) | 2026-12-25 | 0.1 CPU | `STAGE=collect PAIR=en-de COUNT=4500000` | 4,356,509 English sentences | [copy](scripts/distill_kaggle-b57189cc4f21.py) |
| [`mt-deen-sentences`](runs/mt-deen-sentences.json) | 2026-12-25 | 0.1 CPU | `STAGE=collect PAIR=de-en COUNT=4500000` | 4,425,639 German sentences | [copy](scripts/distill_kaggle-b57189cc4f21.py) |
| [`mt-uk-pairs`](runs/mt-uk-pairs.json) | 2026-12-25 | 1.2 GPU | `STAGE=teach PAIR=en-uk HOURS=2.5 BEAM=2` | The sentences of mt-uk-sentences translated into Ukrainian by opus-mt-tc-big-en-zle: 3,916,767 pairs | [copy](scripts/distill_kaggle-b57189cc4f21.py) |
| [`mt-es-pairs`](runs/mt-es-pairs.json) | 2026-12-25 | 1.6 GPU | `STAGE=teach PAIR=es-en HOURS=2.5 BEAM=2` | The Spanish sentences translated into English by opus-mt-tc-big-cat_oci_spa-en: 4,434,608 pairs | [copy](scripts/distill_kaggle-b57189cc4f21.py) |
| [`mt-uk-sentences`](runs/mt-uk-sentences.json) | 2026-12-25 | 0.1 CPU | `STAGE=collect PAIR=en-uk COUNT=4000000` | 3,918,855 English sentences | [copy](scripts/distill_kaggle-b57189cc4f21.py) |
| [`mt-es-sentences`](runs/mt-es-sentences.json) | 2026-12-25 | 0.1 CPU | `STAGE=collect PAIR=es-en COUNT=5000000` | 4,459,776 Spanish sentences | [copy](scripts/distill_kaggle-b57189cc4f21.py) |

## Exports, measurements and trials

| Run | Pushed | Hours | Kind | Settings | Builds on | Result | Code |
| --- | --- | --- | --- | --- | --- | --- | --- |
| [`real-es-original`](runs/real-es-original.json) | 2026-12-27 | 1.1 CPU | measuring | `LANGUAGE_CODE=es COMMIT=661841c76989bc53c5a446545f11f0951f2e639a PACKS=tuned CONDITIONS=clean,noise10,noise5,quiet,babble10` | bench-noise, es-original-export | complete | `c018fd0` |
| [`es-original-export`](runs/es-original-export.json) | 2026-12-27 | 0.0 CPU | export | `LANGUAGE_CODE=es MODEL_FILE=original COMMIT=c018fd0e41607fd01d6014c931ad839e87550353` |  | complete | `4dc9a93` |
| [`try-export-enca`](runs/try-export-enca.json) | 2026-12-27 | 0.0 CPU | export | `LANGUAGE_CODE=en,ca COMMIT=4dc9a93ae8de8c4084136caf6471b2ea13c7f3f5` | try-asr-enca-2 | complete | `4dc9a93` |
| [`real-de-3`](runs/real-de-3.json) | 2026-12-27 | 4.0 CPU | measuring | `LANGUAGE_CODE=de COMMIT=661841c76989bc53c5a446545f11f0951f2e639a PACKS=base,tuned CONDITIONS=clean,babble10,babble5,noise10,noise5,quiet,short,voxpopuli,books` | bench-noise, asr-de-3-export | complete | `c018fd0` |
| [`try-ca-train`](runs/try-ca-train.json) | 2026-12-27 | 0.1 CPU | trial | `STAGE=train PAIR=en-ca STUDENTS=en-ca:tiny+2,ca-en:tiny+2r REVERSED=mt-enca-pairs LIMIT=40 TOKENS=1000` | try-mt-enca-pairs-1, try-mt-enca-pairs-2, try-mt-caen-pairs-1 | complete | `b1b58e3` |
| [`asr-de-3-export`](runs/asr-de-3-export.json) | 2026-12-27 | 0.0 CPU | export | `LANGUAGE_CODE=de COMMIT=661841c76989bc53c5a446545f11f0951f2e639a` | asr-dees-3 | complete | `bfb110e` |
| [`try-sk-talk-3`](runs/try-sk-talk-3.json) | 2026-12-27 | 0.4 CPU | trial | `SHARD=3 LIMIT=25 MINUTES=1.5 LIMIT_WER=0.5 SECOND=nvidia/parakeet-tdt-0.6b-v3` |  | complete | `c5a6966` |
| [`real-es-3`](runs/real-es-3.json) | 2026-12-27 | 4.2 CPU | measuring | `LANGUAGE_CODE=es COMMIT=661841c76989bc53c5a446545f11f0951f2e639a PACKS=base,tuned CONDITIONS=clean,babble10,babble5,noise10,noise5,quiet,short,voxpopuli,books` | bench-noise, asr-es-3-export | complete | `89460ce` |
| [`try-asr-enca-2`](runs/try-asr-enca-2.json) | 2026-12-27 | 0.4 CPU | trial | `LANGUAGE_CODE=en,ca LIMIT=8 HOURS=1 REHEARSE=8 CV_LABELS=original RATE=3e-5 PEOPLE=0.5,2,15` |  | complete | `89460ce` |
| [`asr-es-3-export`](runs/asr-es-3-export.json) | 2026-12-27 | 0.0 CPU | export | `LANGUAGE_CODE=es COMMIT=661841c76989bc53c5a446545f11f0951f2e639a` | asr-dees-3 | complete | `bfb110e` |
| [`try-asr-enca-1`](runs/try-asr-enca-1.json) | 2026-12-27 | 0.1 CPU | trial | `LANGUAGE_CODE=en,ca LIMIT=8 HOURS=1 REHEARSE=8` |  | error | `bfb110e` |
| [`try-mt-enca-pairs-2`](runs/try-mt-enca-pairs-2.json) | 2026-12-27 | 0.2 CPU | trial | `STAGE=teach PAIR=en-ca SHARD=1/4 BEAM=1 LIMIT=3000 HOURS=0.1` | mt-ende-sentences | complete | `b1b58e3` |
| [`try-mt-enca-pairs-1`](runs/try-mt-enca-pairs-1.json) | 2026-12-27 | 0.3 CPU | trial | `STAGE=teach PAIR=en-ca SHARD=0/4 BEAM=1 LIMIT=6000 HOURS=1` | mt-ende-sentences | complete | `b1b58e3` |
| [`try-mt-caen-pairs-1`](runs/try-mt-caen-pairs-1.json) | 2026-12-27 | 0.3 CPU | trial | `STAGE=teach PAIR=ca-en SHARD=0/4 BEAM=1 LIMIT=6000 HOURS=1 MIX=web:0.5` | mt-ca-sentences | complete | `b1b58e3` |
| [`try-caes`](runs/try-caes.json) | 2026-12-27 | 0.1 CPU | trial | `STAGE=teach PAIR=ca-es LIMIT=300 BEAM=1` | mt-ca-sentences | complete | `190f23f` |
| [`try-caen`](runs/try-caen.json) | 2026-12-27 | 0.1 CPU | trial | `STAGE=teach PAIR=ca-en LIMIT=300 BEAM=1` | mt-ca-sentences | complete | `190f23f` |
| [`try-real-de`](runs/try-real-de.json) | 2026-12-27 | 0.1 CPU | measuring | `LANGUAGE_CODE=de COMMIT=c4580b4acd8b853b1dc8537c79cc1d6c37bccc93 COUNT=4 CONDITIONS=clean,babble10,voxpopuli,books,short` | bench-noise | complete | `c4580b4` |
| [`try-export-de`](runs/try-export-de.json) | 2026-12-27 | 0.0 CPU | export | `LANGUAGE_CODE=de COMMIT=c4580b4acd8b853b1dc8537c79cc1d6c37bccc93` | asr-itde-2 | complete | `c4580b4` |
| [`try-pins-used`](runs/try-pins-used.json) | 2026-12-27 | 0.0 CPU | trial | `PAIRS=nl-uk COUNT=400 LIMIT=1 BRANCH=feat/model-iteration-2` |  | The word piece script loads the shared code and works on fixed versions | `190f23f` |
| [`try-pins-zip`](runs/try-pins-zip.json) | 2026-12-27 | 0.1 CPU | trial | `STAGE=teach PAIR=es-en LIMIT=20` | mt-es-sentences | The Spanish teacher's archive matches its checksum | `190f23f` |
| [`try-pins-noise`](runs/try-pins-noise.json) | 2026-12-27 | 0.1 CPU | trial | `STAGE=noise LIMIT=1` |  | The noise recordings match their checksums | `190f23f` |
| [`try-pins-sk`](runs/try-pins-sk.json) | 2026-12-27 | 0.1 CPU | trial | `PUPILS=pl LIMIT=10` | try-pins-sk-data | The Slovak training script works on fixed versions | `190f23f` |
| [`try-pins-teacher`](runs/try-pins-teacher.json) | 2026-12-27 | 0.1 CPU | trial | `LANGUAGE_CODE=sk COUNT=4 LIMIT=4 MODELS=kinit/parakeet-tdt-0.6b-v3-sk,app` |  | The teachers' measure works on fixed versions | `190f23f` |
| [`try-pins-sk-data`](runs/try-pins-sk-data.json) | 2026-12-27 | 0.0 CPU | trial | `SHARDS=2 LIMIT=60` |  | The Slovak data script works on fixed versions | `190f23f` |
| [`try-pins-mt`](runs/try-pins-mt.json) | 2026-12-27 | 0.1 CPU | trial | `STAGE=teach+train PAIR=en-es STUDENTS=tiny+2 LIMIT=40 STEPS=10` | mt-ende-sentences | Teaching and training work on fixed versions | `190f23f` |
| [`try-pins-collect`](runs/try-pins-collect.json) | 2026-12-27 | 0.0 CPU | trial | `STAGE=collect PAIR=de-en LIMIT=40` |  | Sentences are gathered from fixed versions | `190f23f` |
| [`try-pins-asr-2`](runs/try-pins-asr-2.json) | 2026-12-27 | 0.1 CPU | trial | `LANGUAGE_CODE=uk,de EVALUATE=original LIMIT=8` |  | Ukrainian and German: every test set loads at its fixed version | `190f23f` |
| [`try-pins-asr`](runs/try-pins-asr.json) | 2026-12-27 | 0.1 CPU | trial | `LANGUAGE_CODE=nl LIMIT=8 HOURS=1` |  | The recognizer script trains, mixes and scores on fixed versions | `190f23f` |
| [`pipe-it-voxpopuli-2`](runs/pipe-it-voxpopuli-2.json) | 2026-12-27 | 0.9 CPU | measuring | `LANGUAGE_CODE=it SET=voxpopuli ROOM=- VARIANTS=base:0.2,tuned:0.2 COMMIT=89a86c08de7e5e0cf4a2baaae9169ce61f1ea68c` | asr-it-2-export | complete | [copy](scripts/pipeline_kaggle-565321f82700.py) |
| [`real-it-2`](runs/real-it-2.json) | 2026-12-27 | 2.6 CPU | measuring | `LANGUAGE_CODE=it COMMIT=89a86c08de7e5e0cf4a2baaae9169ce61f1ea68c PACKS=base,tuned` | bench-noise, asr-it-2-export | complete | `882fffe` |
| [`try-asr-de-3`](runs/try-asr-de-3.json) | 2026-12-27 | 0.1 CPU | trial | `LANGUAGE_CODE=de LIMIT=8 HOURS=1 REHEARSE=8` |  | complete | `494e0da` |
| [`asr-it-2-export`](runs/asr-it-2-export.json) | 2026-12-27 | 0.0 CPU | export | `ONLY=it SOURCE_URL=https://huggingface.co/nvidia/stt_it_fastconformer_hybrid_large_pc` | asr-itde-2 | complete | [copy](scripts/export_kaggle-816924b4d775.py) |
| [`pipe-uk-television-2`](runs/pipe-uk-television-2.json) | 2026-12-26 | 0.6 CPU | measuring | `LANGUAGE_CODE=uk SET=television ROOM=- VARIANTS=base:0.2,tuned:0.2 COMMIT=563cd833083751ca0aeefbdac7cacf404d24f7cd` | asr-uk-2-export | complete | [copy](scripts/pipeline_kaggle-565321f82700.py) |
| [`real-uk-2`](runs/real-uk-2.json) | 2026-12-26 | 2.7 CPU | measuring | `LANGUAGE_CODE=uk COMMIT=563cd833083751ca0aeefbdac7cacf404d24f7cd PACKS=base,tuned` | bench-noise, asr-uk-2-export | complete | `563cd83` |
| [`real-nl-2`](runs/real-nl-2.json) | 2026-12-26 | 2.5 CPU | measuring | `LANGUAGE_CODE=nl COMMIT=563cd833083751ca0aeefbdac7cacf404d24f7cd PACKS=base,tuned` | bench-noise, asr-nl-2-export | complete | `563cd83` |
| [`pipe-uk-dialects-2`](runs/pipe-uk-dialects-2.json) | 2026-12-26 | 0.3 CPU | measuring | `LANGUAGE_CODE=uk SET=dialects ROOM=- VARIANTS=base:0.2,tuned:0.2 COMMIT=563cd833083751ca0aeefbdac7cacf404d24f7cd` | asr-uk-2-export | complete | [copy](scripts/pipeline_kaggle-565321f82700.py) |
| [`pipe-nl-voxpopuli-2`](runs/pipe-nl-voxpopuli-2.json) | 2026-12-26 | 0.7 CPU | measuring | `LANGUAGE_CODE=nl SET=voxpopuli ROOM=- VARIANTS=base:0.2,tuned:0.2 COMMIT=563cd833083751ca0aeefbdac7cacf404d24f7cd` | asr-nl-2-export | complete | [copy](scripts/pipeline_kaggle-565321f82700.py) |
| [`asr-uk-2-export`](runs/asr-uk-2-export.json) | 2026-12-26 | 0.0 CPU | export | `ONLY=uk SOURCE_URL=https://huggingface.co/nvidia/stt_ua_fastconformer_hybrid_large_pc` | asr-nluk-2 | complete | [copy](scripts/export_kaggle-816924b4d775.py) |
| [`asr-nl-2-export`](runs/asr-nl-2-export.json) | 2026-12-26 | 0.0 CPU | export | `ONLY=nl SOURCE_URL=https://huggingface.co/nvidia/stt_nl_fastconformer_hybrid_large_pc` | asr-nluk-2 | complete | [copy](scripts/export_kaggle-816924b4d775.py) |
| [`try-asr-nl-2`](runs/try-asr-nl-2.json) | 2026-12-26 | 0.1 CPU | trial | `LANGUAGE_CODE=nl LIMIT=8 HOURS=1` |  | complete | `14856c7` |
| [`real-ru`](runs/real-ru.json) | 2026-12-26 | 1.7 CPU | measuring | `LANGUAGE_CODE=ru COMMIT=ea09db9df0a469a45a330916182051740f87c1b7` | bench-noise | complete | `838cb73` |
| [`real-fr`](runs/real-fr.json) | 2026-12-26 | 1.6 CPU | measuring | `LANGUAGE_CODE=fr COMMIT=ea09db9df0a469a45a330916182051740f87c1b7` | bench-noise | complete | `838cb73` |
| [`real-de`](runs/real-de.json) | 2026-12-26 | 1.0 CPU | measuring | `LANGUAGE_CODE=de COMMIT=ea09db9df0a469a45a330916182051740f87c1b7` | bench-noise | complete | `838cb73` |
| [`try-asr-sk`](runs/try-asr-sk.json) | 2026-12-26 | 0.1 CPU | trial | `PUPILS=pl LIMIT=10` | try-sk-data | complete | `6e0abfb` |
| [`real-it`](runs/real-it.json) | 2026-12-26 | 3.5 CPU | measuring | `LANGUAGE_CODE=it COMMIT=ea09db9df0a469a45a330916182051740f87c1b7 PACKS=base,tuned` | bench-noise, asr-it-export | complete | `838cb73` |
| [`try-sk-data`](runs/try-sk-data.json) | 2026-12-26 | 0.0 CPU | trial | `SHARDS=2 LIMIT=60` |  | complete | `baca3cd` |
| [`teach-sk-app`](runs/teach-sk-app.json) | 2026-12-26 | 0.5 CPU | measuring | `LANGUAGE_CODE=sk MODELS=app` |  | complete | `29adcdb` |
| [`real-nl`](runs/real-nl.json) | 2026-12-26 | 2.0 CPU | measuring | `LANGUAGE_CODE=nl COMMIT=ea09db9df0a469a45a330916182051740f87c1b7 PACKS=base,tuned` | bench-noise, asr-tuned-1 | complete | `838cb73` |
| [`real-uk`](runs/real-uk.json) | 2026-12-26 | 2.9 CPU | measuring | `LANGUAGE_CODE=uk COMMIT=ea09db9df0a469a45a330916182051740f87c1b7 PACKS=base,tuned` | bench-noise, asr-tuned-1 | complete | `838cb73` |
| [`try-esca`](runs/try-esca.json) | 2026-12-26 | 0.1 CPU | trial | `STAGE=teach PAIR=es-ca LIMIT=300 BEAM=2` | mt-es-sentences | complete | `08a570b` |
| [`try-enca`](runs/try-enca.json) | 2026-12-26 | 0.1 CPU | trial | `STAGE=teach PAIR=en-ca LIMIT=300 BEAM=2` | mt-ende-sentences | complete | `08a570b` |
| [`real-ca`](runs/real-ca.json) | 2026-12-26 | 2.5 CPU | measuring | `LANGUAGE_CODE=ca COMMIT=ea09db9df0a469a45a330916182051740f87c1b7` | bench-noise | complete | `838cb73` |
| [`real-en`](runs/real-en.json) | 2026-12-26 | 1.2 CPU | measuring | `LANGUAGE_CODE=en COMMIT=ea09db9df0a469a45a330916182051740f87c1b7` | bench-noise | complete | `838cb73` |
| [`try-enes-2`](runs/try-enes-2.json) | 2026-12-26 | 0.5 CPU | trial | `STAGE=teach+train PAIR=en-es STUDENTS=tiny+2r,tiny+2 REVERSED=mt-es-pairs LIMIT=40 STEPS=30` | mt-ende-sentences, mt-es-pairs | complete | `08a570b` |
| [`try-tpu`](runs/try-tpu.json) | 2026-12-26 | CPU | trial |  |  | Kaggle gave a machine without a TPU | [copy](scripts/try_tpu_kaggle-29a4fcdf4b8d.py) |
| [`real-es`](runs/real-es.json) | 2026-12-26 | 1.0 CPU | measuring | `LANGUAGE_CODE=es COMMIT=ea09db9df0a469a45a330916182051740f87c1b7` | bench-noise | complete | `838cb73` |
| [`real-sk`](runs/real-sk.json) | 2026-12-26 | 0.7 CPU | measuring | `LANGUAGE_CODE=sk COMMIT=ea09db9df0a469a45a330916182051740f87c1b7` | bench-noise | complete | `838cb73` |
| [`teach-sk`](runs/teach-sk.json) | 2026-12-26 | 1.5 CPU | measuring | `LANGUAGE_CODE=sk MODELS=kinit/parakeet-tdt-0.6b-v3-sk,nvidia/parakeet-tdt-0.6b-v3,app` |  | error | `838cb73` |
| [`try-enes`](runs/try-enes.json) | 2026-12-26 | 0.1 CPU | trial | `STAGE=teach PAIR=en-es LIMIT=300 BEAM=2` | mt-ende-sentences | complete | `838cb73` |
| [`teach-uk`](runs/teach-uk.json) | 2026-12-26 | 0.8 CPU | measuring | `LANGUAGE_CODE=uk MODELS=nvidia/parakeet-tdt-0.6b-v3,app` | asr-tuned-1 | complete | `ab9a02e` |
| [`teach-nl`](runs/teach-nl.json) | 2026-12-26 | 0.6 CPU | measuring | `LANGUAGE_CODE=nl MODELS=nvidia/parakeet-tdt-0.6b-v3,app` | asr-tuned-1 | complete | `ab9a02e` |
| [`bench-noise`](runs/bench-noise.json) | 2026-12-26 | 0.2 CPU | measuring | `STAGE=noise` |  | complete | `ab9a02e` |
| [`pipe-it-vox`](runs/pipe-it-vox.json) | 2026-12-26 | 2.8 CPU | measuring | `LANGUAGE_CODE=it SET=voxpopuli CLIPS=2000 ROOM=- VARIANTS=base:0.2,tuned:0.2` | asr-it-export | complete | [copy](scripts/pipeline_kaggle-1bb44b1d19fd.py) |
| [`pipe-it-tuned`](runs/pipe-it-tuned.json) | 2026-12-26 | 2.0 CPU | measuring | `LANGUAGE_CODE=it VARIANTS=base:0.2,tuned:0.2` | asr-it-export | complete | [copy](scripts/pipeline_kaggle-1bb44b1d19fd.py) |
| [`asr-it-export`](runs/asr-it-export.json) | 2026-12-26 | 0.0 CPU | export | `SOURCE_URL=https://huggingface.co/nvidia/stt_it_fastconformer_hybrid_large_pc ORIGINAL=nvidia/stt_it_fastconformer_hybrid_large_pc MIX=0.7` | asr-ru-it-2 | complete | [copy](scripts/export_kaggle-4ef6c04236dd.py) |
| [`asr-ru-mix`](runs/asr-ru-mix.json) | 2026-12-25 | 1.4 CPU | measuring | `LANGUAGE_CODE=ru EVALUATE=mixes` | asr-ru-it-2 | Russian: no mix gains | `48e3ae2` |
| [`asr-it-mix`](runs/asr-it-mix.json) | 2026-12-25 | 2.9 CPU | measuring | `LANGUAGE_CODE=it EVALUATE=mixes` | asr-ru-it-2 | Chose 0.7 of the trained Italian weights: the best mix that loses on no development set | `48e3ae2` |
| [`mt-try-3`](runs/mt-try-3.json) | 2026-12-25 | 0.1 CPU | trial | `STAGE=train PAIR=en-uk STUDENTS=short HUMAN=1 LIMIT=20 STEPS=4 TOKENS=1000` | mt-uk-pairs | complete | `86e42a2` |
| [`mt-try-2`](runs/mt-try-2.json) | 2026-12-25 | 0.1 CPU | trial | `STAGE=train PAIR=es-en STUDENTS=short,short3 LIMIT=20 STEPS=6 TOKENS=1000` | mt-es-pairs, mt-es-1 | complete | `a58159f` |
| [`pipe-uk-television`](runs/pipe-uk-television.json) | 2026-12-25 | 0.6 CPU | measuring | `LANGUAGE_CODE=uk SET=television ROOM=- VARIANTS=base:0,tuned:0` | asr-tuned-1 | complete | [copy](scripts/pipeline_kaggle-e5af8ffbb87a.py) |
| [`pipe-uk-dialects`](runs/pipe-uk-dialects.json) | 2026-12-25 | 0.3 CPU | measuring | `LANGUAGE_CODE=uk SET=dialects ROOM=- VARIANTS=base:0,tuned:0` | asr-tuned-1 | complete | [copy](scripts/pipeline_kaggle-e5af8ffbb87a.py) |
| [`pipe-ca`](runs/pipe-ca.json) | 2026-12-25 | 2.2 CPU | measuring | `LANGUAGE_CODE=ca VARIANTS=base:0,base:0.2` | asr-tuned-1 | complete | [copy](scripts/pipeline_kaggle-56e466154a98.py) |
| [`pipe-it`](runs/pipe-it.json) | 2026-12-25 | 1.8 CPU | measuring | `LANGUAGE_CODE=it VARIANTS=base:0,base:0.2` | asr-tuned-1 | complete | [copy](scripts/pipeline_kaggle-56e466154a98.py) |
| [`pipe-fr-vox`](runs/pipe-fr-vox.json) | 2026-12-25 | 0.7 CPU | measuring | `LANGUAGE_CODE=fr SET=voxpopuli ROOM=- VARIANTS=base:0,tuned:0` | asr-fr-1-export | complete | [copy](scripts/pipeline_kaggle-56e466154a98.py) |
| [`pipe-fr-tuned`](runs/pipe-fr-tuned.json) | 2026-12-25 | 2.2 CPU | measuring | `LANGUAGE_CODE=fr VARIANTS=base:0,tuned:0,base:0.2,tuned:0.2` | asr-fr-1-export | complete | [copy](scripts/pipeline_kaggle-56e466154a98.py) |
| [`asr-fr-1-export`](runs/asr-fr-1-export.json) | 2026-12-25 | 0.0 CPU | export | `SOURCE_URL=https://huggingface.co/nvidia/stt_fr_fastconformer_hybrid_large_pc` | asr-fr-1-model | complete | [copy](scripts/export_kaggle-fd1b6dcf99b3.py) |
| [`pipe-de`](runs/pipe-de.json) | 2026-12-25 | 1.8 CPU | measuring | `LANGUAGE_CODE=de VARIANTS=base:0,base:0.2` | asr-tuned-1 | complete | [copy](scripts/pipeline_kaggle-708148459f22.py) |
| [`pipe-es`](runs/pipe-es.json) | 2026-12-25 | 1.5 CPU | measuring | `LANGUAGE_CODE=es VARIANTS=base:0,base:0.2` | asr-tuned-1 | complete | [copy](scripts/pipeline_kaggle-708148459f22.py) |
| [`pipe-fr`](runs/pipe-fr.json) | 2026-12-25 | 1.1 CPU | measuring | `LANGUAGE_CODE=fr VARIANTS=base:0,base:0.2` | asr-tuned-1 | complete | [copy](scripts/pipeline_kaggle-708148459f22.py) |
| [`pipe-nl-vox`](runs/pipe-nl-vox.json) | 2026-12-25 | 0.6 CPU | measuring | `LANGUAGE_CODE=nl SET=voxpopuli ROOM=- VARIANTS=base:0,tuned:0` | asr-tuned-1 | complete | [copy](scripts/pipeline_kaggle-b6dbcb4d9e49.py) |
| [`pipe-en`](runs/pipe-en.json) | 2026-12-25 | 0.8 CPU | measuring | `LANGUAGE_CODE=en VARIANTS=base:0,base:0.2` | asr-tuned-1 | complete | [copy](scripts/pipeline_kaggle-d13cd28326fa.py) |
| [`lid-3-export`](runs/lid-3-export.json) | 2026-12-25 | 0.0 CPU | export | `WEIGHT=0.5` | lid-3 | complete | [copy](scripts/export_lid_kaggle-43884713d109.py) |
| [`pipe-uk-02`](runs/pipe-uk-02.json) | 2026-12-25 | 1.2 CPU | measuring | `LANGUAGE_CODE=uk VARIANTS=base:0.2,tuned:0.2` | asr-tuned-1 | complete | [copy](scripts/pipeline_kaggle-d13cd28326fa.py) |
| [`pipe-uk-0`](runs/pipe-uk-0.json) | 2026-12-25 | 1.1 CPU | measuring | `LANGUAGE_CODE=uk VARIANTS=base:0,tuned:0` | asr-tuned-1 | complete | [copy](scripts/pipeline_kaggle-d13cd28326fa.py) |
| [`pipe-ru`](runs/pipe-ru.json) | 2026-12-25 | 1.4 CPU | measuring | `LANGUAGE_CODE=ru VARIANTS=base:0,base:0.2` | asr-tuned-1 | complete | [copy](scripts/pipeline_kaggle-d13cd28326fa.py) |
| [`pipe-nl`](runs/pipe-nl.json) | 2026-12-25 | 1.1 CPU | measuring | `LANGUAGE_CODE=nl VARIANTS=base:0,tuned:0,base:0.2,tuned:0.2` | asr-tuned-1 | complete | [copy](scripts/pipeline_kaggle-d13cd28326fa.py) |
| [`mt-try-short`](runs/mt-try-short.json) | 2026-12-25 | CPU | trial | `STAGE=train PAIR=en-uk LIMIT=40 TOKENS=1000 STUDENTS=short STEPS=300` | mt-try-en-uk | complete | [copy](scripts/distill_kaggle-b57189cc4f21.py) |
| [`pipe-try`](runs/pipe-try.json) | 2026-12-25 | 0.0 CPU | measuring | `LANGUAGE_CODE=nl COUNT=8 VARIANTS=base:0,tuned:0.2` | asr-tuned-1 | complete | [copy](scripts/pipeline_kaggle-d13cd28326fa.py) |
| [`asr-uk-1-export`](runs/asr-uk-1-export.json) | 2026-12-25 | 0.0 CPU | export | `SOURCE_URL=https://huggingface.co/nvidia/stt_ua_fastconformer_hybrid_large_pc` | asr-uk-1-model | complete | [copy](scripts/export_kaggle-fd1b6dcf99b3.py) |
| [`asr-nl-1-export`](runs/asr-nl-1-export.json) | 2026-12-25 | 0.0 CPU | export | `SOURCE_URL=https://huggingface.co/nvidia/stt_nl_fastconformer_hybrid_large_pc` | asr-nl-1-model | complete | [copy](scripts/export_kaggle-fd1b6dcf99b3.py) |
| [`asr-try-two`](runs/asr-try-two.json) | 2026-12-25 | 0.1 CPU | trial | `LANGUAGE_CODE=it,fr EVALUATE=original LIMIT=20` |  | complete | `87a9368` |
| [`asr-uk-1-tuned-d`](runs/asr-uk-1-tuned-d.json) | 2026-12-25 | 0.2 CPU | measuring | `LANGUAGE_CODE=uk EVALUATE=tuned SETS=dialects` | asr-uk-1-model | complete | [copy](scripts/finetune_kaggle-0599e09ca343.py) |
| [`asr-uk-1-original-d`](runs/asr-uk-1-original-d.json) | 2026-12-25 | 0.1 CPU | measuring | `LANGUAGE_CODE=uk EVALUATE=original SETS=dialects` |  | complete | [copy](scripts/finetune_kaggle-0599e09ca343.py) |
| [`asr-nl-1-tuned-b`](runs/asr-nl-1-tuned-b.json) | 2026-12-25 | 0.2 CPU | measuring | `LANGUAGE_CODE=nl EVALUATE=tuned SETS=unseen,cv` | asr-nl-1-model | complete | [copy](scripts/finetune_kaggle-bbf597efc8c3.py) |
| [`asr-nl-1-tuned-a`](runs/asr-nl-1-tuned-a.json) | 2026-12-25 | 0.1 CPU | measuring | `LANGUAGE_CODE=nl EVALUATE=tuned SETS=fleurs` | asr-nl-1-model | complete | [copy](scripts/finetune_kaggle-bbf597efc8c3.py) |
| [`asr-nl-1-original-b`](runs/asr-nl-1-original-b.json) | 2026-12-25 | 0.3 CPU | measuring | `LANGUAGE_CODE=nl EVALUATE=original SETS=unseen,cv` |  | complete | [copy](scripts/finetune_kaggle-bbf597efc8c3.py) |
| [`asr-nl-1-original-a`](runs/asr-nl-1-original-a.json) | 2026-12-25 | 0.1 CPU | measuring | `LANGUAGE_CODE=nl EVALUATE=original SETS=fleurs` |  | complete | [copy](scripts/finetune_kaggle-bbf597efc8c3.py) |
| [`asr-uk-1-tuned-b`](runs/asr-uk-1-tuned-b.json) | 2026-12-25 | 0.3 CPU | measuring | `LANGUAGE_CODE=uk EVALUATE=tuned SETS=unseen,cv` | asr-uk-1-model | complete | [copy](scripts/finetune_kaggle-bbf597efc8c3.py) |
| [`asr-uk-1-tuned-a`](runs/asr-uk-1-tuned-a.json) | 2026-12-25 | 0.2 CPU | measuring | `LANGUAGE_CODE=uk EVALUATE=tuned SETS=fleurs` | asr-uk-1-model | complete | [copy](scripts/finetune_kaggle-bbf597efc8c3.py) |
| [`asr-uk-1-original-b`](runs/asr-uk-1-original-b.json) | 2026-12-25 | 0.3 CPU | measuring | `LANGUAGE_CODE=uk EVALUATE=original SETS=unseen,cv` |  | complete | [copy](scripts/finetune_kaggle-bbf597efc8c3.py) |
| [`asr-uk-1-original-a`](runs/asr-uk-1-original-a.json) | 2026-12-25 | 0.3 CPU | measuring | `LANGUAGE_CODE=uk EVALUATE=original SETS=fleurs` |  | complete | [copy](scripts/finetune_kaggle-bbf597efc8c3.py) |
| [`asr-uk-1-tuned`](runs/asr-uk-1-tuned.json) | 2026-12-25 | 0.0 CPU | measuring | `LANGUAGE_CODE=uk EVALUATE=tuned` | asr-uk-1 | error | [copy](scripts/finetune_kaggle-6d2e7fec87ac.py) |
| [`asr-uk-1-original`](runs/asr-uk-1-original.json) | 2026-12-25 | 0.0 CPU | measuring | `LANGUAGE_CODE=uk EVALUATE=original` | asr-uk-1 | error | [copy](scripts/finetune_kaggle-6d2e7fec87ac.py) |
| [`mt-try-train-uk`](runs/mt-try-train-uk.json) | 2026-12-25 | 0.3 CPU | trial | `STAGE=train PAIR=en-uk TOKENS=1000 STUDENTS=base,short LIMIT=40` | mt-try-en-uk | complete | [copy](scripts/distill_kaggle-8322b5627878.py) |
| [`mt-try-train-es`](runs/mt-try-train-es.json) | 2026-12-25 | 0.2 CPU | trial | `STAGE=train PAIR=es-en TOKENS=1000 LIMIT=40` | mt-try-es-en | complete | [copy](scripts/distill_kaggle-8322b5627878.py) |
| [`mt-try-teach`](runs/mt-try-teach.json) | 2026-12-25 | 0.1 CPU | trial | `STAGE=teach PAIR=es-en LIMIT=40` |  | complete | [copy](scripts/distill_kaggle-8322b5627878.py) |
| [`mt-try-es-en`](runs/mt-try-es-en.json) | 2026-12-25 | 0.6 CPU | trial | `STAGE=teach PAIR=es-en LIMIT=40` |  | complete | [copy](scripts/distill_kaggle-19f9f257bb05.py) |
| [`mt-try-en-uk`](runs/mt-try-en-uk.json) | 2026-12-25 | 0.1 CPU | trial | `STAGE=teach PAIR=en-uk LIMIT=40` |  | complete | [copy](scripts/distill_kaggle-19f9f257bb05.py) |
| [`asr-smoke`](runs/asr-smoke.json) | 2026-12-25 | 0.1 GPU | trial | `LANGUAGE_CODE=nl LIMIT=80` |  | error | [copy](scripts/finetune_kaggle-4796a33886e5.py) |
| [`smoke`](runs/smoke.json) | 2026-12-25 | GPU | trial |  |  | error | [copy](scripts/train_kaggle-341a9fcba636.py) |

## Data and models used

The versions in [`sources.json`](sources.json), which every run downloads. The last column counts the training and data runs that used each.

| Source | Kind | Version | Licence | Runs |
| --- | --- | --- | --- | --- |
| [google/fleurs](https://huggingface.co/datasets/google/fleurs/tree/70bb2e84b976b7e960aa89f1c648e09c59f894dd) | data | `70bb2e8` | CC BY 4.0 | 13 |
| [fsicoli/common_voice_17_0](https://huggingface.co/datasets/fsicoli/common_voice_17_0/tree/8262c16bf297c87a9cd88c51997c4758ed7a8ba2) | data | `8262c16` | CC0 1.0 | 17 |
| [fsicoli/common_voice_22_0](https://huggingface.co/datasets/fsicoli/common_voice_22_0/tree/ae911de250fe9375d08e2daa2105b671d659d446) | data | `ae911de` | CC0 1.0 | 1 |
| [facebook/voxpopuli](https://huggingface.co/datasets/facebook/voxpopuli/tree/42f01879c780b4a2e90ec0b4f616c2ece526e4f1) | data | `42f0187` | CC0 1.0 (the Parliament's recordings: see its card) | 12 |
| [facebook/multilingual_librispeech](https://huggingface.co/datasets/facebook/multilingual_librispeech/tree/2e83e61823b4c47dcbcb1980bb88601274127609) | data | `2e83e61` | CC BY 4.0 | 1 |
| [openslr/librispeech_asr](https://huggingface.co/datasets/openslr/librispeech_asr/tree/71cacbfb7e2354c4226d01e70d77d5fca3d04ba1) | data | `71cacbf` | CC BY 4.0 | 1 |
| [edinburghcstr/ami](https://huggingface.co/datasets/edinburghcstr/ami/tree/46f28f2503e2ec48f8867a84eef356c70476beab) | data | `46f28f2` | CC BY 4.0 | 1 |
| [distil-whisper/earnings22](https://huggingface.co/datasets/distil-whisper/earnings22/tree/0a034f9ed86d33a3859d9025d3e621cf243773ab) | data | `0a034f9` | CC BY-SA 4.0 (Rev's own licence of Earnings-22; this copy's card says CC BY 4.0): only listened to, as a test | 1 |
| [projecte-aina/parlament_parla_v3](https://huggingface.co/datasets/projecte-aina/parlament_parla_v3/tree/10743b326fd465ce3a5f38b17a0131d3b63a46b0) | data | `10743b3` | CC BY 4.0 | 1 |
| [BSC-LT/distilled-catalan-youtube-speech](https://huggingface.co/datasets/BSC-LT/distilled-catalan-youtube-speech/tree/85ac3a24f6167d400d99b271e9de74f3a5c7f3d8) | data | `85ac3a2` | MIT; the recordings are CC BY videos of YouTube: only listened to, as a test | 1 |
| [bond005/podlodka_speech](https://huggingface.co/datasets/bond005/podlodka_speech/tree/4a9161485a70ea849ccaa54a72faa9bfc0a60627) | data | `4a91614` | none stated: only listened to, as a test | 2 |
| [KSE-RESEARCH-Group/ukr-dialects-audio-dataset](https://huggingface.co/datasets/KSE-RESEARCH-Group/ukr-dialects-audio-dataset/tree/92152824f5f1fcdde135cd1d1a8e5d0be5e30e35) | data | `9215282` | CC BY 4.0 | 1 |
| [Yehor/broadcast-speech-uk](https://huggingface.co/datasets/Yehor/broadcast-speech-uk/tree/27e4576fce533f0b37c30f9c04ee4fc49020e1e8) | data | `27e4576` | none stated: only listened to, as a test | 2 |
| [espnet/yodas3.1](https://huggingface.co/datasets/espnet/yodas3.1/tree/0f84863482334602de47c4bfe2ff8f0b1dd25a46) | data | `0f84863` | CC BY 3.0 (the recordings, given by their authors on YouTube; the collection is CC BY 4.0) | 5 |
| [streams-sro/trepal](https://huggingface.co/datasets/streams-sro/trepal/tree/7618dcd3a88a81e6db53e72e7024a64b66503acb) | data | `7618dcd` | CC BY 4.0 | 1 |
| [OpenAssistant/oasst2](https://huggingface.co/datasets/OpenAssistant/oasst2/tree/179dd21fc55192153d94adb0e0ce8f69e222bf75) | data | `179dd21` | Apache-2.0 | 6 |
| [HuggingFaceFW/fineweb](https://huggingface.co/datasets/HuggingFaceFW/fineweb/tree/9bb295ddab0e05d785b879661af7260fed5140fc) | data | `9bb295d` | ODC-By 1.0 | 4 |
| [HuggingFaceFW/fineweb-2](https://huggingface.co/datasets/HuggingFaceFW/fineweb-2/tree/af9c13333eb981300149d5ca60a8e9d659b276b9) | data | `af9c133` | ODC-By 1.0 | 6 |
| [speechbrain/lang-id-voxlingua107-ecapa](https://huggingface.co/speechbrain/lang-id-voxlingua107-ecapa/tree/0253049ae131d6a4be1c4f0d8b0ff483a0f8c8e9) | model | `0253049` | Apache-2.0 | 3 |
| [nvidia/stt_de_fastconformer_hybrid_large_pc](https://huggingface.co/nvidia/stt_de_fastconformer_hybrid_large_pc/tree/f4df00ef37d9b044cb19d824dde17cc65f68630e) | model | `f4df00e` | CC BY 4.0 | 2 |
| [nvidia/stt_es_fastconformer_hybrid_large_pc](https://huggingface.co/nvidia/stt_es_fastconformer_hybrid_large_pc/tree/d3fcff82e2ddec13517256402aa5da86400c5893) | model | `d3fcff8` | CC BY 4.0 | 1 |
| [nvidia/stt_fr_fastconformer_hybrid_large_pc](https://huggingface.co/nvidia/stt_fr_fastconformer_hybrid_large_pc/tree/c33feae0b85396ede1545f8aac5b3e78fa4371f0) | model | `c33feae` | CC BY 4.0 | 1 |
| [nvidia/stt_hr_fastconformer_hybrid_large_pc](https://huggingface.co/nvidia/stt_hr_fastconformer_hybrid_large_pc/tree/27c9225af6529e4d7e9e29aa6cbb8fe65321982f) | model | `27c9225` | CC BY 4.0 | 1 |
| [nvidia/stt_it_fastconformer_hybrid_large_pc](https://huggingface.co/nvidia/stt_it_fastconformer_hybrid_large_pc/tree/10f1a5a3614bc70e9c89b183a8a460b29e1a2521) | model | `10f1a5a` | CC BY 4.0 | 4 |
| [nvidia/stt_nl_fastconformer_hybrid_large_pc](https://huggingface.co/nvidia/stt_nl_fastconformer_hybrid_large_pc/tree/609f83107265ae2357dd90645f5ac885179cb15c) | model | `609f831` | CC BY 4.0 | 2 |
| [nvidia/stt_pl_fastconformer_hybrid_large_pc](https://huggingface.co/nvidia/stt_pl_fastconformer_hybrid_large_pc/tree/90fc78a3d35d7140255f95d4c71cc5593f2d0c4e) | model | `90fc78a` | CC BY 4.0 | 1 |
| [nvidia/stt_ru_fastconformer_hybrid_large_pc](https://huggingface.co/nvidia/stt_ru_fastconformer_hybrid_large_pc/tree/3508825018a834188b025fc89a9abe9ed77530ef) | model | `3508825` | CC BY 4.0 | 2 |
| [nvidia/stt_ua_fastconformer_hybrid_large_pc](https://huggingface.co/nvidia/stt_ua_fastconformer_hybrid_large_pc/tree/da51f457db742cd24faa06002a815dfdce92a78b) | model | `da51f45` | CC BY 4.0 | 2 |
| [nvidia/parakeet-tdt-0.6b-v3](https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3/tree/541d1f99c6b0c3cd0b11a95167540bb8edefd82b) | model | `541d1f9` | CC BY 4.0 |  |
| [nvidia/parakeet-tdt_ctc-110m](https://huggingface.co/nvidia/parakeet-tdt_ctc-110m/tree/431a349f3051ab85c22b9b7a2741b5fe77065665) | model | `431a349` | CC BY 4.0 |  |
| [projecte-aina/stt_ca-es_conformer_transducer_large](https://huggingface.co/projecte-aina/stt_ca-es_conformer_transducer_large/tree/1443963569fb64b5f24b758a6106b9279f9d4aed) | model | `1443963` | CC BY 4.0 |  |
| [kinit/parakeet-tdt-0.6b-v3-sk](https://huggingface.co/kinit/parakeet-tdt-0.6b-v3-sk/tree/cd1ee3b325b9140abcba7b83048f20ebcfffffad) | model | `cd1ee3b` | CC BY 4.0 | 5 |
| [neurlang/zipformer2-66m-streaming-sk](https://huggingface.co/neurlang/zipformer2-66m-streaming-sk/tree/724357ffb7c7fa1c7137ac05b5fb3699b175c71a) | model | `724357f` | CC BY 4.0 |  |
| [Helsinki-NLP/opus-mt-ca-en](https://huggingface.co/Helsinki-NLP/opus-mt-ca-en/tree/b16de52276f0c791f0e4e93ed152481581c2c715) | model | `b16de52` | Apache-2.0 |  |
| [Helsinki-NLP/opus-mt-ca-es](https://huggingface.co/Helsinki-NLP/opus-mt-ca-es/tree/f7f2c138dbff4d4aa6b93190c8a9d84ae7bf0599) | model | `f7f2c13` | Apache-2.0 |  |
| [Helsinki-NLP/opus-mt-de-en](https://huggingface.co/Helsinki-NLP/opus-mt-de-en/tree/1a922f3b32a8e809e17a47d4b32142d8105924e5) | model | `1a922f3` | Apache-2.0 | 3 |
| [Helsinki-NLP/opus-mt-de-uk](https://huggingface.co/Helsinki-NLP/opus-mt-de-uk/tree/a8ddab4329046d95e695b0f8193964f70bb90c65) | model | `a8ddab4` | Apache-2.0 | 1 |
| [Helsinki-NLP/opus-mt-en-ca](https://huggingface.co/Helsinki-NLP/opus-mt-en-ca/tree/b68b9d6a3652d8d0875d9e5054e50bf17e81e1cc) | model | `b68b9d6` | Apache-2.0 |  |
| [Helsinki-NLP/opus-mt-en-de](https://huggingface.co/Helsinki-NLP/opus-mt-en-de/tree/6183067f769a302e3861815543b9f312c71b0ca4) | model | `6183067` | CC BY 4.0 | 3 |
| [Helsinki-NLP/opus-mt-en-es](https://huggingface.co/Helsinki-NLP/opus-mt-en-es/tree/5bc4493d463cf000c1f0b50f8d56886a392ed4ab) | model | `5bc4493` | Apache-2.0 |  |
| [Helsinki-NLP/opus-mt-en-sk](https://huggingface.co/Helsinki-NLP/opus-mt-en-sk/tree/04d19ccd4566720bceeff93623d5cf93be659816) | model | `04d19cc` | Apache-2.0 | 1 |
| [Helsinki-NLP/opus-mt-en-uk](https://huggingface.co/Helsinki-NLP/opus-mt-en-uk/tree/634fdc4b28bf0c8a1d4359cbbcfb29190a09dc0e) | model | `634fdc4` | Apache-2.0 | 3 |
| [Helsinki-NLP/opus-mt-es-ca](https://huggingface.co/Helsinki-NLP/opus-mt-es-ca/tree/d0f388b117d01d511094e1153155884c09033942) | model | `d0f388b` | Apache-2.0 |  |
| [Helsinki-NLP/opus-mt-es-en](https://huggingface.co/Helsinki-NLP/opus-mt-es-en/tree/c96e2c5399ebfae4fc43d9669556b9afa74bb69d) | model | `c96e2c5` | Apache-2.0 | 5 |
| [Helsinki-NLP/opus-mt-es-uk](https://huggingface.co/Helsinki-NLP/opus-mt-es-uk/tree/bbfb340b17d14609665d9bf0b0c9eed303a7caea) | model | `bbfb340` | Apache-2.0 | 1 |
| [Helsinki-NLP/opus-mt-fr-sk](https://huggingface.co/Helsinki-NLP/opus-mt-fr-sk/tree/0bf043ac7f9b57a2672e1d047ce3a90504558f09) | model | `0bf043a` | Apache-2.0 | 1 |
| [Helsinki-NLP/opus-mt-nl-uk](https://huggingface.co/Helsinki-NLP/opus-mt-nl-uk/tree/1742f20a59951f72c98b3a61cc85f056fc2f6b0b) | model | `1742f20` | Apache-2.0 | 2 |
| [Helsinki-NLP/opus-mt-ru-uk](https://huggingface.co/Helsinki-NLP/opus-mt-ru-uk/tree/e1ed571755f7fd90287b6d02e5bac0adcabea484) | model | `e1ed571` | Apache-2.0 | 1 |
| [Helsinki-NLP/opus-mt-sk-en](https://huggingface.co/Helsinki-NLP/opus-mt-sk-en/tree/dd1de0d53e787147ac621680946dd55966049354) | model | `dd1de0d` | Apache-2.0 | 1 |
| [Helsinki-NLP/opus-mt-sk-es](https://huggingface.co/Helsinki-NLP/opus-mt-sk-es/tree/d56d90790eed02d94b9219ed95a0d139eee7aff2) | model | `d56d907` | Apache-2.0 | 1 |
| [Helsinki-NLP/opus-mt-sk-fr](https://huggingface.co/Helsinki-NLP/opus-mt-sk-fr/tree/b2a02275dc81357a7faf1c1d3a185b96c4d43a31) | model | `b2a0227` | Apache-2.0 | 1 |
| [Helsinki-NLP/opus-mt-tc-bible-big-deu_eng_fra_por_spa-gmw](https://huggingface.co/Helsinki-NLP/opus-mt-tc-bible-big-deu_eng_fra_por_spa-gmw/tree/0a10a154b1d057720d03d8227bc59ea9633c590b) | model | `0a10a15` | Apache-2.0 | 1 |
| [Helsinki-NLP/opus-mt-tc-bible-big-gmw-en](https://huggingface.co/Helsinki-NLP/opus-mt-tc-bible-big-gmw-en/tree/5af4b912a33023bc682ee6f27456dab65dbeaa73) | model | `5af4b91` | Apache-2.0 | 1 |
| [Helsinki-NLP/opus-mt-tc-big-ces_slk-en](https://huggingface.co/Helsinki-NLP/opus-mt-tc-big-ces_slk-en/tree/2c4f1841a6cf8a4a79cf8b523c7e8169b5711342) | model | `2c4f184` | CC BY 4.0 |  |
| [Helsinki-NLP/opus-mt-tc-big-en-cat_oci_spa](https://huggingface.co/Helsinki-NLP/opus-mt-tc-big-en-cat_oci_spa/tree/5cac42084e8c40e179cbc83840c5e256319c2664) | model | `5cac420` | CC BY 4.0 | 2 |
| [Helsinki-NLP/opus-mt-tc-big-en-zle](https://huggingface.co/Helsinki-NLP/opus-mt-tc-big-en-zle/tree/708be1d372fe4c358a352f404e6dc9ca0126ba48) | model | `708be1d` | CC BY 4.0 | 1 |
| [Helsinki-NLP/opus-mt-tc-big-itc-itc](https://huggingface.co/Helsinki-NLP/opus-mt-tc-big-itc-itc/tree/a185ba7b3cac07bbd692dd517577b8c2dc7abb2c) | model | `a185ba7` | CC BY 4.0 | 6 |
| [Helsinki-NLP/opus-mt-uk-de](https://huggingface.co/Helsinki-NLP/opus-mt-uk-de/tree/f72b164a363fafddadc342994c89406cba1c0f6c) | model | `f72b164` | Apache-2.0 | 1 |
| [Helsinki-NLP/opus-mt-uk-en](https://huggingface.co/Helsinki-NLP/opus-mt-uk-en/tree/1b9a2a0d1aa2a329d8476d2be5c7b0b27d5397b0) | model | `1b9a2a0` | Apache-2.0 | 1 |
| [Helsinki-NLP/opus-mt-uk-es](https://huggingface.co/Helsinki-NLP/opus-mt-uk-es/tree/b3b59a5c0f677f15905b6745999edfe1c0743d70) | model | `b3b59a5` | Apache-2.0 | 1 |
| [Helsinki-NLP/opus-mt-uk-it](https://huggingface.co/Helsinki-NLP/opus-mt-uk-it/tree/a6a4230c294f9e81413885a1eaa9baaf378c5206) | model | `a6a4230` | Apache-2.0 | 1 |
| [Helsinki-NLP/opus-mt-uk-nl](https://huggingface.co/Helsinki-NLP/opus-mt-uk-nl/tree/e2924abff4fe9ed2b188044d617bf0922eb00ba2) | model | `e2924ab` | Apache-2.0 | 1 |
| [Helsinki-NLP/opus-mt-uk-ru](https://huggingface.co/Helsinki-NLP/opus-mt-uk-ru/tree/d3571bdeda1b75badcc1c63def5d27a10e56f6a2) | model | `d3571bd` | Apache-2.0 | 1 |
| [Helsinki-NLP/opus-mt_tiny_cat-eng](https://huggingface.co/Helsinki-NLP/opus-mt_tiny_cat-eng/tree/a717a864a3452d0f6fdf8d9963e9d2741292ef1a) | model | `a717a86` | Apache-2.0 |  |
| [Helsinki-NLP/opus-mt_tiny_cat-spa](https://huggingface.co/Helsinki-NLP/opus-mt_tiny_cat-spa/tree/0361f5ab4df766c8d19588ad7e892e60b11b52c1) | model | `0361f5a` | Apache-2.0 |  |
| [Helsinki-NLP/opus-mt_tiny_deu-eng](https://huggingface.co/Helsinki-NLP/opus-mt_tiny_deu-eng/tree/d120fdfccd7ba4fadabdc8aba72b86acd473e2b2) | model | `d120fdf` | Apache-2.0 |  |
| [Helsinki-NLP/opus-mt_tiny_eng-cat](https://huggingface.co/Helsinki-NLP/opus-mt_tiny_eng-cat/tree/9028c59be7e616dcf9311cafe1ad1d9f8e2e6f5e) | model | `9028c59` | Apache-2.0 |  |
| [Helsinki-NLP/opus-mt_tiny_eng-deu](https://huggingface.co/Helsinki-NLP/opus-mt_tiny_eng-deu/tree/e17f484673f8c5a3e665b8f9e62ef69d0358b67d) | model | `e17f484` | Apache-2.0 |  |
| [Helsinki-NLP/opus-mt_tiny_eng-spa](https://huggingface.co/Helsinki-NLP/opus-mt_tiny_eng-spa/tree/691fd47381a57d0de256a0e0b201bd83d1f48ba0) | model | `691fd47` | Apache-2.0 | 1 |
| [Helsinki-NLP/opus-mt_tiny_spa-cat](https://huggingface.co/Helsinki-NLP/opus-mt_tiny_spa-cat/tree/791e8d69a8185c7124265d5fd70bf9cd48d79ecc) | model | `791e8d6` | Apache-2.0 |  |
| [Helsinki-NLP/opus-mt_tiny_spa-eng](https://huggingface.co/Helsinki-NLP/opus-mt_tiny_spa-eng/tree/ca15fbd0a8412a473b95e010ad54429a7a34a7ba) | model | `ca15fbd` | Apache-2.0 | 1 |
| [FLORES-200, test sentences](https://dl.fbaipublicfiles.com/nllb/flores200_dataset.tar.gz) | file | `b8b0b76` | CC BY-SA 4.0 | 30 |
| [Tatoeba Challenge, test sentences](https://object.pouta.csc.fi/Tatoeba-Challenge-devtest/test-v2021-08-07.tar) | file | `e9366e1` | CC BY 2.0 FR | 30 |
| [opus-mt-tc-big-cat_oci_spa-en, its authors' release](https://object.pouta.csc.fi/Tatoeba-MT-models/cat%2Boci%2Bspa-eng/opusTCv20210807%2Bbt_transformer-big_2022-03-13.zip) | file | `a2d13b9` | CC BY 4.0 | 4 |
| [DEMAND noise, PCAFETER](https://zenodo.org/records/1227121/files/PCAFETER_16k.zip?download=1) | file | `89be719` | CC BY 4.0 |  |
| [DEMAND noise, PSTATION](https://zenodo.org/records/1227121/files/PSTATION_16k.zip?download=1) | file | `f19565b` | CC BY 4.0 |  |
| [DEMAND noise, SPSQUARE](https://zenodo.org/records/1227121/files/SPSQUARE_16k.zip?download=1) | file | `82e9075` | CC BY 4.0 |  |
| [DEMAND noise, STRAFFIC](https://zenodo.org/records/1227121/files/STRAFFIC_16k.zip?download=1) | file | `2df9b44` | CC BY 4.0 |  |
| [DEMAND noise, TBUS](https://zenodo.org/records/1227121/files/TBUS_16k.zip?download=1) | file | `82e7998` | CC BY 4.0 |  |
| [DEMAND noise, TMETRO](https://zenodo.org/records/1227121/files/TMETRO_16k.zip?download=1) | file | `62deb6b` | CC BY 4.0 |  |
| [Tatoeba, sentences and translations](https://downloads.tatoeba.org/exports/) | data | changes every week; each run notes a checksum | CC BY 2.0 FR | 24 |
