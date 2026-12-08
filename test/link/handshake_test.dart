import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/conversation/partner.dart';
import 'package:tradai/link/crypto/x25519.dart';
import 'package:tradai/link/frames.dart';
import 'package:tradai/link/handshake.dart';
import 'package:tradai/link/session_messages.dart';

const _alice = LinkIdentity(id: 'alice-id', name: 'Pixel 7', language: 'en');
const _bob = LinkIdentity(id: 'bob-id', name: 'Galaxy A14', language: 'es');
const _mallory = LinkIdentity(id: 'mallory', name: 'Pixel 7', language: 'en');

/// Runs a whole handshake in memory: [initiator] calls [responder].
(SessionKeys, SessionKeys) _handshake(
  InitiatorHandshake initiator,
  ResponderHandshake responder,
) {
  final hello = initiator.onResponderHello(responder.hello());
  final key = responder.onInitiatorHello(hello);
  final (reveal, initiatorKeys) = initiator.onKey(key);
  return (initiatorKeys, responder.onReveal(reveal));
}

Uint8List _json(Map<String, Object?> json) =>
    Uint8List.fromList(utf8.encode(jsonEncode(json)));

void main() {
  group('frames', () {
    test('come back whole however the bytes are split', () {
      final frames = [
        utf8.encode('one'),
        Uint8List(0),
        Uint8List(5000)..fillRange(0, 5000, 7),
      ];
      final bytes = [for (final f in frames) ...encodeFrame(f)];
      for (final chunk in [1, 3, 7, 1000, bytes.length]) {
        final decoder = FrameDecoder();
        final out = <Uint8List>[];
        for (var i = 0; i < bytes.length; i += chunk) {
          out.addAll(
            decoder.add(bytes.sublist(i, min(i + chunk, bytes.length))),
          );
        }
        expect(out, frames, reason: 'chunks of $chunk');
      }
    });

    test('larger than the limit are refused', () {
      expect(
        () => encodeFrame(Uint8List(maxFramePayload + 1)),
        throwsArgumentError,
      );
      final header = ByteData(4)..setUint32(0, maxFramePayload + 1);
      expect(
        () => FrameDecoder().add(header.buffer.asUint8List()),
        throwsFormatException,
      );
    });
  });

  group('handshake', () {
    test('both phones get the same code and matching keys', () {
      final random = Random(1);
      final (i, r) = _handshake(
        InitiatorHandshake(_alice, random: random),
        ResponderHandshake(_bob, random: random),
      );
      expect(i.code, matches(RegExp(r'^\d{6}$')));
      expect(i.code, r.code);
      expect(i.sendKey, r.receiveKey);
      expect(i.receiveKey, r.sendKey);
      expect(i.sendKey, isNot(i.receiveKey));
      expect(i.ticket.sessionId, r.ticket.sessionId);
      expect(i.ticket.secret, r.ticket.secret);
      expect(i.ticket.peerId, _bob.id);
      expect(r.ticket.peerId, _alice.id);
      expect(i.resumed || r.resumed, isFalse);
    });

    test('each connection has its own code and keys', () {
      final random = Random(2);
      final (first, _) = _handshake(
        InitiatorHandshake(_alice, random: random),
        ResponderHandshake(_bob, random: random),
      );
      final (second, _) = _handshake(
        InitiatorHandshake(_alice, random: random),
        ResponderHandshake(_bob, random: random),
      );
      expect(first.sendKey, isNot(second.sendKey));
    });

    test('a man in the middle ends up with two different codes', () {
      // Mallory answers Alice as if she were Bob, and calls Bob as if she
      // were Alice, relaying the identities.
      final random = Random(3);
      final (alice, _) = _handshake(
        InitiatorHandshake(_alice, random: random),
        ResponderHandshake(_bob, random: random),
      );
      final (_, bob) = _handshake(
        InitiatorHandshake(_alice, random: random),
        ResponderHandshake(_bob, random: random),
      );
      expect(alice.code, isNot(bob.code));
    });

    test('a reveal that does not match the commitment is refused', () {
      final random = Random(4);
      final initiator = InitiatorHandshake(_alice, random: random);
      final responder = ResponderHandshake(_bob, random: random);
      final key = responder.onInitiatorHello(
        initiator.onResponderHello(responder.hello()),
      );
      initiator.onKey(key);
      // A key chosen after seeing the responder's: what an attacker would
      // need to steer the code.
      final forged = _json({
        't': 'reveal',
        'pub': base64Encode(X25519KeyPair.generate(random).publicKey),
        'nonce': base64Encode(Uint8List(16)),
      });
      expect(
        () => responder.onReveal(forged),
        throwsA(isA<LinkProtocolException>()),
      );
    });

    test('a ticket resumes the session without a code', () {
      final random = Random(5);
      final (aliceFirst, bobFirst) = _handshake(
        InitiatorHandshake(_alice, random: random),
        ResponderHandshake(_bob, random: random),
      );
      final (alice, bob) = _handshake(
        InitiatorHandshake(_alice, resume: aliceFirst.ticket, random: random),
        ResponderHandshake(
          _bob,
          findResume: (peerId, sessionId) =>
              peerId == _alice.id ? bobFirst.ticket : null,
          random: random,
        ),
      );
      expect(alice.resumed, isTrue);
      expect(bob.resumed, isTrue);
      expect(alice.sendKey, bob.receiveKey);
      expect(alice.ticket.sessionId, isNot(aliceFirst.ticket.sessionId));
    });

    test('a ticket with the wrong secret gives keys that do not match', () {
      final random = Random(6);
      final (aliceFirst, bobFirst) = _handshake(
        InitiatorHandshake(_alice, random: random),
        ResponderHandshake(_bob, random: random),
      );
      final stolen = ResumeTicket(
        peerId: aliceFirst.ticket.peerId,
        sessionId: aliceFirst.ticket.sessionId,
        secret: Uint8List(32),
      );
      final (mallory, bob) = _handshake(
        InitiatorHandshake(_alice, resume: stolen, random: random),
        ResponderHandshake(
          _bob,
          findResume: (_, _) => bobFirst.ticket,
          random: random,
        ),
      );
      expect(bob.resumed, isTrue);
      expect(mallory.sendKey, isNot(bob.receiveKey));
      // The first frame Mallory seals does not open on Bob's side.
      expect(
        () => SecureChannel(bob).open(SecureChannel(mallory).seal([1, 2])),
        throwsA(isA<LinkProtocolException>()),
      );
    });

    test('an unknown session is paired again', () {
      final random = Random(7);
      final (aliceFirst, _) = _handshake(
        InitiatorHandshake(_alice, random: random),
        ResponderHandshake(_bob, random: random),
      );
      final (alice, bob) = _handshake(
        InitiatorHandshake(_alice, resume: aliceFirst.ticket, random: random),
        ResponderHandshake(_bob, random: random),
      );
      expect(alice.resumed || bob.resumed, isFalse);
      expect(alice.code, bob.code);
    });

    test('a ticket for another phone is not offered', () {
      final random = Random(8);
      final (aliceFirst, _) = _handshake(
        InitiatorHandshake(_alice, random: random),
        ResponderHandshake(_bob, random: random),
      );
      var asked = false;
      _handshake(
        InitiatorHandshake(_alice, resume: aliceFirst.ticket, random: random),
        ResponderHandshake(
          _mallory,
          findResume: (_, _) {
            asked = true;
            return null;
          },
          random: random,
        ),
      );
      expect(asked, isFalse);
    });

    test('another protocol version, a busy phone and junk are refused', () {
      final initiator = InitiatorHandshake(_alice);
      expect(
        () => initiator.onResponderHello(
          _json({..._helloOf(_bob), 'v': linkProtocolVersion + 1}),
        ),
        throwsA(
          isA<LinkVersionException>().having(
            (e) => e.version,
            'version',
            linkProtocolVersion + 1,
          ),
        ),
      );
      expect(
        () =>
            initiator.onResponderHello(_json({..._helloOf(_bob), 'app': 'x'})),
        throwsA(isA<LinkProtocolException>()),
      );
      expect(
        () => initiator.onResponderHello(utf8.encode('not json')),
        throwsA(isA<LinkProtocolException>()),
      );
      final next = InitiatorHandshake(_alice);
      next.onResponderHello(ResponderHandshake(_bob).hello());
      expect(
        () => next.onKey(ResponderHandshake.busy()),
        throwsA(isA<LinkBusyException>()),
      );
      expect(
        () => readResponderHello(_json({..._helloOf(_bob), 'lang': 'EN'})),
        throwsA(isA<LinkProtocolException>()),
      );
    });
  });

  group('secure channel', () {
    final random = Random(9);
    final (aliceKeys, bobKeys) = _handshake(
      InitiatorHandshake(_alice, random: random),
      ResponderHandshake(_bob, random: random),
    );

    test('opens frames in order and refuses replays and changes', () {
      final alice = SecureChannel(aliceKeys);
      final bob = SecureChannel(bobKeys);
      final first = alice.seal(utf8.encode('one'));
      final second = alice.seal(utf8.encode('two'));
      expect(utf8.decode(bob.open(first)), 'one');
      expect(
        () => bob.open(first),
        throwsA(isA<LinkProtocolException>()),
        reason: 'replayed',
      );
      final changed = Uint8List.fromList(second)..[0] ^= 1;
      expect(() => bob.open(changed), throwsA(isA<LinkProtocolException>()));
      expect(utf8.decode(bob.open(second)), 'two');
      expect(utf8.decode(alice.open(bob.seal(utf8.encode('back')))), 'back');
    });

    test('does not let a frame be reordered', () {
      final alice = SecureChannel(aliceKeys);
      final bob = SecureChannel(bobKeys);
      alice.seal(utf8.encode('skipped'));
      expect(
        () => bob.open(alice.seal(utf8.encode('next'))),
        throwsA(isA<LinkProtocolException>()),
      );
    });
  });

  group('session messages', () {
    test('round trip', () {
      PartnerEvent? roundTrip(Map<String, Object?> m) => decodeSessionMessage(
        jsonDecode(jsonEncode(m)) as Map<String, Object?>,
      );

      final final_ =
          roundTrip(
                finalMessage(
                  3,
                  'Hola',
                  language: 'es',
                  level: -23.456,
                  duration: const Duration(milliseconds: 1250),
                ),
              )!
              as PartnerFinal;
      expect(
        (final_.utterance, final_.text, final_.language, final_.level),
        (3, 'Hola', 'es', -23.5),
      );
      expect(final_.duration, const Duration(milliseconds: 1250));
      final partial =
          roundTrip(partialMessage(4, 'Ho', level: -30))! as PartnerPartial;
      expect((partial.utterance, partial.text, partial.level), (4, 'Ho', -30));
      final speech = roundTrip(speechMessage(talking: true))! as PartnerSpeech;
      expect((speech.talking, speech.level), (true, null));
      final aloud = roundTrip(aloudMessage(playing: true))! as PartnerAloud;
      expect(aloud.playing, isTrue);
      expect(
        () => decodeSessionMessage({'t': 'aloud', 'on': 'yes'}),
        throwsA(isA<LinkProtocolException>()),
      );
      final heard =
          roundTrip(heardMessage(3, translation: 'Hello', done: true))!
              as PartnerHeard;
      expect(
        (heard.translation, heard.done, heard.failed, heard.dropped),
        ('Hello', true, false, false),
      );
      final dropped =
          roundTrip(heardMessage(5, dropped: true))! as PartnerHeard;
      expect(dropped.dropped, isTrue);
      final profile =
          roundTrip(profileMessage('ca'))! as PartnerLanguageChanged;
      expect(profile.language, 'ca');
      expect(roundTrip({'t': 'from-a-newer-version'}), isNull);
    });

    test('malformed messages are refused', () {
      for (final bad in <Map<String, Object?>>[
        {'t': 'final', 'u': -1, 'text': 'x', 'lang': 'es'},
        {'t': 'final', 'u': 1, 'text': 'x', 'lang': 'Spanish'},
        {'t': 'partial', 'u': 1, 'text': 7},
        {'t': 'partial', 'u': 1, 'text': 'x' * (maxMessageText + 1)},
        {'t': 'speech'},
        {'t': 'speech', 'on': true, 'level': 'loud'},
      ]) {
        expect(
          () => decodeSessionMessage(bad),
          throwsA(isA<LinkProtocolException>()),
          reason: '$bad',
        );
      }
      final long = finalMessage(
        1,
        'x' * (maxMessageText + 10),
        language: 'en',
        level: double.nan,
      );
      expect((long['text']! as String).length, maxMessageText);
      expect(long['level'], -120);
    });
  });
}

Map<String, Object?> _helloOf(LinkIdentity identity) => {
  't': 'hello',
  'v': linkProtocolVersion,
  'app': 'tradai',
  ...identity.toJson(),
};
