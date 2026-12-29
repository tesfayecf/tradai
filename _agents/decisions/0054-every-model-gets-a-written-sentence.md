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
sentences of FLORES: 13 from Catalan to English, 15 back, 11 to Spanish, 1 from Spanish, 9 from English to Italian and 9 to Dutch; 0 to 5 in 1,500 everyday ones of Catalan.
Catalan with Slovak goes through English, so both directions have it.

## Decision

1. **`PivotTranslator` gives every model its text in the form of a written sentence** (`asSentence`,
   `lib/pipeline/translation/sentence_form.dart`): a capital letter at the start and a full stop at the end, if they are missing, on both legs
   of a route through English. A quotation mark without its other half goes. **Only Ukrainian → Russian and Italian → English get the text
   as it was heard** (`PivotTranslator.asHeard`): they had no scraps, and sentences without a mark got worse (long ones from Ukrainian −1.9 [−3.1, −0.9] chrF, everyday ones
   from Italian −1.3 [−2.5, −0.3]).
2. **Byte codes become the letters they stand for** (`restoreByteCodes`, `marian_translator.dart`), in every model's answer.
3. **An answer without any word, or with a sign that nobody says and the text does not have** (`→`, `≥`, `{`, `♪`, `✔`, `0x`: `isScrap`), **is tried once more**
   with the text in another form (`otherForm`): curly quotation marks and long dashes as plain ones, or, for up to four words, the bare fragment instead of
   the sentence. That answer is shown unless it is a scrap too. A longer sentence without such marks keeps its answer, sign and all.
4. **What a person sees of their own words does not change.** Captions, the turn's text and what goes to a linked phone are the recognizer's.
   Only final texts are translated, so no caption gets a full stop that the final text takes back.
5. **The translation is shown as the model writes it**, with its full stop, also for a single word.
6. **A figure with a full stop before a lower-case word is an ordinal, not the end of a sentence** (`splitSentences`). Slovak writes
   "v 20. storočí" and "15. augusta"; each half was translated alone.

## Rationale

The request is the owner's; the measurements chose the form. "Before" is app 0.6.0's way with the same models, "after" is this decision, both in the
app's decoder, for all 32 direct pairs and five routes through English. Each pair got 95 to 100 sentences of FLORES with their capital and mark; 150 more in lower
case without marks; 500 to 1,500 everyday sentences of Tatoeba the same way; and 1,300 texts as short as people say them: the 1,000 most frequent words of Tatoeba and
300 fragments of two to four words. The two middle columns are the difference in chrF of the words alone (capitals and marks taken out), with the paired
bootstrap 95 % interval. The last one counts answers with a figure, a sign or a code that the text does not have. Some are right: 91 of the
347 before and 5 of the 32 after answer number words ("tridsať" → 30).

| Direction | Whole sentences unchanged | Lower case, no marks: written | everyday | Scraps and figures in 1,300 words and fragments |
| --- | --- | --- | --- | --- |
| Slovak → English | 99/99 | +0.5 [−0.5, +1.5] | +2.3 [+1.3, +3.0] | 26 → 0 |
| English → Slovak | 99/99 | −0.3 [−1.4, +0.8] | +0.7 [−0.1, +1.5] | 13 → 1 |
| Slovak → Spanish | 97/99 | −0.5 [−1.3, +0.3] | +1.5 [+0.5, +2.4] | 32 → 0 |
| Slovak → French | 97/99 | +0.3 [−0.7, +1.3] | +1.8 [+0.9, +2.6] | 39 → 2 |
| French → Slovak | 95/96 | +0.3 [−1.0, +1.6] | +0.5 [−0.4, +1.3] | 23 → 1 |
| Catalan → English | 100/100 | −0.3 [−1.3, +0.8] | +0.2 [−0.7, +1.2] | 27 → 0 |
| English → Catalan | 97/99 | +1.2 [+0.4, +2.2] | −0.8 [−2.0, +0.3] | 2 → 1 |
| Spanish → Catalan | 95/95 | +0.1 [−0.1, +0.3] | −0.1 [−1.2, +0.8] | 1 → 0 |
| Catalan → Spanish | 98/100 | −0.1 [−0.3, +0.1] | +0.5 [−0.2, +1.2] | 2 → 0 |
| Spanish → English | 95/95 | +0.4 [−0.1, +1.0] | +0.6 [+0.2, +1.1] | 1 → 0 |
| English → Spanish | 99/99 | +0.1 [−0.3, +0.5] | +0.4 [−0.1, +0.8] | 0 → 0 |
| English → German | 99/99 | −0.5 [−1.6, +0.5] | +1.8 [+1.2, +2.4] | 0 → 1 |
| German → English | 99/99 | +0.3 [−0.4, +0.9] | +2.2 [+1.5, +2.9] | 0 → 0 |
| English → Ukrainian | 99/99 | +0.9 [−0.2, +2.0] | +5.3 [+4.4, +6.3] | 1 → 0 |
| Ukrainian → English | 97/98 | +0.2 [−0.9, +1.4] | +8.9 [+6.9, +10.5] | 15 → 3 |
| English → Russian | 99/99 | +0.2 [−1.0, +1.3] | not measured | 7 → 0 |
| Russian → English | 100/100 | +0.4 [−0.5, +1.7] | not measured | 9 → 0 |
| English → French | 99/99 | −0.3 [−1.1, +0.4] | +0.2 [−0.7, +1.2] | 3 → 0 |
| French → English | 96/96 | +0.4 [−0.3, +1.1] | +0.7 [−0.2, +1.6] | 1 → 0 |
| English → Italian | 98/99 | +0.3 [−0.4, +1.1] | +0.4 [−0.7, +1.4] | 1 → 0 |
| Italian → English (left as heard) | 100/100 | (−0.3 [−1.1, +0.5]) | (−0.9 [−2.1, +0.4]) | 0 → 0 |
| English → Dutch | 98/99 | +0.7 [+0.0, +1.5] | not measured | 0 → 0 |
| Dutch → English | 98/98 | +0.1 [−0.8, +0.9] | +0.2 [−0.7, +1.2] | 2 → 0 |
| German → Ukrainian | 99/99 | +1.2 [−0.7, +2.8] | +3.6 [+2.1, +5.1] | 0 → 1 |
| Spanish → Ukrainian | 95/95 | −1.5 [−2.9, −0.2] | +4.9 [+3.2, +6.6] | 2 → 0 |
| Dutch → Ukrainian | 98/98 | +0.7 [−0.5, +1.9] | +3.2 [+1.6, +4.9] | 7 → 4 |
| Russian → Ukrainian | 100/100 | −2.4 [−4.0, −0.5] | +3.4 [+1.8, +4.9] | 2 → 1 |
| Ukrainian → German | 98/98 | −0.2 [−1.4, +0.9] | +3.1 [+1.3, +5.0] | 2 → 5 |
| Ukrainian → Spanish | 96/98 | −0.2 [−1.1, +0.9] | +6.1 [+4.1, +8.0] | 18 → 1 |
| Ukrainian → Italian | 98/98 | −1.0 [−2.0, +0.0] | +6.0 [+4.2, +7.9] | 4 → 2 |
| Ukrainian → Dutch | 98/98 | +0.2 [−1.2, +1.6] | +3.1 [+1.5, +4.8] | 4 → 2 |
| Ukrainian → Russian (left as heard) | 98/98 | (−1.8 [−3.1, −0.6]) | (−0.1 [−1.7, +1.3]) | 0 → 0 |
| Catalan → Slovak | 100/100 | +0.0 [−0.9, +1.0] | not measured | 29 → 1 |
| Slovak → Catalan | 95/99 | +0.3 [−0.7, +1.3] | not measured | 22 → 2 |
| Spanish → Slovak | 95/95 | −0.0 [−0.9, +0.9] | not measured | 8 → 3 |
| Slovak → German | 96/99 | +0.8 [−0.3, +1.8] | not measured | 25 → 1 |
| Slovak → Ukrainian | 96/99 | −0.1 [−1.4, +1.0] | not measured | 19 → 0 |

- **Whole sentences do not change**, except where the answer had a sign or a code (14 of 3,147 in the direct pairs). On the routes through English 10 of 492 changed, most of
  them where the English in the middle had no mark.
- **Everyday text without marks is translated better or as well**, by up to 8.9 chrF, in the 29 direct pairs measured on it (English → Dutch and Russian from and to English were not) but the two left out. When only the last mark is missing, English → Catalan loses a little (−0.7 [−1.4, −0.0]); it stays in,
  because its single words gain far more (19 of 1,000 were empty, now none) and English speech comes with its marks. Long written sentences in lower case stay the same but for two: Russian →
  Ukrainian and Spanish → Ukrainian lose 2.4 and 1.5 chrF, and gain 3.4 and 4.9 on everyday ones, which is what the app hears.
- **Single words too.** The 184 one-word sentences among them: 60.1 → 67.2 (+7.2 [+2.6, +11.9]) before and after. "Cool" was "fresco" in Spanish and is "Genial.", as its translator
  wrote; "fakt" was "Fait à Bruxelles, le 12 juillet 2014." in French and is "Vraiment.". Against a bilingual dictionary the sentence form looks worse (73.9 % → 70.5 % of 11,077 frequent
  words in 14 pairs), because it gives what the word means when it is said alone: "entre" is "Come in." and no longer "between".
- **Fewer empty answers.** 921 of the 41,600 short texts of the direct pairs came back without a word, now 6. Catalan had most: 2 to 10 % of its single words.
- **A question whose mark the recognizer left out** is not turned into a statement more often than before: of 2,507 such questions, 901 answers ended
  with a question mark before and 941 now. It differs by pair (English → Slovak 156 before, 68 now; English → German 41 and 122), and English speech almost always
  comes with its marks.
- **Ordinals:** 28 of the 1,012 Slovak sentences of FLORES were cut at one. Whole, their English gains 5.4 chrF (63.3 → 68.7): "Vo 20. storočí tu bola
  fabrika." was "In 20. There was a factory for centuries." and is "In the 20th century, there was a factory."

## Alternatives considered

- **Forbidding figures in the answer when the text has none:** it removes the scraps and turns "14 schools" into "Fourteen schools", but gives a poor word where the sentence form
  gives the right one ("neho" → "<", "kým" → "≥", now "Him.", "Mientras."), and a figure is often right.
- **Trying again when the answer to a few words has a figure:** a figure can be right, and nothing in the app can tell which. The sentence form left about ten invented ones in 48,100 short texts where the
  bare word had none ("art" → "Článok 2", as if it were the abbreviation); of 9,590 short everyday sentences the second try would have changed one, and that one for the worse.
- **Taking the added full stop out of the answer:** a single word now comes back with one ("Sí."), where most answers had none. That is what every recognizer that writes marks already
  gives, it is right for a whole sentence whose mark was lost, and taking it away would break "8 p.m.".
- **The bare word first, and the sentence form only when the answer is a scrap:** 60.1 → 61.0 on the one-word sentences instead of 67.2.
- **Only for Slovak:** the other base models and the Catalan ones have the fault too, Ukrainian above all, and all pairs but the two left out gain or stay about as they are.
- **New models:** training on bare words would work as well, but the fault is in packs people already have.

## Consequences

- Nothing to download: the fix is in the app and works with every installed pack.
- A model test covers it (`test/translation/fragments_test.dart`): it fails without the fix in all six directions it tests.
- The benchmark `mt_bench.dart` and the Python reference give `MarianTranslator` the text as it is; only `PivotTranslator`, which the app uses, changes it. A model must be
  tested on bare words through it.
- An answer with a stray sign costs a second translation.
