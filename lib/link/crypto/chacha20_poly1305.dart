/// ChaCha20-Poly1305 authenticated encryption (RFC 8439).
///
/// Our own code (decision 0003), tested against the RFC's vectors in
/// `test/link/crypto_test.dart`.
library;

import 'dart:typed_data';

import 'sha256.dart' show constantTimeEquals;

const int _mask = 0xffffffff;

int _rotl(int x, int n) => ((x << n) | (x >>> (32 - n))) & _mask;

/// Length of the key in bytes.
const int chachaKeyLength = 32;

/// Length of the nonce in bytes.
const int chachaNonceLength = 12;

/// Length of the authentication tag in bytes.
const int poly1305TagLength = 16;

void _quarterRound(Uint32List s, int a, int b, int c, int d) {
  s[a] = (s[a] + s[b]) & _mask;
  s[d] = _rotl(s[d] ^ s[a], 16);
  s[c] = (s[c] + s[d]) & _mask;
  s[b] = _rotl(s[b] ^ s[c], 12);
  s[a] = (s[a] + s[b]) & _mask;
  s[d] = _rotl(s[d] ^ s[a], 8);
  s[c] = (s[c] + s[d]) & _mask;
  s[b] = _rotl(s[b] ^ s[c], 7);
}

/// One 64-byte block of the ChaCha20 key stream.
Uint8List chacha20Block(List<int> key, int counter, List<int> nonce) {
  if (key.length != chachaKeyLength || nonce.length != chachaNonceLength) {
    throw ArgumentError('ChaCha20 takes a 32-byte key and a 12-byte nonce');
  }
  final keyView = ByteData.sublistView(Uint8List.fromList(key));
  final nonceView = ByteData.sublistView(Uint8List.fromList(nonce));
  final initial = Uint32List(16)
    ..[0] = 0x61707865
    ..[1] = 0x3320646e
    ..[2] = 0x79622d32
    ..[3] = 0x6b206574;
  for (var i = 0; i < 8; i++) {
    initial[4 + i] = keyView.getUint32(i * 4, Endian.little);
  }
  initial[12] = counter & _mask;
  for (var i = 0; i < 3; i++) {
    initial[13 + i] = nonceView.getUint32(i * 4, Endian.little);
  }
  final s = Uint32List.fromList(initial);
  for (var i = 0; i < 10; i++) {
    _quarterRound(s, 0, 4, 8, 12);
    _quarterRound(s, 1, 5, 9, 13);
    _quarterRound(s, 2, 6, 10, 14);
    _quarterRound(s, 3, 7, 11, 15);
    _quarterRound(s, 0, 5, 10, 15);
    _quarterRound(s, 1, 6, 11, 12);
    _quarterRound(s, 2, 7, 8, 13);
    _quarterRound(s, 3, 4, 9, 14);
  }
  final out = ByteData(64);
  for (var i = 0; i < 16; i++) {
    out.setUint32(i * 4, (s[i] + initial[i]) & _mask, Endian.little);
  }
  return out.buffer.asUint8List();
}

/// [data] XORed with the ChaCha20 key stream that starts at block
/// [counter].
Uint8List chacha20(
  List<int> key,
  int counter,
  List<int> nonce,
  List<int> data,
) {
  final out = Uint8List(data.length);
  for (var offset = 0, block = counter; offset < data.length; block++) {
    final stream = chacha20Block(key, block, nonce);
    final end = offset + 64 < data.length ? offset + 64 : data.length;
    for (var i = offset; i < end; i++) {
      out[i] = data[i] ^ stream[i - offset];
    }
    offset = end;
  }
  return out;
}

final BigInt _p1305 = (BigInt.one << 130) - BigInt.from(5);
final BigInt _mask128 = (BigInt.one << 128) - BigInt.one;
final BigInt _clamp = BigInt.parse(
  '0ffffffc0ffffffc0ffffffc0fffffff',
  radix: 16,
);

BigInt _le(List<int> bytes) {
  var result = BigInt.zero;
  for (var i = bytes.length - 1; i >= 0; i--) {
    result = (result << 8) | BigInt.from(bytes[i]);
  }
  return result;
}

/// The Poly1305 tag of [message] under the one-time [key] (32 bytes).
Uint8List poly1305(List<int> key, List<int> message) {
  if (key.length != 32) throw ArgumentError('Poly1305 takes a 32-byte key');
  final r = _le(key.sublist(0, 16)) & _clamp;
  final s = _le(key.sublist(16, 32));
  var acc = BigInt.zero;
  for (var offset = 0; offset < message.length; offset += 16) {
    final end = offset + 16 < message.length ? offset + 16 : message.length;
    final n = _le([...message.sublist(offset, end), 1]);
    acc = ((acc + n) * r) % _p1305;
  }
  var tag = (acc + s) & _mask128;
  final out = Uint8List(16);
  final byte = BigInt.from(0xff);
  for (var i = 0; i < 16; i++) {
    out[i] = (tag & byte).toInt();
    tag = tag >> 8;
  }
  return out;
}

Uint8List _macData(List<int> aad, List<int> ciphertext) {
  int pad(int n) => (16 - n % 16) % 16;
  final length =
      aad.length +
      pad(aad.length) +
      ciphertext.length +
      pad(ciphertext.length) +
      16;
  final out = Uint8List(length);
  var offset = 0;
  out.setAll(offset, aad);
  offset += aad.length + pad(aad.length);
  out.setAll(offset, ciphertext);
  offset += ciphertext.length + pad(ciphertext.length);
  final view = ByteData.sublistView(out);
  view.setUint64(offset, aad.length, Endian.little);
  view.setUint64(offset + 8, ciphertext.length, Endian.little);
  return out;
}

/// Encrypts [plaintext] and authenticates it with [aad]: the ciphertext
/// followed by the 16-byte tag.
Uint8List chachaPolySeal(
  List<int> key,
  List<int> nonce,
  List<int> plaintext, {
  List<int> aad = const [],
}) {
  final polyKey = chacha20Block(key, 0, nonce).sublist(0, 32);
  final ciphertext = chacha20(key, 1, nonce, plaintext);
  final tag = poly1305(polyKey, _macData(aad, ciphertext));
  return Uint8List(ciphertext.length + poly1305TagLength)
    ..setAll(0, ciphertext)
    ..setAll(ciphertext.length, tag);
}

/// Checks and decrypts [sealed] (ciphertext and tag); null when it was not
/// sealed with this key, nonce and [aad], or was changed.
Uint8List? chachaPolyOpen(
  List<int> key,
  List<int> nonce,
  List<int> sealed, {
  List<int> aad = const [],
}) {
  if (sealed.length < poly1305TagLength) return null;
  final split = sealed.length - poly1305TagLength;
  final ciphertext = sealed.sublist(0, split);
  final polyKey = chacha20Block(key, 0, nonce).sublist(0, 32);
  final expected = poly1305(polyKey, _macData(aad, ciphertext));
  if (!constantTimeEquals(expected, sealed.sublist(split))) return null;
  return chacha20(key, 1, nonce, ciphertext);
}
