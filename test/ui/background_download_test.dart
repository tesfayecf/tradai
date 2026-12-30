import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/catalog/catalog.dart';
import 'package:tradai/catalog/pack_store.dart';
import 'package:tradai/core/platform/native_bridge.dart';
import 'package:tradai/ui/background_download.dart';
import 'package:tradai/ui/strings/app_strings.dart';

import 'fake_packs.dart';

void main() {
  const channel = MethodChannel('tradai/native');
  final strings = AppStrings.forLanguage('en');
  late Directory dir;
  late FakePackStore store;
  late NativeBridge bridge;
  late List<MethodCall> calls;
  Object? Function(MethodCall call)? reply;

  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    dir = Directory.systemTemp.createTempSync('background_download');
    store = FakePackStore(dir.path);
    bridge = NativeBridge();
    calls = [];
    reply = (call) => call.method == 'showDownload' ? true : null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return reply!(call);
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    store.dispose();
    dir.deleteSync(recursive: true);
  });

  /// Starts a download that ends when the returned completer does.
  (Completer<void>, Future<void>) start({List<ModelPack> packs = const []}) {
    final end = Completer<void>();
    final done = BackgroundDownload(
      store: store,
      packs: packs,
      bridge: bridge,
      strings: strings,
    ).during(() => end.future);
    return (end, done);
  }

  Map<Object?, Object?> shown() =>
      calls.lastWhere((c) => c.method == 'showDownload').arguments as Map;

  testWidgets('shows the download in a notification, once a second at '
      'most', (tester) async {
    final (end, done) = start();
    store.show(download: spanishDownload());
    await tester.pump();
    expect(shown(), {
      'title': 'Downloading languages',
      'text': '212 MB of 515 MB · About 3 min left',
      'percent': 41,
      'active': true,
    });
    expect(bridge.downloadInBackground.value, isTrue);

    // Many changes within a second make one update, with the last state.
    for (var mb = 213; mb <= 220; mb++) {
      store.show(download: spanishDownload(received: mb * 1000000));
    }
    await tester.pump(const Duration(milliseconds: 500));
    expect(calls, hasLength(1));
    await tester.pump(const Duration(milliseconds: 600));
    expect(calls, hasLength(2));
    expect(shown()['text'], startsWith('220 MB'));

    // Nothing new, nothing sent.
    await tester.pump(const Duration(seconds: 3));
    expect(calls, hasLength(2));

    store.show(
      download: spanishDownload(
        stage: InstallStage.waiting,
        waitingFor: DownloadFailure.network,
      ),
    );
    await tester.pump();
    expect(shown()['text'], strings.waitingForNetwork);
    expect(shown()['active'], isFalse);

    end.complete();
    await done;
    expect(calls.last.method, 'endDownload');
    expect(calls.last.arguments, {'title': null, 'text': null});
    expect(bridge.downloadInBackground.value, isFalse);
    await tester.pump(const Duration(seconds: 3));
    expect(calls.last.method, 'endDownload');
  });

  testWidgets('tells a person who left the app how it ended', (tester) async {
    final binding = tester.binding;
    addTearDown(
      () => binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed),
    );
    Future<Map<Object?, Object?>> endWith(
      DownloadFailure? failure, {
      List<ModelPack> packs = const [],
    }) async {
      final (end, done) = start(packs: packs);
      store.show(failure: failure);
      end.complete();
      await done;
      return calls.last.arguments as Map;
    }

    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    expect(await endWith(null), {
      'title': 'Language packs',
      'text': 'Ready to use offline.',
    });
    expect(await endWith(DownloadFailure.noSpace), {
      'title': 'Language packs',
      'text': strings.failedNoSpace,
    });
    // Paused by the person: something is missing and nothing failed.
    final missing = Catalog.requiredPacks('es', 'en', useNemotron: false);
    expect(await endWith(null, packs: missing), {'title': null, 'text': null});

    // In front of the screen, the screen says it.
    binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(await endWith(DownloadFailure.noSpace), {
      'title': null,
      'text': null,
    });
  });

  testWidgets('a phone that refuses the service still downloads', (
    tester,
  ) async {
    for (final answer in <Object? Function(MethodCall)>[
      (_) => false,
      (_) => throw PlatformException(code: 'x'),
    ]) {
      reply = answer;
      final (end, done) = start();
      store.show(download: spanishDownload());
      await tester.pump();
      expect(bridge.downloadInBackground.value, isFalse);
      end.complete();
      await done;
    }
  });
}
