/// SHA-256 (FIPS 180-4), HMAC-SHA256 (RFC 2104) and HKDF (RFC 5869).
///
/// Our own code (decision 0003); tested against the published test
/// vectors in `test/link/crypto_test.dart`.
library;

import 'dart:math' as math;
import 'dart:typed_data';

const List<int> _k = [
  0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, //
  0x923f82a4, 0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3,
  0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786,
  0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
  0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147,
  0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13,
  0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b,
  0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
  0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a,
  0x5b9cca4f, 0x682e6ff3, 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208,
  0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
];

const int _mask = 0xffffffff;

int _rotr(int x, int n) => ((x >>> n) | (x << (32 - n))) & _mask;

/// The SHA-256 digest of [data], 32 bytes.
Uint8List sha256(List<int> data) => (Sha256()..add(data)).close();

/// SHA-256 of data that arrives in pieces, such as a file too large to hold
/// in memory.
class Sha256 {
  final Uint32List _h = Uint32List.fromList(const [
    0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, //
    0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19,
  ]);
  final Uint32List _w = Uint32List(64);

  /// The start of a block that is not complete yet.
  final Uint8List _pending = Uint8List(64);
  int _pendingLength = 0;
  int _length = 0;

  /// Adds [data] to what is hashed.
  void add(List<int> data) {
    final bytes = data is Uint8List ? data : Uint8List.fromList(data);
    _length += bytes.length;
    var from = 0;
    if (_pendingLength > 0) {
      from = math.min(64 - _pendingLength, bytes.length);
      _pending.setRange(_pendingLength, _pendingLength + from, bytes);
      _pendingLength += from;
      if (_pendingLength < 64) return;
      _block(ByteData.sublistView(_pending), 0);
    }
    final view = ByteData.sublistView(bytes);
    for (; from + 64 <= bytes.length; from += 64) {
      _block(view, from);
    }
    _pendingLength = bytes.length - from;
    _pending.setRange(0, _pendingLength, bytes, from);
  }

  /// The digest of everything added, 32 bytes. Nothing may be added after.
  Uint8List close() {
    // Padding: a 1 bit, zeros, and the length in bits as 64-bit big endian.
    final bitLength = _length * 8;
    final padding = Uint8List((_pendingLength < 56 ? 64 : 128) - _pendingLength)
      ..[0] = 0x80;
    ByteData.sublistView(padding)
      ..setUint32(padding.length - 8, bitLength ~/ 0x100000000)
      ..setUint32(padding.length - 4, bitLength & _mask);
    add(padding);
    final out = ByteData(32);
    for (var i = 0; i < 8; i++) {
      out.setUint32(i * 4, _h[i]);
    }
    return out.buffer.asUint8List();
  }

  /// Hashes the 64 bytes of [view] at [block].
  void _block(ByteData view, int block) {
    final h = _h;
    final w = _w;
    for (var i = 0; i < 16; i++) {
      w[i] = view.getUint32(block + i * 4);
    }
    for (var i = 16; i < 64; i++) {
      final s0 = _rotr(w[i - 15], 7) ^ _rotr(w[i - 15], 18) ^ (w[i - 15] >>> 3);
      final s1 = _rotr(w[i - 2], 17) ^ _rotr(w[i - 2], 19) ^ (w[i - 2] >>> 10);
      w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & _mask;
    }
    var a = h[0], b = h[1], c = h[2], d = h[3];
    var e = h[4], f = h[5], g = h[6], hh = h[7];
    for (var i = 0; i < 64; i++) {
      final s1 = _rotr(e, 6) ^ _rotr(e, 11) ^ _rotr(e, 25);
      final ch = (e & f) ^ (~e & _mask & g);
      final t1 = (hh + s1 + ch + _k[i] + w[i]) & _mask;
      final s0 = _rotr(a, 2) ^ _rotr(a, 13) ^ _rotr(a, 22);
      final maj = (a & b) ^ (a & c) ^ (b & c);
      final t2 = (s0 + maj) & _mask;
      hh = g;
      g = f;
      f = e;
      e = (d + t1) & _mask;
      d = c;
      c = b;
      b = a;
      a = (t1 + t2) & _mask;
    }
    h[0] = (h[0] + a) & _mask;
    h[1] = (h[1] + b) & _mask;
    h[2] = (h[2] + c) & _mask;
    h[3] = (h[3] + d) & _mask;
    h[4] = (h[4] + e) & _mask;
    h[5] = (h[5] + f) & _mask;
    h[6] = (h[6] + g) & _mask;
    h[7] = (h[7] + hh) & _mask;
  }
}

/// HMAC-SHA256 of [message] under [key], 32 bytes.
Uint8List hmacSha256(List<int> key, List<int> message) {
  const blockSize = 64;
  final k = Uint8List(blockSize)
    ..setAll(0, key.length > blockSize ? sha256(key) : key);
  final inner = Uint8List(blockSize + message.length);
  final outer = Uint8List(blockSize + 32);
  for (var i = 0; i < blockSize; i++) {
    inner[i] = k[i] ^ 0x36;
    outer[i] = k[i] ^ 0x5c;
  }
  inner.setAll(blockSize, message);
  outer.setAll(blockSize, sha256(inner));
  return sha256(outer);
}

/// HKDF-SHA256: [length] bytes of keying material from [secret], [salt]
/// and [info] (RFC 5869).
Uint8List hkdf(
  List<int> secret, {
  required List<int> salt,
  required List<int> info,
  required int length,
}) {
  if (length > 255 * 32) {
    throw ArgumentError.value(length, 'length', 'at most 8160 bytes');
  }
  final prk = hmacSha256(salt.isEmpty ? Uint8List(32) : salt, secret);
  final out = BytesBuilder(copy: false);
  var previous = Uint8List(0);
  for (var i = 1; out.length < length; i++) {
    previous = hmacSha256(prk, [...previous, ...info, i]);
    out.add(previous);
  }
  return Uint8List.sublistView(out.takeBytes(), 0, length);
}

/// Whether [a] and [b] hold the same bytes, in time that does not depend on
/// where they differ.
bool constantTimeEquals(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  var diff = 0;
  for (var i = 0; i < a.length; i++) {
    diff |= a[i] ^ b[i];
  }
  return diff == 0;
}
