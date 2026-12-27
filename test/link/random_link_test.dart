// Random sequences of events against the link of two phones (and a third one
// that calls them): whatever the people and the network do, the link must not
// stay stuck, must not lose what was said while it holds, and must close
// what it opened.
//
// As in test/conversation/random_events_test.dart, a failure prints its seed
// and the shortest sequence found that still fails. More seeds, or one:
//
//   TRADAI_RANDOM_RUNS=2000 flutter test test/link/random_link_test.dart
//   TRADAI_RANDOM_SEED=17 flutter test test/link/random_link_test.dart
import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/conversation/partner.dart';
import 'package:tradai/link/link_service.dart';

import '../support/virtual_time.dart';
import 'simulated_network.dart';

enum Event {
  start(4),
  stop(1),
  connect(6),
  cancelCall(1),
  confirm(8),
  decline(1),
  language(1),
  say(10),
  answer(6),
  networkDown(2),
  networkUp(4),
  networkBreaks(2),
  wait(8);

  const Event(this.weight);

  final int weight;

  static final List<Event> _bag = [
    for (final e in values)
      for (var i = 0; i < e.weight; i++) e,
  ];

  static Event random(Random random) => _bag[random.nextInt(_bag.length)];
}

typedef Step = (Event, int);

List<Step> _sequence(int seed) {
  final random = Random(seed);
  return [
    // Most sequences start linked: that is where most can go wrong.
    if (seed % 4 != 0) ...[
      (Event.start, 0),
      (Event.start, 1),
      (Event.connect, seed.isEven ? 0 : 1),
      (Event.wait, 100),
      (Event.confirm, 0),
      (Event.confirm, 1),
      (Event.wait, 100),
    ],
    for (var i = 5 + random.nextInt(40); i > 0; i--)
      (Event.random(random), random.nextInt(1 << 16)),
  ];
}

class _Phone {
  _Phone(this.network, this.name, String address)
    : zone = network.zoneOf(address),
      discovery = SimulatedDiscovery(network, address) {
    zone.run(() {
      link = LinkService(discovery: discovery);
      link.addListener(_onLink);
      link.events.listen(_onEvent);
    });
  }

  final SimulatedNetwork network;
  final String name;
  final Zone zone;
  final SimulatedDiscovery discovery;
  late final LinkService link;
  int _utterance = 0;

  /// What was said over the link that holds now and what came over it, by
  /// utterance; both start over with a new link.
  final Map<int, String> said = {};
  final Map<int, String> heard = {};
  final Set<int> answered = {};
  final Set<int> answers = {};
  int gone = 0;

  void _onLink() {
    if (link.phase == LinkPhase.connected ||
        link.phase == LinkPhase.reconnecting) {
      return;
    }
    said.clear();
    heard.clear();
    answered.clear();
    answers.clear();
  }

  void _onEvent(PartnerEvent event) {
    switch (event) {
      case PartnerFinal(:final utterance, :final text):
        // As the conversation does: known ones are answered again.
        heard[utterance] = text;
        if (answered.contains(utterance)) {
          link.sendHeard(utterance, translation: text, done: true);
        }
      case PartnerHeard(:final utterance, :final done):
        if (done) answers.add(utterance);
      case PartnerGone():
        gone++;
      default:
        break;
    }
  }

  void say() {
    if (link.phase != LinkPhase.connected &&
        link.phase != LinkPhase.reconnecting) {
      return;
    }
    final utterance = _utterance++;
    said[utterance] = '$name$utterance';
    link.sendFinal(
      utterance,
      '$name$utterance',
      language: 'en',
      level: -20,
      duration: Duration.zero,
    );
  }

  void answer() {
    for (final utterance in heard.keys) {
      if (!answered.add(utterance)) continue;
      link.sendHeard(utterance, translation: heard[utterance]!, done: true);
      return;
    }
  }
}

class _Broken implements Exception {
  _Broken(this.message);

  final String message;

  @override
  String toString() => message;
}

class World {
  World() {
    network = SimulatedNetwork(time);
    phones = [
      for (final (i, name) in const ['anna', 'ben', 'carla'].indexed)
        _Phone(network, name, '192.168.1.${i + 1}'),
    ];
  }

  final VirtualTime time = VirtualTime();
  late final SimulatedNetwork network;
  // ignore: library_private_types_in_public_api, a test's own type
  late final List<_Phone> phones;

  void apply(Step step) {
    final (event, value) = step;
    // The third phone joins in now and then.
    final phone = phones[value % 11 == 0 ? 2 : value % 2];
    final link = phone.link;
    phone.zone.run(() {
      switch (event) {
        case Event.start:
          unawaited(link.start(name: phone.name, language: 'en'));
        case Event.stop:
          unawaited(link.stop());
        case Event.connect:
          final nearby = link.nearby;
          if (nearby.isEmpty) return;
          unawaited(link.connect(nearby[value ~/ 2 % nearby.length]));
        case Event.cancelCall:
          link.cancelCall();
        case Event.confirm:
          unawaited(link.confirmCode());
        case Event.decline:
          link.declineCode();
        case Event.language:
          link.setLanguage(const ['en', 'es', 'ca'][value ~/ 2 % 3]);
        case Event.say:
          phone.say();
        case Event.answer:
          phone.answer();
        case Event.networkDown:
          network.up = false;
        case Event.networkUp:
          network.up = true;
        case Event.networkBreaks:
          network.breakAll();
        case Event.wait:
          break; // [_run] moves the clock.
      }
    });
  }

  String describe() => [
    for (final phone in phones)
      '${phone.name} ${phone.link.phase.name} with '
          '${phone.link.partner?.name ?? phone.link.pairing?.peer.name}, '
          'dialing ${phone.link.dialing}, problem ${phone.link.problem}, '
          'said ${phone.said}, heard ${phone.heard}',
  ].join('\n  ');

  void check(bool holds, String rule) {
    if (!holds) throw _Broken('$rule\n  ${describe()}');
  }

  void checkAlways() {
    if (time.errors.isEmpty) return;
    final (error, stack) = time.errors.first;
    final trace = '$stack'.split('\n').take(12).join('\n');
    throw _Broken('an error nobody handled: $error\n$trace');
  }

  /// The network works and everybody waits long enough.
  Future<void> comeToRest() async {
    network.up = true;
    // Longer than a phone tries to get a connection back.
    await time.advance(const Duration(seconds: 90));
    for (var i = 0; i < 20; i++) {
      for (final phone in phones) {
        phone.zone.run(phone.answer);
      }
      await time.settle();
    }
    await time.advance(const Duration(seconds: 1));
  }

  void checkAtRest() {
    checkAlways();
    for (final phone in phones) {
      final link = phone.link;
      final other = phones
          .where((p) => p.link.me != null && p.link.me!.id == link.partner?.id)
          .firstOrNull;
      check(!link.dialing, 'a call ends');
      switch (link.phase) {
        case LinkPhase.reconnecting:
          check(false, 'reconnecting ends');
        case LinkPhase.connected:
          check(
            other != null &&
                other.link.phase == LinkPhase.connected &&
                other.link.partner?.id == link.me!.id,
            'both phones of a link know it',
          );
          check(!phone.discovery.advertising, 'a linked phone is not shown');
          for (final MapEntry(:key, :value) in phone.said.entries) {
            check(other!.heard[key] == value, '"$value" arrives');
            check(phone.answers.contains(key), 'the answer to "$value" does');
          }
        case LinkPhase.pairing:
          final code = link.pairing?.code;
          check(
            phones.any((p) => p != phone && p.link.pairing?.code == code),
            'both phones show the code',
          );
        case LinkPhase.searching:
          check(
            phone.discovery.advertising &&
                phone.discovery.browsing &&
                phone.discovery.wifiHeld &&
                link.port != null,
            'a phone that searches is found and finds',
          );
        case LinkPhase.off || LinkPhase.ended:
          check(
            !phone.discovery.advertising &&
                !phone.discovery.browsing &&
                !phone.discovery.wifiHeld &&
                link.port == null,
            'a link that is off holds nothing',
          );
      }
    }
  }

  /// From wherever they are, the two phones can link again.
  Future<void> checkLinksAgain() async {
    for (final phone in phones) {
      phone.zone.run(() => unawaited(phone.link.stop()));
    }
    for (final phone in phones.take(2)) {
      phone.zone.run(
        () => unawaited(phone.link.start(name: phone.name, language: 'en')),
      );
    }
    await time.advance(const Duration(seconds: 6));
    checkAtRest();
    final [anna, ben, _] = phones;
    check(anna.link.nearby.isNotEmpty, 'the phones find each other again');
    anna.zone.run(() => unawaited(anna.link.connect(anna.link.nearby.single)));
    await time.advance(const Duration(seconds: 1));
    check(ben.link.pairing != null, 'the code shows again');
    for (final phone in [anna, ben]) {
      phone.zone.run(() => unawaited(phone.link.confirmCode()));
    }
    await time.advance(const Duration(seconds: 1));
    check(anna.link.phase == LinkPhase.connected, 'the phones link again');
    anna.zone.run(anna.say);
    ben.zone.run(ben.say);
    await comeToRest();
    checkAtRest();
  }

  Future<void> checkDisposed() async {
    for (final phone in phones) {
      phone.zone.run(phone.link.dispose);
    }
    await time.advance(const Duration(seconds: 90));
    checkAlways();
    check(network.openServers == 0, 'no port stays open');
    check(network.openSockets == 0, 'no connection stays open');
    for (final phone in phones) {
      check(
        !phone.discovery.advertising &&
            !phone.discovery.browsing &&
            !phone.discovery.wifiHeld,
        'nothing is held at the end',
      );
    }
    check(time.pendingTimers == 0, 'no timer is left');
  }
}

Future<String?> _run(List<Step> steps) async {
  final world = World();
  try {
    for (final step in steps) {
      world.apply(step);
      await world.time.advance(
        step.$1 == Event.wait
            ? Duration(milliseconds: step.$2 % 12000)
            : Duration.zero,
      );
      world.checkAlways();
    }
    await world.comeToRest();
    world.checkAtRest();
    await world.checkLinksAgain();
    await world.checkDisposed();
    return null;
  } on _Broken catch (e) {
    return e.message;
  }
}

String _rule(String message) =>
    message.split('\n').first.replaceAll(RegExp(r'"[^"]*"|\d+'), '…');

Future<List<Step>> _shrink(List<Step> steps, String broken) async {
  Future<bool> fails(List<Step> candidate) async {
    final message = await _run(candidate);
    return message != null && _rule(message) == _rule(broken);
  }

  var current = steps;
  for (var size = current.length ~/ 2; size >= 1; size ~/= 2) {
    for (var at = 0; at + size <= current.length;) {
      final candidate = [...current]..removeRange(at, at + size);
      if (await fails(candidate)) {
        current = candidate;
      } else {
        at += size;
      }
    }
  }
  return current;
}

void main() {
  debugPrint = (_, {wrapWidth}) {};
  final environment = Platform.environment;
  final single = int.tryParse(environment['TRADAI_RANDOM_SEED'] ?? '');
  final runs = int.tryParse(environment['TRADAI_RANDOM_RUNS'] ?? '') ?? 60;

  test('random events never leave the link stuck', () async {
    final failures = <String, (int, String)>{};
    final seeds = single == null ? Iterable<int>.generate(runs) : [single];
    for (final seed in seeds) {
      final message = await _run(_sequence(seed));
      if (message == null) continue;
      failures.putIfAbsent(_rule(message), () => (seed, message));
      if (failures.length >= 8) break;
    }
    final report = StringBuffer();
    for (final (seed, message) in failures.values) {
      final steps = await _shrink(_sequence(seed), message);
      report
        ..writeln('seed $seed: ${await _run(steps) ?? message}')
        ..writeln(
          '  after: ${steps.map((s) => '${s.$1.name} ${s.$2}').join(', ')}',
        )
        ..writeln();
    }
    expect(failures, isEmpty, reason: '$report');
  }, timeout: Timeout(Duration(minutes: runs > 100 ? 60 : 2)));
}
