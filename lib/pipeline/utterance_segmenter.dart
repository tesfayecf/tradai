import 'dart:typed_data';

import 'audio_utils.dart';

/// Tells whether the audio fed so far currently contains speech.
abstract interface class SpeechDetector {
  /// Feeds mono samples at the detector's sample rate.
  void accept(Float32List samples);

  /// Whether speech is detected right now.
  ///
  /// It stays true through short pauses and turns false only after the
  /// detector's minimum silence duration.
  bool get isSpeech;

  /// Forgets all audio and returns to the "no speech" state.
  void reset();
}

/// A streaming speech recognizer that handles one utterance at a time.
abstract interface class StreamingRecognizer {
  /// Feeds mono samples at the recognizer's sample rate.
  void accept(Float32List samples);

  /// Decodes everything that is ready and returns the current hypothesis.
  String get text;

  /// Feeds silence padding so the model can emit its last words, decodes,
  /// returns the final text and resets the recognizer for the next
  /// utterance.
  String finish();

  /// Drops the current utterance without producing a result.
  void reset();
}

/// Something that happened while segmenting audio into utterances.
sealed class SegmenterEvent {
  const SegmenterEvent();
}

/// Speech began; the recognizer received the pre-roll and the current frame.
final class SpeechStarted extends SegmenterEvent {
  /// Creates the event.
  const SpeechStarted();

  @override
  String toString() => 'SpeechStarted()';
}

/// The hypothesis of the running utterance changed.
final class PartialText extends SegmenterEvent {
  /// Creates the event.
  const PartialText(this.text);

  /// The current hypothesis, never empty.
  final String text;

  @override
  String toString() => 'PartialText($text)';
}

/// The utterance ended.
final class UtteranceEnded extends SegmenterEvent {
  /// Creates the event.
  const UtteranceEnded(this.text);

  /// The final text, trimmed; it may be empty.
  final String text;

  @override
  String toString() => 'UtteranceEnded($text)';
}

/// Cuts a continuous audio stream into utterances.
///
/// It always feeds the [SpeechDetector]. Audio before speech is kept in a
/// ring buffer of the last `preRoll` so the first word is not clipped; when
/// speech starts the buffered audio and the current frame go to the
/// [StreamingRecognizer], and every following frame too. When the detector
/// reports silence the utterance ends and [StreamingRecognizer.finish]
/// produces the final text. An utterance is also ended after `maxUtterance`
/// of audio, so a detector that never settles cannot grow it without bound.
class UtteranceSegmenter {
  /// Creates a segmenter over [vad] and [asr] for audio at [sampleRate].
  UtteranceSegmenter(
    this._vad,
    this._asr, {
    int sampleRate = 16000,
    Duration preRoll = const Duration(milliseconds: 400),
    Duration maxUtterance = const Duration(seconds: 20),
  }) : _preRollSamples = sampleRate * preRoll.inMicroseconds ~/ 1000000,
       _maxUtteranceSamples =
           sampleRate * maxUtterance.inMicroseconds ~/ 1000000,
       _ring = Float32List(sampleRate * preRoll.inMicroseconds ~/ 1000000);

  final SpeechDetector _vad;
  final StreamingRecognizer _asr;
  final int _preRollSamples;
  final int _maxUtteranceSamples;

  // The last `_ringFilled` samples before the current frame sit at the end of
  // `_ring`.
  final Float32List _ring;
  int _ringFilled = 0;

  bool _inUtterance = false;
  int _utteranceSamples = 0;
  String _lastPartial = '';

  /// Whether an utterance is in progress.
  bool get inUtterance => _inUtterance;

  /// Processes one frame of audio and returns what happened.
  List<SegmenterEvent> feed(Float32List frame) {
    final events = <SegmenterEvent>[];
    _vad.accept(frame);
    final speech = _vad.isSpeech;

    if (!_inUtterance) {
      if (!speech) {
        _remember(frame);
        return events;
      }
      events.add(const SpeechStarted());
      _inUtterance = true;
      _lastPartial = '';
      final preRoll = _takePreRoll();
      _utteranceSamples = preRoll.length + frame.length;
      _asr.accept(concatFloat32([preRoll, frame]));
      _emitPartial(events);
      return events;
    }

    if (!speech) {
      _endUtterance(events);
      _remember(frame);
      return events;
    }

    _asr.accept(frame);
    _utteranceSamples += frame.length;
    _emitPartial(events);
    if (_utteranceSamples >= _maxUtteranceSamples) {
      _endUtterance(events);
    }
    return events;
  }

  /// Forces the end of the current utterance, for example when the speaker
  /// releases the button. Does nothing between utterances.
  List<SegmenterEvent> flush() {
    final events = <SegmenterEvent>[];
    if (_inUtterance) {
      _endUtterance(events);
      _vad.reset();
      _ringFilled = 0;
    }
    return events;
  }

  /// Drops everything: the utterance in progress, the pre-roll and the
  /// detector state, for example after the app has spoken.
  void reset() {
    _vad.reset();
    _asr.reset();
    _ringFilled = 0;
    _inUtterance = false;
    _utteranceSamples = 0;
    _lastPartial = '';
  }

  void _emitPartial(List<SegmenterEvent> events) {
    final text = _asr.text.trim();
    if (text == _lastPartial) return;
    _lastPartial = text;
    if (text.isNotEmpty) events.add(PartialText(text));
  }

  void _endUtterance(List<SegmenterEvent> events) {
    final text = _asr.finish().trim();
    events.add(UtteranceEnded(text));
    _inUtterance = false;
    _utteranceSamples = 0;
    _lastPartial = '';
    _ringFilled = 0;
  }

  void _remember(Float32List frame) {
    final capacity = _ring.length;
    if (capacity == 0) return;
    if (frame.length >= capacity) {
      _ring.setRange(0, capacity, frame, frame.length - capacity);
      _ringFilled = capacity;
      return;
    }
    _ring.setRange(0, capacity - frame.length, _ring, frame.length);
    _ring.setRange(capacity - frame.length, capacity, frame);
    _ringFilled = _ringFilled + frame.length > capacity
        ? capacity
        : _ringFilled + frame.length;
  }

  Float32List _takePreRoll() {
    final out = Float32List.fromList(
      Float32List.sublistView(_ring, _preRollSamples - _ringFilled),
    );
    _ringFilled = 0;
    return out;
  }
}
