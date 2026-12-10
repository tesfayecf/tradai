# 0023: A female and a male voice for each language

- **Status:** Accepted
- **Date:** 2026-12-10

## Context

The project owner asked for a male and a female voice per language. The app had one Piper voice per
language, and every voice pack held one speaker. The model cards in the archives
(`MODEL_CARD`) and Piper's `.onnx.json` say nothing about the speaker's sex, so no file in the
repository or in the archives could tell which voice is which.

## Decision

- A setting `voice` (female by default, male) applies to every language. `Catalog` maps each
  language to a female and a male voice (`Language.femaleVoicePackId`, `maleVoicePackId`, and the
  speaker inside the pack). The conversation downloads only the voices of the chosen gender.
- The voices, all int8 from the sherpa-onnx `tts-models` release:

  | Language | Female | Male |
  | --- | --- | --- |
  | English | `amy` (kept) | `joe` (CC0) |
  | Spanish | `sharvard`, speaker 1 | `sharvard`, speaker 0 (CC BY 3.0); one 23 MB pack |
  | French | `siwis` (kept) | `gilles`, low (CC0) |
  | German | `kerstin`, low (CC0) | `thorsten` (kept) |
  | Catalan | `upc_ona` (kept) | `upc_pau`, x_low |
  | Slovak | `lili` | none: it speaks with `lili` whatever is chosen |

- Spanish changes its voice (Davefx is dropped), under the new pack id `voice-es-sharvard`.
- The gender of a voice is not taken from its name. It was measured: the median pitch of one
  sentence per voice, by autocorrelation, and the model test `voices` repeats the measurement and
  requires the female voice of each language to be at least 30 Hz above the male one.

## Rationale

Measured on 2026-12-10 (median pitch of the same sentence, 40 ms windows; 22 or 16 kHz int8 models):

| Voice | Pitch |
| --- | --- |
| English amy / joe | 206 / 102 Hz |
| Spanish sharvard speaker 1 / speaker 0 | 212 / 125 Hz |
| French siwis / gilles | 223 / 102 Hz |
| German kerstin / thorsten | 184 / 116 Hz |
| Catalan upc_ona / upc_pau | 193 / 94 Hz |
| Slovak lili | 199 Hz |

Sharvard's `speaker_id_map` is `{M: 0, F: 1}`, which agrees with the measurement and is the only
place where a voice file states a sex. Davefx (158 Hz), the previous Spanish voice, is between the
two ranges, so it could not be labeled; sharvard has both and costs one pack. Kerstin and Joe have
CC0 data; Gilles is CC0 too. Slovak: no other Slovak voice exists in the `sherpa-onnx` `tts-models`
release or in `rhasspy/piper-voices` (checked 2026-12-10), so the app does not pretend to have one.

## Alternatives considered

- **`fr_FR-tom-medium` (137 Hz, AGPLv3 data, 44.1 kHz) for French male:** better sampling rate but
  four times the samples per second to synthesize on a budget phone; `gilles` is CC0 and 16 kHz, at
  Piper's low quality. Not listened to: a listening test could change this choice.
- **`en_US-ryan`, `hfc_male`:** CC BY-NC-SA data, a poor match for a GPL app. Not chosen.
- **A gender setting per half:** the two halves would need two voice sets loaded; one setting is
  enough for the owner's request. Not done.
- **The language's original voice as the default:** installed phones would not need new downloads,
  but the setting would mean different things per language. Rejected for a plain female default.

## Consequences

- Phones that have Spanish or German need a download (about 23 and 21 MB) for the default female
  voice; the app offers it as it does for any missing pack. Spanish loses the old voice.
- The voice packs are ten instead of six; the catalog test checks that every language has a female
  voice and every language but Slovak has a male one.
- Voice quality was not listened to; the low and x_low voices (`gilles`, `kerstin`, `upc_pau`) may
  sound worse than the medium ones. Nothing is measured on an ARM phone.
