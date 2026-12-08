// Two phones, each with its own conversation controller, joined by the real
// LinkService over TCP on the loopback interface: what one person says is
// recognized on their phone, crosses the encrypted link as text, and is
// translated and spoken on the other phone. The speech engines and the
// microphones are fakes, and discovery is (FakeNetwork); the link, the
// protocol and the controllers are the code the app runs.
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/catalog/pack_store.dart';
import 'package:tradai/conversation/conversation_controller.dart';
import 'package:tradai/core/storage/settings_store.dart';
import 'package:tradai/link/link_connection.dart';
import 'package:tradai/link/link_service.dart';
import 'package:tradai/pipeline/listen_worker.dart';

import '../conversation/fakes.dart';
import 'fakes.dart';

const _timeouts = LinkTimeouts(
  connect: Duration(seconds: 1),
  handshake: Duration(seconds: 2),
  ping: Duration(milliseconds: 50),
  silence: Duration(milliseconds: 400),
);

/// A frame of 100 ms at [db] dBFS.
Float32List _frame(double db) =>
    Float32List(1600)..fillRange(0, 1600, math.pow(10, db / 20).toDouble());

/// One of the two phones: its person's language, its fake engines, its
/// link and its controller.
class _Phone {
  _Phone._(
    this.dir,
    this.settings,
    this.packs,
    this.audio,
    this.listen,
    this.speak,
    this.link,
    this.controller,
  );

  static Future<_Phone> create(
    String language,
    String name,
    FakeNetwork network,
    DateTime Function() clock,
  ) async {
    final dir = Directory.systemTemp.createTempSync('tradai_two_phones');
    final settings = await settingsStoreIn(dir.path);
    await settings.update(
      settings.value.copyWith(
        topLanguage: language == 'en' ? 'es' : 'en',
        bottomLanguage: language,
      ),
    );
    final packs = await installedPackStore('${dir.path}/packs');
    final audio = FakeAudio();
    final listen = FakeListen();
    final speak = FakeSpeak();
    final link = LinkService(
      discovery: FakeDiscovery(network),
      timeouts: _timeouts,
      retryEvery: const Duration(milliseconds: 50),
      preferredPort: 0,
      gatewayProbeEvery: const Duration(milliseconds: 100),
    );
    final controller = ConversationController(
      clock: clock,
      settings: settings,
      packs: packs,
      audio: audio,
      listenFactory: (_) async => listen,
      speakFactory: () async => speak,
    );
    await link.start(name: name, language: language);
    return _Phone._(
      dir,
      settings,
      packs,
      audio,
      listen,
      speak,
      link,
      controller,
    );
  }

  final Directory dir;
  final SettingsStore settings;
  final PackStore packs;
  final FakeAudio audio;
  final FakeListen listen;
  final FakeSpeak speak;
  final LinkService link;
  final ConversationController controller;

  /// The microphone hears [frames] frames at [db].
  void hears(int frames, double db) {
    for (var i = 0; i < frames; i++) {
      audio.frames.add(_frame(db));
    }
  }

  /// Translates and speaks the turn the other phone sent, sentence by
  /// sentence, as the speak engine would.
  Future<void> speakTurn(String translation) async {
    final turn = controller.turns.lastWhere((t) => t.speaker == Side.top);
    speak
      ..sentence(turn.id, 0, turn.source, translation)
      ..audio(turn.id, 0);
    await until(() => audio.plays.isNotEmpty, reason: 'plays');
    audio.plays.last.complete(true);
    speak.done(turn.id);
    await settle();
  }

  Future<void> dispose() async {
    controller.dispose();
    link.dispose();
    await settle();
    settings.dispose();
    packs.dispose();
    dir.deleteSync(recursive: true);
  }
}

void main() {
  late FakeNetwork network;
  late DateTime now;
  late _Phone alice;
  late _Phone bob;

  setUp(() async {
    network = FakeNetwork();
    now = DateTime(2026);
    // Alice speaks English, Bob Spanish; both phones read the same clock,
    // as two phones side by side do.
    alice = await _Phone.create('en', 'Pixel 7', network, () => now);
    bob = await _Phone.create('es', 'Galaxy A14', network, () => now);
    await pairPhones(alice.link, bob.link);
    await alice.controller.startLinked(alice.link);
    await bob.controller.startLinked(bob.link);
    await settle();
  });

  tearDown(() async {
    await alice.dispose();
    await bob.dispose();
  });

  /// The clock moves on by [frames] frames of 100 ms.
  void elapse(int frames) =>
      now = now.add(Duration(milliseconds: 100 * frames));

  test('each phone listens to its own person in their language', () {
    expect(alice.controller.phase, ConversationPhase.listening);
    expect(bob.controller.phase, ConversationPhase.listening);
    expect(alice.controller.language(Side.top), 'es');
    expect(bob.controller.language(Side.top), 'en');
    expect(alice.listen.log, contains('setLanguage:en'));
    expect(bob.listen.log, contains('setLanguage:es'));
  });

  test('what one person says is spoken in the other language on the other '
      'phone, and comes back as heard', () async {
    alice.listen.controller.add(const ListenSpeechStarted());
    await settle();
    alice.hears(15, -20);
    elapse(15);
    alice.listen.controller.add(const ListenPartial('Where is'));
    await until(
      () => bob.controller.partnerPartial == 'Where is',
      reason: 'Bob sees Alice talking',
    );
    alice.listen.controller.add(
      const ListenFinal('Where is the train station?', 'en'),
    );

    await until(() => bob.speak.requests.isNotEmpty, reason: 'translated');
    final request = bob.speak.requests.single;
    expect(request.text, 'Where is the train station?');
    expect((request.from, request.to), ('en', 'es'));
    await bob.speakTurn('¿Dónde está la estación de tren?');

    final mine = alice.controller.turns.single;
    await until(
      () => mine.status == TurnStatus.done,
      reason: 'Alice learns it was heard',
    );
    expect(mine.speaker, Side.bottom);
    expect(mine.source, 'Where is the train station?');
    expect(mine.translation, '¿Dónde está la estación de tren?');
    expect(alice.speak.requests, isEmpty, reason: 'nothing to say aloud');

    final theirs = bob.controller.turns.single;
    expect(theirs.speaker, Side.top);
    expect(theirs.status, TurnStatus.done);
  });

  test('the answer goes the other way', () async {
    bob.listen.controller.add(const ListenSpeechStarted());
    await settle();
    bob.hears(12, -22);
    elapse(12);
    bob.listen.controller.add(
      const ListenFinal('Está a dos calles, a la derecha.', 'es'),
    );
    await until(() => alice.speak.requests.isNotEmpty, reason: 'translated');
    expect(
      (alice.speak.requests.single.from, alice.speak.requests.single.to),
      ('es', 'en'),
    );
    await alice.speakTurn('It is two streets away, on the right.');
    await until(
      () => bob.controller.turns.single.status == TurnStatus.done,
      reason: 'Bob learns it was heard',
    );
    expect(
      bob.controller.turns.single.translation,
      'It is two streets away, on the right.',
    );
  });

  test('one voice heard by both phones is sent only by the phone of the '
      'person who spoke', () async {
    // Alice talks into her phone; Bob's phone, a metre away, hears her
    // too, quietly, and its recognizer makes Spanish of it.
    alice.listen.controller.add(const ListenSpeechStarted());
    bob.listen.controller.add(const ListenSpeechStarted());
    await settle();
    for (var i = 0; i < 15; i++) {
      alice.hears(1, -18);
      bob.hears(1, -40);
      elapse(1);
    }
    alice.listen.controller.add(const ListenPartial('Where is'));
    await until(
      () => bob.controller.partnerPartial == 'Where is',
      reason: 'Bob sees Alice talking',
    );
    // Bob's phone finishes first, with what it overheard...
    bob.listen.controller.add(const ListenFinal('Güer is de estei', 'es'));
    await settle();
    // ...then Alice's, with what she said.
    alice.listen.controller.add(
      const ListenFinal('Where is the train station?', 'en'),
    );

    await until(() => bob.speak.requests.isNotEmpty, reason: 'translated');
    expect(bob.speak.requests.single.text, 'Where is the train station?');
    await bob.speakTurn('¿Dónde está la estación de tren?');
    await until(
      () => alice.controller.turns.single.status == TurnStatus.done,
      reason: 'Alice learns it was heard',
    );
    // Bob's overheard copy is neither shown on Bob's phone nor sent.
    expect(bob.controller.turns.map((t) => t.source), [
      'Where is the train station?',
    ]);
    expect(alice.controller.turns.map((t) => t.source), [
      'Where is the train station?',
    ]);
    expect(alice.speak.requests, isEmpty);
  });
}
