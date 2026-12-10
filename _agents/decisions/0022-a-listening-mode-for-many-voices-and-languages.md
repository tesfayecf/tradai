# 0022: A listening mode for many voices and languages

- **Status:** Proposed
- **Date:** 2026-12-10

## Context

The project owner asked for a new mode: the phone listens to several people speaking different
languages at the same time and translates all of them into the headphones of its wearer, each
person with a voice of their own. It needs more than one voice per language. Nothing is built yet;
this record fixes the design and the facts it rests on, so the work can be reviewed first.

Today (decisions [0005](0005-speech-models-and-tiers.md), [0011](0011-hands-free-turn-taking-and-one-button-per-moment.md),
[0020](0020-two-phones-linked-on-the-local-network.md)) a conversation has two fixed languages, one
recognizer loaded for the side that listens, and one Piper voice per language
(`Catalog.voices`, one `VoiceModel` per language). There is no language detection and no notion of
who is speaking; the only exception is the cross-talk guard, which compares levels.

What exists in the installed `sherpa_onnx` 2.0.3 package (read in the pub cache, not guessed):

- `SpokenLanguageIdentification` takes only a **Whisper** encoder and decoder
  (`SpokenLanguageIdentificationWhisperConfig`). There is no lighter identifier.
- `SpeakerEmbeddingExtractor` and `SpeakerEmbeddingManager` (`speaker_identification.dart`) give one
  embedding per audio segment and match or add speakers by cosine similarity.
- `OfflineSpeakerDiarization` (pyannote segmentation + embedding + clustering) works on a **whole
  recording**, not on a stream.
- `OfflineTtsConfig.sid` selects the speaker of a multi-speaker voice.

Piper voices on `rhasspy/piper-voices` (Hugging Face), checked on 2026-12-10 by reading each
voice's `.onnx.json` (`num_speakers`, sample rate):

| Language | Multi-speaker voices | Other voices in the repository |
| --- | --- | --- |
| English | `en_US-libritts_r-medium` (904), `en_US-l2arctic-medium` (24), `en_GB-vctk-medium` (109), all 22 050 Hz | many single-speaker (`amy`, `ryan`, `lessac`, ...) |
| Spanish | `es_ES-sharvard-medium` (2) | `carlfm`, `davefx`, `mls_10246`, `mls_9972`; `es_MX` `ald`, `claude` (1 each) |
| French | `fr_FR-mls-medium` (125) | `gilles`, `siwis`, `tom`, `upmc`, `mls_1840` |
| German | `de_DE-mls-medium` (236) | `eva_k`, `karlsson`, `kerstin`, `pavoque`, `ramona`, `thorsten`, `thorsten_emotional` |
| Catalan | none | `upc_ona` (1, 22 050 Hz) and `upc_pau` (1, 16 000 Hz, x_low) |
| Slovak | none | `lili` only |

## Decision

Proposed; the project owner decides on the open points below before any code.

1. **A third mode, "room", next to the shared phone and the linked phones.** The wearer picks one
   target language (the language they hear) and a set of source languages that may be spoken (two to
   four). Everything is translated into the target language and played in the headphones. The mode
   needs headphones, so the microphone can stay on (full duplex, as in decision 0020); without them
   it does not start.
2. **Work per utterance, after the detector ends it.** The VAD segments the audio as today. The
   utterance's samples are kept; then, in this order:
   1. **Speaker:** a speaker embedding of the utterance is matched to the known speakers
      (`SpeakerEmbeddingManager`, cosine threshold); a new speaker gets the next number. This is
      online and needs no diarization of a whole recording. Overlapping speech is not separated: two
      people talking at once become one utterance and one speaker.
   2. **Language:** the Whisper-based identifier looks at the first seconds, restricted to the chosen
      source languages (the identifier's scores are filtered to that set). A speaker's language is
      remembered and used as the prior for their next utterances, so the identifier runs for the
      first utterances of a speaker and then only to confirm.
   3. **Recognition:** the recognizer of that language decodes the buffered utterance. Streaming
      recognizers cannot start before the language is known, so their captions appear only when the
      utterance ends; the offline ones (English, Catalan) already work that way.
   4. **Translation and speech** run in the speak isolate as now, with the voice chosen for that
      speaker (point 3).
3. **One voice per speaker, taken from what already exists.** Chosen with the project owner: use
   multi-speaker Piper voices (`sid`) where they exist, and add no new voice packs for now.
   - English, French and German: speaker ids of one multi-speaker pack per language (the table
     above; which pack per language is open).
   - Spanish: the two speakers of `es_ES-sharvard-medium`; a third speaker repeats a voice.
   - Catalan and Slovak have a single voice. Their speakers are told apart by a change of
     **speed** (the synthesizer already takes it) and by a short spoken-order cue in the text view,
     and the app says so on screen. A pitch change would be our own resampling and is not planned
     before listening tests.
   - The assignment is stable for the session: speaker 1 keeps the same voice in the same language.
4. **Playback queue, not overlap.** Translations play one after the other in the order the
   utterances ended; a long backlog drops the oldest unplayed speech and keeps its text on screen.
   Playing several voices at once is not done: the owner's wording ("at the same time") is read as
   "without taking turns to talk", and mixing voices hurts understanding (the Which? finding quoted
   in decision 0020 about hearing speaker and translation together).
5. **Memory:** the listen isolate gets the Whisper identifier and the embedding extractor next to
   the recognizers of the chosen source languages, behind the same LRU budget. The mode refuses
   more source languages than the tier's budget holds (decision 0005 and the pair-aware budgets
   in `ARCHITECTURE.md`); it does not load models it cannot keep.

## Rationale

- Speaker identification per utterance reuses what the detector already delimits and avoids the
  whole-recording diarizer, which cannot run on a live stream. This is a design choice of this
  record; it is not measured.
- The identifier is Whisper-only in the installed package, so a language-identification pack is
  unavoidable if languages are not given by the user (the owner asked for several languages at the
  same time). Restricting the scores to a chosen set is what keeps a short or noisy utterance from
  being sent to a recognizer that is not loaded.
- Multi-speaker voices were chosen by the owner to avoid new downloads; the table shows where that
  works (English, French, German, a little in Spanish) and where it does not (Catalan, Slovak).
- Queued playback follows decision 0020's finding that simultaneous speech and translation are
  hard to follow, and keeps the playback code (`_pump`) as it is.

## Alternatives considered

- **Run every recognizer on every utterance and keep the best.** No identifier, but the memory and
  the time multiply with the languages, which a 4 GB phone cannot hold (decision 0005). Rejected.
- **Offline diarization of windows of audio** (pyannote). Needs seconds of audio before it answers
  and is built for recordings. Rejected for a live conversation.
- **Extra single-speaker voice packs per language.** Better for Catalan and Slovak (only `upc_pau`
  exists for Catalan, and it is 16 kHz x_low), but costs downloads and file-name checks; deferred
  by the owner.
- **Overlapping playback of several voices.** Rejected above.
- **Voice cloning the speaker.** No model for it in the dependency set (decision 0003).

## Consequences

- A `RoomConversation` (controller) and its speaker/language identification would live next to
  `ConversationController`; the listen worker gets new commands, the speak worker gets a speaker
  id in `SpeakRequest`, and `VoiceModel` gets a list of speaker ids. The catalog needs new pack
  entries for the identifier and the embedding model: their file names and sizes **must be read from
  the archive listings** before they are written (working rule 7); none is known yet.
- Quality is bounded by short utterances: the identifier and the embedding both degrade under about
  1 to 2 seconds of speech; those utterances fall back to the speaker's last language and voice.
- Latency of a streaming recognizer rises (no captions while speaking); decision 0019's budget does
  not apply to this mode until it is measured.
- The mode is for a few people at close range; a noisy crowd, overlapping speech and similar
  voices will be merged or split wrongly, and the app cannot tell.
