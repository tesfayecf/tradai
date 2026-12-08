/// Length-prefixed frames on a byte stream.
library;

import 'dart:typed_data';

/// The largest payload a frame may carry; the link sends text, not audio.
const int maxFramePayload = 64 * 1024;

/// [payload] with its length in front, as 4 bytes big-endian.
Uint8List encodeFrame(List<int> payload) {
  if (payload.length > maxFramePayload) {
    throw ArgumentError.value(payload.length, 'payload', 'frame too large');
  }
  final frame = Uint8List(4 + payload.length);
  ByteData.sublistView(frame).setUint32(0, payload.length);
  frame.setAll(4, payload);
  return frame;
}

/// Splits a byte stream back into the payloads of its frames.
class FrameDecoder {
  Uint8List _buffer = Uint8List(1024);
  int _start = 0;
  int _end = 0;

  /// Adds [chunk] and returns the payloads it completed, in order.
  ///
  /// Throws a [FormatException] when a frame announces more than
  /// [maxFramePayload] bytes; the stream cannot be read after that.
  List<Uint8List> add(List<int> chunk) {
    _append(chunk);
    final frames = <Uint8List>[];
    while (_end - _start >= 4) {
      final length = ByteData.sublistView(
        _buffer,
        _start,
        _start + 4,
      ).getUint32(0);
      if (length > maxFramePayload) {
        throw const FormatException('Frame too large');
      }
      if (_end - _start - 4 < length) break;
      frames.add(
        Uint8List.fromList(
          Uint8List.sublistView(_buffer, _start + 4, _start + 4 + length),
        ),
      );
      _start += 4 + length;
    }
    if (_start == _end) _start = _end = 0;
    return frames;
  }

  void _append(List<int> chunk) {
    if (_end + chunk.length > _buffer.length) {
      final pending = _end - _start;
      final needed = pending + chunk.length;
      if (needed > _buffer.length) {
        var size = _buffer.length;
        while (size < needed) {
          size *= 2;
        }
        _buffer = Uint8List(size)..setRange(0, pending, _buffer, _start);
      } else {
        _buffer.setRange(0, pending, _buffer, _start);
      }
      _start = 0;
      _end = pending;
    }
    _buffer.setRange(_end, _end + chunk.length, chunk);
    _end += chunk.length;
  }
}
