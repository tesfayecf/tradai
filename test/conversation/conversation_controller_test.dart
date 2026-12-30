import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/catalog/catalog.dart'
    show VoiceGender, germanAsrPackId, spanishAsrPackId;
import 'package:tradai/catalog/pack_store.dart';
import 'package:tradai/conversation/conversation_controller.dart';
import 'package:tradai/core/storage/settings_store.dart';
import 'package:tradai/pipeline/listen_worker.dart';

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
  late List<ListenOptions> listenFactoryArgs;
  late DateTime now;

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
    now = DateTime(2026);
    controller = ConversationController(
      clock: () => now,
      settings: settings,
      packs: packs,
      audio: audio,
      listenFactory: (options) async {
        listenCreated++;
        listenFactoryArgs.add(options);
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

    test('applies the memory plan of the pair before loading', () async {
      controller.dispose();
      final plans = <String>[];
      controller = ConversationController(
        clock: () => now,
        settings: settings,
        packs: packs,
        audio: audio,
        memoryPlan: (a, b, {required useNemotron}) {
          plans.add('$a-$b-$useNemotron');
          return (listen: 300, speak: 200);
        },
        listenFactory: (options) async => listen,
        speakFactory: () async => speak,
      );
      await startTop();

      expect(plans, isNotEmpty);
      expect(plans.first, 'es-en-false');
      expect(listen.log, ['setBudget:300', 'setLanguage:es']);
      expect(speak.budgets, [200]);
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

    test('permission denied is a problem and does not capture', () async {
      audio.permission = false;
      await controller.toggle(Side.top);

      expect(controller.problem?.kind, ProblemKind.microphone);
      expect(controller.phase, ConversationPhase.idle);
      expect(audio.startCalls, 0);
      expect(listenCreated, 0);
    });

    test('permission denied for good leads to the settings', () async {
      audio
        ..permission = false
        ..refusedForGood = true;
      await controller.toggle(Side.top);
      expect(controller.problem?.kind, ProblemKind.microphoneBlocked);
      await controller.openPhoneSettings();
      expect(audio.settingsOpened, 1);
      // Allowed there: the next start works.
      audio.permission = true;
      await startTop();
      expect(controller.problem, isNull);
    });

    test('missing packs are a problem', () async {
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
      expect(c.problem?.kind, ProblemKind.packs);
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
      expect(failing.problem?.kind, ProblemKind.other);
      expect(failing.problem?.message, contains('no model'));
      expect(audio.stopCalls, 1);
      expect(audio.keepScreenOn.last, isFalse);
      failing.dispose();
    });

    test('a recognizer that cannot load points at the packs', () async {
      final failing = ConversationController(
        settings: settings,
        packs: packs,
        audio: audio,
        listenFactory: (_) async => listen,
        speakFactory: () async => speak,
      );
      listen.languageError = StateError(
        'Cannot load the recognizer for es: Load model failed',
      );
      await failing.toggle(Side.top);

      expect(failing.phase, ConversationPhase.error);
      expect(failing.problem?.kind, ProblemKind.packs);
      failing.dispose();
    });

    test('a successful start clears the problem', () async {
      audio.permission = false;
      await controller.toggle(Side.top);
      expect(controller.problem, isNotNull);
      audio.permission = true;
      await startTop();
      expect(controller.problem, isNull);
    });

    test('clearError forgets the message', () async {
      await startTop();
      listen.controller.add(const ListenError('model broke'));
      await settle();
      controller.clearError();
      expect(controller.lastError, isNull);
    });
  });

  group('when memory runs low', () {
    Future<void> lowMemory() async {
      audio.memory.add(null);
      await settle();
    }

    test('the models of the side that listens stay', () async {
      await startTop();
      await lowMemory();
      expect(listen.log.last, 'freeUnused');
      expect(speak.kept, [(from: 'es', to: 'en', gender: VoiceGender.female)]);
      expect(controller.phase, ConversationPhase.listening);
    });

    test('all of them go while nobody listens', () async {
      await startTop();
      await controller.stop();
      await lowMemory();
      expect(listen.log.last, 'freeAll');
      expect(speak.kept, [null]);
      // The next start loads what it needs.
      await startTop();
      expect(listen.log.last, 'setLanguage:es');
    });

    test('nothing happens before the engines run', () async {
      await lowMemory();
      expect(listenCreated, 0);
      expect(speakCreated, 0);
    });

    test('in the automatic mode the direction that is spoken stays', () async {
      await controller.startAutomatic();
      await controller.toggle(Side.bottom);
      listen.controller
        ..add(const ListenSpeechStarted())
        ..add(const ListenLanguage('en'));
      await settle();
      await lowMemory();
      expect(speak.kept.single?.from, 'en');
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
      // Playback mechanics only: no hand-over to the other side.
      await settings.update(settings.value.copyWith(handsFree: false));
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

    test('says which sentence is spoken, how long it is and to whom', () async {
      await say();
      expect(controller.spokenTo, isNull);
      speak
        ..sentence(0, 0, 'One.', 'Uno.')
        ..audio(0, 0, 22050)
        ..sentence(0, 1, 'Two.', 'Dos.')
        ..audio(0, 1, 2 * 22050)
        ..done(0);
      await settle();
      expect(controller.spokenTo, Side.bottom);
      expect(controller.spoken!.turn, controller.turns.single);
      expect(controller.spoken!.sentence, 0);
      expect(controller.spoken!.length, const Duration(seconds: 1));

      audio.plays.last.complete(true);
      await settle();
      expect(controller.spoken!.sentence, 1);
      expect(controller.spoken!.length, const Duration(seconds: 2));

      audio.plays.last.complete(true);
      await settle();
      expect(controller.spoken, isNull);
      expect(controller.spokenTo, isNull);

      // Played again, it is for the same person.
      controller.replay(controller.turns.single);
      await settle();
      expect(controller.spokenTo, Side.bottom);
      expect(controller.spoken!.sentence, 0);
      await controller.stopSpeaking();
      expect(controller.spokenTo, isNull);
    });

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
        expect(listenFactoryArgs.map((o) => o.useNemotron), [false, true]);
        expect(secondListen.log, ['setLanguage:es']);
        expect(controller.phase, ConversationPhase.listening);

        audio.frames.add(Float32List(1600));
        await settle();
        expect(secondListen.fed, hasLength(1));
        expect(listen.fed, isEmpty);
      },
    );

    test('a changed pause recreates the listen engine with it', () async {
      await startTop();
      await settings.update(settings.value.copyWith(pause: PauseLength.long));
      await settle();

      expect(listen.disposed, isTrue);
      expect(listenFactoryArgs.map((o) => o.pauseSeconds), [0.8, 1.3]);
      expect(controller.phase, ConversationPhase.listening);
    });

    test('requiredPacks follows the languages and the recognizer', () async {
      expect(
        controller.requiredPacks().map((p) => p.id),
        contains(spanishAsrPackId),
      );
      await settings.update(settings.value.copyWith(topLanguage: 'de'));
      expect(
        controller.requiredPacks().map((p) => p.id),
        contains(germanAsrPackId),
      );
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

  group('turn-taking', () {
    /// Top says something, its translation is made and played to the end.
    Future<void> topSpeaksAndIsTranslated() async {
      await startTop();
      listen.controller.add(const ListenFinal('hola', 'es'));
      await settle();
      final id = controller.turns.last.id;
      speak
        ..sentence(id, 0, 'hola', 'Hello')
        ..audio(id, 0)
        ..done(id);
      await settle();
      audio.plays.last.complete(true);
      await settle();
    }

    test('hands-free: the other side listens after the translation', () async {
      await topSpeaksAndIsTranslated();

      expect(controller.speaking, isFalse);
      expect(controller.activeSide, Side.bottom);
      expect(controller.phase, ConversationPhase.listening);
      expect(controller.handedOver, Side.bottom);
      expect(listen.log.last, 'setLanguage:en');
      // Still one microphone session.
      expect(audio.startCalls, 1);
    });

    test('hands-free off: the same side keeps listening', () async {
      await settings.update(settings.value.copyWith(handsFree: false));
      await topSpeaksAndIsTranslated();

      expect(controller.activeSide, Side.top);
      expect(controller.handedOver, isNull);
    });

    test('no hand-over after the listening side was stopped', () async {
      await startTop();
      listen.controller.add(const ListenFinal('hola', 'es'));
      await settle();
      await controller.stop();
      speak
        ..audio(0, 0)
        ..done(0);
      await settle();
      audio.plays.last.complete(true);
      await settle();

      expect(controller.phase, ConversationPhase.idle);
      expect(controller.activeSide, isNull);
    });

    test('speech on the new side clears the hand-over hint', () async {
      await topSpeaksAndIsTranslated();
      listen.controller.add(const ListenSpeechStarted());
      await settle();

      expect(controller.handedOver, isNull);
      expect(controller.hearing, isTrue);
    });

    test('a tap while speaking interrupts and listens to that side', () async {
      await startTop();
      listen.controller.add(const ListenFinal('hola', 'es'));
      await settle();
      speak.audio(0, 0);
      await settle();
      expect(controller.speaking, isTrue);

      await controller.tap(Side.bottom);
      await settle();

      expect(audio.stopPlaybackCalls, 1);
      expect(speak.cancelled, [0]);
      expect(controller.speaking, isFalse);
      expect(controller.activeSide, Side.bottom);
      expect(controller.phase, ConversationPhase.listening);
    });

    test('a tap on the listening side while speaking only stops', () async {
      await startTop();
      listen.controller.add(const ListenFinal('hola', 'es'));
      await settle();
      speak.audio(0, 0);
      await settle();

      await controller.tap(Side.top);
      await settle();

      expect(controller.speaking, isFalse);
      expect(controller.activeSide, Side.top);
      expect(controller.phase, ConversationPhase.listening);
    });

    test('a tap while talking ends the utterance now', () async {
      await startTop();
      listen.controller.add(const ListenSpeechStarted());
      await settle();
      expect(controller.hearing, isTrue);

      await controller.tap(Side.top);

      expect(listen.log.last, 'flush');
      expect(controller.phase, ConversationPhase.listening);
      expect(controller.activeSide, Side.top);
    });

    test('a tap between utterances stops listening', () async {
      await startTop();
      await controller.tap(Side.top);
      expect(controller.phase, ConversationPhase.idle);
    });
  });

  group('what was heard', () {
    test('long speech that gave no text is reported as not heard', () async {
      await startTop();
      listen.controller.add(const ListenSpeechStarted());
      await settle();
      now = now.add(const Duration(seconds: 2));
      listen.controller.add(const ListenFinal('', 'es'));
      await settle();

      expect(controller.notHeard, Side.top);
      expect(controller.turns, isEmpty);
      expect(controller.hearing, isFalse);
    });

    test('a short noise is ignored silently', () async {
      await startTop();
      listen.controller.add(const ListenSpeechStarted());
      await settle();
      now = now.add(const Duration(milliseconds: 300));
      listen.controller.add(const ListenFinal('m', 'es'));
      await settle();

      expect(controller.notHeard, isNull);
      expect(controller.turns, isEmpty);
    });

    test('a real turn clears the not-heard hint', () async {
      await startTop();
      listen.controller.add(const ListenSpeechStarted());
      await settle();
      now = now.add(const Duration(seconds: 2));
      listen.controller.add(const ListenFinal('', 'es'));
      await settle();
      listen.controller.add(const ListenFinal('hola', 'es'));
      await settle();

      expect(controller.notHeard, isNull);
      expect(controller.turns, hasLength(1));
    });

    test('isMeaningful', () {
      expect(ConversationController.isMeaningful(''), isFalse);
      expect(ConversationController.isMeaningful('a'), isFalse);
      expect(ConversationController.isMeaningful('. ,'), isFalse);
      expect(ConversationController.isMeaningful('sí'), isTrue);
      expect(ConversationController.isMeaningful('no'), isTrue);
      expect(ConversationController.isMeaningful('是'), isTrue);
    });

    test('the input level follows the microphone while listening', () async {
      await startTop();
      final loud = Float32List(1600)..fillRange(0, 1600, 0.3);
      audio.frames.add(loud);
      await settle();
      expect(controller.inputLevel.value, greaterThan(0.8));

      audio.frames.add(Float32List(1600));
      await settle();
      // Falls slowly, not at once.
      expect(controller.inputLevel.value, greaterThan(0.5));

      await controller.stop();
      expect(controller.inputLevel.value, 0);
    });
  });

  group('replay', () {
    test('plays a spoken translation again', () async {
      await settings.update(settings.value.copyWith(handsFree: false));
      await startTop();
      listen.controller.add(const ListenFinal('hola', 'es'));
      await settle();
      final turn = controller.turns.single;
      expect(controller.canReplay(turn), isFalse);
      speak
        ..audio(0, 0, 5)
        ..done(0);
      await settle();
      audio.plays.last.complete(true);
      await settle();
      expect(controller.canReplay(turn), isTrue);

      controller.replay(turn);
      await settle();
      expect(audio.playedLengths, [5, 5]);
      expect(controller.speaking, isTrue);
      audio.plays.last.complete(true);
      await settle();

      expect(controller.speaking, isFalse);
      expect(turn.status, TurnStatus.done);
      expect(controller.activeSide, Side.top);
    });

    test('a replay does not hand the turn over', () async {
      await startTop();
      listen.controller.add(const ListenFinal('hola', 'es'));
      await settle();
      speak
        ..audio(0, 0)
        ..done(0);
      await settle();
      audio.plays.last.complete(true);
      await settle();
      expect(controller.activeSide, Side.bottom);

      controller.replay(controller.turns.single);
      await settle();
      audio.plays.last.complete(true);
      await settle();

      expect(controller.activeSide, Side.bottom);
    });
  });
  group('voice', () {
    test('requests and preloads use the chosen voice', () async {
      await settings.update(settings.value.copyWith(voice: VoiceGender.male));
      await startTop();
      listen.controller.add(const ListenFinal('hola', 'es'));
      await settle();

      expect(speak.preloads, ['es>en (male)']);
      expect(speak.requests.single.gender, VoiceGender.male);
    });

    test('the voice is female by default', () async {
      await startTop();
      listen.controller.add(const ListenFinal('hola', 'es'));
      await settle();

      expect(speak.requests.single.gender, VoiceGender.female);
    });

    test('requiredPacks follow the voice setting', () async {
      expect(
        controller.requiredPacks().map((p) => p.id),
        contains('voice-en-3'),
      );
      await settings.update(settings.value.copyWith(voice: VoiceGender.male));
      expect(
        controller.requiredPacks().map((p) => p.id),
        contains('voice-en-male-2'),
      );
    });
  });

  group('muting a language', () {
    test('a muted language is translated but not spoken', () async {
      await startTop();
      controller.setMuted(Side.bottom, true);
      listen.controller.add(const ListenFinal('hola', 'es'));
      await settle();
      expect(speak.requests.single.speak, isFalse);

      speak
        ..sentence(0, 0, 'hola', 'hello')
        ..done(0);
      await settle();

      final turn = controller.turns.single;
      expect(turn.translation, 'hello');
      expect(turn.status, TurnStatus.done);
      expect(audio.playedLengths, isEmpty);
      expect(controller.speaking, isFalse);
    });

    test('audio that arrives after the mute is dropped', () async {
      await startTop();
      listen.controller.add(const ListenFinal('hola', 'es'));
      await settle();
      expect(speak.requests.single.speak, isTrue);

      controller.setMuted(Side.bottom, true);
      speak
        ..sentence(0, 0, 'hola', 'hello')
        ..audio(0, 0)
        ..done(0);
      await settle();

      expect(audio.playedLengths, isEmpty);
      expect(controller.turns.single.status, TurnStatus.done);
      expect(controller.canReplay(controller.turns.single), isFalse);
    });

    test('muting silences what is playing and queued', () async {
      await startTop();
      listen.controller.add(const ListenFinal('hola', 'es'));
      await settle();
      speak
        ..audio(0, 0)
        ..audio(0, 1)
        ..done(0);
      await settle();
      expect(controller.speaking, isTrue);

      controller.setMuted(Side.bottom, true);
      await settle();

      expect(audio.stopPlaybackCalls, greaterThan(0));
      expect(controller.speaking, isFalse);
      expect(audio.playedLengths, hasLength(1));
    });

    test('muting one language leaves the other one speaking', () async {
      await startTop();
      controller.setMuted(Side.top, true);
      listen.controller.add(const ListenFinal('hola', 'es'));
      await settle();

      expect(speak.requests.single.speak, isTrue);
      expect(controller.isMuted(Side.top), isTrue);
      expect(controller.isMuted(Side.bottom), isFalse);
    });

    test('unmuting speaks again', () async {
      await startTop();
      controller
        ..setMuted(Side.bottom, true)
        ..setMuted(Side.bottom, false);
      listen.controller.add(const ListenFinal('hola', 'es'));
      await settle();

      expect(speak.requests.single.speak, isTrue);
    });

    test('a muted language does not load its voice ahead', () async {
      controller.setMuted(Side.bottom, true);
      await startTop();

      expect(speak.preloads, ['es>en (no voice)']);
    });
  });
}
