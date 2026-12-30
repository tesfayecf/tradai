import 'dart:io';
import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tradai/app/app.dart';
import 'package:tradai/app/services.dart';
import 'package:tradai/conversation/conversation_controller.dart';
import 'package:tradai/core/storage/settings_store.dart';
import 'package:tradai/link/link_service.dart';

import '../conversation/fakes.dart';
import '../link/fakes.dart' show FakeDiscovery, FakeNetwork;

void main() {
  late Directory dir;
  late AppServices services;

  /// Starts the whole app on the phone's language [locale], with the
  /// interface language [setting] in the settings file.
  Future<void> startApp(
    WidgetTester tester, {
    required Locale locale,
    String setting = phoneInterfaceLanguage,
  }) async {
    tester.platformDispatcher.localeTestValue = locale;
    addTearDown(tester.platformDispatcher.clearLocaleTestValue);
    await tester.runAsync(() async {
      dir = Directory.systemTemp.createTempSync('tradai_interface_test');
      final settings = await settingsStoreIn(dir.path);
      await settings.update(
        settings.value.copyWith(interfaceLanguage: setting),
      );
      final packs = await installedPackStore('${dir.path}/packs');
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
          listenFactory: (_) async => FakeListen(),
          speakFactory: () async => FakeSpeak(),
        ),
        link: LinkService(discovery: FakeDiscovery(FakeNetwork())),
      );
    });
    await tester.pumpWidget(TradaiApp(createServices: () async => services));
    await tester.pump();
  }

  tearDown(() => dir.deleteSync(recursive: true));

  testWidgets('the interface follows a phone in a language of the app', (
    tester,
  ) async {
    await startApp(tester, locale: const Locale('es', 'ES'));

    expect(find.byTooltip('Intercambiar idiomas'), findsOneWidget);
    expect(find.byTooltip('Swap languages'), findsNothing);
    // The panels keep speaking their own language.
    expect(find.text('Toca para hablar'), findsOneWidget);
    expect(find.text('Tap to speak'), findsOneWidget);
  });

  testWidgets('the interface is English on any other phone', (tester) async {
    await startApp(tester, locale: const Locale('ja', 'JP'));

    expect(find.byTooltip('Swap languages'), findsOneWidget);
    expect(find.byTooltip('Intercambiar idiomas'), findsNothing);
  });

  testWidgets('the interface changes with the language of the phone', (
    tester,
  ) async {
    await startApp(tester, locale: const Locale('en', 'US'));
    expect(find.byTooltip('Swap languages'), findsOneWidget);

    tester.platformDispatcher.localeTestValue = const Locale('fr', 'FR');
    await tester.pump();

    expect(find.byTooltip('Inverser les langues'), findsOneWidget);
    expect(find.byTooltip('Swap languages'), findsNothing);
  });

  testWidgets('a language chosen in the settings overrides the phone', (
    tester,
  ) async {
    await startApp(tester, locale: const Locale('es'), setting: 'sk');

    expect(find.byTooltip('Vymeniť jazyky'), findsOneWidget);
    expect(find.byTooltip('Intercambiar idiomas'), findsNothing);
  });

  testWidgets('choosing the interface language in the settings changes the '
      'screen at once', (tester) async {
    await startApp(tester, locale: const Locale('en', 'US'));
    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();

    expect(find.text('Interface language'), findsOneWidget);
    expect(find.text("Phone's language"), findsOneWidget);

    await tester.tap(find.text('Interface language'));
    await tester.pumpAndSettle();
    // The phone's language and the six languages, each in its own name.
    expect(find.text("Phone's language"), findsNWidgets(2));
    expect(find.text('Deutsch'), findsWidgets);
    await tester.tap(find.text('Deutsch').last);
    await tester.pumpAndSettle();

    expect(services.settings.value.interfaceLanguage, 'de');
    expect(find.text('Einstellungen'), findsOneWidget);
    expect(find.text('Sprache der Oberfläche'), findsOneWidget);
    expect(find.text('Settings'), findsNothing);

    // Back to the phone's language, which is English here.
    await tester.tap(find.text('Sprache der Oberfläche'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sprache des Handys').last);
    await tester.pumpAndSettle();

    expect(services.settings.value.interfaceLanguage, phoneInterfaceLanguage);
    expect(find.text('Settings'), findsOneWidget);
  });
}
