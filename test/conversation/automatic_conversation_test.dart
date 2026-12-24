import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/catalog/catalog.dart';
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
  late FakeSpeak speak;
  late ConversationController controller;

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('tradai_automatic_test');
    settings = await settingsStoreIn(dir.path);
    packs = await installedPackStore('${dir.path}/packs');
    audio = FakeAudio();
    listen = FakeListen();
    speak = FakeSpeak();
    controller = ConversationController(
      settings: settings,
      packs: packs,
      audio: audio,
      listenFactory: (_) async => listen,
      speakFactory: () async => speak,
      automaticMemoryPlan: (mappings, {required useNemotron}) =>
          (listen: mappings.length, speak: 7),
    );
  });

  tearDown(() async {
    controller.dispose();
    await settle();
    settings.dispose();
    packs.dispose();
    dir.deleteSync(recursive: true);
  });

  Future<void> start() async {
    await controller.startAutomatic();
    await controller.tap(Side.bottom);
    await settle();
  }

  Future<void> emit(ListenEvent event) async {
    listen.controller.add(event);
    await settle();
  }

  test('listens to the languages of the mappings, within the plan', () async {
    await start();
    expect(controller.phase, ConversationPhase.listening);
    expect(listen.log, ['setBudget:2', 'setLanguage:es+en']);
    expect(speak.budgets, [7]);
    expect(speak.preloads, ['es>en']);
  });

  test('needs the identifier and only the directions of the mappings', () {
    final ids = Catalog.automaticPacks(const [
      LanguageMapping('ca', 'en'),
    ], useNemotron: false).map((p) => p.id);
    expect(ids, [
      vadPackId,
      languageIdPackId,
      catalanAsrPackId,
      punctuationPackId,
      'mt-ca-en',
      'voice-en-3',
    ]);
  });

  test('translates each utterance as its language says', () async {
    await start();
    await emit(const ListenSpeechStarted());
    await emit(const ListenLanguage('en'));
    expect(controller.heardLanguage, 'en');
    // Loaded while the person still talks.
    expect(speak.preloads.last, 'en>es');
    await emit(const ListenFinal('Good morning', 'en'));
    expect(controller.heardLanguage, isNull);
    await emit(const ListenFinal('Buenos días', 'es'));
    expect(
      [for (final r in speak.requests) '${r.from}>${r.to} ${r.text}'],
      ['en>es Good morning', 'es>en Buenos días'],
    );
    expect(controller.turns.map((t) => '${t.from}>${t.to}'), [
      'en>es',
      'es>en',
    ]);
  });

  test('two languages can go into the same one', () async {
    await settings.update(
      settings.value.copyWith(
        mappings: const [
          LanguageMapping('es', 'en'),
          LanguageMapping('ca', 'en'),
        ],
      ),
    );
    await controller.startAutomatic();
    expect(controller.ready, isFalse);
    expect(
      packs.missing(controller.requiredPacks()).map((p) => p.id),
      containsAll([catalanAsrPackId, 'mt-ca-en']),
    );
  });

  test('says when another language was spoken', () async {
    await start();
    await emit(const ListenSpeechStarted());
    await emit(const ListenOtherLanguage('fr'));
    expect(controller.otherLanguage, 'fr');
    expect(controller.hearing, isFalse);
    expect(controller.turns, isEmpty);
    expect(speak.requests, isEmpty);
    await emit(const ListenSpeechStarted());
    expect(controller.otherLanguage, isNull);
  });

  test('keeps listening after the translation: nothing to hand over', () async {
    await start();
    await emit(const ListenFinal('Good morning', 'en'));
    final id = speak.requests.single.id;
    speak
      ..audio(id, 0)
      ..done(id);
    await settle();
    expect(controller.speaking, isTrue);
    audio.plays.single.complete(true);
    await settle();
    expect(controller.speaking, isFalse);
    expect(controller.phase, ConversationPhase.listening);
    expect(controller.activeSide, Side.bottom);
    expect(controller.handedOver, isNull);
    expect(listen.count('setLanguage:es+en'), 1);
  });

  test('a language muted in the conversation is spoken here', () async {
    controller.setMuted(Side.top, true);
    await start();
    await emit(const ListenFinal('Good morning', 'en'));
    expect(speak.requests.single.speak, isTrue);
  });

  test('changed mappings are listened to at once', () async {
    await start();
    await settings.update(
      settings.value.copyWith(mappings: const [LanguageMapping('en', 'es')]),
    );
    await settle();
    expect(listen.log.last, 'setLanguage:en');
    expect(controller.phase, ConversationPhase.listening);
    // Said before the change, in a language that is gone.
    await emit(const ListenFinal('Buenos días', 'es'));
    expect(controller.turns, isEmpty);
  });

  test('with headphones the microphone stays on', () async {
    audio.setRoute(const AudioRoute(headphones: true));
    await start();
    expect(controller.fullDuplex, isTrue);
    await controller.endAutomatic();
    expect(controller.fullDuplex, isFalse);
  });

  test('ending it gives back the two-person conversation', () async {
    await start();
    await emit(const ListenFinal('Good morning', 'en'));
    await controller.endAutomatic();
    expect(controller.phase, ConversationPhase.idle);
    expect(controller.turns, isEmpty);
    await controller.toggle(Side.top);
    await settle();
    expect(listen.log.last, 'setLanguage:es');
  });
}
