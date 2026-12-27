import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tradai/ui/packs_screen.dart';
import 'package:tradai/catalog/pack_store.dart';

import 'fake_packs.dart';
import 'fits.dart';

void main() => checkFits([
  FitCase('packs', () => const PacksScreen(), installed: false),
  FitCase('packs, installed', () => const PacksScreen()),
  FitCase(
    'packs, installed, details open',
    () => const PacksScreen(),
    open: (tester) async {
      for (final name in ['Details', 'Spanish']) {
        await tester.dragUntilVisible(
          find.widgetWithText(ExpansionTile, name).hitTestable(),
          find.byType(ListView),
          const Offset(0, -100),
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text(name).last);
        await tester.pumpAndSettle();
        await tester.tap(find.text(name).last);
        await tester.pumpAndSettle();
      }
    },
  ),
  FitCase(
    'packs, downloading',
    () => const PacksScreen(),
    packs: (packs) => packs.show(download: spanishDownload()),
  ),
  FitCase(
    'packs, waiting to reconnect',
    () => const PacksScreen(),
    packs: (packs) => packs.show(
      download: spanishDownload(
        stage: InstallStage.waiting,
        waitingFor: DownloadFailure.network,
      ),
    ),
  ),
  for (final failure in DownloadFailure.values)
    FitCase(
      'packs, stopped by ${failure.name}',
      () => const PacksScreen(),
      packs: (packs) => packs.show(failure: failure),
    ),
  FitCase(
    'packs, no space',
    () => const PacksScreen(),
    installed: false,
    open: (tester) async {
      const channel = MethodChannel('tradai/native');
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        channel,
        (call) async => call.method == 'freeBytes' ? 12345678 : null,
      );
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final button = find.byIcon(Icons.download);
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
    },
  ),
]);
