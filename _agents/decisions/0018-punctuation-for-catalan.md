# 0018: Punctuation and capitals for Catalan text before translation

- **Status:** Accepted
- **Date:** 2026-12-08

## Context

The Catalan recognizer ([decision 0016](0016-a-faster-recognizer-for-catalan.md)) writes lower-case
text without punctuation. The Opus-MT models were trained on cased, punctuated text, so such input
translates worse. On OPUS Tatoeba pairs with the text reduced the way the recognizer writes it:

| Pair | Original text (chrF) | Recognizer-style text | + capital and period | With a punctuation model (int8) |
| --- | --- | --- | --- | --- |
| ca → es | 85.2 | 78.3 | 80.9 | 82.0 |
| ca → en | 67.2 | 61.7 | 63.5 | 66.2 |

The shown source text of a turn was also lower case and unpunctuated.

## Decision

- The listen isolate runs a punctuation, truecasing and sentence-boundary model on the **final** text
  of a Catalan utterance (`PunctuatingRecognizer` around the offline recognizer; live captions stay
  raw). The model is `1-800-BAD-CODE/punctuation_fullstop_truecase_romance` (Apache-2.0; revision
  `1e8d395731a9e19471cee4b636f034e0cff7b405`), exported by `tool/punct/export.py` (outputs cast to
  float, because our ONNX Runtime binding reads floats only; weights dynamically quantized to int8,
  36.4 MB) and hosted as assets `punct-romance.model.onnx` and `punct-romance.sp.model` of the GitHub
  release `punct-1` of this repository. Pack id `punct-romance`, kind `punctuation`, required for
  Catalan (`Language.punctuationPackId`) and counted in the listen memory with the recognizer.
- `Punctuator` (`lib/pipeline/punctuation/punctuator.dart`) tokenizes with our SentencePiece (now able
  to return piece ids), runs the model through our ONNX Runtime binding and ports the authors'
  text assembly. Text over 254 tokens is split into word windows. `tool/punct/reference.py` is the
  Python reference of its model test.
- If the model fails, the recognizer's own text is used.
- The restored text is what the turn shows as source and what is translated.

## Rationale

The table above (chrF recovers from 78.3 to 82.0 for ca → es and from 61.7 to 66.2 for ca → en).
The model costs 1.2 ms per sentence in Python and 1.8 ms in Dart on the development machine, far
below the 0.5 s of the Catalan decode. int8 loses 0.3 chrF against fp32 and is 3 times faster and
a quarter of the size (144 MB fp32). A capital-and-period heuristic recovers about half of the
gain (80.9 and 63.5) and is the fallback if the pack is ever unavailable; it is not implemented.

## Alternatives considered

- **Heuristic only** (capitalize the first letter, add a period): half the gain, no names or
  sentence splits.
- **Applying it to every language:** the other recognizers write punctuation (Parakeet, Kroko with
  its own capitals); not measured, not done.
- **The 47-language model** (`punct_cap_seg_47lang`): larger and not Catalan-specific; the Romance
  model supports Catalan, Spanish, French, Italian, Portuguese and Romanian.

## Consequences

- Catalan needs one more pack (36 MB) next to the recognizer; installed phones must download it.
- Commas are sometimes placed wrongly ("bàsicament, una mescla"), and an uncommon name can be put
  in capitals ("XINA") in the model's own output: these are the model's limits, not measured beyond
  the Tatoeba scores above.
- The sentence boundaries it predicts are joined with a space into the turn's text; the speak
  worker already splits sentences itself.
