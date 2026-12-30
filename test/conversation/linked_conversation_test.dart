// The conversation controller linked to the partner's phone: one person per
// phone, each phone recognizing its own person and speaking the partner's
// words in its own person's language.
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/catalog/catalog.dart';
import 'package:tradai/catalog/pack_store.dart';
import 'package:tradai/conversation/conversation_controller.dart';
import 'package:tradai/conversation/cross_talk.dart';
import 'package:tradai/conversation/partner.dart';
import 'package:tradai/core/storage/settings_store.dart';
import 'package:tradai/pipeline/listen_worker.dart';
import 'package:tradai/pipeline/speak_worker.dart';

import 'fakes.dart';

/// A frame of 100 ms at [db] dBFS.
Float32List _frame(double db) =>
    Float32List(1600)..fillRange(0, 1600, math.pow(10, db / 20).toDouble());

void main() {
  late Directory dir;
  late SettingsStore settings;
  late PackStore packs;
  late FakeAudio audio;
  late FakeListen listen;
  late FakeSpeak speak;
  late FakePartner partner;
  late ConversationController controller;
  late DateTime now;

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('tradai_linked_test');
    // This phone's person speaks English (the bottom language); the
    // partner's phone says Spanish.
    settings = await settingsStoreIn(dir.path);
    packs = await installedPackStore('${dir.path}/packs');
    audio = FakeAudio();
    listen = FakeListen();
    speak = FakeSpeak();
    partner = FakePartner();
    now = DateTime(2026);
    controller = ConversationController(
      clock: () => now,
      settings: settings,
      packs: packs,
      audio: audio,
      listenFactory: (_) async => listen,
      speakFactory: () async => speak,
    );
  });

  tearDown(() async {
    controller.dispose();
    await settle();
    settings.dispose();
    packs.dispose();
    dir.deleteSync(recursive: true);
  });

  Future<void> link() async {
    await controller.startLinked(partner);
    await settle();
  }

  /// This phone's person says [text] at [db] for [seconds].
  Future<void> say(String text, {double db = -20, int seconds = 2}) async {
    listen.controller.add(const ListenSpeechStarted());
    await settle();
    for (var i = 0; i < seconds * 10; i++) {
      audio.frames.add(_frame(db));
      now = now.add(const Duration(milliseconds: 100));
    }
    await settle();
    listen.controller.add(ListenFinal(text, 'en'));
    await settle();
  }

  group('linking', () {
    test(
      'listens to this phone\'s person, the partner is the top side',
      () async {
        await link();
        expect(controller.linked, isTrue);
        expect(controller.phase, ConversationPhase.listening);
        expect(controller.activeSide, Side.bottom);
        expect(controller.language(Side.top), 'es');
        expect(controller.language(Side.bottom), 'en');
        expect(listen.log, contains('setLanguage:en'));
        // Only the direction this phone speaks: Spanish into English.
        expect(speak.preloads, ['es>en']);
        expect(
          controller.requiredPacks().map((p) => p.id),
          unorderedEquals([vadPackId, 'asr-en-2', 'voice-en-3', 'mt-es-en-2']),
        );
      },
    );

    test('the top side cannot listen', () async {
      await link();
      await controller.toggle(Side.top);
      expect(controller.activeSide, Side.bottom);
    });

    test(
      'a partner language this version does not know is a problem',
      () async {
        partner.partnerLanguage = 'xx';
        await link();
        expect(controller.problem?.kind, ProblemKind.partnerLanguage);
        expect(controller.problem?.message, contains('(xx)'));
        expect(audio.startCalls, 0);
      },
    );

    test(
      'ending the link clears the conversation and shares the phone again',
      () async {
        audio.setRoute(const AudioRoute(headphones: true));
        await link();
        await say('Hello there');
        expect(controller.turns, hasLength(1));
        await controller.endLinked();
        await settle();
        expect(controller.linked, isFalse);
        expect(controller.turns, isEmpty);
        expect(controller.phase, ConversationPhase.idle);
        expect(controller.language(Side.top), 'es');
        expect(audio.fullDuplex.last, isFalse);
        expect(controller.fullDuplex, isFalse);
      },
    );
  });

  group('what this phone\'s person says', () {
    test('is sent to the partner, who sends back the translation', () async {
      await link();
      await say('Where is the station');
      expect(partner.sent, [
        'speech true',
        'final 0 Where is the station (en)',
      ]);
      final turn = controller.turns.single;
      expect(turn.speaker, Side.bottom);
      expect((turn.from, turn.to), ('en', 'es'));
      expect(turn.status, TurnStatus.translating);
      // Translated on the partner's phone, not here.
      expect(speak.requests, isEmpty);

      partner.emit(const PartnerHeard(0, translation: '¿Dónde está'));
      await settle();
      expect(turn.translation, '¿Dónde está');
      expect(turn.status, TurnStatus.translating);
      partner.emit(
        const PartnerHeard(
          0,
          translation: '¿Dónde está la estación?',
          done: true,
        ),
      );
      await settle();
      expect(turn.translation, '¿Dónde está la estación?');
      expect(turn.status, TurnStatus.done);
    });

    test('the partner\'s phone hears every second that this person still '
        'talks', () async {
      await link();
      await say('Can you tell me the way', seconds: 3);
      // At the start, then after each second.
      expect(partner.talkingReports, 4);
      expect(partner.sent, [
        'speech true',
        'final 0 Can you tell me the way (en)',
      ]);
    });

    test('live captions go to the partner with the utterance number', () async {
      await link();
      listen.controller.add(const ListenSpeechStarted());
      listen.controller.add(const ListenPartial('Where'));
      await settle();
      expect(partner.sent, ['speech true', 'partial 0 Where']);
    });

    test('noise is not sent, a failed translation is shown', () async {
      await link();
      await say('a');
      expect(partner.sent, ['speech true', 'speech false']);
      expect(controller.turns, isEmpty);
      expect(controller.notHeard, Side.bottom);

      await say('Thank you');
      partner.emit(const PartnerHeard(0, failed: true));
      await settle();
      expect(controller.turns.single.status, TurnStatus.failed);
    });

    test('does not wait for a partner who left', () async {
      await link();
      await say('Good morning');
      partner.emit(const PartnerSpeech(talking: true, level: -20));
      await settle();
      partner.emit(const PartnerGone());
      await settle();
      expect(controller.turns.single.status, TurnStatus.failed);
      expect(controller.partnerTalking, isFalse);
      expect(controller.busy, isEmpty);
    });

    test('a language change is told to the partner', () async {
      await link();
      await settings.update(settings.value.copyWith(bottomLanguage: 'ca'));
      await settle();
      expect(partner.sent, contains('language ca'));
      expect(listen.log, contains('setLanguage:ca'));
    });

    test('an utterance cut by a language change ends on the partner\'s phone '
        'too', () async {
      await link();
      listen.controller.add(const ListenSpeechStarted());
      await settle();
      await settings.update(settings.value.copyWith(bottomLanguage: 'ca'));
      await settle();
      expect(listen.log, contains('reset'));
      expect(partner.sent, ['speech true', 'speech false', 'language ca']);
    });

    test('a broken speech engine here does not fail what the partner\'s '
        'phone translates', () async {
      await link();
      await say('Good morning');
      speak.controller.add(
        const SpeakError(requestId: -1, message: 'isolate crashed'),
      );
      await settle();
      expect(controller.turns.single.status, TurnStatus.translating);
      expect(partner.sent.where((m) => m.startsWith('heard')), isEmpty);
    });
  });

  group('what the partner says', () {
    test('while this phone gets ready is kept, not lost', () async {
      final linking = controller.startLinked(partner);
      partner.emit(const PartnerFinal(0, 'Hola', language: 'es', level: -20));
      await linking;
      await settle();
      expect(controller.turns.single.source, 'Hola');
      expect(speak.requests.single.text, 'Hola');
    });

    test(
      'is translated and spoken here, and the partner learns how it went',
      () async {
        await link();
        partner.emit(const PartnerFinal(7, 'Hola', language: 'es', level: -20));
        await settle();
        final turn = controller.turns.single;
        expect(turn.speaker, Side.top);
        expect((turn.from, turn.to), ('es', 'en'));
        final request = speak.requests.single;
        expect((request.from, request.to, request.text), ('es', 'en', 'Hola'));

        speak.sentence(turn.id, 0, 'Hola', 'Hello');
        speak.audio(turn.id, 0);
        await settle();
        // Without headphones the partner's phone is also told this phone
        // plays aloud.
        expect(partner.sent, ['heard 7 Hello', 'aloud true']);
        expect(audio.plays, hasLength(1));
        speak.done(turn.id);
        audio.plays.single.complete(true);
        await settle();
        expect(partner.sent, [
          'heard 7 Hello',
          'aloud true',
          'heard 7 Hello done',
          'aloud false',
        ]);
        expect(turn.status, TurnStatus.done);
        // No hand-over: each person has a phone.
        expect(controller.activeSide, Side.bottom);
      },
    );

    test('is shown live while the partner talks', () async {
      await link();
      partner.emit(const PartnerSpeech(talking: true, level: -20));
      partner.emit(const PartnerPartial(3, 'Ho', level: -20));
      await settle();
      expect(controller.partnerTalking, isTrue);
      expect(controller.partnerPartial, 'Ho');
      partner.emit(const PartnerSpeech(talking: false));
      await settle();
      expect(controller.partnerTalking, isFalse);
      expect(controller.partnerPartial, '');
    });

    test('a failed translation is reported to the partner', () async {
      await link();
      partner.emit(const PartnerFinal(2, 'Hola', language: 'es', level: -20));
      await settle();
      speak.error(controller.turns.single.id, 'no voice');
      await settle();
      expect(partner.sent.last, 'heard 2  failed');
    });

    test('that comes again is answered again, not translated twice', () async {
      await link();
      const hola = PartnerFinal(5, 'Hola', language: 'es', level: -20);
      partner.emit(hola);
      await settle();
      final id = controller.turns.single.id;
      speak
        ..sentence(id, 0, 'Hola', 'Hello')
        ..done(id);
      await settle();
      expect(partner.sent.last, 'heard 5 Hello done');
      partner.sent.clear();

      // The answer was lost with the connection.
      partner.emit(hola);
      await settle();
      expect(partner.sent, ['heard 5 Hello done']);
      expect(controller.turns, hasLength(1));
      expect(speak.requests, hasLength(1));
    });

    test('and was refused is refused again', () async {
      await link();
      const hallo = PartnerFinal(2, 'Hallo', language: 'xx', level: -20);
      partner
        ..emit(hallo)
        ..emit(hallo);
      await settle();
      expect(partner.sent, ['heard 2  failed', 'heard 2  failed']);
      expect(controller.turns, isEmpty);
    });

    test('a language this version does not know is refused', () async {
      await link();
      partner.emit(const PartnerFinal(2, 'Hallo', language: 'xx', level: -20));
      await settle();
      expect(controller.turns, isEmpty);
      expect(partner.sent.last, 'heard 2  failed');
    });
  });

  group('two phones in one room', () {
    test('the partner\'s voice overheard by this phone is not sent', () async {
      await link();
      // The partner talks; their phone hears them at -20 dBFS.
      partner.emit(const PartnerSpeech(talking: true, level: -20));
      partner.emit(const PartnerPartial(0, 'Hola qué tal', level: -20));
      await settle();
      // This phone hears the same voice from a metre away, much quieter;
      // its voice detector reports it after a few frames.
      for (var i = 0; i < 3; i++) {
        audio.frames.add(_frame(-38));
        now = now.add(const Duration(milliseconds: 100));
      }
      await settle();
      listen.controller.add(const ListenSpeechStarted());
      listen.controller.add(const ListenPartial('Allah k'));
      await settle();
      expect(controller.partial, '', reason: 'not shown as this person');
      expect(partner.sent, ['speech true'], reason: 'nor sent');
      for (var i = 0; i < 15; i++) {
        audio.frames.add(_frame(-38));
        now = now.add(const Duration(milliseconds: 100));
      }
      await settle();
      expect(controller.partial, '');
      listen.controller.add(const ListenFinal('Allah k tal', 'en'));
      await settle();
      expect(controller.turns, isEmpty);
      expect(partner.sent, ['speech true', 'speech false']);
      expect(controller.notHeard, isNull);
    });

    test(
      'this person\'s voice overheard by the partner\'s phone is dropped',
      () async {
        await link();
        // This person talks, loud on this phone...
        listen.controller.add(const ListenSpeechStarted());
        await settle();
        for (var i = 0; i < 15; i++) {
          audio.frames.add(_frame(-18));
          now = now.add(const Duration(milliseconds: 100));
        }
        await settle();
        // ...and the partner's phone sends what it overheard, quietly.
        partner.emit(
          const PartnerFinal(
            4,
            'Gué ar llu',
            language: 'es',
            level: -40,
            duration: Duration(milliseconds: 1500),
          ),
        );
        await settle();
        expect(controller.turns, isEmpty);
        expect(speak.requests, isEmpty);
        expect(partner.sent.last, 'heard 4  dropped');
      },
    );

    test('a turn the partner\'s phone dropped disappears here', () async {
      await link();
      await say('Hola', db: -40);
      expect(controller.turns, hasLength(1));
      partner.emit(const PartnerHeard(0, dropped: true));
      await settle();
      expect(controller.turns, isEmpty);
    });

    test('this phone does not take the partner\'s loudspeaker for its '
        'person', () async {
      await link();
      partner.emit(const PartnerAloud(playing: true));
      await settle();
      await say('Bona tarda', db: -25);
      expect(controller.turns, isEmpty);
      expect(partner.sent, ['speech true', 'speech false']);
      partner.emit(const PartnerAloud(playing: false));
      now = now.add(const Duration(seconds: 1));
      await settle();
      await say('Thank you', db: -25);
      expect(partner.sent.last, 'final 0 Thank you (en)');
    });

    test('a lost end of the partner\'s loudspeaker does not keep this phone '
        'deaf', () async {
      final quick = ConversationController(
        clock: () => now,
        settings: settings,
        packs: packs,
        audio: audio,
        listenFactory: (_) async => listen,
        speakFactory: () async => speak,
        partnerAloudFor: const Duration(milliseconds: 50),
      );
      addTearDown(quick.dispose);
      controller.dispose();
      controller = quick;
      await link();
      partner.emit(const PartnerAloud(playing: true));
      await settle();
      await Future<void>.delayed(const Duration(milliseconds: 80));
      now = now.add(const Duration(seconds: 1));
      await say('Thank you');
      expect(partner.sent.last, 'final 0 Thank you (en)');
    });

    test('a partner who talks on without captions stays talking', () async {
      final quick = ConversationController(
        clock: () => now,
        settings: settings,
        packs: packs,
        audio: audio,
        listenFactory: (_) async => listen,
        speakFactory: () async => speak,
        partnerQuietAfter: const Duration(milliseconds: 60),
      );
      addTearDown(quick.dispose);
      controller.dispose();
      controller = quick;
      await link();
      partner.emit(const PartnerSpeech(talking: true, level: -20));
      for (var i = 0; i < 4; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 30));
        partner.emit(const PartnerSpeech(talking: true, level: -21));
      }
      await settle();
      expect(controller.partnerTalking, isTrue);
    });

    test('a partner whose phone went silent counts as quiet', () async {
      final quick = ConversationController(
        clock: () => now,
        settings: settings,
        packs: packs,
        audio: audio,
        listenFactory: (_) async => listen,
        speakFactory: () async => speak,
        partnerQuietAfter: const Duration(milliseconds: 50),
      );
      addTearDown(quick.dispose);
      controller.dispose();
      controller = quick;
      await link();
      partner.emit(const PartnerPartial(1, 'Bon', level: -20));
      await settle();
      expect(controller.partnerTalking, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(controller.partnerTalking, isFalse);
      expect(controller.partnerPartial, '');
    });

    test('both people talking at once are both kept', () async {
      await link();
      partner.emit(const PartnerSpeech(talking: true, level: -21));
      await settle();
      await say('Excuse me', db: -19);
      expect(partner.sent, contains('final 0 Excuse me (en)'));
      partner.emit(
        const PartnerFinal(
          1,
          'Perdone',
          language: 'es',
          level: -21,
          duration: Duration(seconds: 2),
        ),
      );
      await settle();
      expect(controller.turns, hasLength(2));
    });
  });

  group('headphones', () {
    Future<int> speakPartnerTurn() async {
      partner.emit(const PartnerFinal(0, 'Hola', language: 'es', level: -20));
      await settle();
      final id = controller.turns.last.id;
      speak.sentence(id, 0, 'Hola', 'Hello');
      speak.audio(id, 0);
      await settle();
      expect(controller.speaking, isTrue);
      return id;
    }

    test('with headphones the phone listens while it speaks', () async {
      audio.setRoute(const AudioRoute(headphones: true, name: 'Pixel Buds'));
      await link();
      expect(controller.fullDuplex, isTrue);
      expect(audio.fullDuplex, [true]);
      expect(controller.audioRoute.name, 'Pixel Buds');
      await speakPartnerTurn();
      // Nothing is cut short before speaking...
      expect(listen.count('flush'), 0);
      // ...and the microphone keeps feeding the recognizer.
      final fed = listen.fed.length;
      audio.frames.add(_frame(-30));
      await settle();
      expect(listen.fed.length, fed + 1);
      // A tap on the microphone mutes it without stopping the translation.
      final stops = audio.stopPlaybackCalls;
      await controller.tap(Side.bottom);
      await settle();
      expect(controller.speaking, isTrue);
      expect(controller.phase, ConversationPhase.idle);
      expect(audio.stopPlaybackCalls, stops);
    });

    test(
      'without headphones the phone does not listen while it speaks',
      () async {
        await link();
        expect(controller.fullDuplex, isFalse);
        await speakPartnerTurn();
        final fed = listen.fed.length;
        audio.frames.add(_frame(-30));
        await settle();
        expect(listen.fed.length, fed);
      },
    );

    test(
      'without headphones the partner\'s phone knows it plays aloud',
      () async {
        await link();
        final id = await speakPartnerTurn();
        expect(partner.sent, contains('aloud true'));
        speak.done(id);
        audio.plays.single.complete(true);
        await settle();
        expect(controller.speaking, isFalse);
        expect(partner.sent.last, 'aloud false');
      },
    );

    test('in headphones nothing is played aloud', () async {
      audio.setRoute(const AudioRoute(headphones: true));
      await link();
      final id = await speakPartnerTurn();
      speak.done(id);
      audio.plays.single.complete(true);
      await settle();
      expect(partner.sent.where((m) => m.startsWith('aloud')), isEmpty);
    });

    test(
      'headphones that go away stop the translation playing in them',
      () async {
        audio.setRoute(const AudioRoute(headphones: true));
        await link();
        await speakPartnerTurn();
        audio.setRoute(const AudioRoute(headphones: false));
        await settle();
        expect(controller.fullDuplex, isFalse);
        expect(audio.fullDuplex, [true, false]);
        expect(audio.stopPlaybackCalls, greaterThan(0));
        expect(controller.speaking, isFalse);
      },
    );
  });

  group('CrossTalkGuard', () {
    final start = DateTime(2026);
    DateTime at(int ms) => start.add(Duration(milliseconds: ms));

    test('needs a louder overlapping copy on the other phone', () {
      final guard = CrossTalkGuard();
      guard.remoteStarted(at(0), level: -20);
      final quiet = guard.localStarted(at(100))..level = -35;
      quiet.end = at(1500);
      expect(guard.overheardHere(quiet, at(1500)), isTrue);
      final close = SpeechWindow(at(100), end: at(1500), level: -25);
      expect(guard.overheardHere(close, at(1500)), isFalse, reason: '5 dB');
    });

    test('needs the copies to overlap for half the utterance', () {
      final guard = CrossTalkGuard();
      guard.remoteStarted(at(0), level: -20);
      guard.remoteEnded(at(500));
      final later = SpeechWindow(at(400), end: at(2400), level: -40);
      expect(guard.overheardHere(later, at(2400)), isFalse);
      final inside = SpeechWindow(at(100), end: at(600), level: -40);
      expect(guard.overheardHere(inside, at(600)), isTrue);
    });

    test('places a final without a reported start by its length', () {
      final guard = CrossTalkGuard();
      final local = guard.localStarted(at(0))..level = -18;
      final remote = guard.remoteEnded(
        at(2000),
        length: const Duration(milliseconds: 1800),
        level: -40,
      );
      expect(remote.start, at(200));
      expect(guard.overheardThere(remote, at(2000)), isTrue);
      expect(guard.overheardHere(local, at(2000)), isFalse);
    });

    test('anything heard while the other phone plays aloud is overheard', () {
      final guard = CrossTalkGuard();
      guard.aloudStarted(at(0));
      final loud = SpeechWindow(at(100), end: at(900), level: -10);
      expect(guard.overheardHere(loud, at(900)), isTrue);
      final unmeasured = SpeechWindow(at(100), end: at(900));
      expect(guard.overheardHere(unmeasured, at(900)), isTrue);
      guard.aloudStopped(at(1000));
      final after = SpeechWindow(at(1200), end: at(2000), level: -30);
      expect(guard.overheardHere(after, at(2000)), isFalse);
    });

    test('a partner who talks on keeps one window, at the latest level', () {
      final guard = CrossTalkGuard();
      guard.remoteStarted(at(0), level: -30);
      guard.remoteLevel(at(1000), -22);
      guard.remoteLevel(at(2000), -24);
      expect(guard.remote, hasLength(1));
      expect(guard.openRemote!.level, -24);
    });

    test('forgets old speech', () {
      final guard = CrossTalkGuard(memory: const Duration(seconds: 1));
      guard.remoteStarted(at(0), level: -20);
      guard.remoteEnded(at(100));
      guard.remoteStarted(at(5000), level: -20);
      expect(guard.remote, hasLength(1));
    });

    test('an utterance level ignores the pauses', () {
      final level = UtteranceLevel();
      expect(level.value, -120);
      for (final db in [-20.0, -22.0, -60.0, -60.0]) {
        level.add(db);
      }
      expect(level.value, -21);
    });
  });
}
