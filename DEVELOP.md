# Developing Tradai

How to set up, test and change the app. What it is: [`README.md`](README.md); how it is built:
[`ARCHITECTURE.md`](ARCHITECTURE.md); agent entry point: [`AGENTS.md`](AGENTS.md).

## Toolchain

Everything the build needs lives in the project's git-ignored `.sdk/` folder, nothing in the home
folder: Flutter 3.50.2 (Dart 3.14.2) in `.sdk/flutter`, the Android SDK (platform 36, build-tools
36.0.0, NDK 28.2) in `.sdk/android`, Temurin JDK 21 in `.sdk/jdk`, and the pub cache, Gradle home,
Android user folder and the Python environment of `tool/opus_mt` beside them. Rust, in `.sdk/rust`, builds TinyASR's
library from its source (`tool/tinyasr/build.sh`, [decision 0061](_agents/decisions/0061-tinyasr-is-a-sixth-library.md)); without it the Android build stops.
`tool/setup_sdk.sh` installs whatever is missing (pinned versions, checksums verified);
`tool/env.sh` points every tool at it and must be sourced in each shell.

- Host tools that are not in `.sdk/`: git, curl, unzip, Node (any recent version) for
  `cmd/check-docs.mjs`, Docker for the emulator, and `uv` or Python 3.12 for `--with-python`.
- iOS needs macOS and Xcode and is not set up yet
  ([decision 0004](_agents/decisions/0004-android-first-ios-later.md)).

```bash
tool/setup_sdk.sh            # once; add --with-python for the model export tool
. tool/env.sh                # in every shell
```

## Running

```bash
flutter run                                   # on a connected phone (USB debugging)
flutter build apk --release --split-per-abi   # build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
```

Install packs from the app's packs screen, or import them from a folder (see [`README.md`](README.md#language-packs)).

To try two linked phones, install the app on two phones on the same Wi-Fi network (or one on the
other's hotspot) and choose "Connect to another phone" in the menu of both. Each phone needs the packs for its
own person's language and the translation from the other person's; the link screen offers them.

With one phone, a computer on the same network can play the other phone, without models: it sends
what is typed on it as what its person said, prints what the phone's person says, and shows what
the phone heard. On the phone, open the help of the link screen and type an address the tool
prints, or call the phone with `--call <address>`.

```bash
dart run tool/link_peer.dart --lang es                  # the computer's person speaks Spanish
dart run tool/link_peer.dart --call 192.168.1.23 --yes --say "Hola, ¿qué tal?"
```

## Tests

```bash
flutter test                                  # unit and widget tests; model tests are skipped
```

The link tests (`test/link/`) open real TCP sockets on the loopback interface; discovery is faked.
`test/link/two_phones_test.dart` links two whole conversation controllers through them, with fake
speech engines.

### Model tests

Tests that load real models run on a Linux x64 computer with the Linux builds of sherpa-onnx,
ONNX Runtime and piper-phonemize from the pub cache. Install the packs once, then run the suite with
the helper, which sets the `TRADAI_*` environment variables the tests read:

```bash
dart run tool/fetch_packs.dart models/tradai-packs vad-silero-v5 asr-en-2 asr-es-3 asr-fr-2 asr-de-3 voice-en-3 voice-en-male-2 voice-es-3 voice-fr-2 voice-fr-male-2 voice-de-2 voice-de-female-2 voice-ca-male \
  mt-en-es-2 mt-es-en-2 mt-en-fr mt-fr-en mt-en-de-2 mt-de-en-2 \
  asr-ca asr-tiny-sk asr-tiny-ru-uk punct-romance voice-ca-3 voice-sk-2 mt-en-ca mt-ca-en mt-es-ca mt-ca-es mt-en-sk mt-sk-en mt-sk-es
dart run tool/fetch_packs.dart models/tradai-packs asr-nemotron-3.5-streaming   # optional, 475 MB
tool/model_tests.sh models/tradai-packs                                         # all tests
tool/model_tests.sh models/tradai-packs test/translation                        # one folder
```

What they check:

- Translation: tokens and output text equal what Hugging Face's `MarianTokenizer` and a Python
  ONNX Runtime greedy decode produce, for all ten directions.
- Speech: a sentence synthesized by a Piper voice is recognized again (English, Spanish, French and
  German through their offline NeMo models, Nemotron, Catalan through its offline Conformer, Slovak
  through TinyASR), and a
  Spanish → French request
  goes through translation and synthesis in the speak isolate.

Our own translation exports are downloaded from the release `models-2` of this repository; if the
assets are not uploaded yet, copy the export folders (see below) into `models/tradai-packs/mt-<pair>/` and
create an empty `.installed` file in each.

Tests for a model whose pack is missing fail with the missing pack named.

### Benchmarks

`tool/bench/` holds Python scripts that compare models the way the app runs them, on public test
sets. They are not part of the quality gate. Their environment goes into `.sdk/` like the rest of
the toolchain:

```bash
uv venv --python 3.12 .sdk/bench-venv
VIRTUAL_ENV=.sdk/bench-venv uv pip install -r tool/bench/requirements.txt
```

`noise_wer.py` (a denoiser or a level normalizer in front of the Slovak recognizer, on speech with
noise; the streaming one, `asr-sk`, which the catalog had until app 0.7.0) and `sk_punct_prep.py` with `punct_translate.dart` (what punctuation does to a translation)
take the same FLEURS folder as `models/fleurs-sk` ([decision 0025](_agents/decisions/0025-slovak-and-catalan-without-training-what-worked.md));
`noise_wer.py` also needs the denoisers of the sherpa-onnx `speech-enhancement-models` release in
`models/denoise`.

`asr_bench.py` compares recognizer packs (streaming transducers, offline NeMo transducers, NeMo
Canary, Omnilingual) on FLEURS: word error rate, compute per second of audio and the wait for the final text
([decision 0014](_agents/decisions/0014-a-streaming-recognizer-for-slovak.md) used the first 79
utterances of the Slovak test archive). FLEURS is public on Hugging Face:

```bash
mkdir -p fleurs-sk
curl -sL -o fleurs-sk/test.tsv https://huggingface.co/datasets/google/fleurs/resolve/main/data/sk_sk/test.tsv
curl -sL https://huggingface.co/datasets/google/fleurs/resolve/main/data/sk_sk/audio/test.tar.gz | tar -xz -C fleurs-sk
.sdk/bench-venv/bin/python -I tool/bench/asr_bench.py fleurs-sk streaming=models/tradai-packs/asr-sk omnilingual=models/tradai-packs/asr-omnilingual
```

`windowed_wer.py` prototypes the windowed decoding of long English utterances
([decision 0021](_agents/decisions/0021-decode-long-english-utterances-in-windows.md)) over the same
decoder, to try its three settings (trigger, margin, context, in seconds) on FLEURS before they go into
the app; it prints the word errors with and without windows. It needs a model's FLEURS test set as above:

```bash
.sdk/bench-venv/bin/python -I tool/bench/windowed_wer.py fleurs-en 100 models/tradai-packs/asr-en-2 8 4 3
```

`mt_bench.dart` translates a file of sentences through a route of translation packs with the app's own
translator and prints the load time and the time per sentence; score its output with chrF
(`sacrebleu`). It compared the direct pairs with the route through English on FLORES-200 devtest
([decision 0033](_agents/decisions/0033-italian-dutch-russian-and-ukrainian.md)):

```bash
dart run tool/bench/mt_bench.dart models/tradai-packs mt-uk-es flores/ukr_Cyrl.devtest out-direct.txt 200
dart run tool/bench/mt_bench.dart models/tradai-packs mt-uk-en,mt-en-es-2 flores/ukr_Cyrl.devtest out-pivot.txt 200
.sdk/bench-venv/bin/sacrebleu flores/spa_Latn.devtest -i out-direct.txt -m chrf -b   # the first 200 lines of the reference
```

`tts_synth.dart` renders a file of sentences (one per line) to WAV files through the app's own
phonemizer and `Synthesizer`, and prints the real-time factor; `tts_score.py` recognizes the files with
a recognizer pack and prints the round-trip word errors; `tts_mos.py` predicts naturalness (UTMOS;
needs torch, in its own environment). They compared the voices of
[decision 0017](_agents/decisions/0017-quality-pass-recognizers-voices-and-memory-plan.md):

```bash
dart run tool/bench/tts_synth.dart models/tradai-packs/voice-ca-3 ca sentences.txt out/ca   # see the file's header for the arguments
.sdk/bench-venv/bin/python -I tool/bench/tts_score.py sentences.txt out/ca models/tradai-packs/asr-ca   # an offline NeMo pack; add `streaming` for asr-sk
```

`final_latency.dart` measures the wait for the final text with the app's own detector, segmenter and
recognizers (see the header of the file; native libraries as in `tool/model_tests.sh`) and writes the
texts to a TSV that can be scored for word errors:

```bash
dart run tool/bench/final_latency.dart models/tradai-packs ca fleurs-ca/test 60 - 0.2 out-ca.tsv   # padding, anticipation
dart run tool/bench/final_latency.dart models/tradai-packs en fleurs-en/test 30 0.8 0.2 - 8        # a device 8 times slower
dart run tool/bench/final_latency.dart models/tradai-packs en fleurs-en/test 30 0.8 0.2 - 1 0.15:0.02   # in a room: speech peak, noise
dart run tool/bench/final_latency.dart models/tradai-packs en fleurs-en/test 200 - 0.2 out-en.tsv 1 - 1.0   # 1.0 s of pre-roll
```

A clip the detector splits at a pause gives several utterances: the wait and the captions are those of
its first, and the texts of all of them, joined, are scored, so a split does not count as lost words.

An offline recognizer's captions and windows follow how long its decodes take, so on a busy computer
the texts of long clips change from run to run. To compare texts, set `TRADAI_DECODE_COST` (for
example `0.03`, about this computer's cost per second of audio): each decode then counts as that many
seconds per second of audio, times the slowdown, and two runs give the same texts whatever else the
computer is doing. The waits it prints are still measured.

The slowdown (8 above) multiplies every processing time (an offline decoder really takes that long), to
stand in for a slower device. It assumes the work scales linearly: it is a sensitivity analysis, not
a measurement on a phone. To compare two versions like for like, check the older commit out in a
`git worktree` and run the same tool from there with the same arguments.

`speak_latency.dart` measures the other half of a turn: the time from a request to the first spoken
audio (translation and synthesis of the first sentence) on a worker that already loaded the pair, and
the cold load of the pair. It needs the native libraries as `tool/model_tests.sh` does:

```bash
dart run tool/bench/speak_latency.dart models/tradai-packs en es sentences.txt 20   # one sentence per line
```

`first_tap.dart` measures what the first tap on the microphone and the first change of speaker wait for: starting
the isolates and loading each model of a pair, one line each, and the same taps with the recognizers loaded
ahead. It needs the same libraries:

```bash
dart run tool/bench/first_tap.dart models/tradai-packs en es 3   # medians of three runs
```

### Training runs

Models are trained further on Kaggle's free GPUs. [`tool/training/README.md`](tool/training/README.md) lists every run: its code, settings, data and
result, and the pack it became ([decision 0046](_agents/decisions/0046-every-training-run-is-recorded.md)). `tool/kaggle.sh` pushes a script and writes the record; its header
says what it needs.

```bash
tool/kaggle.sh asr-nl-4 tool/nemo/finetune_kaggle.py LANGUAGE_CODE=nl HOURS=3   # writes tool/training/runs/asr-nl-4.json
tool/training/runs.py note asr-nl-4 model="Dutch recognizer" trained_on="..." outcome="..." decision=0044 packs=asr-nl-4@asr-7
tool/training/runs.py check                                                    # part of the quality gate
```

Commit the script before you push a run, and `tool/training/` when it has ended. A script downloads only what `tool/training/sources.json` names, through
`hub()`, `pinned()` and `checked()` of `tool/training/kaggle_prelude.py`: read the licence of a new source, then add it there with its revision.

### Exporting the punctuation model

The Catalan punctuation model ([decision 0018](_agents/decisions/0018-punctuation-for-catalan.md)) is
`model.onnx` and `sp.model` of Hugging Face's `1-800-BAD-CODE/punctuation_fullstop_truecase_romance`
(revision `1e8d395731a9e19471cee4b636f034e0cff7b405`). `tool/punct/export.py` casts its outputs to
float and quantizes it (the pinned versions in `tool/punct/requirements.txt`, in a Python 3.12 environment); the two files
are uploaded to the release `punct-1` as `punct-romance.model.onnx` and `punct-romance.sp.model`
(with its licence files, see "Licence files of our releases"), and `tool/punct/reference.py` prints the sentences the app's `Punctuator` must reproduce:

```bash
python -I tool/punct/export.py original/ out/punct-romance
python -I tool/punct/reference.py out/punct-romance "on és l'estació de tren" "bon dia com estàs avui"
```

### Exporting the language identifier

The identifier of the automatic mode ([decision 0037](_agents/decisions/0037-an-automatic-mode-that-finds-out-the-language.md))
is Hugging Face's `speechbrain/lang-id-voxlingua107-ecapa` (revision
`0253049ae131d6a4be1c4f0d8b0ff483a0f8c8e9`), trained further on a free Kaggle GPU by
`tool/lid/train_kaggle.py` ([decision 0038](_agents/decisions/0038-the-language-identifier-trained-further.md)). `tool/lid/export.py` writes it as an ONNX model that takes
raw audio, checks it against SpeechBrain and quantizes it; `tool/bench/lid_bench.py` measures it on the
FLEURS sets in `models/fleurs-*` (see its header). `model.int8.onnx` and `labels.txt` are uploaded to the
release `lang-2` as `lang-id.model.int8.onnx` and `lang-id.labels.txt`, with its licence files:

```bash
uv venv --python 3.12 .sdk/lid-venv
VIRTUAL_ENV=.sdk/lid-venv uv pip install --index-strategy unsafe-best-match -r tool/lid/requirements.txt
tool/kaggle.sh lid-3 tool/lid/train_kaggle.py STEPS=7000     # needs a Kaggle account: see its header
.sdk/lid-venv/bin/python -I tool/lid/export.py original/ out/lang-id models/kaggle/lid-3/tuned-0.5.pt
.sdk/lid-venv/bin/python -I tool/bench/lid_bench.py score out/lang-id/model.int8.onnx models en,es,ca scores.npz
```

`test/pipeline/automatic_model_test.dart` runs real speech through the listen isolate in the automatic
mode. It also needs `TRADAI_FLEURS_ROOT=$PWD/models`; `TRADAI_AUTOMATIC_CLIPS` sets the clips per language.

### Exporting translation models

We export every Opus-MT direction ourselves: the tiny models (`Helsinki-NLP/opus-mt_tiny_*`) for
English, Spanish, Catalan, French, German, Italian, Dutch and Russian, and the base models where no
tiny one exists: Slovak, Ukrainian and the direct pairs
([decisions 0015](_agents/decisions/0015-faster-translation.md) and
[0033](_agents/decisions/0033-italian-dutch-russian-and-ukrainian.md)). The export needs Python 3.12 and
the pinned versions in `tool/opus_mt/requirements.txt`, installed into `.sdk/venv`:

```bash
tool/setup_sdk.sh --with-python
py() { "$TRADAI_VENV/bin/python" -I "$@"; }
for p in eng-spa:en-es spa-eng:es-en eng-cat:en-ca cat-eng:ca-en spa-cat:es-ca cat-spa:ca-es; do
  py tool/opus_mt/export.py Helsinki-NLP/opus-mt_tiny_${p%%:*} out/mt-${p##*:}     # a few minutes each
done
for p in en-sk sk-en sk-es; do
  py tool/opus_mt/export.py Helsinki-NLP/opus-mt-$p out/mt-$p                      # about 15 minutes each
done
# models-3 (decision 0033):
for p in eng-fra:en-fr fra-eng:fr-en eng-deu:en-de deu-eng:de-en eng-ita:en-it ita-eng:it-en \
         eng-nld:en-nl nld-eng:nl-en eng-rus:en-ru rus-eng:ru-en; do
  py tool/opus_mt/export.py Helsinki-NLP/opus-mt_tiny_${p%%:*} out3/mt-${p##*:}
done
for p in en-uk uk-en sk-fr fr-sk uk-es es-uk uk-ru ru-uk uk-de de-uk uk-it uk-nl nl-uk; do
  py tool/opus_mt/export.py Helsinki-NLP/opus-mt-$p out3/mt-$p
done
# models-4, the base models that replaced tiny ones (decision 0035):
for p in es-en en-de de-en; do
  py tool/opus_mt/export.py Helsinki-NLP/opus-mt-$p out4/mt-$p
done
# models-5, every base model without the rows of its word table that it never uses (decision 0040). A new
# base model is first counted on a Kaggle GPU (its header says how), and its counts go into used_pieces.json:
for p in es-en en-de de-en en-sk sk-en sk-es en-uk uk-en sk-fr fr-sk uk-es es-uk uk-ru ru-uk uk-de de-uk uk-it uk-nl nl-uk; do
  py tool/opus_mt/trim.py packs/mt-$p out5/mt-$p tool/opus_mt/used_pieces.json $p
done
# English to Ukrainian, trained further on a Kaggle GPU (tool/opus_mt/distill_kaggle.py, decision 0042):
py tool/opus_mt/blend.py Helsinki-NLP/opus-mt-en-uk models/kaggle/mt-uk-3/base 0.5 blend/en-uk
py tool/opus_mt/export.py $PWD/blend/en-uk raw/mt-en-uk
py tool/opus_mt/trim.py raw/mt-en-uk out5/mt-en-uk tool/opus_mt/used_pieces.json en-uk
# models-6: Spanish to English, trained further in the same way (decision 0043):
py tool/opus_mt/blend.py Helsinki-NLP/opus-mt-es-en models/kaggle/mt-es-base/base-human2 0.7 blend/es-en
py tool/opus_mt/export.py $PWD/blend/es-en raw/mt-es-en
py tool/opus_mt/trim.py raw/mt-es-en out6/mt-es-en tool/opus_mt/used_pieces.json es-en
# English to Spanish, the trained weights as they are (a tiny model has no rows to cut):
py tool/opus_mt/export.py $PWD/models/kaggle/mt-enes-1/tiny-human2 out6/mt-en-es
# English and German, three decoder layers (decision 0045):
py tool/opus_mt/export.py $PWD/models/kaggle/mt-de-2/short3 raw/mt-en-de
py tool/opus_mt/export.py $PWD/models/kaggle/mt-de-2/de-en-short3 raw/mt-de-en
for p in en-de de-en; do py tool/opus_mt/trim.py raw/mt-$p out6/mt-$p tool/opus_mt/used_pieces.json $p; done
```

`export.py` converts the model with opset 14 into an encoder and a merged decoder (the first step
and the steps with past key values in one file, chosen by its `use_cache_branch` input), quantizes
both to 8 bits and copies `config.json`, `vocab.json`, `source.spm` and `target.spm`; it prints the
file sizes as JSON. The exported decoder keeps an untied int8 output projection, which makes each
step several times faster than in the Xenova exports, whose tied projection is dequantized at every
step. Check that `vocab.json` has no `>>xxx<<` tokens (multi-target models are not supported, see
[decision 0013](_agents/decisions/0013-chinese-and-russian-are-no-longer-offered.md)).

The translation tests compare the app with a Python reference, `tool/opus_mt/reference.py`
(transformers' `MarianTokenizer` and the same cached greedy decoding through ONNX Runtime). For new
or re-exported models, put its output in `test/translation/marian_translator_test.dart` and the
tokenizer's ids in `sentencepiece_test.dart`, then run the model tests before publishing:

```bash
py tool/opus_mt/reference.py out/mt-en-es "Hello, how are you today?"
```

Upload the files as assets of their release, each named `opus-mt-<pair>.<file>`, which is what
`_ownMtPack` in `lib/catalog/catalog.dart` downloads (`models-5` for the base models and `models-6` for Spanish to English and both ways of German, with a
`target_vocab.json`; of the tiny ones `models-6` for English to Spanish, `models-2` for the others of English, Spanish and Catalan, `models-3` for the rest), and
put the file sizes in the catalog.
A release's assets never change once an app version uses them: new exports go into a new release.
(`models-1`, used by version 0.1.2 and earlier, holds the first Catalan and Slovak exports.) The app
downloads without a login, so the repository must stay public
([decision 0012](_agents/decisions/0012-the-repository-is-public.md)):

```bash
mkdir -p stage && for d in out/mt-*; do
  p=${d#out/mt-}; for f in "$d"/*; do cp "$f" "stage/opus-mt-$p.$(basename "$f")"; done
done
gh release create models-2 --repo tesfayecf/tradai --title "Translation models 2" --notes "Opus-MT ONNX exports" stage/*
```

Then attach the licence files (see "Licence files of our releases").

### Exporting the voices

The sherpa-onnx `tts-models` release holds old Piper voices, many fine-tuned from the Lessac voice,
which forbids commercial use. The voices Piper has retrained since keep their names, so the catalog
packs them itself ([decision 0026](_agents/decisions/0026-voices-whose-whole-licence-chain-allows-commercial-use.md)).
The export needs only `onnx` and `onnxruntime` (versions in `tool/opus_mt/requirements.txt`) and reads
the voice from `rhasspy/piper-voices` at the commit pinned in the script. Before using a voice, open
its `MODEL_CARD` and walk the `Training` line down to a voice "Trained from scratch": every dataset in
the chain must allow commercial use.

```bash
py() { "$TRADAI_VENV/bin/python" -I "$@"; }
for v in es/es_ES/sharvard/medium:es-sharvard fr/fr_FR/siwis/medium:fr-siwis fr/fr_FR/upmc/medium:fr-upmc \
         de/de_DE/thorsten/medium:de-thorsten de/de_DE/kerstin/medium:de-kerstin sk/sk_SK/lili/medium:sk-lili; do
  py tool/piper/export_voice.py ${v%%:*} out/${v##*:} --fp32      # prints the file sizes for the catalog
done
mkdir -p stage && for d in out/*; do for f in "$d"/*; do cp "$f" "stage/voice-$(basename $d).$(basename $f)"; done; done
gh release create voices-1 --repo tesfayecf/tradai --title "Voices 1" --notes "Retrained Piper voices" stage/*
```

The voices of Italian (`it/it_IT/paola/medium`), Dutch (`nl/nl_BE/nathalie/medium`,
`nl/nl_NL/pim/medium`), Russian (`ru/ru_RU/denis/medium`) and Ukrainian (`uk/uk_UA/lada/medium`) are in
the release `voices-2`, made the same way
([decision 0033](_agents/decisions/0033-italian-dutch-russian-and-ukrainian.md)).

Check a new voice with `tool/bench/tts_synth.dart` and `tts_score.py` (round-trip word errors; the
voices model test also measures pitch, which labels female and male). Spanish's Sharvard and French's UPMC
hold two speakers: `speaker_id_map` in the `.onnx.json` says which is which.

### Exporting the recognizers

The Catalan recognizer is `projecte-aina/stt_ca-es_conformer_transducer_large`
([decision 0016](_agents/decisions/0016-a-faster-recognizer-for-catalan.md)), the French one
NVIDIA's `stt_fr_fastconformer_hybrid_large_pc`
([decision 0032](_agents/decisions/0032-nvidia-fastconformer-replaces-kroko.md)), and the Italian,
Dutch, Russian and Ukrainian ones NVIDIA's `stt_{it,nl,ru,ua}_fastconformer_hybrid_large_pc`
([decision 0033](_agents/decisions/0033-italian-dutch-russian-and-ukrainian.md), revisions in
`tool/licences/asr-3/NOTICE.md`). They exist only as NeMo `.nemo` files, so we convert them to the
sherpa-onnx layout; of a hybrid model only the transducer branch is exported (about a minute each). The export needs NeMo, about 5 GB of Python packages
(`tool/nemo/requirements.txt`), installed into `.sdk/nemo-venv`:

```bash
uv venv --python 3.12 .sdk/nemo-venv
VIRTUAL_ENV=.sdk/nemo-venv uv pip install --index-strategy unsafe-best-match -r tool/nemo/requirements.txt
curl -L -O https://huggingface.co/projecte-aina/stt_ca-es_conformer_transducer_large/resolve/main/stt_ca-es_conformer_transducer_large.nemo
.sdk/nemo-venv/bin/python -I tool/nemo/export_transducer.py stt_ca-es_conformer_transducer_large.nemo out/asr-ca \
    https://huggingface.co/projecte-aina/stt_ca-es_conformer_transducer_large   # about 10 minutes
curl -L -O https://huggingface.co/nvidia/stt_fr_fastconformer_hybrid_large_pc/resolve/c33feae0b85396ede1545f8aac5b3e78fa4371f0/stt_fr_fastconformer_hybrid_large_pc.nemo
.sdk/nemo-venv/bin/python -I tool/nemo/export_transducer.py stt_fr_fastconformer_hybrid_large_pc.nemo out/asr-fr \
    https://huggingface.co/nvidia/stt_fr_fastconformer_hybrid_large_pc
```

Each writes `encoder.int8.onnx` (131 to 138 MB), `decoder.int8.onnx`, `joiner.int8.onnx` and
`tokens.txt` (the float models next to them are not used). The weights are quantized to 8 bits except
the depthwise convolutions, which stay in float: quantized per tensor they cost up to 1.7 points of
word errors ([decision 0035](_agents/decisions/0035-quality-over-speed-for-recognizers-and-translation.md)).
`tool/nemo/quantize.py` does that alone, for a float encoder exported earlier or published by
sherpa-onnx (the English one of `asr-4` came from sherpa-onnx's float Parakeet archive); it needs only
`onnx` and `onnxruntime` of `tool/nemo/requirements.txt`:

```bash
.sdk/nemo-venv/bin/python -I tool/nemo/quantize.py out/asr-nl/encoder.onnx out/asr-nl/encoder.int8.onnx
```

The files of `asr-1`, `asr-2` and `asr-3` came from the export before it kept those convolutions in
float; `asr-4` holds the encoders of English, French, Dutch and Catalan quantized again (the other
languages did not change measurably), and the rest of the English model, copied from sherpa-onnx's
int8 archive. Put the four files in
`models/tradai-packs/asr-ca/` (or `asr-fr-2/`, `asr-it/`, ...) with an empty `.installed` file to run the model tests,
compare them with the benchmark (`asr_bench.py FLEURS_DIR 80 nemo=out/asr-ca ...`, on the FLEURS
archive of the language, such as `data/ca_es/audio/test.tar.gz`), and upload the files as assets of
their release, each named `asr-<language>.<file>`: Catalan in `asr-1`, French in `asr-2`, Italian,
Dutch, Russian and Ukrainian in `asr-3`, the encoders quantized again in `asr-4`, Dutch, Ukrainian and Italian trained further
(`tool/nemo/finetune_kaggle.py`, [decision 0041](_agents/decisions/0041-dutch-ukrainian-and-italian-recognizers-trained-further.md)) in `asr-5`, Dutch, Ukrainian and
Italian once more, with people talking behind the speaker ([decision 0044](_agents/decisions/0044-recognizers-trained-with-people-talking-behind.md)), in `asr-6`, and German and Spanish
([decision 0055](_agents/decisions/0055-a-german-recognizer-that-rehearses-what-it-knew.md), [0056](_agents/decisions/0056-a-spanish-recognizer-from-the-version-under-cc-by.md)) in `asr-7`. That is
what the catalog downloads; put their sizes in the catalog. A release's assets never change once an
app version uses them (each app checks the SHA-256 it was built with), so a new export goes into a new release.
Write its digests with `dart run tool/pack_digests.dart --staged models/release/<release>.sha256`, and
compare them once it is published with `dart run tool/pack_digests.dart --check`.
Attach the licence files to the release too (see "Licence files of our releases").

### Licence files of our releases

Apache-2.0 and CC BY 4.0 ask whoever redistributes a model to give the licence text, or a link, with
the files, and to say what was modified. Each release of our own exports therefore carries, besides the
model files, `LICENSE-<name>.txt` (the verbatim licence text) and `NOTICE.md` (the original model, its
author, source, revision and licence, and what we changed). The files are in `tool/licences/`, kept
with the export scripts because they describe what those scripts do: the two licence texts at the top
(`LICENSE-Apache-2.0.txt` for `models-2`, `models-3`, `punct-1`, `lang-1` and `lang-2`, `LICENSE-CC-BY-4.0.txt` for `asr-1`
to `asr-7`, both for `models-4` to `models-6`, whose `opus-mt-en-de` is CC BY 4.0, with `SHA256SUMS`) and a
`NOTICE.md` in a folder named after each release. Change a `NOTICE.md` when an
export script changes what it does, and add one for every new release of our own exports.

`tool/upload_release_licences.sh` attaches them. It only prints what it would do unless you pass
`--upload`, never overwrites or deletes an asset (one that is already in the release is left alone),
and needs `gh` logged in:

```bash
tool/upload_release_licences.sh                    # dry run for every release
tool/upload_release_licences.sh --upload punct-1   # attach to one release
```

Adding a licence file does not change the model files, which never change once an app version uses
them. A new release (such as a `models-7`) gets its files with the same command; add its `NOTICE.md`
and its licences to the script first.

### Device test

`integration_test/device_pipeline_test.dart` runs the real speak and listen isolates on a phone or
emulator: English text is translated to Spanish and spoken, and that speech is recognized again.
It installs the four packs it needs (about 270 MB, so the device needs internet), because
`flutter test` reinstalls the app and so deletes its packs. It prints the time of each stage.

```bash
flutter test integration_test/device_pipeline_test.dart -d <device id>
```

On a 4 GB Android 15 x86_64 emulator (2026-12-06): speak isolate ready in 1.9 s, two sentences
translated and synthesized in 1.7 s, recognizer ready in 4.1 s, 2.7 s of speech recognized in 0.45 s.

### Emulator in Docker

`tool/emulator.sh` runs a headless Android 15 x86_64 emulator (4 GB RAM) in Docker
([decision 0009](_agents/decisions/0009-docker-emulator-for-end-to-end-tests.md)). It needs Docker
and KVM (`/dev/kvm`). The AVD, with installed apps and packs, is kept in a Docker volume.

```bash
tool/emulator.sh build                  # once: builds the image (about 6 GB)
tool/emulator.sh up                     # boots and runs adb connect 127.0.0.1:15555
tool/emulator.sh install                # the x86_64 release APK (build it first)
tool/emulator.sh screenshot shot.png
tool/emulator.sh mic speech.wav         # 16-bit WAV into the microphone (gRPC)
tool/emulator.sh record 10 out.wav      # what the emulator plays, 16 kHz mono
tool/emulator.sh down                   # stop; reset also deletes the AVD volume
```

Use `adb -s 127.0.0.1:15555 ...` or `flutter run -d 127.0.0.1:15555` like any device; to see and
use the screen, run `scrcpy -s 127.0.0.1:15555`.

### End-to-end tests

`tool/e2e/run.sh <packs-dir>` tests the release app on the Docker emulator: it installs it, imports
the packs through the folder picker, and for English→Spanish, Spanish→English, Catalan→Slovak and
Slovak→Catalan plays a sentence into the microphone, checks the caption and translation on screen
and that the translation is played. `E2E_INTEGRATION=1` adds the device test above. Screenshots and
recordings go to `build/e2e/`. The packs folder must hold the packs the script lists; the speech
files in `tool/e2e/speech/` are regenerated with
`tool/model_tests.sh <packs-dir> tool/e2e/speech_fixtures_test.dart`.

```bash
flutter build apk --release --split-per-abi
tool/emulator.sh build
tool/e2e/run.sh <packs-dir>
```

The run takes many minutes. The project owner asked not to run it for UI work: run it for changes
to the audio, the turn flow or the native code, and before a release.

### Screenshots without a device

`test/screens_preview_test.dart` renders the conversation screen in its main states (idle, speaking,
hand-over, hearing, a start problem, missing packs, the language choice), the packs screen, the
settings, the licences and the link screen (phones nearby, help, the code, a conversation in headphones and on the
loudspeaker, ended, missing packs) to PNG files, on a 360 × 740 dp screen with the Roboto and Material Icons fonts from the
Flutter SDK. It is skipped unless `SHOTS` names the output folder. Use it to review a UI change in
seconds. Text without a glyph in that Roboto (arrows, for example) shows as boxes there but not on a
phone, which falls back to its system fonts.

```bash
SHOTS=build/shots flutter test test/screens_preview_test.dart   # the folder must exist
```

`SHOTS_LANGUAGE=de` (or another language code) renders the interface in that language, to check
that its texts fit. `SHOTS_SIZE=320x568` sets the screen size in dp (a small phone here),
`SHOTS_TEXT=2` shows text at 200 %, `SHOTS_THEME=light` uses light colours and `SHOTS_SCALE=3` sets
the pixels per dp; `SHOTS_FALLBACK_FONT` names a font file for the glyphs Roboto lacks, such as
arrows; and `SHOTS_PLAIN_NAMES=1` leaves out the product names of other companies, for images that
are published. The images of the Google Play listing are made from these screens
([`store/README.md`](store/README.md)). `test/ui/fits*_test.dart` checks on every run that nothing
overflows on a small phone in any language, at 100 and 200 %, and that whatever can be tapped has a
name and 48 dp; the pictures show what a test cannot judge.

## Common tasks

- Add a language: [`add-a-language.md`](_agents/workflows/add-a-language.md).
- Record a decision: [`add-a-decision-record.md`](_agents/workflows/add-a-decision-record.md).
- Before a commit: [`run-the-quality-gate.md`](_agents/workflows/run-the-quality-gate.md).

## Contribution workflow

Branch, commit and pull request rules:
[`deliver-a-change-by-pull-request.md`](_agents/workflows/deliver-a-change-by-pull-request.md).

## Definition of done

- The quality gate is green, including the model tests when the change touches models, the
  pipeline or the catalog.
- The release APK builds.
- `_agents/`, `ARCHITECTURE.md` and the READMEs describe the new state.
