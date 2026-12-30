// The settings of how the app looks: the size of the newest translation, light
// or dark colours, and whether every text can be read in both.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tradai/app/app.dart';
import 'package:tradai/app/services.dart';
import 'package:tradai/conversation/conversation_controller.dart';
import 'package:tradai/core/storage/settings_store.dart';
import 'package:tradai/link/link_service.dart';
import 'package:tradai/pipeline/listen_worker.dart';
import 'package:tradai/ui/fitted_text.dart';
import 'package:tradai/ui/settings_screen.dart';

import '../conversation/fakes.dart';
import '../link/fakes.dart' show FakeDiscovery, FakeNetwork;

void main() {
  late AppServices services;
  late FakeListen listen;
  late FakeSpeak speak;

  Future<void> start(
    WidgetTester tester, {
    Brightness phone = Brightness.light,
    ThemeChoice theme = ThemeChoice.phone,
  }) async {
    await tester.runAsync(() async {
      final dir = Directory.systemTemp.createTempSync('tradai_display');
      addTearDown(() => dir.deleteSync(recursive: true));
      final settings = await settingsStoreIn(dir.path);
      await settings.update(settings.value.copyWith(theme: theme));
      final packs = await installedPackStore('${dir.path}/packs');
      listen = FakeListen();
      speak = FakeSpeak();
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
          speakFactory: () async => speak,
        ),
        link: LinkService(discovery: FakeDiscovery(FakeNetwork())),
      );
    });
    tester.view.physicalSize = const Size(360, 740) * 3;
    tester.view.devicePixelRatio = 3;
    tester.platformDispatcher.platformBrightnessTestValue = phone;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpWidget(TradaiApp(createServices: () async => services));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  Brightness shown(WidgetTester tester) =>
      Theme.of(tester.element(find.byType(Scaffold).first)).brightness;

  /// Somebody says something on top, which the app speaks to the bottom.
  Future<void> talk(WidgetTester tester) async {
    await services.controller.toggle(Side.top);
    await tester.pump();
    listen.controller.add(const ListenFinal('Está allí.', 'es'));
    await tester.pump();
    await tester.pump();
    speak
      ..sentence(0, 0, 'Está allí.', 'It is there.')
      ..audio(0, 0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  /// For animations that end while the microphone's goes on.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> openSettings(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Menu'));
    await settle(tester);
    await tester.tap(find.text('Settings'));
    await settle(tester);
    await tester.scrollUntilVisible(find.text('Light or dark'), 100);
    await tester.pump();
  }

  testWidgets('the colours follow the phone', (tester) async {
    await start(tester);
    expect(shown(tester), Brightness.light);
    expect(SystemChrome.latestStyle!.statusBarIconBrightness, Brightness.dark);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pumpAndSettle();
    expect(shown(tester), Brightness.dark);
    expect(SystemChrome.latestStyle!.statusBarIconBrightness, Brightness.light);
  });

  testWidgets('a setting overrides the phone, at once', (tester) async {
    await start(tester, phone: Brightness.dark);
    await openSettings(tester);
    expect(shown(tester), Brightness.dark);
    expect(find.text('Same as the phone'), findsOneWidget);
    await tester.tap(find.text('Light or dark'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();
    expect(services.settings.value.theme, ThemeChoice.light);
    expect(
      Theme.of(tester.element(find.byType(SettingsScreen))).brightness,
      Brightness.light,
    );
  });

  testWidgets('a larger text size enlarges the newest translation', (
    tester,
  ) async {
    await start(tester);
    await talk(tester);
    double size() => tester
        .widget<Text>(
          find.descendant(
            of: find.byType(FittedText),
            matching: find.text('It is there.'),
          ),
        )
        .style!
        .fontSize!;
    final normal = size();
    await openSettings(tester);
    final example = find.text('The translation is this large.');
    // The settings were scrolled past it, to the colours below.
    await tester.scrollUntilVisible(example, -100);
    await tester.pump();
    expect(tester.widget<Text>(example).style!.fontSize, normal);
    final largest = find.bySemanticsLabel('Very large');
    await tester.ensureVisible(largest);
    await settle(tester);
    await tester.tap(largest);
    await settle(tester);
    expect(services.settings.value.textSize, TextSize.largest);
    expect(tester.widget<Text>(example).style!.fontSize, greaterThan(normal));
    await tester.pageBack();
    await settle(tester);
    expect(size(), closeTo(normal * TextSize.largest.factor, 0.01));
  });

  for (final brightness in Brightness.values) {
    testWidgets('every text can be read in ${brightness.name} colours', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await start(tester, phone: brightness);
      Future<void> check(String what) async {
        await expectLater(
          tester,
          meetsGuideline(textContrastGuideline),
          reason: what,
        );
      }

      await check('nothing said');
      await talk(tester);
      await check('speaking');
      await tester.tap(find.byIcon(Icons.menu));
      await settle(tester);
      await check('menu');
      await tester.tap(find.text('Settings'));
      await settle(tester);
      await check('settings');
      semantics.dispose();
    });
  }
}
