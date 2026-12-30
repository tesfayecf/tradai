// Renders the screens in their main states to PNG files, for reviewing the
// design without a phone or an emulator. Opt-in: skipped unless SHOTS names
// an output folder (see DEVELOP.md, "Screenshots without a device"). The
// screen is a budget phone's, 360 x 740 dp, unless SHOTS_SIZE says otherwise;
// fonts come from the Flutter SDK.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tradai/app/app.dart';
import 'package:tradai/app/licences.dart';
import 'package:tradai/app/services.dart';
import 'package:tradai/catalog/pack_store.dart';
import 'package:tradai/conversation/conversation_controller.dart';
import 'package:tradai/conversation/ports.dart' show AudioFocus;
import 'package:tradai/conversation/partner.dart';
import 'package:tradai/link/handshake.dart';
import 'package:tradai/link/link_service.dart';
import 'package:tradai/pipeline/listen_worker.dart';
import 'package:tradai/ui/automatic_screen.dart';
import 'package:tradai/ui/conversation_screen.dart';
import 'package:tradai/ui/link_screen.dart';
import 'package:tradai/ui/pack_names.dart' show languageTitle;
import 'package:tradai/ui/packs_screen.dart';
import 'package:tradai/ui/settings_screen.dart';
import 'package:tradai/ui/strings/app_strings.dart';
import 'package:tradai/ui/strings/strings_scope.dart';

import 'conversation/fakes.dart';
import 'ui/fake_link.dart';
import 'ui/fake_packs.dart';

final _out = Platform.environment['SHOTS'];

/// The interface language of the screenshots (SHOTS_LANGUAGE, a language
/// code); the phone's, which is English in a test, when unset.
final _language = Platform.environment['SHOTS_LANGUAGE'];

/// The size of the screen in dp (SHOTS_SIZE, for example 400x860); a budget
/// phone's when unset.
final _size = switch ((Platform.environment['SHOTS_SIZE'] ?? '').split('x')) {
  [final w, final h] => Size(double.parse(w), double.parse(h)),
  _ => const Size(360, 740),
};

/// Pixels of the PNG files per dp (SHOTS_SCALE).
final _scale = double.parse(Platform.environment['SHOTS_SCALE'] ?? '2');

/// A font file (SHOTS_FALLBACK_FONT) for what the SDK's Roboto lacks, such as
/// arrows, which a phone takes from its system fonts.
final _fallbackFont = Platform.environment['SHOTS_FALLBACK_FONT'];

/// The text size (SHOTS_TEXT, 2 for 200 %).
final _textScale = double.parse(Platform.environment['SHOTS_TEXT'] ?? '1');

/// Whether the screenshots have light colours (SHOTS_THEME=light).
final _light = Platform.environment['SHOTS_THEME'] == 'light';

/// The texts the screenshots look for.
final _texts = AppStrings.forLanguage(_language ?? 'en');

/// Whether to leave brand names of other companies out (SHOTS_PLAIN_NAMES),
/// for screenshots that are published.
final _plainNames = Platform.environment['SHOTS_PLAIN_NAMES'] != null;

final _galaxy = LinkIdentity(
  id: 'fedcba9876543210',
  name: _plainNames ? 'Android phone' : 'Galaxy A14',
  language: 'es',
);

const _redmi = LinkIdentity(
  id: '0011223344556677',
  name: 'Redmi Note 13',
  language: 'fr',
);

/// This phone's address on the Wi-Fi network, as the link screen reads it.
Future<List<String>> _addresses() async => const ['192.168.1.40'];

Future<void> _font(String family, List<String> files) async {
  final loader = FontLoader(family);
  for (final f in files) {
    loader.addFont(
      Future.value(ByteData.sublistView(File(f).readAsBytesSync())),
    );
  }
  await loader.load();
}

void main() {
  // Set SHOTS to a folder to render the screens.
  final skip = _out == null;
  final fonts =
      '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';

  setUpAll(() async {
    if (_out == null) return;
    await _font('Roboto', [
      '$fonts/Roboto-Regular.ttf',
      '$fonts/Roboto-Medium.ttf',
      '$fonts/Roboto-Bold.ttf',
      '$fonts/Roboto-Italic.ttf',
    ]);
    await _font('MaterialIcons', ['$fonts/MaterialIcons-Regular.otf']);
    if (_fallbackFont case final file?) await _font('Fallback', [file]);
  });

  late Directory dir;
  late AppServices services;
  late FakeListen listen;
  late FakeSpeak speak;
  late FakeAudio audio;
  late FakeLinkService link;

  Future<void> setUp(
    WidgetTester tester, {
    bool installed = true,
    PackStore Function(String dir)? store,
  }) => tester.runAsync(() async {
    dir = Directory.systemTemp.createTempSync('tradai_shots');
    addTearDown(() => dir.deleteSync(recursive: true));
    final settings = await settingsStoreIn(dir.path);
    final language = _language;
    if (language != null) {
      await settings.update(
        settings.value.copyWith(interfaceLanguage: language),
      );
    }
    final PackStore packs = installed
        ? await installedPackStore('${dir.path}/packs')
        : (store ?? PackStore.new)('${dir.path}/packs');
    listen = FakeListen();
    speak = FakeSpeak();
    audio = FakeAudio();
    link = FakeLinkService();
    services = AppServices(
      tier: DeviceTier.standard,
      totalRamBytes: 4 * 1024 * 1024 * 1024,
      packsDir: '${dir.path}/packs',
      settings: settings,
      packs: packs,
      controller: ConversationController(
        settings: settings,
        packs: packs,
        audio: audio,
        listenFactory: (_) async => listen,
        speakFactory: () async => speak,
      ),
      link: link,
      deviceName: 'Pixel 8',
    );
  });

  Future<void> show(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = _size * 3;
    tester.platformDispatcher.textScaleFactorTestValue = _textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    tester.view.devicePixelRatio = 3;
    tester.view.padding = const FakeViewPadding(top: 72, bottom: 48);
    final theme = tradaiTheme(_light ? Brightness.light : Brightness.dark);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _fallbackFont == null
            ? theme
            : theme.copyWith(
                textTheme: theme.textTheme.apply(
                  fontFamilyFallback: const ['Fallback'],
                ),
              ),
        // Around the navigator, so that dialogs are in the picture.
        builder: (context, child) => StringsScope(
          settings: services.settings,
          child: RepaintBoundary(
            key: const ValueKey('shot'),
            child: AppScope(services: services, child: child!),
          ),
        ),
        home: home,
      ),
    );
    await tester.pump();
  }

  Future<void> shot(WidgetTester tester, String name) async {
    await tester.pump(const Duration(milliseconds: 400));
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(const ValueKey('shot')),
    );
    await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: _scale);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$_out/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  }

  /// Lets the app finish what it started: a cancelled subscription
  /// completes in the real event loop, which the test's clock does not run.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  /// Leaves the link screen, which ends the link, before the next test.
  Future<void> leave(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await settle(tester);
  }

  /// What the other phone says, translated and spoken on this one.
  Future<void> partnerSays(
    WidgetTester tester,
    int utterance,
    String text,
    String translation, {
    bool finish = true,
  }) async {
    link.eventsValue.add(
      PartnerFinal(utterance, text, language: 'es', level: -20),
    );
    await tester.pump();
    await tester.pump();
    final id = services.controller.turns.last.id;
    speak
      ..sentence(id, 0, text, translation)
      ..audio(id, 0);
    await tester.pump();
    await tester.pump();
    if (!finish) return;
    audio.plays.last.complete(true);
    speak.done(id);
    await tester.pump();
    await tester.pump();
  }

  /// What this phone's person says, and what the other phone heard.
  Future<void> iSay(
    WidgetTester tester,
    int utterance,
    String text,
    String heard,
  ) async {
    listen.controller
      ..add(const ListenSpeechStarted())
      ..add(ListenFinal(text, 'en'));
    await tester.pump();
    await tester.pump();
    link.eventsValue.add(
      PartnerHeard(utterance, translation: heard, done: true),
    );
    await tester.pump();
    await tester.pump();
  }

  Future<void> feed(WidgetTester tester, ListenEvent e) async {
    listen.controller.add(e);
    await tester.pump();
    await tester.pump();
  }

  testWidgets('idle', (tester) async {
    await setUp(tester);
    await show(tester, const ConversationScreen());
    await shot(tester, '01-idle');
  }, skip: skip);

  testWidgets('conversation', (tester) async {
    await setUp(tester);
    await show(tester, const ConversationScreen());
    final c = services.controller;
    await c.toggle(Side.bottom);
    await tester.pump();
    await feed(
      tester,
      const ListenFinal('Good morning. Where is the train station?', 'en'),
    );
    speak
      ..sentence(0, 0, 'Good morning.', 'Buenos días.')
      ..sentence(
        0,
        1,
        'Where is the train station?',
        '¿Dónde está la estación de tren?',
      )
      ..done(0);
    await tester.pump();
    await tester.pump();
    await c.toggle(Side.top);
    await tester.pump();
    await feed(
      tester,
      const ListenFinal('Está a dos calles, a la derecha.', 'es'),
    );
    speak
      ..sentence(
        1,
        0,
        'Está a dos calles, a la derecha.',
        'It is two streets away, on the right.',
      )
      ..audio(1, 0)
      ..done(1);
    await tester.pump();
    await tester.pump();
    await shot(tester, '02-speaking');
    audio.plays.last.complete(true);
    await tester.pump();
    await tester.pump();
    await tester.pump();
    await shot(tester, '03-handed-over');
    await feed(tester, const ListenSpeechStarted());
    await feed(tester, const ListenPartial('Thank you very'));
    audio.frames.add(Float32List(1600)..fillRange(0, 1600, 0.05));
    await tester.pump();
    await shot(tester, '04-hearing');
  }, skip: skip);

  testWidgets('problem', (tester) async {
    await setUp(tester);
    await show(tester, const ConversationScreen());
    listen.languageError = StateError('Load model failed');
    await tester.runAsync(() => services.controller.toggle(Side.bottom));
    await tester.pump();
    await shot(tester, '05-problem');
  }, skip: skip);

  testWidgets('microphone refused for good', (tester) async {
    await setUp(tester);
    await show(tester, const ConversationScreen());
    audio
      ..permission = false
      ..refusedForGood = true;
    await tester.runAsync(() => services.controller.toggle(Side.bottom));
    await tester.pump();
    await shot(tester, '05b-microphone');
  }, skip: skip);

  testWidgets('a call', (tester) async {
    await setUp(tester);
    await show(tester, const ConversationScreen());
    unawaited(services.controller.toggle(Side.bottom));
    await tester.pump();
    await tester.pump();
    audio.focus.add(AudioFocus.paused);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await shot(tester, '05c-call');
  }, skip: skip);

  testWidgets('missing packs', (tester) async {
    await setUp(tester, installed: false);
    await show(tester, const ConversationScreen());
    await shot(tester, '06-missing');
  }, skip: skip);

  testWidgets('picker', (tester) async {
    await setUp(tester);
    await show(tester, const ConversationScreen());
    await tester.tap(find.text('English'));
    await tester.pump();
    await shot(tester, '07-picker');
  }, skip: skip);

  testWidgets('menu', (tester) async {
    await setUp(tester, installed: false);
    await show(tester, const ConversationScreen());
    await tester.tap(find.byTooltip(_texts.menu));
    await tester.pumpAndSettle();
    await shot(tester, '07b-menu');
  }, skip: skip);

  testWidgets('packs', (tester) async {
    late FakePackStore packs;
    await setUp(
      tester,
      installed: false,
      store: (dir) => packs = FakePackStore(dir),
    );
    await show(tester, const PacksScreen());
    await shot(tester, '08-packs');
    packs.show(download: spanishDownload());
    await shot(tester, '08b-packs-downloading');
    packs.show(
      download: spanishDownload(
        stage: InstallStage.waiting,
        waitingFor: DownloadFailure.network,
      ),
    );
    await shot(tester, '08c-packs-waiting');
    packs.show(failure: DownloadFailure.noSpace);
    await shot(tester, '08d-packs-full');
    const channel = MethodChannel('tradai/native');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => call.method == 'freeBytes' ? 300000000 : null,
    );
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.ensureVisible(find.byIcon(Icons.download));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.download));
    await tester.pump();
    await shot(tester, '08e-packs-no-room');
  }, skip: skip);

  testWidgets('packs, installed', (tester) async {
    await setUp(tester);
    await show(tester, const PacksScreen());
    await shot(tester, '08f-packs-ready');
    await tester.scrollUntilVisible(find.text(_texts.details), 100);
    await tester.pump();
    await tester.tap(find.text(_texts.details));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(_texts.details));
    await tester.pumpAndSettle();
    await shot(tester, '08g-packs-details');
    await tester.tap(find.text(languageTitle(_texts, 'es')).last);
    await tester.pumpAndSettle();
    await shot(tester, '08h-packs-language');
  }, skip: skip);

  testWidgets('settings', (tester) async {
    await setUp(tester);
    await show(tester, const SettingsScreen());
    await shot(tester, '09-settings');
    await tester.scrollUntilVisible(find.text(_texts.sourceCode), 200);
    await shot(tester, '09b-settings-about');
  }, skip: skip);

  testWidgets('licences', (tester) async {
    await setUp(tester);
    registerModelLicences();
    await show(
      tester,
      const LicensePage(
        applicationName: 'Tradai',
        applicationLegalese: appLegalese,
      ),
    );
    // The page reads the licences in the real event loop.
    await settle(tester);
    await shot(tester, '17-licences');
    await tester.tap(find.text(modelsPackageName));
    await settle(tester);
    await shot(tester, '18-licences-models');
  }, skip: skip);

  testWidgets('link: phones nearby', (tester) async {
    await setUp(tester);
    await show(tester, const LinkScreen(addresses: _addresses));
    link.set(
      nearby: [
        NearbyPhone(identity: _galaxy, host: '192.168.1.41', port: 47862),
        const NearbyPhone(identity: _redmi, host: '192.168.1.57', port: 47862),
      ],
    );
    await shot(tester, '10-link-search');
    await leave(tester);
  }, skip: skip);

  testWidgets('link: help', (tester) async {
    await setUp(tester);
    await show(tester, const LinkScreen(addresses: _addresses));
    await tester.scrollUntilVisible(find.text(_texts.notFindingTitle), 200);
    await tester.pump();
    await tester.tap(find.text(_texts.notFindingTitle));
    await settle(tester);
    await tester.scrollUntilVisible(
      find.widgetWithText(FilledButton, _texts.connect),
      200,
      // The address field is one too.
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    await shot(tester, '11-link-help');
    await leave(tester);
  }, skip: skip);

  testWidgets('link: code', (tester) async {
    await setUp(tester);
    await show(tester, const LinkScreen(addresses: _addresses));
    link.set(
      phase: LinkPhase.pairing,
      pairing: Pairing(peer: _galaxy, code: '042917', incoming: true),
    );
    await shot(tester, '12-link-code');
    await leave(tester);
  }, skip: skip);

  testWidgets('link: conversation in headphones', (tester) async {
    await setUp(tester);
    audio.setRoute(
      AudioRoute(
        headphones: true,
        name: _plainNames ? 'Headphones' : 'Pixel Buds Pro',
      ),
    );
    await show(tester, const LinkScreen(addresses: _addresses));
    link.set(phase: LinkPhase.connected, partner: _galaxy, clearPairing: true);
    await settle(tester);
    await partnerSays(
      tester,
      0,
      'Hola, ¿sabes dónde está la estación de tren?',
      'Hello, do you know where the train station is?',
    );
    await iSay(
      tester,
      0,
      'Yes, it is two streets away, on the right.',
      'Sí, está a dos calles, a la derecha.',
    );
    link.eventsValue
      ..add(const PartnerSpeech(talking: true, level: -20))
      ..add(const PartnerPartial(1, 'Muchas gracias, ¿y', level: -20));
    await tester.pump();
    await tester.pump();
    await shot(tester, '13-link-talking');
    link.eventsValue.add(const PartnerSpeech(talking: false));
    await partnerSays(
      tester,
      1,
      'Muchas gracias. ¿Y hay un café cerca?',
      'Thank you very much. And is there a café nearby?',
      finish: false,
    );
    await shot(tester, '14-link-playing');
    await leave(tester);
  }, skip: skip);

  testWidgets('link: loudspeaker, then ended', (tester) async {
    await setUp(tester);
    await show(tester, const LinkScreen(addresses: _addresses));
    link.set(phase: LinkPhase.connected, partner: _galaxy, clearPairing: true);
    await settle(tester);
    await partnerSays(
      tester,
      0,
      'Hola, ¿sabes dónde está la estación de tren?',
      'Hello, do you know where the train station is?',
    );
    await shot(tester, '15-link-aloud');
    link.set(phase: LinkPhase.ended);
    await settle(tester);
    await shot(tester, '16-link-ended');
    await leave(tester);
  }, skip: skip);

  testWidgets('link: missing packs', (tester) async {
    await setUp(tester, installed: false);
    await show(tester, const LinkScreen(addresses: _addresses));
    link.set(phase: LinkPhase.connected, partner: _redmi, clearPairing: true);
    await settle(tester);
    await shot(tester, '17-link-missing');
    await leave(tester);
  }, skip: skip);

  testWidgets('automatic mode', (tester) async {
    await setUp(tester);
    await show(tester, const AutomaticScreen());
    await settle(tester);
    await shot(tester, '20-automatic');
    await tester.tap(find.byIcon(Icons.mic));
    await settle(tester);
    Future<void> say(String from, String text, String translation) async {
      listen.controller.add(ListenFinal(text, from));
      await settle(tester);
      final id = speak.requests.last.id;
      speak
        ..sentence(id, 0, text, translation)
        ..done(id);
      await settle(tester);
    }

    await say(
      'es',
      'Hola, ¿sabes dónde está la estación de tren?',
      'Hello, do you know where the train station is?',
    );
    await say(
      'en',
      'Yes, it is two streets away, on the right.',
      'Sí, está a dos calles, a la derecha.',
    );
    listen.controller
      ..add(const ListenSpeechStarted())
      ..add(const ListenLanguage('es'))
      ..add(const ListenPartial('Muchas gracias, ¿y'));
    await tester.pump();
    await tester.pump();
    await shot(tester, '21-automatic-hearing');
    listen.controller.add(const ListenOtherLanguage('it'));
    await tester.pump();
    await tester.pump();
    await shot(tester, '22-automatic-other');
    await leave(tester);
  }, skip: skip);

  testWidgets('automatic mode: missing packs', (tester) async {
    await setUp(tester, installed: false);
    await show(tester, const AutomaticScreen());
    await settle(tester);
    await tester.tap(find.byIcon(Icons.add));
    await settle(tester);
    await shot(tester, '23-automatic-missing');
    await leave(tester);
  }, skip: skip);
}
