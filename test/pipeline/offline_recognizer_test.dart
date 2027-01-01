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
  OfflineDecoding decode(Float32List samples, int sampleRate) {
    decodedLengths.add(samples.length);
    sampleRates.add(sampleRate);
    return OfflineDecoding(answer?.call(samples) ?? 'text ${samples.length}');
  }

  @override
  void free() => freed = true;
}

/// Returns tokens at fixed [times].
class _TimedDecoder implements OfflineDecoder {
  _TimedDecoder(this.times);

  final List<double> times;

  @override
  OfflineDecoding decode(Float32List samples, int sampleRate) =>
      OfflineDecoding(
        '',
        tokens: [for (final _ in times) 'a'],
        timestamps: times,
      );

  @override
  void free() {}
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

  test('setLanguage tells the decoder, and only a language it has', () {
    final told = <String>[];
    final shared = OfflineBufferedRecognizer(
      decoder,
      languages: {'ru', 'uk'},
      onLanguage: told.add,
    )..setLanguage('uk');
    expect(() => shared.setLanguage('en'), throwsArgumentError);
    expect(told, ['uk']);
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

  group('silence around the audio', () {
    test('is on both sides and does not touch the audio', () {
      late Float32List heard;
      decoder.answer = (samples) {
        heard = samples;
        return 'text';
      };
      final result = SilencePaddedDecoder(
        decoder,
        seconds: 0.2,
      ).decode(_seconds(1), 16000);
      expect(result.text, 'text');
      expect(heard, hasLength(16000 + 2 * 3200));
      expect(heard.sublist(0, 3200), everyElement(0));
      expect(heard.sublist(3200, 19200), everyElement(closeTo(0.1, 1e-6)));
      expect(heard.sublist(19200), everyElement(0));
    });

    test('the times count from the start of the audio', () {
      final padded = SilencePaddedDecoder(
        _TimedDecoder([0.1, 0.2, 0.7, 1.3]),
        seconds: 0.2,
      );
      final times = padded.decode(_seconds(1), 16000).timestamps;
      expect(times[0], 0); // in the silence before
      expect(times[1], closeTo(0, 1e-9));
      expect(times[2], closeTo(0.5, 1e-9));
      expect(times[3], 1); // in the silence after
    });

    test('none leaves the audio as it is', () {
      SilencePaddedDecoder(decoder, seconds: 0).decode(_seconds(1), 16000);
      expect(decoder.decodedLengths, [16000]);
    });

    test('free releases the decoder', () {
      SilencePaddedDecoder(decoder).free();
      expect(decoder.freed, isTrue);
    });
  });

  group('caption share', () {
    test('captions stay below their share of the audio heard', () {
      var now = 0;
      var decodeMicros = 100000; // 0.1 s per caption decode
      final slow = _FakeDecoder();
      final limited = OfflineBufferedRecognizer(
        slow,
        partialInterval: const Duration(milliseconds: 500),
        captionShare: 0.25,
        microseconds: () => now,
      );
      slow.answer = (samples) {
        now += decodeMicros;
        return 'text ${samples.length}';
      };
      // The first caption needs only the interval: 0.1 s of captions for 0.5 s
      // of audio is 20 %, under the 25 % share.
      limited.accept(_seconds(0.5));
      expect(limited.text, 'text 8000');
      // 1.0 s heard: 0.1 s is 10 %, so the next one comes at once...
      limited.accept(_seconds(0.5));
      expect(limited.text, 'text 16000');
      // ...but now 0.2 s of captions against 1.5 s heard is 13 %: allowed.
      limited.accept(_seconds(0.5));
      expect(limited.text, 'text 24000');
      // A decode of 1 s makes the next wait until 1.0 s + 0.25 * heard is met.
      decodeMicros = 1000000;
      limited.accept(_seconds(0.5));
      expect(limited.text, 'text 32000'); // 0.3 s of 2.0 s: allowed
      // 1.3 s of captions need 5.2 s of audio at a 25 % share.
      limited.accept(_seconds(0.5));
      expect(limited.text, 'text 32000');
      limited.accept(_seconds(2.6));
      expect(limited.text, 'text 32000');
      limited.accept(_seconds(0.2));
      expect(limited.text, 'text 84800'); // 5.3 s heard
      expect(slow.decodedLengths, hasLength(5));
    });

    test('without a share only the interval counts', () {
      var now = 0;
      final fixed = _FakeDecoder();
      final recognizer = OfflineBufferedRecognizer(
        fixed,
        partialInterval: const Duration(milliseconds: 500),
        microseconds: () => now += 5000000,
      );
      recognizer.accept(_seconds(0.5));
      expect(recognizer.text, 'text 8000');
      recognizer.accept(_seconds(0.5));
      expect(recognizer.text, 'text 16000');
    });

    test('the final decode is not limited and counts for nothing', () {
      var now = 0;
      final d = _FakeDecoder();
      final recognizer = OfflineBufferedRecognizer(
        d,
        partialInterval: const Duration(milliseconds: 500),
        captionShare: 0.01,
        microseconds: () => now += 1000000,
      );
      recognizer.accept(_seconds(0.5));
      expect(recognizer.text, 'text 8000');
      // The first caption took 1 s, far over the share: no more captions.
      recognizer.accept(_seconds(1));
      expect(recognizer.text, 'text 8000');
      expect(recognizer.finish(), 'text 24000');
    });
  });
  group('windowed decoding of long utterances', () {
    const rate = 1000; // 1 kHz: a word is a block of 500 samples (0.5 s)

    /// Audio of [words] words; the samples of word n are all n.
    Float32List speech(int words, {int Function(int)? id}) =>
        Float32List.fromList([
          for (var n = 1; n <= words; n++)
            for (var i = 0; i < 500; i++) (id?.call(n) ?? n).toDouble(),
        ]);

    String expected(int words, {int Function(int)? id}) =>
        [for (var n = 1; n <= words; n++) 'w${id?.call(n) ?? n}'].join(' ');

    OfflineBufferedRecognizer windowed(
      _WordDecoder decoder, {
      WindowedDecoding? windows = const WindowedDecoding(),
    }) => OfflineBufferedRecognizer(
      decoder,
      sampleRate: rate,
      partialInterval: const Duration(milliseconds: 500),
      windowed: windows,
    );

    /// Feeds [audio] in 100 ms chunks, asking for the caption after each one.
    List<String> feed(OfflineBufferedRecognizer recognizer, Float32List audio) {
      final captions = <String>[];
      for (var at = 0; at < audio.length; at += 100) {
        recognizer.accept(Float32List.sublistView(audio, at, at + 100));
        captions.add(recognizer.text.trim());
      }
      return captions;
    }

    test(
      'the final text is the whole utterance, with no word twice or lost',
      () {
        final words = _WordDecoder();
        final recognizer = windowed(words);
        final captions = feed(recognizer, speech(48)); // 24 s
        expect(recognizer.finish(), expected(48));
        // Every caption is the start of what was said so far.
        for (final caption in captions) {
          expect(expected(48), startsWith(caption));
        }
        expect(captions.last, expected(48));
      },
    );

    test('later decodes cover a window, not the whole utterance', () {
      final words = _WordDecoder();
      final recognizer = windowed(words);
      feed(recognizer, speech(48));
      recognizer.finish();
      // 8 s of audio before the first commit, the window afterwards: 3 s of
      // context, the margin of 4 s and what came since, never above 9 s.
      expect(
        words.decodedLengths.reduce((a, b) => a > b ? a : b),
        lessThan(9000),
      );
      expect(words.decodedLengths.last, lessThan(9000));
      // The whole utterance was 24 s.
      expect(words.decodedLengths, contains(greaterThan(7000)));
    });

    test(
      'a short utterance is decoded whole and its text is the decoder\'s',
      () {
        final words = _WordDecoder()..text = 'Hello there';
        final recognizer = windowed(words);
        feed(recognizer, speech(12)); // 6 s, below the trigger
        expect(recognizer.finish(), 'Hello there');
        expect(words.decodedLengths.last, 6000);
      },
    );

    test('repeated words at the seam do not fool it', () {
      // Words alternate a, b, a, b: the last three committed tokens occur
      // all over the window, and only one of them is where it should be.
      final words = _WordDecoder(label: (id) => id.isOdd ? 1 : 2);
      final recognizer = windowed(words);
      feed(recognizer, speech(60, id: (n) => n)); // 30 s
      expect(
        recognizer.finish(),
        [for (var n = 1; n <= 60; n++) 'w${n.isOdd ? 1 : 2}'].join(' '),
      );
    });

    test('without a matching tail the committed time decides', () {
      // Each decode spells the tokens differently, so the committed tail is
      // never found in the next window.
      final words = _WordDecoder(spell: true);
      final recognizer = windowed(words);
      feed(recognizer, speech(48));
      final ids = RegExp(r'\d+')
          .allMatches(recognizer.finish())
          .map((m) => int.parse(m.group(0)!))
          .toList();
      expect(ids, [for (var n = 1; n <= 48; n++) n]);
    });

    test('a shift of a frame in the timestamps still matches', () {
      final words = _WordDecoder(shift: 0.08);
      final recognizer = windowed(words);
      feed(recognizer, speech(48));
      expect(recognizer.finish(), expected(48));
    });

    test('a decoder without tokens is decoded whole', () {
      final words = _WordDecoder(tokens: false)..text = 'plain text';
      final recognizer = windowed(words);
      feed(recognizer, speech(40)); // 20 s
      expect(recognizer.finish(), 'plain text');
      expect(words.decodedLengths.last, 20000);
    });

    test('without windows nothing is committed', () {
      final words = _WordDecoder();
      final recognizer = windowed(words, windows: null);
      feed(recognizer, speech(40));
      recognizer.finish();
      expect(words.decodedLengths.last, 20000);
    });

    test('the final decode never commits', () {
      final words = _WordDecoder();
      final recognizer = windowed(words);
      recognizer.accept(speech(30)); // 15 s at once, no caption asked for
      expect(recognizer.finish(), expected(30));
      expect(words.decodedLengths, [15000]);
    });

    test('the decode ahead of the end commits and finish uses its text', () {
      final words = _WordDecoder();
      final recognizer = windowed(words);
      feed(recognizer, speech(40));
      recognizer.anticipateEnd();
      final decodes = words.decodedLengths.length;
      recognizer.accept(Float32List(300)); // quiet
      expect(recognizer.finish(), expected(40));
      expect(words.decodedLengths, hasLength(decodes));
    });

    test('speech after the decode ahead goes on from the committed text', () {
      final words = _WordDecoder();
      final recognizer = windowed(words);
      final audio = speech(60);
      feed(recognizer, Float32List.sublistView(audio, 0, 20000));
      recognizer.anticipateEnd();
      recognizer.speechResumed();
      feed(recognizer, Float32List.sublistView(audio, 20000));
      expect(recognizer.finish(), expected(60));
    });

    test('the next utterance starts from nothing', () {
      final words = _WordDecoder();
      final recognizer = windowed(words);
      feed(recognizer, speech(40));
      recognizer.finish();
      words.decodedLengths.clear();
      feed(recognizer, speech(6)); // 3 s
      expect(recognizer.finish(), expected(6));
      expect(words.decodedLengths.last, 3000);
    });

    group('on a slow device', () {
      /// The longest decode, in samples, while 60 words (30 s) are spoken to a
      /// recognizer whose decoder takes [secondsPerSecond] of the clock per
      /// second of audio.
      int longestDecode(double secondsPerSecond) {
        final clock = _Clock();
        final words = _WordDecoder(
          clock: clock,
          secondsPerSecond: secondsPerSecond,
        );
        final recognizer = OfflineBufferedRecognizer(
          words,
          sampleRate: rate,
          partialInterval: const Duration(milliseconds: 500),
          windowed: const WindowedDecoding(),
          microseconds: () => clock.micros,
        );
        feed(recognizer, speech(60));
        expect(recognizer.finish(), expected(60));
        return words.decodedLengths.reduce((a, b) => a > b ? a : b);
      }

      test('a fast device keeps the full windows', () {
        // 0.08 s for a window of 8 s, inside the 1.2 s budget.
        expect(longestDecode(0.01), allOf(greaterThan(8000), lessThan(9000)));
      });

      test('a device that needs the grace after the pause keeps them too', () {
        // 0.8 s for 8 s: more than the 0.6 s left in the pause, less than the
        // 1.2 s with the grace (decision 0035).
        expect(longestDecode(0.1), allOf(greaterThan(8000), lessThan(9000)));
      });

      test('a device in between shortens them in proportion', () {
        // 1.6 s for 8 s against 1.2 s: three quarters, a trigger of 6 s.
        expect(longestDecode(0.2), allOf(greaterThan(5500), lessThan(7000)));
      });

      test('a slow device shortens them to half, no further', () {
        // 4 s of trigger at the floor, whatever the cost.
        expect(longestDecode(0.4), allOf(greaterThan(3500), lessThan(5500)));
        expect(longestDecode(5), allOf(greaterThan(3500), lessThan(5500)));
      });

      test('the text is still the whole utterance', () {
        final clock = _Clock();
        final words = _WordDecoder(clock: clock, secondsPerSecond: 0.2);
        final recognizer = OfflineBufferedRecognizer(
          words,
          sampleRate: rate,
          partialInterval: const Duration(milliseconds: 500),
          windowed: const WindowedDecoding(),
          microseconds: () => clock.micros,
        );
        final captions = feed(recognizer, speech(60));
        for (final caption in captions) {
          expect(expected(60), startsWith(caption));
        }
        expect(recognizer.finish(), expected(60));
      });
    });
  });
}

/// Decodes audio made of runs of equal samples, each run being the id of a
/// word, into the tokens `w<id>` with the second each run starts at.
class _WordDecoder implements OfflineDecoder {
  _WordDecoder({
    this.label,
    this.spell = false,
    this.shift = 0,
    this.tokens = true,
    this.clock,
    this.secondsPerSecond = 0,
  });

  /// Maps a block's value to the word it is spelled as.
  final int Function(int)? label;

  /// Spells the tokens differently on every other decode.
  final bool spell;

  /// Added to every timestamp.
  final double shift;

  /// Whether to give the tokens at all.
  final bool tokens;

  /// What the text says, when set; else the tokens joined.
  String? text;

  /// A clock to advance by [secondsPerSecond] for every second of audio
  /// decoded, to make the decoder as slow as a device that takes that long.
  final _Clock? clock;
  final double secondsPerSecond;

  final List<int> decodedLengths = [];
  int _calls = 0;

  @override
  OfflineDecoding decode(Float32List samples, int sampleRate) {
    decodedLengths.add(samples.length);
    _calls++;
    clock?.micros += (samples.length / sampleRate * secondsPerSecond * 1e6)
        .round();
    final names = <String>[];
    final times = <double>[];
    var at = 0;
    while (at < samples.length) {
      var end = at;
      while (end < samples.length && samples[end] == samples[at]) {
        end++;
      }
      // A run of at least 0.2 s is a word; the stub of one cut by the start of
      // the window is also heard, as a real model would.
      if (end - at >= 200) {
        final id = samples[at].round();
        final prefix = spell ? (_calls.isOdd ? 'a' : 'b') : 'w';
        names.add(' $prefix${label?.call(id) ?? id}');
        times.add(at / sampleRate + shift);
      }
      at = end;
    }
    return OfflineDecoding(
      text ?? names.join().trim(),
      tokens: tokens ? names : const [],
      timestamps: tokens ? times : const [],
    );
  }

  @override
  void free() {}
}

/// A clock that only moves when told to.
class _Clock {
  int micros = 0;
}
