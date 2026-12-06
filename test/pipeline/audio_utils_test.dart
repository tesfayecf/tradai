import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/pipeline/audio_utils.dart';

void main() {
  group('pcm16ToFloat32', () {
    test('converts little-endian signed samples', () {
      final bytes = Uint8List.fromList([
        0x00, 0x00, // 0
        0x00, 0x40, // 16384
        0x00, 0x80, // -32768
        0xFF, 0x7F, // 32767
        0x01, 0x00, // 1
      ]);
      final out = pcm16ToFloat32(bytes);
      expect(out, hasLength(5));
      expect(out[0], 0.0);
      expect(out[1], 0.5);
      expect(out[2], -1.0);
      expect(out[3], closeTo(32767 / 32768, 1e-7));
      expect(out[4], closeTo(1 / 32768, 1e-9));
    });

    test('ignores a trailing odd byte and handles a view with an offset', () {
      final backing = Uint8List.fromList([9, 9, 0x00, 0x40, 0x7F]);
      expect(pcm16ToFloat32(Uint8List.sublistView(backing, 2)), [0.5]);
    });

    test('empty input gives empty output', () {
      expect(pcm16ToFloat32(Uint8List(0)), isEmpty);
    });
  });

  group('resampleLinear', () {
    test('returns the input when the rates are equal', () {
      final input = Float32List.fromList([0, 1, 2]);
      expect(identical(resampleLinear(input, 16000, 16000), input), isTrue);
    });

    test('halves the length when downsampling by two', () {
      final input = Float32List.fromList([0, 1, 2, 3, 4, 5, 6, 7]);
      expect(resampleLinear(input, 32000, 16000), [0, 2, 4, 6]);
    });

    test('interpolates when upsampling', () {
      final input = Float32List.fromList([0, 2, 4]);
      expect(resampleLinear(input, 8000, 16000), [0, 1, 2, 3, 4, 4]);
    });

    test('22050 to 16000 keeps the duration', () {
      final input = Float32List(22050);
      expect(resampleLinear(input, 22050, 16000), hasLength(16000));
    });

    test('keeps the shape of a sine wave', () {
      final input = Float32List.fromList([
        for (var i = 0; i < 4410; i++) math.sin(2 * math.pi * 440 * i / 22050),
      ]);
      final out = resampleLinear(input, 22050, 16000);
      for (var i = 10; i < out.length - 10; i++) {
        final expected = math.sin(2 * math.pi * 440 * i / 16000);
        expect(out[i], closeTo(expected, 0.08));
      }
    });

    test('empty input and bad rates', () {
      expect(resampleLinear(Float32List(0), 22050, 16000), isEmpty);
      expect(
        () => resampleLinear(Float32List(1), 0, 16000),
        throwsArgumentError,
      );
    });
  });

  test('concatFloat32 joins parts into a new array', () {
    final a = Float32List.fromList([1, 2]);
    final b = Float32List(0);
    final c = Float32List.fromList([3]);
    expect(concatFloat32([a, b, c]), [1, 2, 3]);
    expect(concatFloat32([]), isEmpty);
  });
}
