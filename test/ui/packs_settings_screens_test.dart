import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tradai/app/licences.dart';
import 'package:tradai/app/services.dart';
import 'package:tradai/catalog/catalog.dart';
import 'package:tradai/catalog/pack_store.dart';
import 'package:tradai/conversation/conversation_controller.dart';
import 'package:tradai/core/platform/native_bridge.dart';
import 'package:tradai/core/storage/settings_store.dart';
import 'package:tradai/link/link_service.dart';
import 'package:tradai/ui/download_advice.dart';
import 'package:tradai/ui/download_texts.dart';
import 'package:tradai/ui/pack_names.dart' show languageOfPack;
import 'package:tradai/ui/packs_screen.dart';
import 'package:tradai/ui/settings_screen.dart';
import 'package:tradai/ui/strings/app_strings.dart';

import '../conversation/fakes.dart';
import '../link/fakes.dart' show FakeDiscovery, FakeNetwork;
import 'fake_packs.dart';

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

  group('what the conversation needs', () {
    const channel = MethodChannel('tradai/native');

    /// Answers the phone's questions; [replies] by method.
    void mockPhone(WidgetTester tester, Map<String, Object?> replies) {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        (call) async => replies[call.method],
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
    }

    /// Services whose packs are not installed, with a download to steer.
    Future<FakePackStore> setUpMissing(WidgetTester tester) async {
      late FakePackStore packs;
      await tester.runAsync(() async {
        dir = Directory.systemTemp.createTempSync('tradai_screens_test');
        final settings = await settingsStoreIn(dir.path);
        packs = FakePackStore('${dir.path}/packs');
        await packs.load();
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
      return packs;
    }

    testWidgets('is said in plain words, without names of models', (
      tester,
    ) async {
      await setUpMissing(tester);
      await pumpScreen(tester, const PacksScreen());

      expect(find.text('Language packs'), findsOneWidget);
      expect(find.text('Spanish ↔ English'), findsOneWidget);
      expect(find.text('Spanish'), findsOneWidget);
      expect(find.text('English'), findsOneWidget);
      expect(find.text('Listening · Voice'), findsNWidgets(2));
      expect(find.text('Translation'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle), findsNothing);
      expect(find.text('Download (515 MB)'), findsOneWidget);
      expect(find.textContaining('Silero'), findsNothing);
      expect(find.textContaining('asr-'), findsNothing);
      // The way without internet stays in sight, its help one tap away.
      expect(find.text('Import from a folder'), findsOneWidget);
      expect(find.textContaining('tool/fetch_packs.dart'), findsNothing);
      await tester.tap(find.byTooltip('Without internet'));
      await tester.pumpAndSettle();
      expect(find.textContaining('tool/fetch_packs.dart'), findsOneWidget);
    });

    testWidgets('in the automatic mode is what its languages need', (
      tester,
    ) async {
      final packs = await setUpMissing(tester);
      mockPhone(tester, {'isUnmetered': true});
      await tester.runAsync(services.controller.startAutomatic);
      await pumpScreen(tester, PacksScreen(bridge: NativeBridge()));
      final needed = services.controller.requiredPacks();
      expect(needed.map((p) => p.id), contains(languageIdPackId));

      expect(find.text('Automatic translation'), findsOneWidget);
      expect(find.text('Spanish'), findsOneWidget);
      expect(find.text('English'), findsOneWidget);
      await tester.tap(
        find.text(
          'Download (${megabytes(needed.fold(0, (s, p) => s + p.downloadBytes))})',
        ),
      );
      await tester.pumpAndSettle();
      expect(packs.calls, ['installAll ${needed.length}']);
    });

    testWidgets('of a linked phone is its own language and one direction', (
      tester,
    ) async {
      await setUpMissing(tester);
      final partner = FakePartner(partnerLanguage: 'fr');
      await tester.runAsync(() => services.controller.startLinked(partner));
      await pumpScreen(tester, const PacksScreen());

      // The partner's language is not one this phone listens to or speaks.
      expect(find.text('French → English'), findsOneWidget);
      expect(find.text('English'), findsOneWidget);
      expect(find.text('French'), findsNothing);
      expect(find.text('Translation'), findsOneWidget);
      final needed = services.controller.requiredPacks();
      expect(
        needed.map((p) => p.id),
        unorderedEquals([vadPackId, 'asr-en-2', 'voice-en-3', 'mt-fr-en']),
      );
      expect(
        find.text(
          'Download (${megabytes(needed.fold(0, (s, p) => s + p.downloadBytes))})',
        ),
        findsOneWidget,
      );
    });

    testWidgets('one button downloads all of it', (tester) async {
      final packs = await setUpMissing(tester);
      mockPhone(tester, {'isUnmetered': true, 'freeBytes': 5000000000});
      await pumpScreen(tester, PacksScreen(bridge: NativeBridge()));

      await tester.tap(find.text('Download (515 MB)'));
      await tester.pumpAndSettle();
      expect(packs.calls, ['installAll 7']);
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('is not downloaded without room for it, and the message says '
        'how much is missing', (tester) async {
      final packs = await setUpMissing(tester);
      mockPhone(tester, {'isUnmetered': true, 'freeBytes': 400000000});
      await pumpScreen(tester, PacksScreen(bridge: NativeBridge()));
      // 515 MB, some files twice while they are unpacked, and the reserve.
      final needed =
          packs.needs(services.controller.requiredPacks()).space +
          spaceReserveBytes;

      await tester.tap(find.text('Download (515 MB)'));
      await tester.pumpAndSettle();
      expect(find.text('Not enough space'), findsOneWidget);
      expect(
        find.textContaining(
          'This needs ${megabytes(needed)} of free space. Free up '
          '${megabytes(needed - 400000000)} more',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Dismiss'));
      await tester.pumpAndSettle();
      expect(packs.calls, isEmpty);
    });

    testWidgets('is downloaded when the phone does not know its free space', (
      tester,
    ) async {
      final packs = await setUpMissing(tester);
      mockPhone(tester, {'isUnmetered': true});
      await pumpScreen(tester, PacksScreen(bridge: NativeBridge()));
      await tester.tap(find.text('Download (515 MB)'));
      await tester.pumpAndSettle();
      expect(packs.calls, ['installAll 7']);
    });

    testWidgets('one bar shows the download, with the time left', (
      tester,
    ) async {
      final packs = await setUpMissing(tester);
      await pumpScreen(tester, const PacksScreen());
      packs.show(download: spanishDownload());
      await tester.pump();

      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(find.text('212 MB of 515 MB'), findsOneWidget);
      expect(find.text('About 3 min left'), findsOneWidget);
      expect(find.textContaining('Download ('), findsNothing);

      packs.show(
        download: spanishDownload(timeLeft: const Duration(seconds: 40)),
      );
      await tester.pump();
      expect(find.text('Less than a minute left'), findsOneWidget);

      packs.show(download: spanishDownload(stage: InstallStage.unpacking));
      await tester.pump();
      expect(find.text('Preparing the files…'), findsOneWidget);

      await tester.tap(find.text('Pause'));
      expect(packs.calls, ['cancel']);
    });

    testWidgets('says that it goes on in the background only when the phone '
        'allows it', (tester) async {
      final packs = await setUpMissing(tester);
      final bridge = NativeBridge();
      await pumpScreen(tester, PacksScreen(bridge: bridge));
      packs.show(download: spanishDownload());
      await tester.pump();
      const text = 'You can use other apps meanwhile.';
      expect(find.text(text), findsNothing);

      mockPhone(tester, {'showDownload': true});
      await bridge.showDownload(title: '', text: '', percent: 1, active: true);
      await tester.pump();
      expect(find.text(text), findsOneWidget);
    });

    testWidgets('a dropped connection says that it goes on by itself', (
      tester,
    ) async {
      final packs = await setUpMissing(tester);
      await pumpScreen(tester, const PacksScreen());
      packs.show(
        download: spanishDownload(
          stage: InstallStage.waiting,
          waitingFor: DownloadFailure.network,
        ),
      );
      await tester.pump();

      expect(find.textContaining('No connection.'), findsOneWidget);
      expect(find.textContaining(' left'), findsNothing);
      await tester.tap(find.text('Try now'));
      expect(packs.calls, ['retryNow']);
    });

    testWidgets('a download that stopped says why, in the language of the '
        'interface', (tester) async {
      final packs = await setUpMissing(tester);
      await pumpScreen(tester, const PacksScreen());
      final strings = AppStrings.forLanguage('en');
      for (final failure in DownloadFailure.values) {
        packs.show(failure: failure);
        await tester.pump();
        expect(find.text(failureText(strings, failure)), findsOneWidget);
        expect(find.text('Download (515 MB)'), findsOneWidget);
      }
    });

    testWidgets('an unfinished download goes on with what is left', (
      tester,
    ) async {
      final packs = await setUpMissing(tester);
      final pack = services.controller.requiredPacks().firstWhere(
        (p) => p.id == spanishAsrPackId,
      );
      final encoder = pack.sources.first as FileSource;
      await tester.runAsync(() async {
        // A file of which 100 MB arrived.
        File('${dir.path}/packs/${pack.id}/${encoder.path}.part')
          ..createSync(recursive: true)
          ..openSync(mode: FileMode.write).truncateSync(100000000);
      });
      await pumpScreen(tester, const PacksScreen());
      expect(find.text('Continue (415 MB left)'), findsOneWidget);
      expect(packs.diskUsage(pack.id), 100000000);
    });

    testWidgets('once it is there, one tap leads back to the conversation', (
      tester,
    ) async {
      await setUpServices(tester, DeviceTier.standard);
      await pumpScreen(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) =>
                    AppScope(services: services, child: const PacksScreen()),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('Ready to use offline.'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle), findsNWidgets(3));
      await tester.tap(find.text('Start talking'));
      await tester.pumpAndSettle();
      expect(find.byType(PacksScreen), findsNothing);
    });
  });

  group('no longer used packs', () {
    /// An installed pack folder the catalog does not offer.
    Future<void> addLegacy(WidgetTester tester, String id, int bytes) async {
      final folder = Directory('${dir.path}/packs/$id')
        ..createSync(recursive: true);
      File('${folder.path}/model.onnx').writeAsBytesSync(List.filled(bytes, 1));
      File('${folder.path}/.installed').writeAsStringSync('');
      await tester.runAsync(services.packs.load);
    }

    /// Lets the deletion running on real I/O finish, until [left] are left.
    Future<void> settleDeletion(WidgetTester tester, int left) async {
      for (var i = 0; i < 200; i++) {
        if (services.packs.obsolete.length == left) return;
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
    }

    testWidgets('are absent when there are none', (tester) async {
      await setUpServices(tester, DeviceTier.standard);
      await pumpScreen(tester, const PacksScreen());

      expect(find.text('No longer used'), findsNothing);
    });

    testWidgets('are listed with their size and removed one by one', (
      tester,
    ) async {
      await setUpServices(tester, DeviceTier.standard);
      await addLegacy(tester, 'voice-sk', 3000000);
      await addLegacy(tester, 'voice-fr', 1500000);
      await pumpScreen(tester, const PacksScreen());

      expect(find.text('No longer used'), findsOneWidget);
      expect(find.text('voice-sk'), findsOneWidget);
      expect(
        find.descendant(
          of: find.widgetWithText(ListTile, 'voice-sk'),
          matching: find.text('3 MB'),
        ),
        findsOneWidget,
      );
      expect(find.text('Remove all (frees 5 MB)'), findsOneWidget);

      await tester.tap(
        find.descendant(
          of: find.widgetWithText(ListTile, 'voice-sk'),
          matching: find.byIcon(Icons.delete_outline),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Delete voice-sk?'), findsOneWidget);
      expect(find.text('This frees 3 MB.'), findsOneWidget);
      await tester.tap(find.text('Delete').last);
      await settleDeletion(tester, 1);
      await tester.pumpAndSettle();

      expect(find.text('voice-sk'), findsNothing);
      expect(find.text('voice-fr'), findsOneWidget);
      expect(Directory('${dir.path}/packs/voice-sk').existsSync(), isFalse);
      expect(Directory('${dir.path}/packs/voice-fr').existsSync(), isTrue);
    });

    testWidgets('are all removed by one button after a confirmation', (
      tester,
    ) async {
      await setUpServices(tester, DeviceTier.standard);
      await addLegacy(tester, 'voice-sk', 3000000);
      await addLegacy(tester, 'voice-fr', 1500000);
      await pumpScreen(tester, const PacksScreen());

      await tester.tap(find.text('Remove all (frees 5 MB)'));
      await tester.pumpAndSettle();
      expect(find.text('Remove all unused packs?'), findsOneWidget);

      // Cancelling deletes nothing.
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(Directory('${dir.path}/packs/voice-sk').existsSync(), isTrue);

      await tester.tap(find.text('Remove all (frees 5 MB)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete').last);
      await settleDeletion(tester, 0);
      await tester.pumpAndSettle();

      expect(find.text('No longer used'), findsNothing);
      expect(Directory('${dir.path}/packs/voice-sk').existsSync(), isFalse);
      expect(Directory('${dir.path}/packs/voice-fr').existsSync(), isFalse);
      // The packs the conversation needs are still there.
      expect(find.text('Ready to use offline.'), findsOneWidget);
    });
  });

  group('download advice', () {
    const channel = MethodChannel('tradai/native');

    testWidgets('a metered network asks before the download', (tester) async {
      await setUpServices(tester, DeviceTier.standard);
      // The biggest pack the conversation needs is above the threshold;
      // deleting it makes it missing.
      final biggest = services.controller.requiredPacks().reduce(
        (a, b) => a.downloadBytes >= b.downloadBytes ? a : b,
      );
      expect(biggest.downloadBytes, greaterThan(largeDownloadBytes));
      await tester.runAsync(() => services.packs.remove(biggest.id));
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        (call) async => call.method == 'isUnmetered' ? false : null,
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
      await pumpScreen(tester, PacksScreen(bridge: NativeBridge()));

      await tester.tap(find.textContaining('Download ('));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Use Wi-Fi to avoid mobile data'),
        findsOneWidget,
      );
      expect(find.text('Download anyway'), findsOneWidget);

      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();
      expect(services.packs.busy, isFalse);
      expect(find.byType(AlertDialog), findsNothing);
    });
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
        PlatformException(code: 'IMPORT_NO_SPACE', message: 'ENOSPC'),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Import failed: The phone is full. Free up some space, then '
          'continue.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Copying'), findsNothing);
    });
  });

  group('details', () {
    Future<void> open(WidgetTester tester, String group) async {
      await tester.tap(find.text('Details'));
      await tester.pumpAndSettle();
      final tile = find.widgetWithText(ExpansionTile, group).last;
      await tester.ensureVisible(tile);
      await tester.pumpAndSettle();
      await tester.tap(find.text(group).last);
      await tester.pumpAndSettle();
    }

    testWidgets('hold every pack once, under its language', (tester) async {
      await setUpServices(tester, DeviceTier.standard);
      final byLanguage = <String?, List<String>>{};
      for (final pack in Catalog.packs.values) {
        (byLanguage[languageOfPack(pack)] ??= []).add(pack.id);
      }
      expect(byLanguage[null], [
        vadPackId,
        languageIdPackId,
        russianUkrainianAsrPackId,
        nemotronPackId,
      ]);
      expect(
        byLanguage['en'],
        unorderedEquals([englishAsrPackId, 'voice-en-3', 'voice-en-male-2']),
      );
      for (final language in Catalog.languages) {
        expect(
          byLanguage[language.code],
          language.asrPackId == russianUkrainianAsrPackId
              ? isNot(contains(language.asrPackId))
              : contains(language.asrPackId),
          reason: language.code,
        );
      }

      await pumpScreen(tester, const PacksScreen());
      await tester.tap(find.text('Details'));
      await tester.pumpAndSettle();
      // The languages in use come first.
      final titles = [
        for (final tile in tester.widgetList<ExpansionTile>(
          find.byType(ExpansionTile),
        ))
          (tile.title as Text).data,
      ];
      expect(titles.take(3), ['Details', 'Spanish', 'English']);
      expect(titles.last, 'For all languages');
      expect(titles, hasLength(12));
      expect(find.text('Not on this phone'), findsNWidgets(8));
    });

    testWidgets('say which languages share a recognizer', (tester) async {
      await setUpServices(tester, DeviceTier.standard);
      await pumpScreen(tester, const PacksScreen());
      await open(tester, 'For all languages');
      expect(find.text('Listening: Russian, Ukrainian'), findsOneWidget);
    });

    testWidgets('name what a pack does and show its technical name', (
      tester,
    ) async {
      await setUpServices(tester, DeviceTier.standard);
      await pumpScreen(tester, const PacksScreen());
      await open(tester, 'English');
      expect(find.text('Voice: Female'), findsOneWidget);
      expect(find.text('Voice: Male'), findsOneWidget);
      expect(
        find.textContaining(englishAsrPackId, findRichText: true),
        findsOneWidget,
      );
    });

    testWidgets('delete one pack, or a whole language', (tester) async {
      await setUpServices(tester, DeviceTier.standard);
      await pumpScreen(tester, const PacksScreen());
      await open(tester, 'Spanish');
      final all = [
        for (final pack in Catalog.packs.values)
          if (languageOfPack(pack) == 'es' &&
              services.packs.isInstalled(pack.id))
            pack.id,
      ];
      expect(all, hasLength(4));

      Future<void> settle(bool Function() done) async {
        for (var i = 0; i < 200 && !done(); i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 5)),
          );
          await tester.pump();
        }
        await tester.pumpAndSettle();
      }

      final listeningDelete = find.descendant(
        of: find.widgetWithText(ListTile, 'Listening'),
        matching: find.byTooltip('Delete'),
      );
      await tester.ensureVisible(listeningDelete);
      await tester.pumpAndSettle();
      await tester.tap(listeningDelete);
      await tester.pumpAndSettle();
      expect(find.text('Delete Spanish: Listening?'), findsOneWidget);
      await tester.tap(find.text('Delete'));
      await settle(() => !services.packs.isInstalled(spanishAsrPackId));
      expect(services.packs.isInstalled(spanishAsrPackId), isFalse);
      expect(services.packs.isInstalled('voice-es-3'), isTrue);

      await tester.tap(find.textContaining('Remove all (frees '));
      await tester.pumpAndSettle();
      expect(find.text('Delete Spanish?'), findsOneWidget);
      await tester.tap(find.text('Delete'));
      await settle(() => !all.any(services.packs.isInstalled));
      expect(all.any(services.packs.isInstalled), isFalse);
      expect(services.packs.isInstalled(englishAsrPackId), isTrue);
    });

    testWidgets('mark Nemotron as 6 GB+ and do not offer it to a small '
        'phone', (tester) async {
      await setUpServices(tester, DeviceTier.standard);
      await pumpScreen(tester, const PacksScreen());
      await open(tester, 'For all languages');
      final tile = find.ancestor(
        of: find.textContaining('6 GB+ phones', findRichText: true),
        matching: find.byType(ListTile),
      );
      expect(tester.widget<ListTile>(tile).enabled, isFalse);
      expect(
        find.descendant(of: tile, matching: find.byType(IconButton)),
        findsNothing,
      );
    });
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
