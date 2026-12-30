import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/catalog/pack_store.dart';
import 'package:tradai/conversation/conversation_controller.dart';
import 'package:tradai/core/storage/settings_store.dart';
import 'package:tradai/pipeline/listen_worker.dart';

import 'fakes.dart';

/// Models are loaded before a tap needs them (decision 0059).
void main() {
  late Directory dir;
  late SettingsStore settings;
  late PackStore packs;
  late FakeAudio audio;
  late FakeListen listen;
  late FakeSpeak speak;
  late ConversationController controller;

  Future<void> open(PackStore store) async {
    packs = store;
    controller = ConversationController(
      settings: settings,
      packs: packs,
      audio: audio,
      listenFactory: (_) async => listen,
      speakFactory: () async => speak,
      quietBeforeLoading: Duration.zero,
    );
  }

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('tradai_load_ahead');
    settings = await settingsStoreIn(dir.path);
    audio = FakeAudio();
    listen = FakeListen();
    speak = FakeSpeak();
    await open(await installedPackStore('${dir.path}/packs'));
  });

  tearDown(() async {
    controller.dispose();
    await settle();
    settings.dispose();
    packs.dispose();
    dir.deleteSync(recursive: true);
  });

  test(
    'loads what the person at the bottom needs, and does not listen',
    () async {
      controller.loadModelsAhead();
      await settle();
      expect(listen.log, ['loadAhead:en']);
      expect(speak.preloads, ['en>es']);
      expect(controller.phase, ConversationPhase.idle);
      expect(audio.startCalls, 0);

      // The tap finds the engines there.
      await controller.toggle(Side.bottom);
      expect(listen.log, ['loadAhead:en', 'setLanguage:en']);
      expect(controller.phase, ConversationPhase.listening);
    },
  );

  test('nothing is loaded before the app asks for it', () async {
    await settings.update(settings.value.copyWith(bottomLanguage: 'fr'));
    await settle();
    expect(listen.log, isEmpty);
  });

  test('follows a change of language while nothing happens, once', () async {
    controller.loadModelsAhead();
    await settle();
    await settings.update(
      settings.value.copyWith(topLanguage: 'en', bottomLanguage: 'es'),
    );
    await settle();
    await settings.update(settings.value.copyWith(speechSpeed: 1.2));
    await settle();
    expect(listen.log.where((l) => l.startsWith('load')), [
      'loadAhead:en',
      'loadAhead:es',
    ]);
    expect(speak.preloads, ['en>es', 'es>en']);
  });

  test('waits for the packs', () async {
    controller.dispose();
    packs.dispose();
    await open(PackStore('${dir.path}/later'));
    controller.loadModelsAhead();
    await settle();
    expect(listen.log, isEmpty);

    // Downloaded meanwhile.
    (await installedPackStore('${dir.path}/later')).dispose();
    await packs.load();
    await settle();
    expect(listen.log, ['loadAhead:en']);
  });

  test('a failure is not shown; the tap says what is wrong', () async {
    listen.languageError = StateError('Load model failed');
    controller.loadModelsAhead();
    await settle();
    expect(controller.problem, isNull);
    expect(controller.lastError, isNull);

    await controller.toggle(Side.bottom);
    expect(controller.problem?.kind, ProblemKind.packs);
  });

  test('while the app speaks it loads the recognizer of who answers', () async {
    controller.loadModelsAhead();
    await settle();
    await controller.toggle(Side.bottom);
    listen.log.clear();
    listen.controller.add(const ListenFinal('Where is the station?', 'en'));
    await settle();
    expect(listen.log, isNot(contains('loadAhead:es')));
    speak
      ..sentence(0, 0, '', '¿Dónde está la estación?')
      ..audio(0, 0)
      ..audio(0, 1);
    await settle();
    // Once for the turn, not for each sentence.
    expect(listen.count('loadAhead:es'), 1);
    audio.plays.last.complete(true);
    await settle();
    expect(listen.count('loadAhead:es'), 1);
  });
}
