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
3. **Adaptive caption interval for offline recognizers.** The next caption decode comes after twice the
   duration of the last decode, between 0.4 s and 1.2 s of new audio (`minPartialInterval`,
   `partialInterval`): a fast device updates captions more often than the former fixed 1.2 s and a slow
   one never spends more than a third of its time on captions.

## Rationale

Measured wait for the final text, mean of 60 FLEURS utterances per language (median in brackets):

| Language | Recognizer | Before decision 0017 (`asr_bench.py`, greedy) | After decision 0017 only | Now |
| --- | --- | --- | --- | --- |
| English | Parakeet (offline) | 27 ms (Kroko) | 104 ms (94) | **13 ms** (0) |
| Catalan | Conformer (offline) | 440 ms (decision 0016) | 443 ms (376) | **1 ms** (0) |
| Spanish | Kroko, beam 8 | 43 ms | 38 ms (33) | **20 ms** (33) |
| Slovak | Zipformer, beam 8 | 38 ms | 30 ms (27) | **18 ms** (27) |

(The two measuring tools differ a little: for the same Spanish recognizer with beam 8 and the old padding
`asr_bench.py` gave 50 ms and `final_latency.dart` 38 ms; the "before" column is `asr_bench.py` on 100
FLEURS utterances.) Word errors in the same runs, pipeline included:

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
  about 0.3 s. A longer decode (very long utterances, or a slow phone) is hidden in part: the wait is
  never longer than before, because the decode starts earlier.
- A pause inside a sentence longer than 0.2 s wastes one decode (and keeps the isolate busy for its
  duration, so captions of what follows come a little later). The result is used as the caption.
- English captions still arrive in steps of 0.4 to 1.2 s, not word by word as with Kroko.
- Beam search still costs about 10 % more compute while the person speaks; it does not add to the wait.
- Everything is measured on x86 ([open questions](../memory/open-questions.md)).
