# 0019: The final text without waiting: decode in the pause, shorter padding, adaptive captions

- **Status:** Accepted
- **Date:** 2026-12-08

## Context

[Decision 0017](0017-quality-pass-recognizers-voices-and-memory-plan.md) raised quality but made the
wait for the final text longer in two places: English moved to the offline Parakeet, which decodes the
whole utterance after the detector ends it (about 105 ms on the development machine, against 27 ms for
the streaming Kroko), and beam search added a little to every streaming recognizer. The project owner
asked for quality to rise with the timing kept constant, so the wait had to come back down.

The wait is measured with `tool/bench/final_latency.dart`: the app's own detector, segmenter and
recognizers over recorded speech (the first 60 FLEURS test utterances per language), 100 ms frames as the
microphone delivers them, time simulated so that work done during a pause is hidden in it and a decode in
progress delays the frames behind it. The latency is the time from the end of the frame in which the
detector ends the utterance (after its 0.8 s of silence) to the final text.

Two facts made it possible. The detector keeps reporting speech through the whole pause, so the
recognizer receives the pause's audio and already decodes it as it arrives (streaming) or could decode
the utterance early (offline). And a streaming recognizer was fed 1.5 s of silence after the detector's
0.8 s, of which about half was unnecessary.

## Decision

1. **Anticipate the end.** `UtteranceSegmenter` tracks how long the utterance has been quiet (a frame is
   quiet when its RMS is below 12 % of the loudest frame of the utterance and below 0.02). After 0.2 s it
   calls `StreamingRecognizer.anticipateEnd()` once; `OfflineBufferedRecognizer` then decodes the buffer
   at once, keeps the text as the caption and returns it from `finish()` without decoding again. If a
   non-quiet frame follows, the segmenter calls `speechResumed()` and the prepared text is dropped.
   `ListenConfig.anticipateSeconds` (0.2; 0 turns it off).
2. **Shorter padding for streaming recognizers.** The silence fed at the end is `max(0.8, 1.6 − pause)`
   seconds (0.8 s with the default 0.8 s pause, 1.1 s with the 0.5 s pause setting), instead of 1.5 s:
   `ListenConfig.streamingPaddingSeconds`.
3. **A caption budget for offline recognizers.** A caption decode needs at least 0.5 s of new audio and
   is allowed only while the time spent on captions in the utterance is below 1/6 of the audio heard so
   far (`partialInterval`, `captionShare`). The former rule was a fixed 1.2 s. Captions now come quickly
   at the start, when decoding is cheap, and further apart as the utterance grows, and a slow device is
   not kept busy by captions (its microphone frames would queue up behind them).

## Rationale

**Like for like.** The commit before decision 0017 (`2485679`: Kroko English with greedy search, 1.5 s
of padding, fixed 1.2 s Catalan captions) and the current code were both run through
`tool/bench/final_latency.dart` on the first 30 FLEURS test utterances of each language, same machine,
same detector. `slowdown` multiplies every processing time (an offline decoder really takes that much
longer) to stand in for a slower device: it is a sensitivity analysis that assumes the work scales
linearly, not a measurement on a phone.

Wait for the final text after the detector ends the utterance (mean ms; p90 in brackets):

| Language | Before, ×1 | Now, ×1 | Before, ×4 | Now, ×4 | Before, ×8 | Now, ×8 |
| --- | --- | --- | --- | --- | --- | --- |
| English | 26 (41) | **13** (96) | 104 (170) | **78** (386) | 216 (333) | 332 (777) |
| Catalan | 377 (648) | **0** (0) | 2505 (6210) | **751** (3001) | 8890 (21513) | **3332** (9119) |
| Spanish | 34 (59) | **24** (36) | 133 (225) | **94** (139) | not run | not run |
| Slovak | 26 (43) | **18** (28) | 99 (173) | **70** (117) | not run | not run |

Compute (everything the listen isolate does, per second of speech) and captions (×1):

| Language | Compute before | Compute now | First caption after speech starts | Median gap between caption changes |
| --- | --- | --- | --- | --- |
| English | 0.019 | 0.112 | 1543 ms → 34 ms | 1300 ms → 505 ms |
| Catalan | 0.171 | 0.186 | 548 ms → 17 ms | 1239 ms → 517 ms |
| Spanish | 0.024 | 0.025 | 829 ms → 833 ms | 1300 ms → 1300 ms |
| Slovak | 0.017 | 0.019 | 821 ms → 826 ms | 1300 ms → 1300 ms |

(The streaming Kroko and Zipformer models update their captions only about every 1.3 s in this
measurement; the offline recognizers now update twice as often as they did.) At ×4 the compute of English
is 0.077 → 0.221 and of Catalan 0.693 → 0.416; at ×8 English 0.151 → 0.306 and Catalan 1.439 → 0.777
(above 1.0 the old Catalan fell behind the microphone).

Word errors in 60-utterance pipeline runs, with and without the change:

| Language | Without the change | With it |
| --- | --- | --- |
| English | 11.42 % | 11.72 % (0.2 s), 11.57 % (0.3 s) |
| Catalan | 5.48 % | 5.35 % (0.2 s), 5.55 % (0.3 s) |
| Spanish, padding 1.5 s / 0.8 s / 0.5 s | 11.28 % | 11.28 % / 11.61 % |
| Slovak, padding 1.5 s / 0.8 s / 0.5 s | 12.34 % | 12.34 % / 13.28 % |

For the offline recognizers the texts of a few utterances change (NeMo features are normalized over the
whole buffer, so the amount of trailing silence changes the decode a little), in both directions, with
differences of a few words in about 1,400. A padding of 0.5 s lost words in Slovak and Spanish; 0.8 s lost
none, which is the 1.6 s tail the comment in `recognizer.dart` had found necessary.

## Alternatives considered

- **Greedy search again for the streaming recognizers**, to recover the beam's compute: the wait is
  dominated by the padding, which shortening fixes while keeping the 2 to 17 % fewer word errors.
- **A shorter detector pause** (0.5 s): ends turns earlier by changing who gets to finish a sentence;
  that is the owner's setting (decision 0011), not ours.
- **A looser quiet threshold** so that anticipation triggers on more utterances (about one in ten still
  waits the whole decode, 90 to 160 ms for English): it risks cutting a soft last word, the one failure
  that is worse than a short wait.
- **A smaller offline model for English**: no faster English model within the quality of Parakeet was
  found.

## Consequences

- With the 0.8 s pause an offline decode up to about 0.6 s long is fully hidden; with the 0.5 s pause,
  about 0.3 s. A longer decode is hidden in part: the wait is never longer than it would be without
  anticipation, because the decode starts earlier.
- **English on a slow phone is the exception to "never longer than before".** Parakeet decodes slower
  than Kroko, so somewhere between 4 and 8 times slower than the development machine its wait exceeds
  that of the old streaming recognizer (332 against 216 ms at ×8, assuming linear scaling). Catalan is
  better at every speed tried. Whether a budget phone is at ×2 or ×10 is not known
  ([open questions](../memory/open-questions.md)).
- English now costs about six times the compute of the streaming recognizer while someone speaks
  (0.112 against 0.019 of real time); beam search adds about 10 % to the streaming ones.
- A pause inside a sentence longer than 0.2 s wastes one decode (and keeps the isolate busy for its
  duration). The result is used as the caption.
