/// X25519 key agreement (RFC 7748).
///
/// Our own code (decision 0003), tested against the RFC's vectors in
/// `test/link/crypto_test.dart`. It uses [BigInt] and is not constant-time:
/// the keys are ephemeral, made for one connection between two phones in
/// the same room, and never leave the app, so timing attacks are out of
/// scope.
library;

import 'dart:math';
import 'dart:typed_data';

final BigInt _p = (BigInt.one << 255) - BigInt.from(19);
final BigInt _a24 = BigInt.from(121665);

/// Length of keys and shared secrets in bytes.
const int x25519KeyLength = 32;

/// The u-coordinate of the base point, 9.
final Uint8List x25519BasePoint = Uint8List(32)..[0] = 9;

BigInt _decode(List<int> bytes) {
  var result = BigInt.zero;
  for (var i = bytes.length - 1; i >= 0; i--) {
    result = (result << 8) | BigInt.from(bytes[i]);
  }
  return result;
}

Uint8List _encode(BigInt value) {
  final out = Uint8List(32);
  var v = value;
  final byte = BigInt.from(0xff);
  for (var i = 0; i < 32; i++) {
    out[i] = (v & byte).toInt();
    v = v >> 8;
  }
  return out;
}

/// The X25519 function: [scalar] times the point with u-coordinate [u].
Uint8List x25519(List<int> scalar, List<int> u) {
  if (scalar.length != 32 || u.length != 32) {
    throw ArgumentError('X25519 takes 32-byte inputs');
  }
  final k = Uint8List.fromList(scalar);
  k[0] &= 248;
  k[31] &= 127;
  k[31] |= 64;
  final uBytes = Uint8List.fromList(u);
  uBytes[31] &= 127;
  final kInt = _decode(k);
  final x1 = _decode(uBytes) % _p;
  var x2 = BigInt.one;
  var z2 = BigInt.zero;
  var x3 = x1;
  var z3 = BigInt.one;
  var swap = 0;
  for (var t = 254; t >= 0; t--) {
    final bit = ((kInt >> t) & BigInt.one).toInt();
    swap ^= bit;
    if (swap == 1) {
      (x2, x3) = (x3, x2);
      (z2, z3) = (z3, z2);
    }
    swap = bit;
    final a = (x2 + z2) % _p;
    final aa = (a * a) % _p;
    final b = (x2 - z2) % _p;
    final bb = (b * b) % _p;
    final e = (aa - bb) % _p;
    final c = (x3 + z3) % _p;
    final d = (x3 - z3) % _p;
    final da = (d * a) % _p;
    final cb = (c * b) % _p;
    final sum = (da + cb) % _p;
    final diff = (da - cb) % _p;
    x3 = (sum * sum) % _p;
    z3 = (x1 * diff * diff) % _p;
    x2 = (aa * bb) % _p;
    z2 = (e * (aa + _a24 * e)) % _p;
  }
  if (swap == 1) {
    (x2, x3) = (x3, x2);
    (z2, z3) = (z3, z2);
  }
  return _encode((x2 * z2.modPow(_p - BigInt.two, _p)) % _p);
}

/// An X25519 key pair.
class X25519KeyPair {
  /// A key pair from a private key of 32 bytes.
  X25519KeyPair.fromPrivate(List<int> privateKey)
    : privateKey = Uint8List.fromList(privateKey),
      publicKey = x25519(privateKey, x25519BasePoint);

  /// A new key pair from a cryptographically secure random source.
  factory X25519KeyPair.generate([Random? random]) =>
      X25519KeyPair.fromPrivate(randomBytes(32, random));

  /// The private scalar, 32 bytes.
  final Uint8List privateKey;

  /// The public u-coordinate, 32 bytes.
  final Uint8List publicKey;

  /// The secret shared with the owner of [otherPublic].
  ///
  /// Throws a [StateError] when the result is all zeros, which happens only
  /// for a public key of small order (RFC 7748, section 6.1).
  Uint8List sharedSecret(List<int> otherPublic) {
    final secret = x25519(privateKey, otherPublic);
    if (secret.every((b) => b == 0)) {
      throw StateError('Invalid public key');
    }
    return secret;
  }
}

/// [length] bytes from [random], by default [Random.secure].
Uint8List randomBytes(int length, [Random? random]) {
  final source = random ?? Random.secure();
  return Uint8List.fromList([
    for (var i = 0; i < length; i++) source.nextInt(256),
  ]);
}
