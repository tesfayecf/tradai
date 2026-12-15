# 0021: Long English utterances are decoded in windows, and offline captions cost less

- **Status:** Accepted; the windows are extended to Spanish, French and German by [0032](0032-nvidia-fastconformer-replaces-kroko.md), their decode budget raised to 1.2 s by [0035](0035-quality-over-speed-for-recognizers-and-translation.md)
- **Date:** 2026-12-08

## Context

[Decision 0019](0019-final-text-without-waiting.md) hid the final decode of the offline recognizers
(English Parakeet, Catalan Conformer) in the detector's pause. Two costs were left, both because an
offline recognizer decodes the whole buffer again every time:

1. **The decode grows with the utterance.** On a device several times slower than the development
   machine a long utterance no longer fits in the pause. In the simulation that multiplies every
   processing time by 8 (`tool/bench/final_latency.dart`, the slowdown argument; it assumes the work scales
   linearly and is not a phone measurement) English waited 332 ms for its final text, against 216 ms
   with the streaming recognizer it replaced.
2. **Captions cost compute that the streaming recognizers do not spend.** Per second of speech English
   needed 0.112 of real time (0.019 before) and Catalan 0.186 (0.171 before).

The FLEURS sentences the benchmarks use are longer than most conversation turns: 9.5 s (English) and
11.5 s (Catalan) at the median. The figures below are for the same two sets as in decision 0019: the
first 30 utterances ("sentences") and the 30 shortest ("short turns": 4.7 s English, 5.5 s Catalan on
average).

## Decision

1. **Windows for English.** `OfflineBufferedRecognizer(windowed: WindowedDecoding())`, switched on by
   `AsrModel.windowed` (English only). Once the buffered audio is longer than 8 s, a caption decode (also
   the one made ahead of the end) commits the tokens that have at least 4 s of audio after them, using
   the token timestamps that sherpa-onnx returns, and cuts the buffer 3 s before the first token that
   is not committed. Later decodes cover only that window, and the text is the committed tokens plus the
   window's tail. The window's decode repeats audio that was already committed, so the seam is where
   the last 3, 2 or 1 committed tokens occur again at the same moment (within 0.4 s, the closest match);
   without a match the first token at or after the committed time is used. The final decode never
   commits. A decoder that returns no timestamps is decoded whole, and so is every utterance up to 8 s:
   the text of a normal turn is unchanged.
2. **The windows follow the device's speed.** The recognizer measures how long its decodes of at least
   a second take per second of audio (smoothed, kept between utterances). If a window of 8 s would take
   longer than the decode that fits in the pause (`ListenConfig.decodeBudgetSeconds`: the detector's 0.8 s
   less the 0.2 s of quiet before the end is anticipated, 0.6 s, never below 0.3 s), the three settings
   are multiplied by budget ÷ that time, but never by less than a half (4 s, 2 s and 1.5 s at the
   most). On a device that decodes 8 s in under 0.6 s, which includes the development machine, nothing
   changes.
3. **Captions every 0.75 s, and a share per model.** `partialInterval` goes from 0.5 s (decision 0019)
   to 0.75 s for both offline recognizers. The share of the audio heard that captions may cost
   (`AsrModel.captionShare`) stays 1/6 for English and becomes 1/10 for Catalan.

## Rationale

**Word errors with windows.** The stitching was prototyped in Python over the same decoder
(`tool/bench/windowed_wer.py`), captions every 0.5 s, on the first utterances of the FLEURS test sets
by file name; every row can be reproduced with the script:

| Set | Windows: trigger / margin / context | Word errors, whole buffer | With windows | Seams (without a tail match) | Audio of the final decode: whole, windows |
| --- | --- | --- | --- | --- | --- |
| English, 300 utterances, 6494 words | **8 / 4 / 3 s**, the default | 9.50 % | **9.50 %** | 1387 (42) | 2892 s, 2152 s |
| | 6.6 / 3.3 / 2.5 s, 0.825 of it | 9.50 % | 9.92 % | 2058 (68) | 2892 s, 1823 s |
| | 4 / 2 / 1.5 s, half of it, the least | 9.50 % | 10.46 % | 3472 (169) | 2892 s, 1149 s |
| Catalan, 100 utterances, 2504 words | 8 / 4 / 3 s | 4.55 % | 5.43 % | 835 (29) | 1183 s, 752 s |
| | 12 / 6 / 4 s | 4.55 % | 5.51 % | 314 (5) | 1183 s, 992 s |

English did not change with 8 s / 4 s / 3 s: 9.50 % with and without windows, and the audio that the
final decode has to cover fell by a quarter. Smaller windows cost words, 0.4 points at 0.825 of the
settings and 1.0 point at half of them: that is the price of the shorter wait on a slow device. An
earlier version of the seam search (the first token at or after the committed time, without looking
for the committed tail) gave 9.61 % at 8 / 4 / 3 s on the same 300 utterances. Catalan rose with every
setting tried, even with few seams (12 / 6 / 4 s has 314 seams in 100 utterances, 5 of them without a
tail match), so the Catalan recognizer is **not** windowed; the cause is not known.

In the app's own pipeline (`final_latency.dart`: detector, segmenter, recognizer) the word errors of 60
utterances, 42 of them longer than 8 s, were **11.72 % with and without windows** (1322 words). The
texts of 18 of the 60 differ, in both directions: windows fixed "Cintra" to "Sintra", "prize" to
"pride", "misses" to "Mrs."; they lost "folks" in one sentence, turned "Some" into "Son" and spelled
"production design" as "productession design" in another. A token that is committed is never revised.
On the first 30 of them (670 words) the whole buffer gave 11.34 %, windows at ×1 11.49 % and the
windows of a device 16 times slower 11.64 %.

**The wait with windows.** The same inputs as decision 0019 (English; mean ms, p90 in brackets; compute
per second of speech), the old streaming recognizer, the first version of the windows (fixed settings)
and the windows that follow the device:

Sentences, wait for the final text in ms, p90 in brackets, and compute:

| English | ×1 | ×4 | ×8 | ×16 |
| --- | --- | --- | --- | --- |
| Streaming Kroko (before decision 0017) | 26 (41), 0.019 | 104 (170), 0.077 | 216 (333), 0.151 | 452 (647), 0.294 |
| Parakeet, whole buffer (decision 0019 as first measured) | 13 (96), 0.112 | 78 (386), 0.221 | 332 (777), 0.306 | not run |
| Parakeet, fixed windows | 8 (81), 0.069 | 52 (365), 0.203 | 192 (696), 0.284 | 1197 (2645), 0.492 |
| **Parakeet, windows that follow the device** | **8** (77), 0.067 | **54** (355), 0.202 | **141** (538), 0.271 | **501** (1074), 0.390 |

Short turns:

| English | ×1 | ×8 | ×16 |
| --- | --- | --- | --- |
| Streaming Kroko (before decision 0017) | 25 (41), 0.022 | 205 (327), 0.173 | 417 (653), 0.340 |
| Parakeet, fixed windows | 0 (0), 0.042 | 30 (129), 0.258 | 209 (533), 0.390 |
| **Parakeet, windows that follow the device** | **0** (0), 0.041 | **26** (144), 0.259 | **194** (588), 0.380 |

Fixed windows already brought ×8 under the old recognizer's mean but left ×16 at more than twice; the
adaptive ones are about 11 % above the old one at ×16 for sentences and 2.1 times below it for short
turns. The p90 stays higher than the old recognizer's for sentences from ×8 (538 against 333 ms): the
eighth of the utterances that are not anticipated wait for a whole window.

**Captions: how often, and what share.** Everything below is the app's own pipeline, 30 utterances,
the processing time multiplied by the slowdown, with fixed windows (they differ from the adaptive ones
only from ×8). "Gap" is the median time between caption changes, "first" the delay of the first
caption after speech starts; before decision 0017 the English gap was 1.3 s and the first caption came
after 1.7 s, Catalan's 1.24 s and 0.55 s.

English, share 1/6:

| Interval | Short turns ×1: compute, first, gap | Sentences ×1: compute, gap | Short ×8: wait, compute, gap | Sentences ×8: wait, compute, gap |
| --- | --- | --- | --- | --- |
| 0.5 s | 0.059, 34 ms, 505 ms | 0.098, 505 ms | 30 ms, 0.275, 636 ms | 187 ms, 0.296, 1191 ms |
| **0.75 s** | 0.040, 115 ms, 807 ms | 0.068, 808 ms | 42 ms, 0.260, 864 ms | 208 ms, 0.289, 971 ms |
| 1.0 s | 0.037, 318 ms, 1009 ms | 0.059, 1009 ms | 16 ms, 0.251, 1074 ms | 193 ms, 0.289, 1078 ms |

(Before decision 0017: compute 0.022 on short turns and 0.019 on sentences at ×1, 0.173 and 0.151 at ×8.)
0.75 s saves a third of the compute of 0.5 s; 1.0 s saves little more and its first caption comes late.

Catalan, share 1/10:

| Interval | Short ×1: compute, first, gap | Sentences ×1: compute, gap | Short ×8: wait, compute, gap |
| --- | --- | --- | --- |
| 0.5 s | 0.122, 0 ms, 516 ms | 0.139, 604 ms | 270 ms, 0.399, 2266 ms |
| **0.75 s** | 0.105, 162 ms, 824 ms | 0.141, 826 ms | 258 ms, 0.399, 2349 ms |
| 1.0 s | 0.085, 340 ms, 1030 ms | 0.142, 1033 ms | 301 ms, 0.401, 2377 ms |

(Before: compute 0.106 on short turns and 0.171 on sentences, first caption 548 ms, gap 1238 ms.) At
0.75 s Catalan costs what it did before on short turns and less on long ones.

Share (interval 0.5 s, sentences):

| Share | English ×1 compute | English ×8: wait, compute, gap | Catalan ×1: compute, gap | Catalan ×8: wait, compute, gap |
| --- | --- | --- | --- | --- |
| 1/6 | 0.098 | 187 ms, 0.296, 1191 ms | 0.186, 517 ms | 3332 ms, 0.777, 2382 ms |
| 1/10 | 0.090 | 183 ms, 0.246, 1714 ms | 0.139, 604 ms | 2982 ms, 0.709, 2392 ms |
| 1/14 | 0.075 | 217 ms, 0.238, 1488 ms | 0.128, 1032 ms | 3043 ms, 0.708, 2655 ms |

A smaller share cuts Catalan's compute and wait and leaves English's captions further apart than they
were before (1.5 to 1.7 s against 1.3 s at ×8), so English keeps 1/6 and Catalan takes 1/10.

## Alternatives considered

- **Windows for Catalan:** rejected on word errors, above.
- **Windows of a fixed size on every device:** the first version; at ×16 English sentences waited
  1197 ms against 452 ms before.
- **Decoding each stretch between pauses inside an utterance on its own** (cut where the detector sees
  0.2, 0.3 or 0.5 s of quiet, English): word errors 8.95 % rose to 13.65, 11.14 and 9.37 % respectively
  on 100 utterances, because the pieces break sentences and lose context (a Python experiment).
- **Anticipating the end after 0.1 s of quiet instead of 0.2 s** (English, fixed windows came later; no
  windows then): the same wait at ×1 (12 ms) but at ×8 453 ms instead of 326 ms and compute 0.453
  instead of 0.308, because pauses inside sentences waste a decode each. It stays 0.2 s.
- **More decoder threads for Parakeet** (Python, 12 utterances, seconds per second of audio): 1 thread
  0.0160, 2 threads 0.0114, 3 threads 0.0106, 4 threads 0.0103, 6 threads 0.0129. Two stays: four are 10 %
  faster and take twice the cores.
- **A longer caption interval for English:** 1.0 s, above.

## Consequences

- English utterances up to 8 s (most turns) are decoded exactly as before. Longer ones bound the audio
  of every decode, captions and final text, to about 8 s plus what came since the last caption (half of
  that on a slow device), and the buffer, and so the memory, stops growing at that.
- A committed word is final, even if more context would have changed it. In 60 pipeline utterances that
  cost and gained the same number of word errors; it is a trade for a bounded wait, not a quality gain,
  and on a slow device the windows are shorter and the trade larger (11.64 % against 11.34 % on 30
  utterances at ×16).
- The speed estimate is a smoothed wall-clock measure of the app's own decodes, so a phone that is
  busy with something else for a while gets shorter windows for a while.
- Catalan captions come about every 0.8 s (they came every 1.2 s before decision 0019) and, on a slow
  device, further apart than they did before (2.4 s against 1.5 s at 8 times slower, short turns), in
  exchange for a final text that comes about 7 times sooner there (284 ms against 1918 ms).
- `AsrModel.captionShare` and `AsrModel.windowed` are per model on purpose: each was measured for the
  model that has it. A model added later gets the defaults (share 1/6, no windows) until it is
  measured.
- The wait of English at the speeds simulated is in [decision 0019](0019-final-text-without-waiting.md).
  Where a real phone lies on that scale is not known ([open questions](../memory/open-questions.md)).
