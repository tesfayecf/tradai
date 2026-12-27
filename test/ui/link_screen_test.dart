import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tradai/app/services.dart';
import 'package:tradai/catalog/pack_store.dart';
import 'package:tradai/conversation/conversation_controller.dart';
import 'package:tradai/conversation/partner.dart';
import 'package:tradai/link/handshake.dart';
import 'package:tradai/link/link_service.dart';
import 'package:tradai/pipeline/listen_worker.dart';
import 'package:tradai/ui/conversation_screen.dart';
import 'package:tradai/ui/link_screen.dart';

import '../conversation/fakes.dart';
import 'fake_link.dart';

const _galaxy = LinkIdentity(
  id: 'fedcba9876543210',
  name: 'Galaxy A14',
  language: 'es',
);

/// This phone's address on the Wi-Fi network, as the screen reads it.
Future<List<String>> _addresses() async => const ['192.168.1.40'];

void main() {
  late Directory dir;
  late AppServices services;
  late FakeLinkService link;
  late FakeListen listen;
  late FakeSpeak speak;
  late FakeAudio audio;

  Future<void> setUpServices(WidgetTester tester, {bool installed = true}) {
    return tester.runAsync(() async {
      dir = Directory.systemTemp.createTempSync('tradai_link_screen_test');
      final settings = await settingsStoreIn(dir.path);
      final PackStore packs = installed
          ? await installedPackStore('${dir.path}/packs')
          : PackStore('${dir.path}/packs');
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
  }

  tearDown(() {
    services.controller.dispose();
    services.link.dispose();
    services.packs.dispose();
    services.settings.dispose();
    dir.deleteSync(recursive: true);
  });

  Future<void> pumpScreen(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(1080, 2220);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) =>
            AppScope(services: services, child: child!),
        home: home,
      ),
    );
    await tester.pump();
  }

  /// Lets a route, a sheet or a dialog finish opening or closing, and the
  /// app finish what it started. The search view spins while it looks for
  /// phones, so the screen never settles; and a cancelled subscription
  /// completes in the real event loop, which the test's clock does not run.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  /// Connects the link to the Galaxy, as both people confirmed the code.
  Future<void> connect(WidgetTester tester) async {
    link.set(phase: LinkPhase.connected, partner: _galaxy, clearPairing: true);
    await settle(tester);
  }

  /// A test that, however it ends, leaves the screen and lets it end the
  /// link before tearDown disposes what the screen uses.
  void linkTest(
    String description,
    Future<void> Function(WidgetTester tester) body,
  ) {
    testWidgets(description, (tester) async {
      try {
        await body(tester);
      } finally {
        await tester.pumpWidget(const SizedBox());
        await settle(tester);
      }
    });
  }

  /// From the conversation screen, through its menu.
  Future<void> openLink(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Connect to another phone'));
    await settle(tester);
  }

  linkTest('the menu opens the link screen', (tester) async {
    await setUpServices(tester);
    await pumpScreen(tester, const ConversationScreen());
    await openLink(tester);
    expect(find.byType(LinkScreen), findsOneWidget);
    expect(link.calls, contains('start Pixel 8 en'));
  });

  linkTest('lists the phones nearby and calls the one tapped', (tester) async {
    await setUpServices(tester);
    await pumpScreen(tester, const LinkScreen(addresses: _addresses));
    expect(find.text('Connect to another phone'), findsOneWidget);
    expect(find.textContaining('Looking for phones'), findsOneWidget);
    expect(find.text('English'), findsOneWidget, reason: 'your language');
    expect(find.text('Pixel 8'), findsOneWidget, reason: 'this phone');

    link.set(
      nearby: const [
        NearbyPhone(identity: _galaxy, host: '192.168.43.1', port: 47862),
      ],
    );
    await tester.pump();
    expect(find.textContaining('Looking for phones'), findsNothing);
    expect(find.text('Galaxy A14'), findsOneWidget);
    expect(find.text('Speaks Español'), findsOneWidget);
    await tester.tap(find.text('Galaxy A14'));
    await tester.pump();
    expect(link.calls, contains('connect Galaxy A14'));
    expect(find.text('Calling…'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pump();
    expect(link.calls.last, 'cancelCall');
    expect(find.text('Calling…'), findsNothing);
    expect(find.text('Speaks Español'), findsOneWidget);
  });

  linkTest('a phone found on the hotspot says so', (tester) async {
    await setUpServices(tester);
    await pumpScreen(tester, const LinkScreen(addresses: _addresses));
    link.set(
      nearby: const [
        NearbyPhone(
          identity: _galaxy,
          host: '192.168.43.1',
          port: 47862,
          viaGateway: true,
        ),
      ],
    );
    await tester.pump();
    expect(
      find.text('Speaks Español · shares the hotspot you are on'),
      findsOneWidget,
    );
  });

  linkTest('a problem shows and can be dismissed', (tester) async {
    await setUpServices(tester);
    await pumpScreen(tester, const LinkScreen(addresses: _addresses));
    link.set(problem: 'The other phone declined.');
    await tester.pump();
    expect(find.text('The other phone declined.'), findsOneWidget);
    await tester.tap(find.byTooltip('Dismiss'));
    await tester.pump();
    expect(find.text('The other phone declined.'), findsNothing);
  });

  linkTest('shows this phone\'s address, connects by a typed one and '
      'refuses a wrong one', (tester) async {
    await setUpServices(tester);
    await pumpScreen(tester, const LinkScreen(addresses: _addresses));
    // The help is below the list of phones; the list moves on the next
    // frame.
    await tester.scrollUntilVisible(
      find.text('The phones do not find each other?'),
      100,
    );
    await tester.pump();
    await tester.tap(find.text('The phones do not find each other?'));
    await settle(tester);
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Connect'));
    await tester.pump();
    expect(find.text('This phone: 192.168.1.40'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'phone');
    await tester.tap(find.widgetWithText(FilledButton, 'Connect'));
    await tester.pump();
    expect(find.text('Type an address like 192.168.1.23'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '192.168.1.23');
    await tester.tap(find.widgetWithText(FilledButton, 'Connect'));
    await tester.pump();
    expect(link.calls, contains('connectTo 192.168.1.23:47862'));
    // While it rings, the button gives the call up.
    await tester.tap(find.widgetWithText(OutlinedButton, 'Cancel'));
    await tester.pump();
    expect(link.calls.last, 'cancelCall');
    expect(find.widgetWithText(FilledButton, 'Connect'), findsOneWidget);
  });

  linkTest('changing the language tells the other phones', (tester) async {
    await setUpServices(tester);
    await pumpScreen(tester, const LinkScreen(addresses: _addresses));
    await tester.tap(find.text('Change'));
    await settle(tester);
    await tester.tap(find.text('Català'));
    await settle(tester);
    expect(services.settings.value.bottomLanguage, 'ca');
    expect(link.calls, contains('setLanguage ca'));
    expect(find.text('Català'), findsOneWidget);
  });

  linkTest('both people compare the number before connecting', (tester) async {
    await setUpServices(tester);
    await pumpScreen(tester, const LinkScreen(addresses: _addresses));
    link.set(
      phase: LinkPhase.pairing,
      pairing: const Pairing(peer: _galaxy, code: '042917', incoming: true),
    );
    await tester.pump();
    expect(find.text('Galaxy A14 wants to connect'), findsOneWidget);
    expect(find.text('042 917'), findsOneWidget);
    expect(find.bySemanticsLabel('0 4 2 9 1 7'), findsOneWidget);
    await tester.tap(find.text('Same number'));
    await tester.pump();
    expect(link.calls, contains('confirmCode'));

    link.set(
      pairing: const Pairing(
        peer: _galaxy,
        code: '042917',
        incoming: true,
        confirmed: true,
      ),
    );
    await tester.pump();
    expect(find.text('Waiting for Galaxy A14…'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    expect(link.calls, contains('declineCode'));
  });

  linkTest('connected, this phone listens and shows both people', (
    tester,
  ) async {
    await setUpServices(tester);
    await pumpScreen(tester, const LinkScreen(addresses: _addresses));
    await connect(tester);
    expect(find.text('Galaxy A14'), findsOneWidget, reason: 'the title');
    expect(find.text('Speaks Español'), findsOneWidget);
    expect(find.text('Connected'), findsOneWidget);
    expect(services.controller.linked, isTrue);
    expect(services.controller.phase, ConversationPhase.listening);
    expect(find.text('Speak now'), findsOneWidget);
    expect(find.textContaining('The translation plays aloud'), findsOneWidget);

    // What the other person says, translated here.
    link.eventsValue.add(
      const PartnerFinal(0, 'Hola, ¿qué tal?', language: 'es', level: -20),
    );
    await tester.pump();
    await tester.pump();
    final id = services.controller.turns.single.id;
    speak.sentence(id, 0, 'Hola, ¿qué tal?', 'Hello, how are you?');
    await tester.pump();
    expect(find.text('Hello, how are you?'), findsOneWidget);
    expect(find.text('Hola, ¿qué tal?'), findsOneWidget);

    // What this person says, sent to the other phone.
    listen.controller.add(const ListenSpeechStarted());
    listen.controller.add(const ListenFinal('Very well, thanks', 'en'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Very well, thanks'), findsOneWidget);
    expect(link.sent, contains('final 0 Very well, thanks'));
    link.eventsValue.add(
      const PartnerHeard(0, translation: 'Muy bien, gracias', done: true),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('Muy bien, gracias'), findsOneWidget);
  });

  linkTest('the other person\'s words show while they talk', (tester) async {
    await setUpServices(tester);
    await pumpScreen(tester, const LinkScreen(addresses: _addresses));
    await connect(tester);
    link.eventsValue
      ..add(const PartnerSpeech(talking: true, level: -20))
      ..add(const PartnerPartial(0, '¿Dónde está', level: -20));
    await tester.pump();
    await tester.pump();
    expect(find.text('¿Dónde está …'), findsOneWidget);
    link.eventsValue.add(const PartnerSpeech(talking: false));
    await tester.pump();
    await tester.pump();
    expect(find.text('¿Dónde está …'), findsNothing);
  });

  linkTest('with headphones it says so, and a stop button shows while '
      'the translation plays', (tester) async {
    await setUpServices(tester);
    await pumpScreen(tester, const LinkScreen(addresses: _addresses));
    audio.setRoute(const AudioRoute(headphones: true, name: 'Pixel Buds'));
    await connect(tester);
    expect(
      find.text('Pixel Buds: you can talk while the translation plays.'),
      findsOneWidget,
    );
    link.eventsValue.add(
      const PartnerFinal(0, 'Hola', language: 'es', level: -20),
    );
    await tester.pump();
    await tester.pump();
    final id = services.controller.turns.single.id;
    speak
      ..sentence(id, 0, 'Hola', 'Hello')
      ..audio(id, 0);
    await tester.pump();
    await tester.pump();
    expect(services.controller.speaking, isTrue);
    // The microphone still listens.
    expect(find.text('Speak now'), findsOneWidget);
    await tester.tap(find.byTooltip('Stop the translation'));
    await tester.pump();
    await tester.pump();
    expect(services.controller.speaking, isFalse);
  });

  linkTest('missing packs for the other language are offered', (tester) async {
    await setUpServices(tester, installed: false);
    await pumpScreen(tester, const LinkScreen(addresses: _addresses));
    await connect(tester);
    expect(
      find.textContaining('To hear Español in English, download'),
      findsOneWidget,
    );
    expect(find.text('Language packs'), findsOneWidget);
  });

  linkTest('reconnecting and ended are shown; ended offers a new search', (
    tester,
  ) async {
    await setUpServices(tester);
    await pumpScreen(tester, const LinkScreen(addresses: _addresses));
    await connect(tester);
    link.set(phase: LinkPhase.reconnecting);
    await tester.pump();
    expect(find.text('Reconnecting…'), findsOneWidget);
    link.set(phase: LinkPhase.ended);
    await tester.pump();
    await tester.pump();
    expect(find.text('Disconnected'), findsOneWidget);
    expect(find.text('Galaxy A14 left the conversation.'), findsOneWidget);
    expect(services.controller.phase, ConversationPhase.idle);
    link.calls.clear();
    await tester.tap(find.text('Find phones'));
    await settle(tester);
    expect(link.calls, contains('start Pixel 8 en'));
    expect(services.controller.linked, isFalse);
  });

  linkTest('leaving a conversation asks first, then ends the link', (
    tester,
  ) async {
    await setUpServices(tester);
    await pumpScreen(tester, const ConversationScreen());
    await openLink(tester);
    await connect(tester);
    await tester.tap(find.byTooltip('End the conversation'));
    await settle(tester);
    expect(find.text('End the conversation?'), findsOneWidget);
    await tester.tap(find.text('Stay'));
    await settle(tester);
    expect(find.byType(LinkScreen), findsOneWidget);
    await tester.tap(find.byTooltip('End the conversation'));
    await settle(tester);
    await tester.tap(find.text('End'));
    await settle(tester);
    expect(find.byType(LinkScreen), findsNothing);
    expect(link.calls.last, 'stop');
    expect(services.controller.linked, isFalse);
  });
}
