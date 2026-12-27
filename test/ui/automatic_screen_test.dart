import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tradai/app/services.dart';
import 'package:tradai/catalog/catalog.dart';
import 'package:tradai/conversation/conversation_controller.dart';
import 'package:tradai/link/link_service.dart';
import 'package:tradai/pipeline/listen_worker.dart';
import 'package:tradai/ui/automatic_screen.dart';
import 'package:tradai/ui/conversation_screen.dart';

import '../conversation/fakes.dart';
import '../link/fakes.dart' show FakeDiscovery, FakeNetwork;

void main() {
  const esEn = LanguageMapping('es', 'en');
  const enEs = LanguageMapping('en', 'es');

  group('changing the mappings', () {
    test('a language chosen on both sides swaps them', () {
      expect(changeMapping([esEn], 0, from: 'en'), [enEs]);
      expect(changeMapping([esEn], 0, to: 'es'), [enEs]);
    });

    test('no language is spoken in two mappings', () {
      expect(changeMapping([esEn, enEs], 0, to: 'es'), [esEn, enEs]);
    });

    test('changes one side', () {
      expect(changeMapping([esEn, enEs], 1, to: 'fr'), [
        esEn,
        const LanguageMapping('en', 'fr'),
      ]);
    });

    test('adds a language nobody speaks yet', () {
      expect(addMapping([esEn, enEs]).last, const LanguageMapping('fr', 'en'));
      expect(addMapping([esEn]).last, const LanguageMapping('fr', 'en'));
    });
  });

  late Directory dir;
  late AppServices services;
  late FakeListen listen;

  Future<void> open(WidgetTester tester) async {
    await tester.runAsync(() async {
      dir = Directory.systemTemp.createTempSync('tradai_automatic_screen');
      final settings = await settingsStoreIn(dir.path);
      final packs = await installedPackStore('${dir.path}/packs');
      listen = FakeListen();
      services = AppServices(
        tier: DeviceTier.standard,
        totalRamBytes: 4 * 1024 * 1024 * 1024,
        packsDir: '${dir.path}/packs',
        settings: settings,
        packs: packs,
        controller: ConversationController(
          settings: settings,
          packs: packs,
          audio: FakeAudio(),
          listenFactory: (_) async => listen,
          speakFactory: () async => FakeSpeak(),
        ),
        link: LinkService(discovery: FakeDiscovery(FakeNetwork())),
      );
    });
    addTearDown(() {
      services.dispose();
      dir.deleteSync(recursive: true);
    });
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) =>
            AppScope(services: services, child: child!),
        home: const ConversationScreen(),
      ),
    );
    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Automatic translation'));
    await tester.pumpAndSettle();
  }

  Future<void> emit(WidgetTester tester, ListenEvent event) async {
    listen.controller.add(event);
    await tester.pump();
    await tester.pump();
  }

  testWidgets('opens with the mappings and leaves the mode on back', (
    tester,
  ) async {
    await open(tester);
    expect(services.controller.automatic, isTrue);
    expect(find.text('Spanish'), findsNWidgets(2));
    expect(find.text('English'), findsNWidgets(2));
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(services.controller.automatic, isFalse);
  });

  testWidgets('takes three languages at most and keeps one', (tester) async {
    await open(tester);
    await tester.tap(find.text('Add a language'));
    await tester.pumpAndSettle();
    expect(services.settings.value.mappings, hasLength(3));
    expect(find.text('Add a language'), findsNothing);
    // French is not installed.
    expect(find.text('Language packs needed'), findsOneWidget);
    for (final name in ['French', 'English']) {
      await tester.tap(find.byTooltip('Remove $name'));
      await tester.pumpAndSettle();
    }
    expect(services.settings.value.mappings, [esEn]);
    await tester.tap(find.byTooltip('Remove Spanish'));
    await tester.pumpAndSettle();
    expect(services.settings.value.mappings, [esEn]);
  });

  testWidgets('shows the language heard, the turn, and other languages', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.byIcon(Icons.mic));
    await tester.pump();
    await tester.pump();
    await emit(tester, const ListenSpeechStarted());
    expect(find.text('Listening…'), findsOneWidget);
    await emit(tester, const ListenLanguage('es'));
    expect(find.text('Listening: Spanish…'), findsOneWidget);
    await emit(tester, const ListenFinal('Buenos días', 'es'));
    expect(find.text('Buenos días'), findsOneWidget);
    expect(find.text('Spanish → English'), findsOneWidget);
    await emit(tester, const ListenOtherLanguage('it'));
    expect(find.textContaining('sounded like Italian'), findsOneWidget);
    await tester.pump(ConversationController.hintDuration);
    expect(find.textContaining('sounded like Italian'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
}
