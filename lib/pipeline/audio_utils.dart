import 'dart:typed_data';

/// Converts little-endian signed 16-bit PCM [bytes] to floats in `[-1, 1)`.
///
/// A trailing odd byte is ignored.
Float32List pcm16ToFloat32(Uint8List bytes) {
  final count = bytes.length ~/ 2;
  final view = ByteData.sublistView(bytes);
  final out = Float32List(count);
  for (var i = 0; i < count; i++) {
    out[i] = view.getInt16(i * 2, Endian.little) / 32768.0;
  }
  return out;
}

/// Resamples mono [input] from [fromRate] to [toRate] with linear
/// interpolation.
///
/// Returns [input] itself when the rates are equal. Linear interpolation does
/// not low-pass filter, which is adequate for speech recognition input.
Float32List resampleLinear(Float32List input, int fromRate, int toRate) {
  if (fromRate <= 0 || toRate <= 0) {
    throw ArgumentError('Sample rates must be positive: $fromRate, $toRate');
  }
  if (fromRate == toRate || input.isEmpty) return input;
  final outLength = (input.length * toRate / fromRate).floor();
  final out = Float32List(outLength);
  final step = fromRate / toRate;
  final last = input.length - 1;
  for (var i = 0; i < outLength; i++) {
    final position = i * step;
    final index = position.floor();
    final fraction = position - index;
    final a = input[index > last ? last : index];
    final b = input[index + 1 > last ? last : index + 1];
    out[i] = a + (b - a) * fraction;
  }
  return out;
}

/// Joins [parts] into one new array.
Float32List concatFloat32(List<Float32List> parts) {
  var total = 0;
  for (final part in parts) {
    total += part.length;
  }
  final out = Float32List(total);
  var offset = 0;
  for (final part in parts) {
    out.setRange(offset, offset + part.length, part);
    offset += part.length;
  }
  return out;
}
