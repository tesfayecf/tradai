# 0026: Voices whose whole licence chain allows commercial use

- **Status:** Accepted
- **Date:** 2026-12-12

## Context

A Piper voice's `MODEL_CARD` names the licence of that voice's own dataset only. Most voices were
fine-tuned from another voice, so their real obligations are the licences of every dataset in the
chain ([Piper's licensing page](https://github.com/OHF-Voice/piper1-gpl/blob/main/docs/LICENSING.md)).
The owner wants to be able to monetize the app, so the audit looked at every voice the catalog
offered. The `MODEL_CARD` of each archive was read on 2026-12-12 (the sherpa-onnx `tts-models`
release; archive files dated 2025-06 to 2026-04):

| Voice | Dataset licence | Chain in the archive | Result |
| --- | --- | --- | --- |
| en `amy` | none documented ("See URL") | lessac | no commercial use |
| es_MX `claude` | apache-2.0 | not documented ("See URL") | unverifiable |
| es `sharvard`, fr `siwis`, de `thorsten`, ca `upc_ona` (medium), en `joe`, sk `lili` | CC BY 3.0 / CC BY 4.0 / CC0 / CC BY-SA 3.0 ES / CC0 / CC0 | lessac | the Lessac Blizzard 2013 licence limits use to research and excludes commercial use of the synthesis |
| fr `gilles`, de `kerstin` (low) | CC0 | ryan (low), trained on RyanSpeech, CC BY-NC-SA 4.0 | non-commercial |
| ca `upc_pau` (x_low) | CC BY-SA 3.0 ES | from scratch | allowed |

The catalog's licence texts named only the dataset ("dataset CC0"), which hid the chain. Piper has
since retrained many voices under the same names from two bases trained from scratch: `rdh` (CC0)
and `hifi_tts_92` (reader Cori Samuel of Hi-Fi TTS, CC BY 4.0). The sherpa-onnx release still holds
the old versions. Non-commercial models are already a non-goal
([project context](../memory/project-context.md)).

## Decision

- Offer only voices whose whole chain is CC0, public domain, CC BY, CC BY-SA or Apache-2.0, and
  whose card says so. Dropped: `amy`, `claude`, `gilles`, `kerstin` (low), and the Lessac-derived
  archives of the others.
- Retrained voices come from `rhasspy/piper-voices` at a pinned commit, packed by
  `tool/piper/export_voice.py` in full precision and hosted in the release `voices-1`
  (`_ownVoices`). Full precision because 8 bits cost intelligibility: Slovak lili read back with
  12.5% word errors against 0% (10 sentences, `tool/bench/tts_score.py`). Piper 1.5 voices merge
  vowel pairs into one phoneme id; the exporter gives each pair a private-use code point in
  `tokens.txt` and `Synthesizer` makes the same replacement (`vowel_clusters` in the voice's
  `.onnx.json`), which older voices do not have.
- The voices:

  | Language | Female | Male |
  | --- | --- | --- |
  | English | `ljspeech`, int8 (public domain, from scratch; sherpa-onnx archive) | `john`, int8 (public domain, from `kristin`; sherpa-onnx archive) |
  | Spanish | `sharvard`, speaker 1 (retrained from hifi_tts_92; CC BY 3.0) | the same pack, speaker 0 |
  | French | `siwis` (retrained; CC BY 4.0) | `upmc`, speaker `pierre` (retrained; CC BY-SA 4.0) |
  | German | `kerstin` medium (retrained; CC0) | `thorsten` (retrained from rdh; CC0) |
  | Catalan | `upc_ona` x_low, int8 (from scratch; CC BY-SA 3.0 ES; sherpa-onnx archive) | `upc_pau` x_low, int8 (unchanged) |
  | Slovak | `lili` (retrained from hifi_tts_92; CC0) | none |

- Each pack gets a new id (`voice-en-3`, `voice-es-3`, `voice-fr-2`, ...), so a phone with the old
  pack downloads the new one. The licence text of each voice names its base voice, and every pack
  ships its `MODEL_CARD`. A catalog test fails when a voice's licence mentions Lessac or Ryan, has
  the default text, or lacks the `MODEL_CARD`.
- `Helsinki-NLP/opus-mt-en-de` says CC-BY-4.0 on its model card, not Apache-2.0: the catalog says so
  now. The other directions say Apache-2.0 (checked 2026-12-12).

## Rationale

The retrained medium Catalan voice (`upc_ona` from hifi_tts_92) read back with 11% word errors
against 0% for the old one, and the x_low voice trained from scratch with 0%; so the x_low one is
used, at 16 kHz. English's `kristin` (141 Hz) is too close to `john` (128 Hz) for the pitch
check of [decision 0023](0023-a-female-and-a-male-voice-for-each-language.md); `ljspeech` gave 210
against 123 Hz. Measured pitches now: en 210/123, es 212/125, fr 212/140, de 182/125, ca 195/91 Hz.

## Alternatives considered

- **Keep the old archives and the dataset-only licence text:** shipping Lessac and Ryan descendants
  in a monetized app; rejected.
- **Quantize the retrained voices to 8 bits** like the sherpa-onnx archives: smaller (20 MB against
  60 MB) but measurably less intelligible for Slovak; not done. The packs of the retrained voices
  are therefore about 60 to 73 MB each.
- **Retrained `upc_ona` medium for Catalan:** worse round trip, see above. It can return when a
  later retrain reads back as well.

## Consequences

- The voice downloads are larger: Spanish and French male 73 MB, German, French female and Slovak
  60 MB (they were 20 MB).
- The new voices were not listened to, and nothing is measured on an ARM phone; naturalness is not
  compared (UTMOS was not run). The round trip and pitch checks passed on the development machine.
- Whether a trained model is a derivative work of its recordings is unsettled; the choice only
  avoids datasets whose licence forbids commercial use. Attribution is owed for Hi-Fi TTS
  (CC BY 4.0), the Harvard sentences, SIWIS and the CC BY-SA datasets; the licences screen shows it.
- The assets of `voices-1` must be uploaded before the catalog works (see
  [DEVELOP.md](../../DEVELOP.md#exporting-the-voices)), and a release's assets never change.
