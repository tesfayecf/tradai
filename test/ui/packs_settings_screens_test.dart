import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/catalog/catalog.dart' show VoiceGender;
import 'package:material_ui/material_ui.dart';
import 'package:tradai/app/licences.dart';
import 'package:tradai/app/services.dart';
import 'package:tradai/conversation/conversation_controller.dart';
import 'package:tradai/core/platform/native_bridge.dart';
import 'package:tradai/core/storage/settings_store.dart';
import 'package:tradai/link/link_service.dart';
import 'package:tradai/ui/packs_screen.dart';
import 'package:tradai/ui/settings_screen.dart';

import '../conversation/fakes.dart';
import '../link/fakes.dart' show FakeDiscovery, FakeNetwork;

Finder nemotronSwitch() => find.ancestor(
  of: find.textContaining('Nemotron'),
  matching: find.byType(SwitchListTile),
);

void main() {
  late Directory dir;
  late AppServices services;

  Future<void> setUpServices(WidgetTester tester, DeviceTier tier) {
    return tester.runAsync(() async {
      dir = Directory.systemTemp.createTempSync('tradai_screens_test');
      final settings = await settingsStoreIn(dir.path);
      final packs = await installedPackStore('${dir.path}/packs');
      services = AppServices(
        tier: tier,
        totalRamBytes: 8 * 1024 * 1024 * 1024,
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
  }

  Future<void> pumpScreen(WidgetTester tester, Widget screen) {
    // A tall screen, so the lazy list builds every section.
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    return tester.pumpWidget(
      MaterialApp(
        home: AppScope(services: services, child: screen),
      ),
    );
  }

  tearDown(() {
    services.link.dispose();
    services.controller.dispose();
    services.packs.dispose();
    services.settings.dispose();
    dir.deleteSync(recursive: true);
  });

  testWidgets('packs screen lists the needed packs and the path', (
    tester,
  ) async {
    await setUpServices(tester, DeviceTier.standard);
    await pumpScreen(tester, const PacksScreen());

    expect(find.text('Language packs'), findsOneWidget);
    expect(find.text('Needed for Spanish ↔ English'), findsOneWidget);
    expect(find.text('Installed'), findsWidgets);
    expect(find.text('All installed'), findsOneWidget);
    expect(find.textContaining('tool/fetch_packs.dart'), findsOneWidget);
    expect(find.textContaining('adb'), findsNothing);
    expect(find.text('Import from a folder'), findsOneWidget);
  });

  group('import from a folder', () {
    const channel = MethodChannel('tradai/native');
    const events = EventChannel('tradai/import');

    void mockImport(WidgetTester tester, Future<Object?> Function() handler) {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        (call) => handler(),
      );
      tester.binding.defaultBinaryMessenger.setMockStreamHandler(
        events,
        MockStreamHandler.inline(onListen: (arguments, sink) {}),
      );
      addTearDown(() {
        tester.binding.defaultBinaryMessenger
          ..setMockMethodCallHandler(channel, null)
          ..setMockStreamHandler(events, null);
      });
    }

    testWidgets('shows the number of imported packs', (tester) async {
      await setUpServices(tester, DeviceTier.standard);
      mockImport(tester, () async => {'packs': 2, 'files': 9, 'bytes': 1000});
      await pumpScreen(tester, PacksScreen(bridge: NativeBridge()));

      await tester.tap(find.text('Import from a folder'));
      await tester.pumpAndSettle();

      expect(find.text('Imported 2 packs'), findsOneWidget);
    });

    testWidgets('is silent when the picker is cancelled', (tester) async {
      await setUpServices(tester, DeviceTier.standard);
      mockImport(tester, () async => null);
      await pumpScreen(tester, PacksScreen(bridge: NativeBridge()));

      await tester.tap(find.text('Import from a folder'));
      await tester.pumpAndSettle();

      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('shows the error and disables the button while copying', (
      tester,
    ) async {
      await setUpServices(tester, DeviceTier.standard);
      final done = Completer<Object?>();
      mockImport(tester, () => done.future);
      await pumpScreen(tester, PacksScreen(bridge: NativeBridge()));

      await tester.tap(find.text('Import from a folder'));
      await tester.pump();
      expect(find.text('Copying… 0 MB'), findsOneWidget);
      expect(
        tester
            .widget<OutlinedButton>(find.byType(OutlinedButton).last)
            .onPressed,
        isNull,
      );

      done.completeError(
        PlatformException(code: 'IMPORT_FAILED', message: 'Disk full'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Import failed: Disk full'), findsOneWidget);
      expect(find.textContaining('Copying'), findsNothing);
    });
  });

  testWidgets('packs screen marks Nemotron as 6 GB+ and disabled', (
    tester,
  ) async {
    await setUpServices(tester, DeviceTier.standard);
    await pumpScreen(tester, const PacksScreen());

    await tester.tap(find.text('All packs'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.textContaining('Nemotron'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.textContaining('6 GB+ phones'), findsOneWidget);
    final tile = tester.widget<ListTile>(
      find.ancestor(
        of: find.textContaining('Nemotron'),
        matching: find.byType(ListTile),
      ),
    );
    expect(tile.enabled, isFalse);
  });

  testWidgets('settings screen disables Nemotron on the standard tier', (
    tester,
  ) async {
    await setUpServices(tester, DeviceTier.standard);
    await pumpScreen(tester, const SettingsScreen());

    final tile = tester.widget<SwitchListTile>(nemotronSwitch());
    expect(tile.onChanged, isNull);
    expect(find.textContaining('8.0 GB RAM, standard tier'), findsOneWidget);
    expect(find.byType(Slider), findsOneWidget);
    expect(find.text('Licences'), findsOneWidget);
  });

  testWidgets('settings screen copies the source code address', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await setUpServices(tester, DeviceTier.standard);
    await pumpScreen(tester, const SettingsScreen());

    expect(find.text(sourceCodeUrl), findsOneWidget);
    await tester.tap(find.text('Source code'));
    await tester.pump();
    expect(copied, sourceCodeUrl);
    expect(find.text('Address copied'), findsOneWidget);
  });

  testWidgets('settings screen enables Nemotron on the high tier', (
    tester,
  ) async {
    await setUpServices(tester, DeviceTier.high);
    await pumpScreen(tester, const SettingsScreen());

    final tile = tester.widget<SwitchListTile>(nemotronSwitch());
    expect(tile.onChanged, isNotNull);
    expect(find.textContaining('8.0 GB RAM, high tier'), findsOneWidget);
  });

  testWidgets('settings screen picks a language from a list', (tester) async {
    await setUpServices(tester, DeviceTier.standard);
    await pumpScreen(tester, const SettingsScreen());
    final settings = AppScope.of(tester.element(find.byType(SettingsScreen)))
        .settings;

    await tester.tap(find.text('Bottom language'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Deutsch'));
    await tester.pumpAndSettle();

    expect(settings.value.bottomLanguage, 'de');
    expect(find.text('Deutsch'), findsOneWidget);
  });

  testWidgets('settings screen changes hands-free and the pause', (
    tester,
  ) async {
    await setUpServices(tester, DeviceTier.standard);
    await pumpScreen(tester, const SettingsScreen());
    final settings = AppScope.of(tester.element(find.byType(SettingsScreen)))
        .settings;
    expect(settings.value.handsFree, isTrue);
    expect(settings.value.pause, PauseLength.normal);

    await tester.tap(find.text('Hands-free turn-taking'));
    await tester.pump();
    expect(settings.value.handsFree, isFalse);

    await tester.tap(find.text('Long'));
    await tester.pump();
    expect(settings.value.pause, PauseLength.long);
    expect(find.text('1.3 s'), findsOneWidget);
  });

  testWidgets('settings screen chooses a female or a male voice', (
    tester,
  ) async {
    await setUpServices(tester, DeviceTier.standard);
    await pumpScreen(tester, const SettingsScreen());
    final settings = AppScope.of(tester.element(find.byType(SettingsScreen)))
        .settings;
    expect(settings.value.voice, VoiceGender.female);

    await tester.ensureVisible(find.text('Male'));
    await tester.tap(find.text('Male'));
    await tester.pump();
    expect(settings.value.voice, VoiceGender.male);
  });
}
