# 0013: Chinese and Russian are no longer offered

- **Status:** Accepted; Russian offered again by [0033](0033-italian-dutch-russian-and-ukrainian.md)
- **Date:** 2026-12-07

## Context

[Decision 0005](0005-speech-models-and-tiers.md) offered English, Spanish, French, German, Russian and
Chinese, and [decision 0010](0010-offline-recognizer-and-own-opus-mt-exports.md) added Catalan and
Slovak. On 2026-12-07 the project owner said that what matters most is handling Catalan, Spanish,
English and Slovak reliably; the other languages are nice to have and need no optimization. They
asked to drop Chinese and Russian.

Chinese and Russian brought code that no other language uses:

- the target-language token (`>>cmn_Hans<<`), which only `opus-mt-en-zh` needs, carried from the
  catalog through the speak worker into `MarianTranslator`;
- the CJK sentence terminators (`。！？`), closing brackets and ideographic space in the sentence
  splitter;
- four recognizer and voice packs, four translation packs and two sets of panel hints.

## Decision

- Remove Chinese and Russian from the catalog: the languages, the packs `asr-zh`, `asr-ru`,
  `voice-zh`, `voice-ru`, `mt-en-zh`, `mt-zh-en`, `mt-en-ru` and `mt-ru-en`, and the `zh` and `ru`
  entries of Nemotron's languages. Remove their panel hints and model tests.
- Remove the code that only they used: target-language token support (`TranslationModel` and
  `MarianTranslator` take none; only single-target Opus-MT models are supported) and the CJK rules
  of the sentence splitter.
- Keep French and German as they are.
- Keep what every language still uses: `trimRepeatedTail` (greedy decoding can loop in any direction)
  and the SentencePiece character map (every Opus-MT model has one). The real-model tokenizer test
  of the character map moves from zh-en (`，` → `,`) to es-en (`…` → `...`), with ids from the
  Python `MarianTokenizer`.

## Rationale

The project owner gave it: Chinese and Russian are "not needed for now", "add complexity and
bloat", and the app's priority is "to handle catalan, spanish, english and slovak reliably"
(2026-12-07).

## Alternatives considered

- **Hide the two languages but keep their code:** the code, packs and tests would still have to be
  maintained; the owner asked to drop them.
- **Keep target-language token support for later multi-target models:** no remaining model needs
  it. It is small and in the history; a future multi-target model brings it back with its own record.

## Consequences

- Six languages and ten translation directions; the translation model tests cover ten directions.
- Saved settings that name `zh` or `ru` fall back to the defaults (`AppSettings.fromJson` already
  drops unknown language codes).
- Packs of these languages already installed on a phone stay in its storage, no longer listed by
  the app: up to about 720 MB if all eight were installed. Clearing the app's storage or reinstalling
  removes them.
- A multi-target Opus-MT model (one with `>>xxx<<` tokens in its `vocab.json`) cannot be added
  without restoring target-language token support.
- The language list of decision 0005 is superseded by this record; the rest of 0005 stands.
