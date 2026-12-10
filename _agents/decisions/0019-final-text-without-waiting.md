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
recognizers over recorded speech, 100 ms frames as the microphone delivers them, time simulated so that
work done during a pause is hidden in it and a decode in progress delays the frames behind it. The
latency is the time from the end of the frame in which the detector ends the utterance (after its 0.8 s
of silence) to the final text. Two sets of FLEURS test utterances are used for every language: the
first 30 by file name ("sentences": 9.5 to 11.6 s at the median, longer than most conversation turns)
and the 30 shortest ("short turns": 4.7 to 6.2 s on average).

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
3. **A caption budget for offline recognizers.** A caption decode needs at least 0.75 s of new audio and
   is allowed only while the time spent on captions in the utterance is below a share of the audio heard
   so far (`partialInterval`, `AsrModel.captionShare`: 1/6 for English, 1/10 for Catalan). The former
   rule was a fixed 1.2 s. Captions now come quickly at the start, when decoding is cheap, and further
   apart as the utterance grows, and a slow device is not kept busy by captions (its microphone frames
   would queue up behind them). How the values were chosen, and how long English utterances are decoded
   in windows, is in [decision 0021](0021-decode-long-english-utterances-in-windows.md).

## Rationale

**Like for like.** The commit before decision 0017 (`2485679`: Kroko English with greedy search, 1.5 s
of padding, fixed 1.2 s Catalan captions, run with a copy of the benchmark adapted to its code) and the
current code went through `tool/bench/final_latency.dart` on the same machine, with the same detector
and the same audio. `slowdown` multiplies every processing time (an offline decoder really takes that
much longer) to stand in for a slower device: it is a sensitivity analysis that assumes the work scales
linearly, not a measurement on a phone. Repeated runs of one configuration differ by about 10 % (the old
Catalan at ×4 waited 2505 ms in one run and 2248 ms in another), and every figure is the mean of 30
utterances.

Wait for the final text after the detector ends the utterance, mean in ms (p90 in brackets), before
→ now. Sentences:

| Language | ×1 | ×4 | ×8 | ×16 |
| --- | --- | --- | --- | --- |
| English | 26 (41) → **8** (77) | 104 (170) → **54** (355) | 216 (333) → **141** (538) | 452 (647) → **501** (1074) |
| Catalan | 377 (648) → **0** (0) | 2505 (6210) → **749** (2952) | 8890 (21513) → **2948** (8272) | not run |
| Spanish | 34 (59) → **24** (36) | 133 (225) → **94** (139) | not run | not run |
| Slovak | 26 (43) → **18** (28) | 99 (173) → **70** (117) | not run | not run |

Short turns:

| Language | ×1 | ×8 | ×16 |
| --- | --- | --- | --- |
| English | 25 (41) → **0** (0) | 205 (327) → **26** (144) | 417 (653) → **194** (588) |
| Catalan | 184 (209) → **0** (0) | 1918 (2321) → **284** (430) | not run |
| Spanish | 33 (56) → **24** (33) | 279 (458) → **196** (256) | not run |
| Slovak | 25 (42) → **20** (28) | 199 (328) → **153** (209) | not run |

The mean is lower than before everywhere except English sentences at ×16 (452 → 501 ms, 11 % more).
The p90 of English is higher than before at ×8 and ×16 for sentences (538 against 333 ms, 1074 against
647 ms) and, at ×16, for short turns it is lower. About one utterance in eight is not anticipated (8 of 60
English utterances in the pipeline run): the detector ended it before 0.2 s of quiet had been seen, so it
waits for the whole window to decode (80 to 90 ms on the development machine). At ×8 the median wait of
the streaming recognizers on short turns is slightly higher than before (Spanish 237 → 253 ms, Slovak
168 → 205 ms) while their mean and p90 are lower; the cause was not investigated.

**In a room, not in digital silence.** Every run above pads each clip with exact zeros, so every pause is
perfectly quiet, which is the best case for the quiet rule. `final_latency.dart` can also put the speech
in a room: each clip is scaled to a peak of 0.15 (RMS of its loudest 100 ms), white noise is added and the
pause is the clip's own quietest half second, repeated. The current code on 30 English sentences, wait for
the final text after the detector ends the utterance, mean (p90):

| Room noise (RMS) | ×1 | ×8 |
| --- | --- | --- |
| 0.005 (a quiet room) | 7 ms (55) | 167 ms (548) |
| 0.02 (a noisy one) | 74 ms (93) | 655 ms (868) |

At 0.02 the noise sits at the quiet ceiling (a frame is quiet below 0.02), so the pause is almost never
quiet by the rule and the median wait is the whole decode (78 ms at ×1; 676 ms at ×8). The code before
decision 0017 was not measured in a room (216 ms at ×8 in digital silence). The room is a white-noise
model of a noisy room, not a recording of one.

Compute (everything the listen isolate does, per second of speech), the first caption after speech
starts and the median gap between caption changes, before → now:

| Language | Compute, short turns ×1 | Compute, sentences ×1 | Compute, short ×8 | Compute, sentences ×8 | First caption, short / sentences ×1 | Median gap, short / sentences ×1 |
| --- | --- | --- | --- | --- | --- | --- |
| English | 0.022 → 0.041 | 0.019 → 0.067 | 0.173 → 0.259 | 0.151 → 0.271 | 1684 → 116 / 1543 → 143 ms | 1298 → 807 / 1300 → 808 ms |
| Catalan | 0.106 → 0.107 | 0.171 → 0.142 | 0.794 → 0.404 | 1.439 → 0.703 | 548 → 164 / 548 → 163 ms | 1238 → 824 / 1239 → 827 ms |
| Spanish | 0.023 → 0.023 | 0.024 → 0.025 | 0.189 → 0.186 | not run | 871 → 874 / 829 → 833 ms | 1298 → 1300 / 1300 → 1300 ms |
| Slovak | 0.020 → 0.022 | 0.017 → 0.019 | 0.159 → 0.174 | not run | 820 → 825 / 821 → 826 ms | 1300 → 1300 / 1300 → 1300 ms |

(The streaming Kroko and Zipformer models update their captions only about every 1.3 s in this
measurement; the offline recognizers now update about every 0.8 s, and the first caption of English
and Catalan comes in 120 to 160 ms instead of 0.55 to 1.7 s.) English costs more than the streaming
recognizer it replaced (Parakeet is a bigger model, and its captions decode the buffer again): about
twice on short turns and three and a half times on sentences at ×1. That work does not add to the wait,
and on a slow device the share and the windows of decision 0021 keep it from growing with the speed
(0.271 of real time on sentences at ×8, 0.390 at ×16, against 0.151 and 0.294 before). Catalan costs
what it did on short turns and half on sentences at ×8. Beam search added nothing measurable to
Spanish and 10 % to Slovak.

**The other half of a turn.** After the final text the speak isolate translates and synthesizes the
first sentence. `tool/bench/speak_latency.dart` measures the time from a request to the first audio, on a
worker that already loaded the pair (20 short sentences per source language, before → now, at ×1: en→es
185 → 89 ms, es→en 234 → 86, ca→es 194 → 95, es→ca 207 → 78, ca→en 234 → 87, en→ca 203 → 77, sk→es
194 → 103, en→sk 204 → 195, es→sk 220 → 219) and the cold load of the pair (1 to 1.5 s before, 0.6 to
1.4 s now). The gain comes mostly from the fp32 voices of decision 0017, which are faster than the int8
ones on x86 and may not be on ARM (open questions), so unlike the waits above it is not evidence for a
phone. Adding it to the wait gives the time from the end of the utterance to the first spoken audio
(ms, before → now; ×8 and ×4 multiply the speak time by the slowdown as well, with the same linear
assumption):

| Direction | Short turns ×1 | Short turns ×8 | Sentences ×1 | Sentences ×4 | Cold load of the pair |
| --- | --- | --- | --- | --- | --- |
| en → es | 210 → **89** | 1685 → **738** | 211 → **97** | 844 → **410** | 959 → 615 ms |
| es → en | 267 → **110** | 2151 → **884** | 268 → **110** | 1069 → **438** | 1047 → 767 ms |
| ca → es | 378 → **95** | 3470 → **1044** | 571 → **95** | 3281 → **1129** | 975 → 645 ms |
| es → ca | 240 → **102** | 1935 → **820** | 241 → **102** | 961 → **406** | 1035 → 632 ms |
| ca → en | 418 → **87** | 3790 → **980** | 611 → **87** | 3441 → **1097** | 1113 → 782 ms |
| en → ca | 228 → **77** | 1829 → **642** | 229 → **85** | 916 → **362** | 1040 → 601 ms |
| sk → es | 219 → **123** | 1751 → **977** | 220 → **121** | 875 → **482** | 1201 → 872 ms |
| en → sk | 229 → **195** | 1837 → **1586** | 230 → **203** | 920 → **834** | 1248 → 1264 ms |
| es → sk | 253 → **243** | 2039 → **1948** | 254 → **243** | 1013 → **970** | 1458 → 1397 ms |

Every direction is faster than before in every column; the smallest gains are those into Slovak, whose
translation model dominates.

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
- **A looser quiet threshold** so that anticipation triggers on more utterances (about one in eight
  still waits the whole decode): it risks cutting a soft last word, the one failure that is worse than
  a short wait.
- **A smaller offline model for English**: no faster English model within the quality of Parakeet was
  found.
- Windows, caption intervals and shares, thread counts and the quiet time before anticipating are
  compared in [decision 0021](0021-decode-long-english-utterances-in-windows.md).

## Consequences

- With the 0.8 s pause an offline decode up to about 0.6 s long is fully hidden; with the 0.5 s pause,
  about 0.3 s. A longer decode is hidden in part: the wait is never longer than it would be without
  anticipation, because the decode starts earlier.
- Measured on x86 with the processing time scaled, the wait for the final text is lower than before
  for every language up to 8 times slower than the development machine, and for English short turns up
  to 16 times slower; English sentences at 16 times slower wait about 11 % longer (501 against 452 ms),
  and their p90 is higher from 8 times slower on. **Nothing is measured on an ARM phone**, and where one
  lies on that scale is not known ([open questions](../memory/open-questions.md)).
- English costs about twice the compute of the streaming recognizer on short turns while someone
  speaks; Catalan costs the same on short turns and less on long ones.
- **Anticipation depends on the room.** It needs a pause below 0.02 RMS; in a room whose noise is at
  that level it does not happen, and an English final text waits for its whole decode (74 ms on the
  development machine, 655 ms at 8 times slower, against 7 and 167 ms in a quiet room). A signal from the
  voice detector instead of the loudness would not depend on the room
  ([open questions](../memory/open-questions.md)).
- A pause inside a sentence longer than 0.2 s wastes one decode (and keeps the isolate busy for its
  duration). The result is used as the caption.
