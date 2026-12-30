// The published test vectors of the link's cryptography: FIPS 180-4
// examples for SHA-256, RFC 4231 for HMAC-SHA256, RFC 5869 for HKDF,
// RFC 7748 for X25519 and RFC 8439 for ChaCha20-Poly1305. Each value was
// also checked against Python's `cryptography` package.
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/link/crypto/chacha20_poly1305.dart';
import 'package:tradai/link/crypto/sha256.dart';
import 'package:tradai/link/crypto/x25519.dart';

Uint8List _hex(String hex) => Uint8List.fromList([
  for (var i = 0; i < hex.length; i += 2)
    int.parse(hex.substring(i, i + 2), radix: 16),
]);

String _toHex(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

void main() {
  group('SHA-256', () {
    test('matches the FIPS 180-4 examples', () {
      expect(
        _toHex(sha256(utf8.encode('abc'))),
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      );
      expect(
        _toHex(sha256(const [])),
        'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
      );
      expect(
        _toHex(
          sha256(
            utf8.encode(
              'abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq',
            ),
          ),
        ),
        '248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1',
      );
      expect(
        _toHex(sha256(Uint8List(1000000)..fillRange(0, 1000000, 0x61))),
        'cdc76e5c9914fb9281a1c7e284d73e67f1809a48a497200e046d39ccc7112cd0',
      );
    });

    test('pads messages at the block boundaries', () {
      List<int> xs(int n) => List.filled(n, 0x78);
      expect(
        _toHex(sha256(xs(55))),
        'd5e285683cd4efc02d021a5c62014694958901005d6f71e89e0989fac77e4072',
      );
      expect(
        _toHex(sha256(xs(56))),
        '04c26261370ee7541549d16dee320c723e3fd14671e66a099afe0a377c16888e',
      );
      expect(
        _toHex(sha256(xs(64))),
        '7ce100971f64e7001e8fe5a51973ecdfe1ced42befe7ee8d5fd6219506b5393c',
      );
    });

    test('gives the same digest however the data is cut', () {
      final random = Random(1);
      final data = Uint8List.fromList([
        for (var i = 0; i < 3000; i++) random.nextInt(256),
      ]);
      final whole = _toHex(sha256(data));
      for (final piece in [1, 7, 55, 63, 64, 65, 128, 1000, 2999]) {
        final hash = Sha256();
        for (var i = 0; i < data.length; i += piece) {
          hash.add(Uint8List.sublistView(data, i, min(i + piece, 3000)));
        }
        expect(_toHex(hash.close()), whole, reason: '$piece bytes at a time');
      }
      // Pieces of every length, so that a block starts and ends anywhere.
      final hash = Sha256();
      for (var i = 0; i < data.length;) {
        final next = min(i + random.nextInt(150), data.length);
        hash.add(data.sublist(i, next));
        i = next;
      }
      expect(_toHex(hash.close()), whole);
    });
  });

  group('HMAC-SHA256', () {
    test('matches RFC 4231 test cases 1, 2 and 6', () {
      expect(
        _toHex(hmacSha256(List.filled(20, 0x0b), utf8.encode('Hi There'))),
        'b0344c61d8db38535ca8afceaf0bf12b881dc200c9833da726e9376c2e32cff7',
      );
      expect(
        _toHex(
          hmacSha256(
            utf8.encode('Jefe'),
            utf8.encode('what do ya want for nothing?'),
          ),
        ),
        '5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843',
      );
      expect(
        _toHex(
          hmacSha256(
            List.filled(131, 0xaa),
            utf8.encode(
              'Test Using Larger Than Block-Size Key - Hash Key First',
            ),
          ),
        ),
        '60e431591ee0b67f0d8a26aacbf5b77f8e0bc6213728c5140546040f0ee37f54',
      );
    });
  });

  group('HKDF', () {
    test('matches RFC 5869 test cases 1 and 3', () {
      expect(
        _toHex(
          hkdf(
            List.filled(22, 0x0b),
            salt: _hex('000102030405060708090a0b0c'),
            info: _hex('f0f1f2f3f4f5f6f7f8f9'),
            length: 42,
          ),
        ),
        '3cb25f25faacd57a90434f64d0362f2a2d2d0a90cf1a5a4c5db02d56ecc4c5bf'
        '34007208d5b887185865',
      );
      expect(
        _toHex(
          hkdf(
            List.filled(22, 0x0b),
            salt: const [],
            info: const [],
            length: 42,
          ),
        ),
        '8da4e775a563c18f715f802a063c5a31b8a11f5c5ee1879ec3454e5f3c738d2d'
        '9d201395faa4b61a96c8',
      );
    });
  });

  group('X25519', () {
    test('matches the RFC 7748 function vectors', () {
      expect(
        _toHex(
          x25519(
            _hex(
              'a546e36bf0527c9d3b16154b82465edd62144c0ac1fc5a18506a2244ba449ac4',
            ),
            _hex(
              'e6db6867583030db3594c1a424b15f7c726624ec26b3353b10a903a6d0ab1c4c',
            ),
          ),
        ),
        'c3da55379de9c6908e94ea4df28d084f32eccf03491c71f754b4075577a28552',
      );
      expect(
        _toHex(
          x25519(
            _hex(
              '4b66e9d4d1b4673c5ad22691957d6af5c11b6421e0ea01d42ca4169e7918ba0d',
            ),
            _hex(
              'e5210f12786811d3f4b7959d0538ae2c31dbe7106fc03c3efc4cd549c715a493',
            ),
          ),
        ),
        '95cbde9476e8907d7aade45cb4b873f88b595a68799fa152e6f8f7647aac7957',
      );
    });

    test('matches the RFC 7748 iterated vector after one step', () {
      expect(
        _toHex(x25519(x25519BasePoint, x25519BasePoint)),
        '422c8e7a6227d7bca1350b3e2bb7279f7897b87bb6854b783c60e80311ae3079',
      );
    });

    test('agrees on the RFC 7748 Diffie-Hellman example', () {
      final alice = X25519KeyPair.fromPrivate(
        _hex(
          '77076d0a7318a57d3c16c17251b26645df4c2f87ebc0992ab177fba51db92c2a',
        ),
      );
      final bob = X25519KeyPair.fromPrivate(
        _hex(
          '5dab087e624a8a4b79e17f8b83800ee66f3bb1292618b6fd1c2f8b27ff88e0eb',
        ),
      );
      expect(
        _toHex(alice.publicKey),
        '8520f0098930a754748b7ddcb43ef75a0dbf3a0d26381af4eba4a98eaa9b4e6a',
      );
      expect(
        _toHex(bob.publicKey),
        'de9edb7d7b7dc1b4d35b61c2ece435373f8343c85b78674dadfc7e146f882b4f',
      );
      const shared =
          '4a5d9d5ba4ce2de1728e3bf480350f25e07e21c947d19e3376f09b3c1e161742';
      expect(_toHex(alice.sharedSecret(bob.publicKey)), shared);
      expect(_toHex(bob.sharedSecret(alice.publicKey)), shared);
    });

    test('generated pairs agree and a small-order key is refused', () {
      final random = Random(7);
      final a = X25519KeyPair.generate(random);
      final b = X25519KeyPair.generate(random);
      expect(a.sharedSecret(b.publicKey), b.sharedSecret(a.publicKey));
      expect(() => a.sharedSecret(Uint8List(32)), throwsStateError);
    });
  });

  group('ChaCha20-Poly1305', () {
    test('the block function matches RFC 8439 section 2.3.2', () {
      expect(
        _toHex(
          chacha20Block(
            List.generate(32, (i) => i),
            1,
            _hex('000000090000004a00000000'),
          ),
        ),
        '10f1e7e4d13b5915500fdd1fa32071c4c7d1f4c733c068030422aa9ac3d46c4e'
        'd2826446079faa0914c2d705d98b02a2b5129cd1de164eb9cbd083e8a2503c4e',
      );
    });

    test('Poly1305 matches RFC 8439 section 2.5.2', () {
      expect(
        _toHex(
          poly1305(
            _hex(
              '85d6be7857556d337f4452fe42d506a80103808afb0db2fd4abff6af4149f51b',
            ),
            utf8.encode('Cryptographic Forum Research Group'),
          ),
        ),
        'a8061dc1305136c6c22b8baf0c0127a9',
      );
    });

    const plaintext =
        "Ladies and Gentlemen of the class of '99: If I could offer you only "
        'one tip for the future, sunscreen would be it.';
    final key = List.generate(32, (i) => 0x80 + i);
    final nonce = _hex('070000004041424344454647');
    final aad = _hex('50515253c0c1c2c3c4c5c6c7');

    test('sealing matches RFC 8439 section 2.8.2', () {
      final sealed = chachaPolySeal(
        key,
        nonce,
        utf8.encode(plaintext),
        aad: aad,
      );
      expect(
        _toHex(sealed.sublist(0, sealed.length - 16)),
        'd31a8d34648e60db7b86afbc53ef7ec2a4aded51296e08fea9e2b5a736ee62d6'
        '3dbea45e8ca9671282fafb69da92728b1a71de0a9e060b2905d6a5b67ecd3b36'
        '92ddbd7f2d778b8c9803aee328091b58fab324e4fad675945585808b4831d7bc'
        '3ff4def08e4b7a9de576d26586cec64b6116',
      );
      expect(
        _toHex(sealed.sublist(sealed.length - 16)),
        '1ae10b594f09e26a7e902ecbd0600691',
      );
    });

    test('opening gives the plaintext back and refuses changes', () {
      final sealed = chachaPolySeal(
        key,
        nonce,
        utf8.encode(plaintext),
        aad: aad,
      );
      expect(
        utf8.decode(chachaPolyOpen(key, nonce, sealed, aad: aad)!),
        plaintext,
      );
      final flipped = Uint8List.fromList(sealed)..[3] ^= 1;
      expect(chachaPolyOpen(key, nonce, flipped, aad: aad), isNull);
      expect(chachaPolyOpen(key, nonce, sealed), isNull);
      final otherNonce = Uint8List.fromList(nonce)..[11] ^= 1;
      expect(chachaPolyOpen(key, otherNonce, sealed, aad: aad), isNull);
      expect(chachaPolyOpen(key, nonce, sealed.sublist(0, 10)), isNull);
      final empty = chachaPolySeal(key, nonce, const []);
      expect(chachaPolyOpen(key, nonce, empty), isEmpty);
    });
  });
}
