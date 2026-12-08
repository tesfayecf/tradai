import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/pipeline/recognizer.dart';

/// Records every decode and answers with the number of samples it got.
class _FakeDecoder implements OfflineDecoder {
  final List<int> decodedLengths = [];
  final List<int> sampleRates = [];
  bool freed = false;
  String Function(Float32List samples)? answer;

  @override
  String decode(Float32List samples, int sampleRate) {
    decodedLengths.add(samples.length);
    sampleRates.add(sampleRate);
    return answer?.call(samples) ?? 'text ${samples.length}';
  }

  @override
  void free() => freed = true;
}

Float32List _seconds(double seconds, {double value = 0.1}) =>
    Float32List((seconds * 16000).round())
      ..fillRange(0, (seconds * 16000).round(), value);

void main() {
  late _FakeDecoder decoder;
  late OfflineBufferedRecognizer recognizer;

  setUp(() {
    decoder = _FakeDecoder();
    recognizer = OfflineBufferedRecognizer(decoder);
  });

  group('partial text', () {
    test('is empty and decodes nothing before 1.2 s of audio', () {
      expect(recognizer.text, '');
      recognizer.accept(_seconds(1.1));
      expect(recognizer.text, '');
      expect(decoder.decodedLengths, isEmpty);
    });

    test('decodes the whole buffer once 1.2 s have arrived', () {
      recognizer.accept(_seconds(0.7));
      recognizer.accept(_seconds(0.5));
      expect(recognizer.text, 'text 19200');
      expect(decoder.decodedLengths, [19200]);
      expect(decoder.sampleRates, [16000]);
    });

    test('decodes at most once per 1.2 s of new audio', () {
      recognizer.accept(_seconds(1.2));
      expect(recognizer.text, 'text 19200');
      // Asking again, or after a little more audio, returns the last text.
      expect(recognizer.text, 'text 19200');
      recognizer.accept(_seconds(0.5));
      expect(recognizer.text, 'text 19200');
      recognizer.accept(_seconds(0.6));
      expect(decoder.decodedLengths, [19200]);
      // 1.1 s are new: still below the interval.
      expect(recognizer.text, 'text 19200');
      recognizer.accept(_seconds(0.1));
      // 1.2 s are new now, and the whole buffer is decoded again.
      expect(recognizer.text, 'text 38400');
      expect(decoder.decodedLengths, [19200, 38400]);
    });

    test('does not mutate the text on small frames in between', () {
      for (var i = 0; i < 30; i++) {
        recognizer.accept(_seconds(0.1));
      }
      // 3 s of 100 ms frames, asked after each frame: one decode per 1.2 s.
      final recognizer2 = OfflineBufferedRecognizer(decoder);
      decoder.decodedLengths.clear();
      for (var i = 0; i < 30; i++) {
        recognizer2.accept(_seconds(0.1));
        recognizer2.text;
      }
      expect(decoder.decodedLengths, [19200, 38400]);
    });

    test('the interval can be changed', () {
      final fast = OfflineBufferedRecognizer(
        decoder,
        partialInterval: const Duration(milliseconds: 500),
      );
      fast.accept(_seconds(0.5));
      expect(fast.text, 'text 8000');
    });
  });

  group('finish', () {
    test('decodes everything buffered, trims and resets', () {
      decoder.answer = (_) => '  hola món \n';
      recognizer.accept(_seconds(0.3));
      recognizer.accept(_seconds(0.4));
      expect(recognizer.finish(), 'hola món');
      expect(decoder.decodedLengths, [11200]);
      expect(recognizer.bufferedSeconds, 0);
      expect(recognizer.text, '');
    });

    test('decodes the full buffer after a partial', () {
      recognizer.accept(_seconds(1.5));
      expect(recognizer.text, 'text 24000');
      recognizer.accept(_seconds(0.5));
      expect(recognizer.finish(), 'text 32000');
      expect(decoder.decodedLengths, [24000, 32000]);
    });

    test('returns an empty string without decoding an empty buffer', () {
      expect(recognizer.finish(), '');
      expect(decoder.decodedLengths, isEmpty);
    });

    test('keeps the audio in order', () {
      decoder.answer = (samples) => samples.map((s) => s.round()).join(',');
      recognizer.accept(Float32List.fromList([1, 2]));
      recognizer.accept(Float32List.fromList([3]));
      expect(recognizer.finish(), '1,2,3');
    });

    test('the next utterance starts from an empty buffer', () {
      recognizer.accept(_seconds(2));
      recognizer.finish();
      recognizer.accept(_seconds(1.3));
      expect(recognizer.text, 'text 20800');
    });
  });

  group('reset', () {
    test('drops the audio and the last text', () {
      recognizer.accept(_seconds(1.3));
      expect(recognizer.text, isNotEmpty);
      recognizer.reset();
      expect(recognizer.text, '');
      expect(recognizer.finish(), '');
      expect(decoder.decodedLengths, hasLength(1));
    });

    test('restarts the throttling', () {
      recognizer.accept(_seconds(1.3));
      recognizer.text;
      recognizer.reset();
      recognizer.accept(_seconds(1.3));
      expect(recognizer.text, 'text 20800');
      expect(decoder.decodedLengths, [20800, 20800]);
    });
  });

  test('accept copies the samples', () {
    decoder.answer = (samples) => '${samples.first}';
    final frame = Float32List.fromList([1, 2, 3]);
    recognizer.accept(frame);
    frame[0] = 9;
    expect(recognizer.finish(), '1.0');
  });

  test('setLanguage accepts the listed languages only', () {
    final limited = OfflineBufferedRecognizer(
      decoder,
      languages: const {'ca', 'sk'},
    );
    limited.setLanguage('ca');
    limited.setLanguage('sk');
    expect(() => limited.setLanguage('en'), throwsArgumentError);
    recognizer.setLanguage('anything');
  });

  test('free releases the decoder', () {
    recognizer.accept(_seconds(1));
    recognizer.free();
    expect(decoder.freed, isTrue);
    expect(recognizer.bufferedSeconds, 0);
  });
  group('anticipating the end', () {
    test('decodes ahead and finish returns that text without decoding', () {
      decoder.answer = (samples) => ' text ${samples.length} ';
      recognizer.accept(_seconds(2));
      recognizer.anticipateEnd();
      expect(decoder.decodedLengths, [32000]);
      // Quiet audio follows; it does not change the text.
      recognizer.accept(_seconds(0.5, value: 0));
      expect(recognizer.finish(), 'text 32000');
      expect(decoder.decodedLengths, [32000]);
      expect(recognizer.bufferedSeconds, 0);
    });

    test('is done once per quiet run', () {
      recognizer.accept(_seconds(2));
      recognizer.anticipateEnd();
      recognizer.anticipateEnd();
      expect(decoder.decodedLengths, hasLength(1));
    });

    test('the caption stands and is not decoded again while quiet', () {
      recognizer.accept(_seconds(1));
      recognizer.anticipateEnd();
      expect(recognizer.text, 'text 16000');
      recognizer.accept(_seconds(3, value: 0));
      expect(recognizer.text, 'text 16000');
      expect(decoder.decodedLengths, [16000]);
    });

    test('speech after it makes finish decode everything again', () {
      recognizer.accept(_seconds(1));
      recognizer.anticipateEnd();
      recognizer.speechResumed();
      recognizer.accept(_seconds(1));
      expect(recognizer.finish(), 'text 32000');
      expect(decoder.decodedLengths, [16000, 32000]);
    });

    test('an empty buffer decodes nothing', () {
      recognizer.anticipateEnd();
      expect(decoder.decodedLengths, isEmpty);
      expect(recognizer.finish(), '');
    });

    test('the next utterance is not served the old text', () {
      recognizer.accept(_seconds(1));
      recognizer.anticipateEnd();
      recognizer.finish();
      recognizer.accept(_seconds(2));
      expect(recognizer.finish(), 'text 32000');
    });
  });

  group('adaptive caption interval', () {
    test('follows twice the decode time between the two limits', () {
      var now = 0;
      var decodeMicros = 100000; // 0.1 s per decode
      final slow = _FakeDecoder();
      final adaptive = OfflineBufferedRecognizer(
        slow,
        minPartialInterval: const Duration(milliseconds: 400),
        microseconds: () => now,
      );
      slow.answer = (samples) {
        now += decodeMicros;
        return 'text ${samples.length}';
      };
      // The first caption comes after the minimum interval.
      adaptive.accept(_seconds(0.4));
      expect(adaptive.text, 'text 6400');
      // A 0.1 s decode makes the next interval 0.4 s (twice 0.1 is below the
      // minimum).
      adaptive.accept(_seconds(0.4));
      expect(adaptive.text, 'text 12800');
      // A 0.5 s decode makes it 1.0 s.
      decodeMicros = 500000;
      adaptive.accept(_seconds(0.4));
      expect(adaptive.text, 'text 19200');
      adaptive.accept(_seconds(0.9));
      expect(adaptive.text, 'text 19200');
      adaptive.accept(_seconds(0.1));
      expect(adaptive.text, 'text 35200');
      // A very slow decode is capped at the maximum interval, 1.2 s: the
      // next decode, after 1.0 s, takes 5 s.
      decodeMicros = 5000000;
      adaptive.accept(_seconds(1.0));
      expect(adaptive.text, 'text 51200');
      adaptive.accept(_seconds(1.1));
      expect(adaptive.text, 'text 51200');
      adaptive.accept(_seconds(0.1));
      expect(adaptive.text, 'text 70400');
      expect(slow.decodedLengths, hasLength(6));
    });
  });
}
