import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/pipeline/utterance_segmenter.dart';

/// Reports speech for frames whose first sample is positive.
class FakeDetector implements SpeechDetector {
  int resets = 0;
  bool _speech = false;

  @override
  void accept(Float32List samples) => _speech = samples.first > 0;

  @override
  bool get isSpeech => _speech;

  @override
  void reset() {
    resets++;
    _speech = false;
  }
}

/// Records the samples it receives and "recognizes" one word per fed frame
/// that is not silent.
class FakeRecognizer implements StreamingRecognizer {
  final List<double> received = [];
  final List<String> words = [];
  int finishes = 0;
  int resets = 0;
  int anticipations = 0;
  int resumes = 0;
  String? forcedText;
  String? forcedFinal;

  @override
  void anticipateEnd() => anticipations++;

  @override
  void speechResumed() => resumes++;

  @override
  void accept(Float32List samples) {
    received.addAll(samples);
    if (samples.any((s) => s != 0)) words.add('w${words.length + 1}');
  }

  @override
  String get text => forcedText ?? words.join(' ');

  @override
  String finish() {
    finishes++;
    final result = forcedFinal ?? text;
    words.clear();
    received.clear();
    forcedText = null;
    forcedFinal = null;
    return result;
  }

  @override
  void reset() {
    resets++;
    words.clear();
    received.clear();
  }
}

Float32List speech([double value = 1, int length = 4]) =>
    Float32List.fromList(List.filled(length, value));
Float32List silence([int length = 4]) => Float32List(length);
Float32List marked(double value, [int length = 4]) =>
    Float32List.fromList(List.filled(length, value));

void main() {
  late FakeDetector vad;
  late FakeRecognizer asr;

  // 1 kHz, 8 ms pre-roll = 8 samples = two 4-sample frames; 100 ms maximum.
  UtteranceSegmenter segmenter({Duration? maxUtterance}) => UtteranceSegmenter(
    vad,
    asr,
    sampleRate: 1000,
    preRoll: const Duration(milliseconds: 8),
    maxUtterance: maxUtterance ?? const Duration(milliseconds: 100),
  );

  setUp(() {
    vad = FakeDetector();
    asr = FakeRecognizer();
  });

  test('silence produces no events and nothing reaches the recognizer', () {
    final s = segmenter();
    for (var i = 0; i < 5; i++) {
      expect(s.feed(silence()), isEmpty);
    }
    expect(asr.received, isEmpty);
    expect(s.inUtterance, isFalse);
  });

  test('speech start feeds the pre-roll and the frame', () {
    final s = segmenter();
    // Positive first sample means speech; give the quiet frames a marker in a
    // later sample so the fake detector still sees silence.
    Float32List quiet(double marker) => Float32List.fromList([0, marker, 0, 0]);
    s.feed(quiet(0.1));
    s.feed(quiet(0.2));
    s.feed(quiet(0.3)); // the oldest (0.1) falls out of the 8-sample pre-roll
    final events = s.feed(speech(1));
    expect(events.first, isA<SpeechStarted>());
    expect(
      asr.received,
      [
        ...[0, 0.2, 0, 0],
        ...[0, 0.3, 0, 0],
        ...[1, 1, 1, 1],
      ].map((v) => v.toDouble()).map((v) => closeToFloat(v)).toList(),
    );
  });

  test('a partial pre-roll is used when less audio was heard', () {
    final s = segmenter();
    s.feed(silence());
    s.feed(speech());
    expect(asr.received, hasLength(8)); // 4 pre-roll + 4 frame
  });

  test('an empty final text falls back to the last caption', () {
    final s = segmenter();
    s.feed(speech());
    s.feed(speech()); // captions: w1, then w1 w2
    asr.forcedFinal = '';
    final events = s.feed(silence());
    expect(events.whereType<UtteranceEnded>().single.text, 'w1 w2');
    // The next utterance does not inherit it.
    s.feed(speech());
    asr.forcedFinal = '';
    final next = s.feed(silence());
    expect(next.whereType<UtteranceEnded>().single.text, 'w1');
  });

  test('partial text is emitted only when it changes', () {
    final s = segmenter();
    final events = <SegmenterEvent>[];
    events.addAll(s.feed(speech())); // w1
    events.addAll(s.feed(speech())); // w1 w2
    asr.forcedText = 'w1 w2';
    events.addAll(s.feed(speech())); // text unchanged
    asr.forcedText = null;
    events.addAll(s.feed(speech())); // w1 w2 w3 w4 (words list grew)
    final partials = [
      for (final e in events)
        if (e is PartialText) e.text,
    ];
    expect(partials, ['w1', 'w1 w2', 'w1 w2 w3 w4']);
  });

  test('empty hypotheses are not reported', () {
    final s = segmenter();
    final events = s.feed(Float32List.fromList([1, 0, 0, 0]));
    expect(events.whereType<PartialText>(), hasLength(1));
    asr.forcedText = '';
    expect(s.feed(speech()).whereType<PartialText>(), isEmpty);
  });

  test('ends the utterance on silence and returns the final text', () {
    final s = segmenter();
    s.feed(speech());
    s.feed(speech());
    final events = s.feed(silence());
    expect(events, hasLength(1));
    expect((events.single as UtteranceEnded).text, 'w1 w2');
    expect(asr.finishes, 1);
    expect(s.inUtterance, isFalse);
    // The silent frame that ended the utterance was not fed to the recognizer.
    expect(asr.received, isEmpty);
  });

  test('an utterance without recognized words ends with empty text', () {
    final s = segmenter();
    asr.forcedText = ''; // nothing is ever recognized, so no caption either
    s.feed(Float32List.fromList([1, 0, 0, 0]));
    final events = s.feed(silence());
    expect((events.single as UtteranceEnded).text, isEmpty);
  });

  test('two utterances in a row each get their own pre-roll', () {
    final s = segmenter();
    s.feed(speech());
    s.feed(silence());
    final second = <SegmenterEvent>[...s.feed(silence()), ...s.feed(speech())];
    expect(second.first, isA<SpeechStarted>());
    expect(s.inUtterance, isTrue);
    // The silence frame that ended utterance one is part of the pre-roll.
    expect(asr.received, hasLength(12));
  });

  test('forces the end after the maximum utterance length', () {
    final s = segmenter(maxUtterance: const Duration(milliseconds: 20));
    final events = <SegmenterEvent>[];
    for (var i = 0; i < 5; i++) {
      events.addAll(s.feed(speech())); // 5 frames x 4 ms = 20 ms
    }
    expect(events.whereType<UtteranceEnded>(), hasLength(1));
    expect(s.inUtterance, isFalse);
    // Speech continues: a new utterance begins at once.
    expect(s.feed(speech()).first, isA<SpeechStarted>());
  });

  test('flush ends the utterance in progress and ignores idle state', () {
    final s = segmenter();
    expect(s.flush(), isEmpty);
    s.feed(speech());
    final events = s.flush();
    expect((events.single as UtteranceEnded).text, 'w1');
    expect(s.inUtterance, isFalse);
    expect(vad.resets, 1);
    expect(s.flush(), isEmpty);
  });

  test('reset drops the utterance, the pre-roll and the detector state', () {
    final s = segmenter();
    s.feed(silence());
    s.feed(speech());
    s.reset();
    expect(s.inUtterance, isFalse);
    expect(vad.resets, 1);
    expect(asr.resets, 1);
    expect(asr.finishes, 0);
    // No pre-roll survives the reset.
    s.feed(speech());
    expect(asr.received, hasLength(4));
  });
  group('anticipating the end', () {
    // 1 kHz: 4-sample frames of 4 ms; anticipate after 12 ms of quiet.
    UtteranceSegmenter anticipating() => UtteranceSegmenter(
      vad,
      asr,
      sampleRate: 1000,
      preRoll: const Duration(milliseconds: 8),
      maxUtterance: const Duration(seconds: 10),
      anticipateAfter: const Duration(milliseconds: 12),
    );

    // A frame the fake detector counts as speech (first sample positive) but
    // whose level is far below the loud ones.
    Float32List soft() => Float32List.fromList([0.01, 0, 0, 0]);

    test('tells the recognizer after enough quiet, once', () {
      final s = anticipating();
      s.feed(speech(0.5));
      s.feed(speech(0.5));
      s.feed(soft());
      s.feed(soft());
      expect(asr.anticipations, 0);
      s.feed(soft());
      expect(asr.anticipations, 1);
      s.feed(soft());
      s.feed(soft());
      expect(asr.anticipations, 1);
      expect(asr.resumes, 0);
    });

    test('speech after the anticipation makes it stale', () {
      final s = anticipating();
      s.feed(speech(0.5));
      for (var i = 0; i < 3; i++) {
        s.feed(soft());
      }
      expect(asr.anticipations, 1);
      s.feed(speech(0.5));
      expect(asr.resumes, 1);
      // A new quiet run anticipates again.
      for (var i = 0; i < 3; i++) {
        s.feed(soft());
      }
      expect(asr.anticipations, 2);
    });

    test('quiet is relative to the loudest frame', () {
      final s = anticipating();
      s.feed(speech(0.5));
      // 0.2 is not below 12 % of 0.5.
      for (var i = 0; i < 6; i++) {
        s.feed(speech(0.2));
      }
      expect(asr.anticipations, 0);
    });

    test('a loud room is never quiet', () {
      final s = anticipating();
      s.feed(speech(0.9));
      // Below 12 % of the loudest, but not below the absolute level.
      for (var i = 0; i < 6; i++) {
        s.feed(speech(0.05));
      }
      expect(asr.anticipations, 0);
    });

    test('is off with a null duration', () {
      final s = UtteranceSegmenter(
        vad,
        asr,
        sampleRate: 1000,
        preRoll: const Duration(milliseconds: 8),
        anticipateAfter: null,
      );
      s.feed(speech(0.5));
      for (var i = 0; i < 6; i++) {
        s.feed(soft());
      }
      expect(asr.anticipations, 0);
    });

    test('a new utterance starts without the old state', () {
      final s = anticipating();
      s.feed(speech(0.5));
      for (var i = 0; i < 3; i++) {
        s.feed(soft());
      }
      s.feed(silence()); // the utterance ends
      expect(asr.finishes, 1);
      s.feed(speech(0.5));
      for (var i = 0; i < 2; i++) {
        s.feed(soft());
      }
      expect(asr.anticipations, 1);
      s.feed(soft());
      expect(asr.anticipations, 2);
    });
  });
}

Matcher closeToFloat(double v) => closeTo(v, 1e-6);
