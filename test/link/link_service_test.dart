// The link over real TCP sockets on the loopback interface; discovery is
// faked (FakeNetwork), everything else is the code the app runs.
import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/conversation/partner.dart';
import 'package:tradai/link/handshake.dart';
import 'package:tradai/link/link_connection.dart';
import 'package:tradai/link/link_service.dart';

import 'fakes.dart';

const _timeouts = LinkTimeouts(
  connect: Duration(seconds: 1),
  handshake: Duration(seconds: 2),
  ping: Duration(milliseconds: 50),
  silence: Duration(milliseconds: 400),
);

const _alice = LinkIdentity(id: 'a-alice', name: 'Pixel 7', language: 'en');
const _bob = LinkIdentity(id: 'b-bob', name: 'Galaxy A14', language: 'es');

/// A connected pair of [LinkConnection]s (Alice called Bob).
Future<(LinkConnection, LinkConnection)> _connectionPair({
  int? throughPort,
  ServerSocket? server,
}) async {
  final listening =
      server ?? await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final answered = Completer<LinkConnection>();
  final sub = listening.listen((socket) async {
    answered.complete(
      await LinkConnection.answer(socket, me: _bob, timeouts: _timeouts),
    );
  });
  final alice = await LinkConnection.dial(
    '127.0.0.1',
    throughPort ?? listening.port,
    me: _alice,
    timeouts: _timeouts,
  );
  final bob = await answered.future;
  await sub.cancel();
  if (server == null) await listening.close();
  return (alice, bob);
}

LinkService _service(
  FakeDiscovery discovery, {
  int preferredPort = 0,
  Duration reconnectFor = const Duration(seconds: 3),
}) => LinkService(
  discovery: discovery,
  timeouts: _timeouts,
  reconnectFor: reconnectFor,
  retryEvery: const Duration(milliseconds: 50),
  preferredPort: preferredPort,
  gatewayProbeEvery: const Duration(milliseconds: 100),
);

void main() {
  group('LinkConnection', () {
    test('confirmed by both, it carries messages both ways', () async {
      final (alice, bob) = await _connectionPair();
      expect(alice.peer, _bob);
      expect(bob.peer, _alice);
      expect(alice.code, bob.code);
      expect(alice.initiator, isTrue);
      expect(bob.initiator, isFalse);
      await Future.wait([alice.confirm(), bob.confirm()]);
      final toBob = bob.messages.first;
      alice.send({'t': 'final', 'text': 'Hello'});
      expect((await toBob)['text'], 'Hello');
      final toAlice = alice.messages.first;
      bob.send({'t': 'heard', 'text': 'Hola'});
      expect((await toAlice)['text'], 'Hola');
      await alice.close();
      expect(await bob.ended, LinkEnd.bye);
      expect(await alice.ended, LinkEnd.local);
    });

    test('stays alive while idle, longer than the silence limit', () async {
      final (alice, bob) = await _connectionPair();
      await Future.wait([alice.confirm(), bob.confirm()]);
      await Future<void>.delayed(const Duration(milliseconds: 900));
      expect(alice.established && bob.established, isTrue);
      await alice.close();
    });

    test('a declined code ends the call on both phones', () async {
      final (alice, bob) = await _connectionPair();
      final confirmed = alice.confirm();
      bob.reject();
      await expectLater(
        confirmed,
        throwsA(
          isA<LinkEndedException>().having(
            (e) => e.end,
            'end',
            LinkEnd.rejected,
          ),
        ),
      );
      expect(await bob.ended, LinkEnd.local);
    });

    test('ends with a timeout when the network goes silent', () async {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final proxy = await TcpProxy.start(server.port);
      addTearDown(proxy.close);
      addTearDown(server.close);
      final (alice, bob) = await _connectionPair(
        throughPort: proxy.port,
        server: server,
      );
      await Future.wait([alice.confirm(), bob.confirm()]);
      proxy.silent = true;
      // The first phone to notice hangs up, and the proxy passes the hang-up
      // on, so the other one may see it before its own timeout.
      final ends = {await alice.ended, await bob.ended};
      expect(ends, contains(LinkEnd.timeout));
      expect(ends.difference({LinkEnd.timeout, LinkEnd.closed}), isEmpty);
    });

    test('messages sent before both confirmed are not delivered', () async {
      final (alice, bob) = await _connectionPair();
      alice.send({'t': 'final', 'text': 'too early'});
      await Future.wait([alice.confirm(), bob.confirm()]);
      final next = bob.messages.first;
      alice.send({'t': 'final', 'text': 'in time'});
      expect((await next)['text'], 'in time');
      await alice.close();
    });

    test('a probe reads who answers without connecting', () async {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      server.listen((socket) async {
        try {
          await LinkConnection.answer(socket, me: _bob, timeouts: _timeouts);
        } on Object {
          // The probe hangs up after the hello.
        }
      });
      final identity = await LinkConnection.probe('127.0.0.1', server.port);
      expect(identity, _bob);
    });
  });

  group('LinkService', () {
    late FakeNetwork network;
    late FakeDiscovery aliceDiscovery;
    late FakeDiscovery bobDiscovery;
    late LinkService alice;
    late LinkService bob;

    setUp(() async {
      network = FakeNetwork();
      aliceDiscovery = FakeDiscovery(network);
      bobDiscovery = FakeDiscovery(network);
      alice = _service(aliceDiscovery);
      bob = _service(bobDiscovery);
      await alice.start(name: 'Pixel 7', language: 'en');
      await bob.start(name: 'Galaxy A14', language: 'es');
    });

    tearDown(() async {
      alice.dispose();
      bob.dispose();
      // Let the sockets close.
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });

    test('phones find each other, but not themselves', () async {
      expect(alice.phase, LinkPhase.searching);
      expect(aliceDiscovery.advert!.port, alice.port);
      await until(() => alice.nearby.isNotEmpty && bob.nearby.isNotEmpty);
      expect(alice.nearby.single.identity.name, 'Galaxy A14');
      expect(alice.nearby.single.identity.language, 'es');
      expect(bob.nearby.single.identity.language, 'en');
    });

    test('pair after both confirmed the same code, then talk', () async {
      await pairPhones(alice, bob);
      expect(alice.partnerName, 'Galaxy A14');
      expect(alice.partnerLanguage, 'es');
      expect(bob.partnerLanguage, 'en');
      // Once connected, nobody else sees the phones.
      expect(aliceDiscovery.advertising || bobDiscovery.advertising, isFalse);
      expect(aliceDiscovery.active, [true]);
      expect(bobDiscovery.active, [true]);

      final atBob = bob.events.firstWhere((e) => e is PartnerFinal);
      alice.sendSpeech(talking: true, level: -20);
      alice.sendFinal(
        0,
        'Where is the station?',
        language: 'en',
        level: -21,
        duration: const Duration(seconds: 2),
      );
      final heard = await atBob as PartnerFinal;
      expect(
        (heard.utterance, heard.text, heard.language),
        (0, 'Where is the station?', 'en'),
      );
      final atAlice = alice.events.first;
      bob.sendHeard(0, translation: '¿Dónde está la estación?', done: true);
      expect(
        (await atAlice as PartnerHeard).translation,
        '¿Dónde está la estación?',
      );
    });

    test('a language change reaches the other phone', () async {
      await pairPhones(alice, bob);
      final change = bob.events.first;
      alice.setLanguage('ca');
      expect((await change as PartnerLanguageChanged).language, 'ca');
      expect(bob.partnerLanguage, 'ca');
    });

    test('a declined code leaves both phones searching', () async {
      await until(() => alice.nearby.isNotEmpty);
      await alice.connect(alice.nearby.single);
      await until(() => bob.pairing != null);
      expect(bob.pairing!.incoming, isTrue);
      expect(alice.pairing!.incoming, isFalse);
      unawaited(alice.confirmCode());
      bob.declineCode();
      await until(() => alice.phase == LinkPhase.searching);
      expect(alice.problem, LinkProblem.declined);
      expect(bob.phase, LinkPhase.searching);
      expect(bob.problem, isNull);
    });

    test('a third phone is told the others are busy', () async {
      await pairPhones(alice, bob);
      final carol = _service(FakeDiscovery(network));
      addTearDown(carol.dispose);
      await carol.start(name: 'Moto G', language: 'fr');
      await carol.connectTo('127.0.0.1', bob.port!);
      expect(carol.problem, LinkProblem.busy);
      expect(carol.phase, LinkPhase.searching);
      expect(bob.phase, LinkPhase.connected);
    });

    test('phones that call each other at once end up in one call', () async {
      await until(() => alice.nearby.isNotEmpty && bob.nearby.isNotEmpty);
      await Future.wait([
        alice.connect(alice.nearby.single),
        bob.connect(bob.nearby.single),
      ]);
      await until(() => alice.pairing != null && bob.pairing != null);
      expect(alice.pairing!.code, bob.pairing!.code);
      expect(alice.pairing!.incoming, isNot(bob.pairing!.incoming));
      await Future.wait([alice.confirmCode(), bob.confirmCode()]);
      await until(
        () =>
            alice.phase == LinkPhase.connected &&
            bob.phase == LinkPhase.connected,
      );
      expect(alice.problem, isNull);
      expect(bob.problem, isNull);
    });

    test('leaving ends the link on the other phone', () async {
      await pairPhones(alice, bob);
      await alice.stop();
      expect(alice.phase, LinkPhase.off);
      await until(() => bob.phase == LinkPhase.ended);
      expect(bob.problem, isNull);
      expect(bob.partnerName, 'Pixel 7');
    });

    test('the phone whose hotspot this phone uses is found by calling the '
        'gateway', () async {
      final port = await freePort();
      final host = _service(FakeDiscovery(FakeNetwork()), preferredPort: port);
      final guest = _service(
        FakeDiscovery(FakeNetwork(), gatewayAddress: '127.0.0.1'),
        preferredPort: port,
      );
      addTearDown(host.dispose);
      addTearDown(guest.dispose);
      await host.start(name: 'Hotspot phone', language: 'sk');
      expect(host.port, port);
      await guest.start(name: 'Guest phone', language: 'en');
      await until(() => guest.nearby.isNotEmpty);
      final phone = guest.nearby.single;
      expect(phone.viaGateway, isTrue);
      expect(phone.identity.name, 'Hotspot phone');
      // The host sees nobody: its gateway is not a Tradai phone.
      expect(host.nearby, isEmpty);
    });

    test('a call given up before the code shows does not pair', () async {
      final carol = _service(FakeDiscovery(network));
      addTearDown(carol.dispose);
      await carol.start(name: 'Moto G', language: 'fr');
      final call = alice.connectTo('127.0.0.1', bob.port!);
      expect(alice.dialing, isTrue);
      alice.cancelCall();
      expect(alice.dialing, isFalse);
      // Another phone at once: only this call counts.
      await alice.connectTo('127.0.0.1', carol.port!);
      await call;
      await until(() => carol.pairing != null, reason: 'carol sees the code');
      expect(alice.pairing!.peer.name, 'Moto G');
      expect(alice.problem, isNull);
      // Bob saw a call that went away.
      await until(
        () => bob.phase == LinkPhase.searching && bob.pairing == null,
      );
    });

    test('a link started again while it stops stays on', () async {
      await pairPhones(alice, bob);
      final stopping = alice.stop();
      expect(alice.phase, LinkPhase.off);
      await alice.start(name: 'Pixel 7', language: 'en');
      await stopping;
      // The end of the stop used to turn the new search off.
      expect(alice.phase, LinkPhase.searching);
      expect(alice.me, isNotNull);
      expect(alice.port, isNotNull);
      expect(aliceDiscovery.advertising, isTrue);
      expect(aliceDiscovery.active.last, isTrue);
    });

    test('a link stopped while it starts holds nothing', () async {
      final discovery = FakeDiscovery(network);
      final carol = _service(discovery);
      addTearDown(carol.dispose);
      final starting = carol.start(name: 'Moto G', language: 'fr');
      await carol.stop();
      await starting;
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(carol.phase, LinkPhase.off);
      expect(carol.port, isNull);
      expect(discovery.advertising, isFalse);
      expect(discovery.browsers, 0);
      expect(discovery.active.lastOrNull ?? false, isFalse);
    });

    test('the conversation learns that the other phone left', () async {
      await pairPhones(alice, bob);
      final gone = bob.events.firstWhere((e) => e is PartnerGone);
      await alice.stop();
      await gone;
    });

    test('stop turns everything off', () async {
      expect(aliceDiscovery.active, [true], reason: 'Wi-Fi kept on to search');
      await alice.stop();
      expect(alice.phase, LinkPhase.off);
      expect(aliceDiscovery.advertising, isFalse);
      expect(aliceDiscovery.browsers, 0);
      expect(aliceDiscovery.active, [true, false]);
      expect(alice.port, isNull);
    });
  });

  group('LinkService across a broken network', () {
    late LinkService alice;
    late LinkService bob;
    late TcpProxy proxy;

    Future<void> connectThroughProxy({Duration? reconnectFor}) async {
      alice = _service(
        FakeDiscovery(FakeNetwork()),
        reconnectFor: reconnectFor ?? const Duration(seconds: 3),
      );
      bob = _service(
        FakeDiscovery(FakeNetwork()),
        reconnectFor: reconnectFor ?? const Duration(seconds: 3),
      );
      await alice.start(name: 'Pixel 7', language: 'en');
      await bob.start(name: 'Galaxy A14', language: 'es');
      proxy = await TcpProxy.start(bob.port!);
      await alice.connectTo('127.0.0.1', proxy.port);
      await until(() => bob.pairing != null);
      await Future.wait([alice.confirmCode(), bob.confirmCode()]);
      await until(
        () =>
            alice.phase == LinkPhase.connected &&
            bob.phase == LinkPhase.connected,
      );
    }

    tearDown(() async {
      alice.dispose();
      bob.dispose();
      await proxy.close();
    });

    test('a dropped connection is resumed without a new code, and what was '
        'said meanwhile arrives', () async {
      await connectThroughProxy();
      proxy.accepting = false;
      proxy.dropAll();
      await until(
        () =>
            alice.phase == LinkPhase.reconnecting &&
            bob.phase == LinkPhase.reconnecting,
      );
      final atAlice = alice.events.firstWhere((e) => e is PartnerFinal);
      bob.sendFinal(
        4,
        'Gracias',
        language: 'es',
        level: -18,
        duration: const Duration(milliseconds: 700),
      );
      bob.sendPartial(5, 'dropped while away');
      proxy.accepting = true;
      await until(
        () =>
            alice.phase == LinkPhase.connected &&
            bob.phase == LinkPhase.connected,
      );
      expect(alice.pairing, isNull);
      expect(((await atAlice) as PartnerFinal).text, 'Gracias');
    });

    test('a silent network is noticed and resumed', () async {
      await connectThroughProxy();
      proxy.silent = true;
      await until(() => alice.phase == LinkPhase.reconnecting);
      proxy.silent = false;
      proxy.dropAll();
      await until(
        () =>
            alice.phase == LinkPhase.connected &&
            bob.phase == LinkPhase.connected,
      );
    });

    test('what was said before the silence was noticed arrives too', () async {
      await connectThroughProxy();
      proxy.silent = true;
      // The phones still count as connected, but nothing gets through.
      expect(alice.phase, LinkPhase.connected);
      final heard = <String>[];
      bob.events.listen((e) {
        if (e is PartnerFinal) heard.add(e.text);
      });
      for (final (utterance, text) in ['Where is', 'the station?'].indexed) {
        alice.sendFinal(
          utterance,
          text,
          language: 'en',
          level: -20,
          duration: const Duration(seconds: 1),
        );
      }
      await until(() => alice.phase == LinkPhase.reconnecting);
      proxy.silent = false;
      proxy.dropAll();
      await until(() => heard.length == 2, reason: 'both arrive');
      expect(heard, ['Where is', 'the station?']);

      // Once they are answered they are not sent again.
      bob
        ..sendHeard(0, translation: 'Dónde está', done: true)
        ..sendHeard(1, translation: 'la estación?', done: true);
      var answers = 0;
      alice.events.listen((e) {
        if (e is PartnerHeard && e.done) answers++;
      });
      await until(() => answers == 2, reason: 'both are answered');
      // The phones may be back before a poll sees them away, so note it.
      var broke = false;
      alice.addListener(() => broke |= alice.phase == LinkPhase.reconnecting);
      proxy.dropAll();
      await until(
        () =>
            broke &&
            alice.phase == LinkPhase.connected &&
            bob.phase == LinkPhase.connected,
        reason: "broken and back",
      );
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(heard, hasLength(2));
    });

    test('what waits for an answer does not pile up', () async {
      await connectThroughProxy();
      proxy.silent = true;
      for (var i = 0; i < 500; i++) {
        alice
          ..sendFinal(
            i,
            'turn $i',
            language: 'en',
            level: -20,
            duration: Duration.zero,
          )
          ..sendHeard(i, translation: 'turno $i', done: true);
      }
      expect(alice.waitingMessages, lessThanOrEqualTo(100));
      await alice.stop();
      expect(alice.waitingMessages, 0);
    });

    test('the link ends when the other phone does not come back', () async {
      await connectThroughProxy(
        reconnectFor: const Duration(milliseconds: 300),
      );
      proxy.accepting = false;
      proxy.dropAll();
      await until(
        () => alice.phase == LinkPhase.ended && bob.phase == LinkPhase.ended,
      );
      expect(alice.problem, LinkProblem.lost);
    });
  });
}
