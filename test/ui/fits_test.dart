// Every screen fits a small phone (320 x 568 dp) at the normal and at twice
// the text size, in every language of the interface: a row or a column that
// is too small for its text is reported by Flutter as an overflow, which
// fails the test with the language and the size of the excess. Larger phones
// have more room for the same layout. Everything that can be tapped also has
// a name for screen readers and 48 dp to hit.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show FontLoader, MethodChannel;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tradai/app/app.dart';
import 'package:tradai/app/services.dart';
import 'package:tradai/catalog/catalog.dart';
import 'package:tradai/catalog/pack_store.dart';
import 'package:tradai/conversation/conversation_controller.dart';
import 'package:tradai/conversation/ports.dart' show AudioFocus;
import 'package:tradai/link/handshake.dart';
import 'package:tradai/link/link_service.dart';
import 'package:tradai/pipeline/listen_worker.dart';
import 'package:tradai/ui/automatic_screen.dart';
import 'package:tradai/ui/conversation_screen.dart';
import 'package:tradai/ui/link_screen.dart';
import 'package:tradai/ui/packs_screen.dart';
import 'package:tradai/ui/settings_screen.dart';
import 'package:tradai/ui/strings/strings_scope.dart';

import '../conversation/fakes.dart';
import 'fake_link.dart';
import 'fake_packs.dart';

const _peer = LinkIdentity(
  id: 'fedcba9876543210',
  name: 'Samsung Galaxy A14 5G',
  language: 'uk',
);

/// Its packs are installed.
const _spanish = LinkIdentity(
  id: '0011223344556677',
  name: 'Samsung Galaxy A14 5G',
  language: 'es',
);

/// A screen in one of its states: [prepare], [packs] and [open] (in this
/// order) bring it there once it is shown.
class _Case {
  const _Case(
    this.name,
    this.home, {
    this.installed = true,
    this.prepare,
    this.drive,
    this.packs,
    this.open,
  });

  final String name;
  final Widget Function() home;
  final bool installed;
  final void Function(FakeLinkService link)? prepare;

  /// Brings a conversation there.
  final Future<void> Function(WidgetTester tester, _Talk talk)? drive;

  /// Puts the download of packs, none of which is installed, in a state.
  final void Function(FakePackStore packs)? packs;

  /// Taps something open.
  final Future<void> Function(WidgetTester tester)? open;
}

/// The languages of two people: together, every language of the app.
const _pairs = [
  ('es', 'en'),
  ('fr', 'de'),
  ('ca', 'sk'),
  ('it', 'nl'),
  ('ru', 'uk'),
];

/// What a conversation is made of.
class _Talk {
  final FakeListen listen = FakeListen();
  final FakeSpeak speak = FakeSpeak();
  final FakeAudio audio = FakeAudio();
  late final ConversationController controller;

  /// The person of [side] says something that is then spoken.
  Future<void> say(WidgetTester tester, Side side) async {
    if (controller.activeSide != side) unawaited(controller.toggle(side));
    await _settle(tester);
    listen.controller.add(
      ListenFinal(
        'Good morning. Where is the train station?',
        controller.language(side),
      ),
    );
    await _settle(tester);
    final id = controller.turns.last.id;
    speak
      ..sentence(id, 0, '', 'Buenos días. ¿Dónde está la estación de tren?')
      ..audio(id, 0)
      ..done(id);
    await _settle(tester);
  }
}

Widget _conversation() => const ConversationScreen();

/// The conversation screen, whose halves speak the languages of the two
/// people, not the one of the interface.
final _conversations = <_Case>[
  _Case('conversation, nothing said', _conversation),
  _Case(
    'conversation, spoken to the top',
    _conversation,
    drive: (tester, talk) => talk.say(tester, Side.bottom),
  ),
  _Case(
    'conversation, answering',
    _conversation,
    drive: (tester, talk) async {
      await talk.say(tester, Side.top);
      unawaited(talk.controller.stopSpeaking());
      await _settle(tester);
      unawaited(talk.controller.toggle(Side.bottom));
      await _settle(tester);
      talk.listen.controller
        ..add(const ListenSpeechStarted())
        ..add(const ListenPartial('It is two streets away, on the right'));
      await _settle(tester);
    },
  ),
  _Case(
    'conversation, a problem',
    _conversation,
    drive: (tester, talk) async {
      talk.listen.languageError = StateError('Load model failed');
      await tester.runAsync(() => talk.controller.toggle(Side.bottom));
      await _settle(tester);
    },
  ),
  _Case(
    'conversation, the microphone refused for good',
    _conversation,
    drive: (tester, talk) async {
      talk.audio
        ..permission = false
        ..refusedForGood = true;
      await tester.runAsync(() => talk.controller.toggle(Side.bottom));
      await _settle(tester);
    },
  ),
  _Case(
    'conversation, a call',
    _conversation,
    drive: (tester, talk) async {
      await talk.say(tester, Side.top);
      talk.audio.focus.add(AudioFocus.paused);
      await _settle(tester);
    },
  ),
  _Case('conversation, packs missing', _conversation, installed: false),
  _Case(
    'conversation, choosing a language',
    _conversation,
    drive: (tester, talk) async {
      if (find.byIcon(Icons.expand_less).evaluate().isEmpty) {
        await tester.tap(find.byIcon(Icons.expand_more).last);
      }
      await _settle(tester);
    },
  ),
];

Future<List<String>> _addresses() async => const ['192.168.100.140'];

Widget _link() => const LinkScreen(addresses: _addresses);

final _cases = <_Case>[
  _Case('settings', () => const SettingsScreen()),
  _Case('packs', () => const PacksScreen(), installed: false),
  _Case('packs, installed', () => const PacksScreen()),
  _Case(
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
  _Case(
    'packs, downloading',
    () => const PacksScreen(),
    packs: (packs) => packs.show(download: spanishDownload()),
  ),
  _Case(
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
    _Case(
      'packs, stopped by ${failure.name}',
      () => const PacksScreen(),
      packs: (packs) => packs.show(failure: failure),
    ),
  _Case(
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
  _Case('automatic', () => const AutomaticScreen()),
  _Case(
    'automatic, packs missing',
    () => const AutomaticScreen(),
    installed: false,
  ),
  _Case(
    'link, phones nearby',
    _link,
    prepare: (link) => link.set(
      nearby: const [
        NearbyPhone(identity: _peer, host: '192.168.100.141', port: 47862),
      ],
    ),
  ),
  _Case(
    'link, incoming code',
    _link,
    prepare: (link) => link.set(
      phase: LinkPhase.pairing,
      pairing: const Pairing(peer: _peer, code: '042917', incoming: true),
    ),
  ),
  _Case(
    'link, outgoing code',
    _link,
    prepare: (link) => link.set(
      phase: LinkPhase.pairing,
      pairing: const Pairing(peer: _peer, code: '042917', incoming: false),
    ),
  ),
  _Case(
    'link, connected, packs missing',
    _link,
    prepare: (link) => link.set(phase: LinkPhase.connected, partner: _peer),
  ),
  _Case(
    'link, connected',
    _link,
    prepare: (link) => link.set(phase: LinkPhase.connected, partner: _spanish),
  ),
  _Case(
    'link, reconnecting',
    _link,
    prepare: (link) =>
        link.set(phase: LinkPhase.reconnecting, partner: _spanish),
  ),
  _Case(
    'link, ended',
    _link,
    prepare: (link) => link.set(phase: LinkPhase.ended, partner: _spanish),
  ),
];

void main() {
  // Without it every letter is as wide as it is high, wider than any font of
  // a phone. flutter test names the SDK, which has the font.
  setUpAll(() async {
    final root = Platform.environment['FLUTTER_ROOT'];
    final fonts = Directory('$root/bin/cache/artifacts/material_fonts');
    if (!fonts.existsSync()) return;
    final roboto = FontLoader('Roboto');
    for (final weight in ['Regular', 'Medium', 'Bold']) {
      final bytes = File('${fonts.path}/Roboto-$weight.ttf').readAsBytesSync();
      roboto.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await roboto.load();
  });

  for (final c in [..._cases, ..._conversations]) {
    for (final scale in const [1.0, 2.0]) {
      testWidgets('${c.name} fits at ${(scale * 100).round()} %', (
        tester,
      ) async {
        _smallPhone(tester, scale);
        final problems = await _show(
          tester,
          c,
          _conversations.contains(c)
              ? _everyPair(tester, c)
              : _everyLanguage(tester),
        );
        expect(problems, isEmpty);
      });
    }

    testWidgets('${c.name}: names and 48 dp for what can be tapped', (
      tester,
    ) async {
      _smallPhone(tester, 1);
      final semantics = tester.ensureSemantics();
      await _show(tester, c, (services, _, _) async {
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      });
      semantics.dispose();
    });
  }
}

void _smallPhone(WidgetTester tester, double textScale) {
  tester.view.physicalSize = const Size(320, 568) * 3;
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(top: 72, bottom: 48);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
}

typedef _Check = Future<void> Function(
  AppServices services,
  void Function(String code) shows,
  _Talk talk,
);

/// Shows [c], runs [check] and returns what Flutter reported meanwhile, one
/// line per language ([check] says which is shown) and error.
Future<Set<String>> _show(WidgetTester tester, _Case c, _Check check) async {
  late Directory dir;
  late AppServices services;
  final link = FakeLinkService();
  final talk = _Talk();
  await tester.runAsync(() async {
    dir = Directory.systemTemp.createTempSync('tradai_fits');
    final settings = await settingsStoreIn(dir.path);
    PackStore packs = c.packs != null
        ? FakePackStore('${dir.path}/packs')
        : PackStore('${dir.path}/packs');
    if (c.installed && c.packs == null) {
      for (final (top, bottom)
          in _conversations.contains(c) ? _pairs : _pairs.take(1)) {
        packs = await installedPackStore(
          '${dir.path}/packs',
          languages: [top, bottom],
        );
      }
    }
    services = AppServices(
      tier: DeviceTier.standard,
      totalRamBytes: 4 * 1024 * 1024 * 1024,
      packsDir: '${dir.path}/packs',
      settings: settings,
      packs: packs,
      controller: talk.controller = ConversationController(
        settings: settings,
        packs: packs,
        audio: talk.audio,
        listenFactory: (_) async => talk.listen,
        speakFactory: () async => talk.speak,
      ),
      link: link,
      deviceName: 'Pixel 8',
    );
  });
  final problems = <String>{};
  var code = 'opening';
  final report = FlutterError.onError;
  FlutterError.onError = (details) =>
      problems.add('$code: ${details.exceptionAsString().split('\n').first}');
  try {
    await tester.pumpWidget(
      MaterialApp(
        theme: tradaiTheme(),
        builder: (context, child) => StringsScope(
          settings: services.settings,
          child: AppScope(services: services, child: child!),
        ),
        home: c.home(),
      ),
    );
    await _settle(tester);
    c.prepare?.call(link);
    if (services.packs case final FakePackStore packs) c.packs?.call(packs);
    await _settle(tester);
    await c.drive?.call(tester, talk);
    await c.open?.call(tester);
    await check(services, (language) => code = language, talk);
    code = 'leaving';
    await tester.pumpWidget(const SizedBox());
    await _settle(tester);
  } finally {
    FlutterError.onError = report;
  }
  await tester.runAsync(() async {
    services.dispose();
    dir.deleteSync(recursive: true);
  });
  return problems;
}

/// Goes through every language of the interface, and all of the screen in
/// each.
_Check _everyLanguage(WidgetTester tester) => (services, shows, _) async {
  for (final language in Catalog.languages) {
    shows(language.code);
    await tester.runAsync(
      () => services.settings.update(
        services.settings.value.copyWith(interfaceLanguage: language.code),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await _scrollThrough(tester);
  }
};

/// Goes through the languages the two people of [c] can speak: each half
/// speaks that of its person.
_Check _everyPair(WidgetTester tester, _Case c) =>
    (services, shows, talk) async {
      for (final (top, bottom) in _pairs) {
        shows('$top and $bottom');
        // Not awaited: both end in the real event loop, see _settle.
        unawaited(talk.controller.stopSpeaking());
        unawaited(talk.controller.stop());
        await _settle(tester);
        await tester.runAsync(
          () => services.settings.update(
            services.settings.value.copyWith(
              topLanguage: top,
              bottomLanguage: bottom,
            ),
          ),
        );
        await _settle(tester);
        await c.drive?.call(tester, talk);
      }
    };

/// A list builds only what is on the screen: goes through all of it, and
/// back to its top.
Future<void> _scrollThrough(WidgetTester tester) async {
  final lists = find.byType(Scrollable);
  if (lists.evaluate().isEmpty) return;
  final position = tester.state<ScrollableState>(lists.first).position;
  for (var i = 0; i < 40; i++) {
    if (position.pixels >= position.maxScrollExtent) break;
    position.jumpTo(
      (position.pixels + position.viewportDimension * 0.8).clamp(
        0,
        position.maxScrollExtent,
      ),
    );
    await tester.pump();
  }
  position.jumpTo(0);
  await tester.pump();
}

/// Lets what the screen started finish: a cancelled subscription completes
/// in the real event loop, which the test's clock does not run.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump(const Duration(milliseconds: 100));
  }
}
