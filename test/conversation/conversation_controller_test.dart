import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/catalog/pack_store.dart';
import 'package:tradai/conversation/conversation_controller.dart';
import 'package:tradai/core/storage/settings_store.dart';
import 'package:tradai/pipeline/listen_worker.dart';
import 'package:tradai/pipeline/speak_worker.dart';

import 'fakes.dart';

void main() {
  late Directory dir;
  late SettingsStore settings;
  late PackStore packs;
  late FakeAudio audio;
  late FakeListen listen;
  late FakeListen secondListen;
  late FakeSpeak speak;
  late ConversationController controller;
  late int listenCreated;
  late int speakCreated;
  late List<bool> listenFactoryArgs;

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('tradai_controller_test');
    settings = await settingsStoreIn(dir.path);
    packs = await installedPackStore('${dir.path}/packs');
    audio = FakeAudio();
    listen = FakeListen();
    secondListen = FakeListen();
    speak = FakeSpeak();
    listenCreated = 0;
    speakCreated = 0;
    listenFactoryArgs = [];
    controller = ConversationController(
      settings: settings,
      packs: packs,
      audio: audio,
      listenFactory: (useNemotron) async {
        listenCreated++;
        listenFactoryArgs.add(useNemotron);
        return listenCreated == 1 ? listen : secondListen;
      },
      speakFactory: () async {
        speakCreated++;
        return speak;
      },
    );
  });

  tearDown(() async {
    controller.dispose();
    await settle();
    settings.dispose();
    packs.dispose();
    dir.deleteSync(recursive: true);
  });

  Future<void> startTop() async {
    await controller.toggle(Side.top);
    await settle();
  }

  group('starting and stopping', () {
    test('creates nothing until the first toggle', () {
      expect(listenCreated, 0);
      expect(speakCreated, 0);
      expect(controller.phase, ConversationPhase.idle);
    });

    test('toggle starts capture and sets the side language', () async {
      await startTop();

      expect(audio.startCalls, 1);
      expect(audio.frameListens, 1);
      expect(audio.keepScreenOn, [true]);
      expect(listen.log, ['setLanguage:es']);
      expect(controller.phase, ConversationPhase.listening);
      expect(controller.activeSide, Side.top);
      expect(listenCreated, 1);
      expect(speakCreated, 1);
      expect(speak.preloads, ['es>en']);
    });

    test('phase is preparing while the recognizer loads', () async {
      listen.languageGate = Completer<void>();
      final started = controller.toggle(Side.bottom);
      await settle();
      expect(controller.phase, ConversationPhase.preparing);
      expect(controller.activeSide, Side.bottom);
      listen.languageGate!.complete();
      await started;
      expect(controller.phase, ConversationPhase.listening);
    });

    test('toggling the listening side stops it', () async {
      await startTop();
      await controller.toggle(Side.top);

      expect(controller.phase, ConversationPhase.idle);
      expect(controller.activeSide, isNull);
    });

    test('stop flushes the listener and stops capture', () async {
      await startTop();
      await controller.stop();

      expect(listen.log, ['setLanguage:es', 'flush']);
      expect(audio.stopCalls, 1);
      expect(audio.frameCancels, 1);
      expect(audio.keepScreenOn, [true, false]);
      expect(controller.phase, ConversationPhase.idle);
    });

    test('a final produced by the flush still becomes a turn', () async {
      await startTop();
      await controller.stop();
      listen.controller.add(const ListenFinal('last words', 'es'));
      await settle();

      expect(controller.turns.single.source, 'last words');
      expect(controller.turns.single.speaker, Side.top);
      expect(speak.requests.single.to, 'en');
    });

    test('starting again after a stop subscribes to the mic again', () async {
      await startTop();
      await controller.stop();
      await startTop();

      expect(audio.frameListens, 2);
      expect(audio.startCalls, 2);
      expect(listenCreated, 1);
    });

    test('permission denied sets lastError and does not capture', () async {
      audio.permission = false;
      await controller.toggle(Side.top);

      expect(controller.lastError, isNotNull);
      expect(controller.phase, ConversationPhase.idle);
      expect(audio.startCalls, 0);
      expect(listenCreated, 0);
    });

    test('missing packs set lastError', () async {
      final empty = PackStore('${dir.path}/none');
      final c = ConversationController(
        settings: settings,
        packs: empty,
        audio: audio,
        listenFactory: (_) async => listen,
        speakFactory: () async => speak,
      );
      expect(c.ready, isFalse);
      await c.toggle(Side.top);
      expect(c.lastError, isNotNull);
      expect(audio.startCalls, 0);
      c.dispose();
      empty.dispose();
    });

    test('a failing recognizer ends in the error phase', () async {
      final failing = ConversationController(
        settings: settings,
        packs: packs,
        audio: audio,
        listenFactory: (_) async => throw StateError('no model'),
        speakFactory: () async => speak,
      );
      await failing.toggle(Side.top);

      expect(failing.phase, ConversationPhase.error);
      expect(failing.lastError, contains('no model'));
      expect(audio.stopCalls, 1);
      expect(audio.keepScreenOn.last, isFalse);
      failing.dispose();
    });

    test('clearError forgets the message', () async {
      audio.permission = false;
      await controller.toggle(Side.top);
      controller.clearError();
      expect(controller.lastError, isNull);
    });
  });

  group('frames', () {
    test('are forwarded only while listening', () async {
      final frame = Float32List(1600);
      listen.languageGate = Completer<void>();
      final started = controller.toggle(Side.top);
      await settle();
      audio.frames.add(frame); // preparing
      await settle();
      expect(listen.fed, isEmpty);

      listen.languageGate!.complete();
      await started;
      audio.frames.add(frame);
      await settle();
      expect(listen.fed, hasLength(1));

      await controller.stop();
      audio.frames.add(frame);
      await settle();
      expect(listen.fed, hasLength(1));
    });
  });

  group('turns', () {
    test(
      'a final creates a turn and a request with the right languages',
      () async {
        await startTop();
        listen.controller.add(const ListenPartial('hola'));
        await settle();
        expect(controller.partial, 'hola');

        listen.controller.add(const ListenFinal(' hola mundo ', 'es'));
        await settle();

        expect(controller.partial, isEmpty);
        final turn = controller.turns.single;
        expect(turn.speaker, Side.top);
        expect(turn.from, 'es');
        expect(turn.to, 'en');
        expect(turn.source, 'hola mundo');
        expect(turn.status, TurnStatus.translating);
        expect(controller.busy, {Side.top});
        final request = speak.requests.single;
        expect(request.id, turn.id);
        expect(request.text, 'hola mundo');
        expect(request.from, 'es');
        expect(request.to, 'en');
        expect(request.speed, 1.0);
        expect(controller.phase, ConversationPhase.listening);
      },
    );

    test('the bottom side translates the other way', () async {
      await controller.toggle(Side.bottom);
      listen.controller.add(const ListenFinal('hello', 'en'));
      await settle();

      expect(controller.turns.single.speaker, Side.bottom);
      expect(speak.requests.single.from, 'en');
      expect(speak.requests.single.to, 'es');
    });

    test('an empty final is ignored', () async {
      await startTop();
      listen.controller.add(const ListenPartial('um'));
      listen.controller.add(const ListenFinal('   ', 'es'));
      await settle();

      expect(controller.turns, isEmpty);
      expect(speak.requests, isEmpty);
      expect(controller.partial, isEmpty);
    });

    test('only the last 50 turns are kept', () async {
      await startTop();
      for (var i = 0; i < 55; i++) {
        listen.controller.add(ListenFinal('text $i', 'es'));
      }
      await settle();

      expect(controller.turns, hasLength(50));
      expect(controller.turns.first.source, 'text 5');
      expect(controller.turns.last.source, 'text 54');
    });

    test('a speak error marks the turn failed', () async {
      await startTop();
      listen.controller.add(const ListenFinal('hola', 'es'));
      await settle();
      speak.error(0, 'no translation model');
      await settle();

      final turn = controller.turns.single;
      expect(turn.status, TurnStatus.failed);
      expect(turn.error, 'no translation model');
      expect(controller.lastError, 'no translation model');
    });

    test('a listen error is reported', () async {
      await startTop();
      listen.controller.add(const ListenError('model broke'));
      await settle();
      expect(controller.lastError, 'model broke');
    });
  });

  group('speaking', () {
    Future<void> say() async {
      await startTop();
      listen.controller.add(const ListenFinal('hola. adios.', 'es'));
      await settle();
    }

    test(
      'plays clips in order, one at a time, after finalizing the listener',
      () async {
        await say();
        speak
          ..sentence(0, 0, 'hola.', 'Hello.')
          ..audio(0, 0, 1)
          ..sentence(0, 1, 'adios.', 'Goodbye.')
          ..audio(0, 1, 2);
        await settle();

        final turn = controller.turns.single;
        expect(turn.translations, ['Hello.', 'Goodbye.']);
        expect(turn.translation, 'Hello. Goodbye.');
        expect(controller.speaking, isTrue);
        // Only the first clip plays; the second waits for it to finish.
        expect(audio.playedLengths, [1]);
        // What the speaker said until playback is kept, not cut.
        expect(listen.count('flush'), 1);

        speak.done(0);
        await settle();
        expect(turn.status, TurnStatus.speaking);

        audio.plays[0].complete(true);
        await settle();
        expect(audio.playedLengths, [1, 2]);
        expect(controller.speaking, isTrue);

        audio.plays[1].complete(true);
        await settle();
        expect(controller.speaking, isFalse);
        expect(listen.count('reset'), 0);
        expect(listen.count('flush'), 1);
        expect(turn.status, TurnStatus.done);
        expect(controller.busy, isEmpty);
      },
    );

    test(
      'stays in the speaking state while the next sentence is made',
      () async {
        await say();
        speak
          ..sentence(0, 0, 'hola.', 'Hello.')
          ..audio(0, 0);
        await settle();
        audio.plays[0].complete(true);
        await settle();

        // The queue is empty but the request is not done yet.
        expect(controller.speaking, isTrue);

        speak
          ..audio(0, 1, 3)
          ..done(0);
        await settle();
        expect(audio.playedLengths, [4, 3]);
        audio.plays[1].complete(true);
        await settle();

        expect(controller.speaking, isFalse);
        // One playback session: the listener is finalized once, not reset.
        expect(listen.count('flush'), 1);
        expect(listen.count('reset'), 0);
      },
    );

    test(
      'microphone frames do not reach the listener while speaking',
      () async {
        await say();
        speak.audio(0, 0);
        await settle();
        expect(controller.speaking, isTrue);
        final before = listen.fed.length;
        audio.frames.add(Float32List(1600));
        await settle();
        expect(listen.fed.length, before);

        audio.plays[0].complete(true);
        speak.done(0);
        await settle();
        audio.frames.add(Float32List(1600));
        await settle();
        expect(listen.fed.length, before + 1);
      },
    );

    test(
      'a failed speak isolate fails the turns in flight and restarts',
      () async {
        await say();
        speak.controller.add(
          const SpeakError(requestId: -1, message: 'isolate crashed'),
        );
        await settle();
        final turn = controller.turns.single;
        expect(turn.status, TurnStatus.failed);
        expect(controller.lastError, 'isolate crashed');
        expect(controller.busy, isEmpty);
      },
    );

    test('a request that ends without audio does not set speaking', () async {
      await say();
      speak.done(0);
      await settle();

      expect(controller.turns.single.status, TurnStatus.done);
      expect(controller.speaking, isFalse);
      expect(audio.plays, isEmpty);
    });

    test('stopSpeaking cancels requests and clears the queue', () async {
      await say();
      speak
        ..sentence(0, 0, 'hola.', 'Hello.')
        ..audio(0, 0)
        ..audio(0, 1);
      await settle();

      await controller.stopSpeaking();
      await settle();

      expect(speak.cancelled, [0]);
      expect(audio.stopPlaybackCalls, 1);
      expect(controller.speaking, isFalse);
      expect(controller.turns.single.status, TurnStatus.done);
      expect(listen.count('reset'), 1);

      // Audio of the cancelled request that is still on its way is ignored.
      speak
        ..audio(0, 2)
        ..done(0, cancelled: true);
      await settle();
      expect(audio.playedLengths, hasLength(1));
      expect(controller.speaking, isFalse);
    });

    test('speech speed comes from the settings', () async {
      await settings.update(settings.value.copyWith(speechSpeed: 1.3));
      await say();
      expect(speak.requests.single.speed, 1.3);
    });
  });

  group('sides and settings', () {
    test('switching sides finalizes the previous speaker first', () async {
      await startTop();
      await controller.toggle(Side.bottom);
      await settle();

      expect(listen.log, ['setLanguage:es', 'flush', 'setLanguage:en']);
      expect(controller.activeSide, Side.bottom);
      expect(controller.phase, ConversationPhase.listening);
      expect(audio.startCalls, 1);
      expect(audio.frameListens, 1);
    });

    test('changed languages reset and reload the active side', () async {
      await startTop();
      await settings.update(settings.value.copyWith(topLanguage: 'fr'));
      await settle();

      expect(listen.log, ['setLanguage:es', 'reset', 'setLanguage:fr']);
      expect(controller.phase, ConversationPhase.listening);
      expect(controller.ready, isFalse);
    });

    test('changed languages while idle only reset', () async {
      await controller.toggle(Side.top);
      await controller.stop();
      listen.log.clear();
      await settings.update(settings.value.copyWith(bottomLanguage: 'de'));
      await settle();

      expect(listen.log, ['reset']);
    });

    test(
      'changing the recognizer family recreates the listen engine',
      () async {
        await startTop();
        await settings.update(settings.value.copyWith(useNemotron: true));
        await settle();

        expect(listen.disposed, isTrue);
        expect(listenCreated, 2);
        expect(listenFactoryArgs, [false, true]);
        expect(secondListen.log, ['setLanguage:es']);
        expect(controller.phase, ConversationPhase.listening);

        audio.frames.add(Float32List(1600));
        await settle();
        expect(secondListen.fed, hasLength(1));
        expect(listen.fed, isEmpty);
      },
    );

    test('requiredPacks follows the languages and the recognizer', () async {
      expect(controller.requiredPacks().map((p) => p.id), contains('asr-es'));
      await settings.update(settings.value.copyWith(topLanguage: 'de'));
      expect(controller.requiredPacks().map((p) => p.id), contains('asr-de'));
      expect(controller.ready, isFalse);
    });

    test('dispose disposes the engines', () async {
      await startTop();
      controller.dispose();
      await settle();

      expect(listen.disposed, isTrue);
      expect(speak.disposed, isTrue);
      expect(audio.stopCalls, greaterThanOrEqualTo(1));
    });
  });
}
