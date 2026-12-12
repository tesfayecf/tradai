import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tradai/core/platform/native_bridge.dart';
import 'package:tradai/ui/download_advice.dart';

void main() {
  const channel = MethodChannel('tradai/native');
  final started = <int>[];

  /// A button that asks [confirmLargeDownload] about [bytes] and, when it
  /// says yes, records that the download started.
  Future<void> pump(
    WidgetTester tester, {
    required int bytes,
    required Future<Object?> Function() platform,
  }) {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (call) => platform(),
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    started.clear();
    return tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                final go = await confirmLargeDownload(
                  context,
                  bridge: NativeBridge(),
                  bytes: bytes,
                  size: '${bytes ~/ 1000000} MB',
                );
                if (go) started.add(bytes);
              },
              child: const Text('go'),
            ),
          ),
        ),
      ),
    );
  }

  const big = 412 * 1000000;

  test('the threshold is 50 MB', () => expect(largeDownloadBytes, 50000000));

  testWidgets('a small download starts without asking the platform', (
    tester,
  ) async {
    var asked = false;
    await pump(
      tester,
      bytes: largeDownloadBytes - 1,
      platform: () async {
        asked = true;
        return false;
      },
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();

    expect(asked, isFalse);
    expect(started, hasLength(1));
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('a large download on an unmetered network just starts', (
    tester,
  ) async {
    await pump(tester, bytes: big, platform: () async => true);
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();

    expect(started, hasLength(1));
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('a large download on a metered network asks first', (
    tester,
  ) async {
    await pump(tester, bytes: big, platform: () async => false);
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();

    expect(started, isEmpty);
    expect(
      find.text(
        'This is about 412 MB. Use Wi-Fi to avoid mobile data charges.',
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(started, isEmpty);
    expect(find.byType(AlertDialog), findsNothing);

    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Download anyway'));
    await tester.pumpAndSettle();
    expect(started, hasLength(1));
  });

  testWidgets('an unknown network gets softer advice and never blocks', (
    tester,
  ) async {
    for (final platform in <Future<Object?> Function()>[
      () async => null,
      () async => throw PlatformException(code: 'x'),
    ]) {
      await pump(tester, bytes: big, platform: platform);
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();

      expect(started, hasLength(1));
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.textContaining('Wi-Fi is recommended'), findsOneWidget);
      expect(find.textContaining('Use Wi-Fi to avoid'), findsNothing);
    }
  });
}
