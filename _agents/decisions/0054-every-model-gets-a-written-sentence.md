# 0054: Every translation model gets a written sentence, and scraps are not shown

- **Status:** Proposed
- **Date:** 2026-12-27

## Context

The project owner reported on 2026-12-27 that translating from or to Slovak sometimes shows numbers instead of text, "as if raw tokens were
displayed". Two causes are reproduced with the released packs and the app's own decoder.

**A word on its own.** In lower case and without a mark, a word can come back as a cell of a table or a code:

| Direction | Heard | Shown before | Shown now |
| --- | --- | --- | --- |
| Slovak → Spanish | no | 4. | Sí. |
| | kým | ≥ 100.000 a < 200.000 | Mientras. |
| Slovak → French | ňou | EU/1/00/157/014 | Lui. |
| | nebude | {\pos (192,210) } | Il ne le sera pas. |
| Slovak → English | neho | < 0.001 | Him. |
| English → Slovak | trying | ↓0, 5 | Snažím sa. |
| French → Slovak | plein | EU/1/00/137/016 | Veľa. |

The base Opus-MT models learnt from written text, where a bare lower-case word stands in a table of a medicine's leaflet or in a subtitle file
(inferred from the answers: authorisation numbers, frequency classes, subtitle positions). The packs are not at fault: the trimmed ones
([decision 0040](0040-base-translation-models-without-the-words-they-never-use.md)) answer exactly like the untrimmed ones. It shows with
Slovak because its recognizer leaves the marks out most: 152 of 199 clips of a word or two ended without one (Italian 109, Ukrainian 44,
Russian 31, Spanish 21, English 7, French 1, Dutch and German 0 of 200; Catalan's text gets its marks from
[decision 0018](0018-punctuation-for-catalan.md)). It also opens a quotation now and then and never ends it, and the models answered that mark with a sign:
"„Ká je predpoveď na tento týždeň" → "✔ ¿Cuál es la previsión para esta semana?".

**Byte codes from the tiny models.** The published tiny models, those of Catalan above all, spell letters they have no word piece for as the codes of
their UTF-8 bytes: "Obviously." came back as `<0xC3><0x92>bviament.`, "€" as `<0xE2><0x82><0xAC>`, "Brasília" as `Bras0xC30xADlia`. In the 1,012 written
sentences of FLORES: 13 from Catalan to English, 15 back, 11 to Spanish, 1 from Spanish, CODES; 0 to 5 in 1,500 everyday ones of Catalan.
Catalan with Slovak goes through English, so both directions have it.

## Decision

1. **`PivotTranslator` gives every model its text in the form of a written sentence** (`asSentence`,
   `lib/pipeline/translation/sentence_form.dart`): a capital letter at the start and a full stop at the end, if they are missing. Both legs
   of a route through English, every language. A quotation mark without its other half goes.
2. **Byte codes become the letters they stand for** (`restoreByteCodes`, `marian_translator.dart`), in every model's answer.
3. **An answer without any word, or with a sign that nobody says and the text does not have** (`→`, `≥`, `{`, `♪`, `✔`, `0x`: `isScrap`), **is tried once more**
   with the text in its other form: a sentence as a bare fragment, or curly quotation marks as plain ones. That answer is shown if it is a good one.
4. **What a person sees of their own words does not change.** Captions, the turn's text and what goes to a linked phone are the recognizer's.
   Only final texts are translated, so no caption gets a full stop that the final text takes back.
5. **The translation is shown as the model writes it**, with its full stop, also for a single word.
6. **A figure with a full stop before a lower-case word is an ordinal, not the end of a sentence** (`splitSentences`). Slovak writes
   "v 20. storočí" and "15. augusta"; each half was translated alone.

## Rationale

The request is the owner's; the measurements chose the form. Before is app 0.6.0's way with the same models, after is this decision, both in the
app's decoder. Each pair got written sentences of FLORES, 150 of them in lower case without marks, the 1,000 most frequent words of Tatoeba and
300 fragments of two to four words.

TABLE

- **Whole sentences do not change**, except the ones that had a scrap.
- **Text without marks is translated better or as well.** 1,500 everyday sentences of Tatoeba a pair, in lower case without marks, chrF of the words
  alone (capitals and marks taken out):

| sk→en | en→sk | sk→es | sk→fr | fr→sk | es→en | en→es | de→en | en→de | en→uk |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 69.7 → 72.0 | 70.1 → 70.8 | 75.9 → 77.4 | 72.2 → 74.0 | 72.0 → 72.4 | 74.8 → 75.4 | 70.6 → 71.0 | 62.5 → 64.7 | 62.5 → 64.3 | 63.6 → 68.9 |

- **Single words too.** The 184 one-word sentences among them: 60.1 → 67.2 (+7.2 [+2.6, +11.9]). "Cool" was "fresco" in Spanish and is "Genial.", as its translator
  wrote; "fakt" was "Fait à Bruxelles, le 12 juillet 2014." in French and is "Vraiment.". Against a bilingual dictionary the sentence form looks worse (73.9 % → 70.5 % of 11,077 frequent
  words in 14 pairs), because it gives what the word means when it is said alone: "entre" is "Come in." and no longer "between".
- **Fewer empty answers.** Bare words from and to Catalan came back empty in 2 to 10 % of cases, now in at most 1 of 1,000.

- **A question whose mark the recognizer left out** is not turned into a statement more often than before: of 2,434 such questions, 901 answers ended
  with a question mark before and 941 now. It differs by pair (English → Slovak 156 before, 68 now; English → German 41 and 122), and English speech almost always
  comes with its marks.
- **Ordinals:** 28 of the 1,012 Slovak sentences of FLORES were cut at one. Whole, their English gains 5.4 chrF (63.3 → 68.7): "Vo 20. storočí tu bola
  fabrika." was "In 20. There was a factory for centuries." and is "In the 20th century, there was a factory."

## Alternatives considered

- **Forbidding figures in the answer when the text has none:** it removes the scraps and turns "14 schools" into "Fourteen schools", but gives a poor word where the sentence form
  gives the right one ("neho" → "<", "kým" → "≥", now "Him.", "Mientras."), and a figure is often right.
- **Trying again when the answer has a figure:** `30` is a right answer to "tridsať", and nothing in the app can tell it from an invented one. RESIDUAL
- **Taking the added full stop out of the answer:** a single word now comes back with one ("Sí."), where most answers had none. That is what every recognizer that writes marks already
  gives, it is right for a whole sentence whose mark was lost, and taking it away would break "8 p.m.".
- **The bare word first, and the sentence form only when the answer is a scrap:** 60.1 → 61.0 on the one-word sentences instead of 67.2.
- **Only for Slovak:** the other base models and the Catalan ones have the fault too, and no pair loses.
- **New models:** training on bare words would work as well, but the fault is in packs people already have.

## Consequences

- Nothing to download: the fix is in the app and works with every installed pack.
- A model test covers it (`test/translation/fragments_test.dart`): it fails without the fix for all six directions.
- The benchmark `mt_bench.dart` and the Python reference give `MarianTranslator` the text as it is; only `PivotTranslator`, which the app uses, changes it. A model must be
  tested on bare words through it.
- An answer with a stray sign costs a second translation.
