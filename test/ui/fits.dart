/// Checks that a screen fits a small phone: 320 x 568 dp, at the normal and at
/// twice the text size, in every language of the interface. A row or a column
/// that is too small for its text is reported by Flutter as an overflow, which
/// fails the test with the language and the size of the excess. Larger phones
/// have more room for the same layout. Everything that can be tapped also has
/// a name for screen readers and 48 dp to hit.
///
/// The screens are spread over several test files, which run side by side.
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tradai/app/app.dart';
import 'package:tradai/app/services.dart';
import 'package:tradai/catalog/catalog.dart';
import 'package:tradai/catalog/pack_store.dart';
import 'package:tradai/conversation/conversation_controller.dart';
import 'package:tradai/pipeline/listen_worker.dart';
import 'package:tradai/ui/strings/strings_scope.dart';

import '../conversation/fakes.dart';
import 'fake_link.dart';
import 'fake_packs.dart';

/// A screen in one of its states: [prepare], [packs] and [open] (in this
/// order) bring it there once it is shown.
class FitCase {
  /// Creates the case.
  const FitCase(
    this.name,
    this.home, {
    this.installed = true,
    this.twoPeople = false,
    this.prepare,
    this.drive,
    this.packs,
    this.open,
  });

  /// Says what is checked.
  final String name;

  /// Builds the screen.
  final Widget Function() home;

  /// Whether the packs are installed.
  final bool installed;

  /// The conversation screen, whose halves speak the languages of the two
  /// people, not the one of the interface.
  final bool twoPeople;

  /// Puts the link in a state.
  final void Function(FakeLinkService link)? prepare;

  /// Brings a conversation there.
  final Future<void> Function(WidgetTester tester, Talk talk)? drive;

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
class Talk {
  /// The engine that listens.
  final FakeListen listen = FakeListen();

  /// The engine that speaks.
  final FakeSpeak speak = FakeSpeak();

  /// The microphone and the loudspeaker.
  final FakeAudio audio = FakeAudio();

  /// What drives it.
  late final ConversationController controller;

  /// The person of [side] says something that is then spoken.
  Future<void> say(WidgetTester tester, Side side) async {
    if (controller.activeSide != side) unawaited(controller.toggle(side));
    await settleScreen(tester);
    listen.controller.add(
      ListenFinal(
        'Good morning. Where is the train station?',
        controller.language(side),
      ),
    );
    await settleScreen(tester);
    final id = controller.turns.last.id;
    speak
      ..sentence(id, 0, '', 'Buenos días. ¿Dónde está la estación de tren?')
      ..audio(id, 0)
      ..done(id);
    await settleScreen(tester);
  }
}

/// Checks [cases], each at 100 and 200 % and for what can be tapped.
void checkFits(List<FitCase> cases) {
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

  for (final c in cases) {
    for (final scale in const [1.0, 2.0]) {
      testWidgets('${c.name} fits at ${(scale * 100).round()} %', (
        tester,
      ) async {
        _smallPhone(tester, scale);
        final problems = await _show(
          tester,
          c,
          c.twoPeople ? _everyPair(tester, c) : _everyLanguage(tester),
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
  Talk talk,
);

/// Shows [c], runs [check] and returns what Flutter reported meanwhile, one
/// line per language ([check] says which is shown) and error.
Future<Set<String>> _show(WidgetTester tester, FitCase c, _Check check) async {
  late Directory dir;
  late AppServices services;
  final link = FakeLinkService();
  final talk = Talk();
  await tester.runAsync(() async {
    dir = Directory.systemTemp.createTempSync('tradai_fits');
    final settings = await settingsStoreIn(dir.path);
    PackStore packs = c.packs != null
        ? FakePackStore('${dir.path}/packs')
        : PackStore('${dir.path}/packs');
    if (c.installed && c.packs == null) {
      for (final (top, bottom) in c.twoPeople ? _pairs : _pairs.take(1)) {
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
    await settleScreen(tester);
    c.prepare?.call(link);
    if (services.packs case final FakePackStore packs) c.packs?.call(packs);
    await settleScreen(tester);
    await c.drive?.call(tester, talk);
    await c.open?.call(tester);
    await check(services, (language) => code = language, talk);
    code = 'leaving';
    await tester.pumpWidget(const SizedBox());
    await settleScreen(tester);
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
    await _wholeList(tester);
  }
};

/// Goes through the languages the two people of [c] can speak: each half
/// speaks that of its person.
_Check _everyPair(WidgetTester tester, FitCase c) =>
    (services, shows, talk) async {
      for (final (top, bottom) in _pairs) {
        shows('$top and $bottom');
        // Not awaited: both end in the real event loop, see _settle.
        unawaited(talk.controller.stopSpeaking());
        unawaited(talk.controller.stop());
        await settleScreen(tester);
        await tester.runAsync(
          () => services.settings.update(
            services.settings.value.copyWith(
              topLanguage: top,
              bottomLanguage: bottom,
            ),
          ),
        );
        await settleScreen(tester);
        await c.drive?.call(tester, talk);
      }
    };

/// A list builds only what is on the screen: on a screen of the same width that
/// is high enough for all of it, everything is laid out at once.
Future<void> _wholeList(WidgetTester tester) async {
  final lists = find.byType(Scrollable);
  if (lists.evaluate().isEmpty) return;
  final position = tester.state<ScrollableState>(lists.first).position;
  if (position.maxScrollExtent <= 0) return;
  final size = tester.view.physicalSize;
  tester.view.physicalSize = Size(size.width, 8000 * 3);
  await tester.pump();
  expect(position.maxScrollExtent, 0, reason: 'the list is not all shown');
  tester.view.physicalSize = size;
  await tester.pump();
}

/// Lets what the screen started finish: a cancelled subscription completes
/// in the real event loop, which the test's clock does not run. Nothing is
/// drawn until the events are through; frames are what these tests spend
/// their time on.
Future<void> settleScreen(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.idle();
  }
  await tester.pump(const Duration(milliseconds: 400));
  await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  await tester.pump();
}
