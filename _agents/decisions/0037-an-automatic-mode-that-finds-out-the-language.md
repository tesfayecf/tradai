# 0037: An automatic mode that finds out the language

- **Status:** Accepted
- **Date:** 2026-12-24

## Context

The project owner asked for a mode without a button per speaker: the user defines what is translated
into what (at most three mappings, because of the hardware), people talk one at a time, and the app
finds out the language of each utterance. Choosing the side by hand "is not ideal", and "the most
important part is being able to identify if the speaker is using the correct language". The owner had
seen an LLM do this well.

The installed sherpa-onnx identifies languages only with Whisper
([decision 0022](0022-a-listening-mode-for-many-voices-and-languages.md)).

## Decision

1. **An automatic mode on a screen of its own** (`lib/ui/automatic_screen.dart`), with one to three
   `LanguageMapping`s, each from a different language, one microphone and one conversation.
2. **Languages are identified by SpeechBrain's `lang-id-voxlingua107-ecapa`** (Apache-2.0), an
   ECAPA-TDNN exported by `tool/lid/export.py` and run through our ONNX Runtime binding: raw audio in,
   107 scores out, 23 MB with 8-bit weights. The Fourier transform and the mel filters stay in float.
3. **The choice is among the mapped languages only**, guessed after about 1.5 s of speech and then
   every second until it is sure, which starts the captions, and checked again on up to 5 s of speech
   when the utterance ends. A wrong first guess is decoded again by the right recognizer.
4. **Speech in another language is refused**, and the screen names the language it sounded like: when
   the mapped languages hold less than 0.1 of the probability of the app's ten languages.
5. **A doubtful short utterance is refused once**: under 3 s of speech with a confidence below 0.7,
   the app asks to say it again. The next utterance is taken as it is, so a short answer cannot be
   refused for ever.
6. **Memory:** the identifier stays loaded; `DeviceTier.automaticBudgets` gives the speak isolate room
   for the largest direction and the recognizers the rest. On the standard tier three recognizers do
   not fit, and the least recently used is loaded when its language is spoken.

## Rationale

Measured on FLEURS with `tool/bench/lid_bench.py`, 60 clips in each of the ten languages, cut after
some seconds of speech; percentage right, over every set of two or three of the ten languages:

| Speech | 1 s | 2 s | 3 s | 5 s | 8 s |
| --- | --- | --- | --- | --- | --- |
| Among 2 languages, mean | 93.9 | 97.8 | 98.9 | 99.6 | 99.9 |
| Among 3 languages, mean | 90.5 | 96.6 | 98.4 | 99.4 | 99.8 |
| Among 3 languages, worst set | 78.3 | 89.4 | 93.3 | 96.7 | 98.9 |
| Among 3 with white noise at 10 dB, mean (30 clips each) | 87.8 | 93.9 | 97.2 | 98.4 | 99.4 |
| Time on the development machine (2 threads) | 16 ms | 29 ms | 41 ms | 67 ms | 100 ms |

- **Better than Whisper tiny**, the smallest model sherpa-onnx takes: among three languages, on 40
  clips per language, Whisper was right 71.1, 84.8, 91.1 and 95.3 % of the time after 1, 2, 3 and 5 s,
  the ECAPA model 89.5, 95.4, 97.5 and 98.6 %. Catalan against Spanish at 3 s: 75.0 against 98.8 %.
- **Refusing other languages:** the limit of 0.1 refuses 0.9 % of the right speech after 3 s and
  catches 96.3 % of the speech in the app's other languages.
- **Asking again:** of the utterances not refused as another language, 8.4 % are guessed wrong at 1 s
  and 3.0 % at 2 s. Refusing those below 0.7 leaves 4.8 and 1.8 %, and refuses 2.5 and 0.8 % that were
  right.
- **The whole listen isolate** (`test/pipeline/automatic_model_test.dart`, standard tier's budget),
  Spanish, English and Catalan mapped and French as the other language, 8 clips each: 32 of 33
  utterances right. The other was the tail of a clip split at a pause, refused rather than translated.

Three mappings at most is the owner's choice.

## Alternatives considered

- **An LLM.** The project does not run one: memory and latency on 4 GB phones
  ([project context](../memory/project-context.md)), and a server is ruled out.
- **Whisper tiny through sherpa-onnx.** Less accurate, as above, and larger.
- **Every recognizer on every utterance, keeping the best text.** Memory and time multiply with the
  languages; already rejected in decision 0022.
- **8-bit weights in the Fourier transform and mel filters too.** 62 % right instead of 98 %.

## Consequences

- Utterances of a second or less stay the weak spot, above all between German and Dutch or Russian
  and Ukrainian. FLEURS is read speech: conversation, accents and real rooms are not measured.
- Captions start about 1.5 s into the speech at the earliest.
- One language has one target: to hear Spanish in two languages is not possible.
- The model is hosted in the release `lang-1`, which must exist before an app version with this mode
  is released.
- Decision 0022 stays proposed. Its mode can use this identifier instead of Whisper.
