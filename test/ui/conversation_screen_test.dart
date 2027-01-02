import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tradai/app/services.dart';
import 'package:tradai/catalog/pack_store.dart';
import 'package:tradai/conversation/conversation_controller.dart';
import 'package:tradai/conversation/ports.dart' show AudioFocus;
import 'package:tradai/core/storage/settings_store.dart';
import 'package:tradai/link/link_service.dart';
import 'package:tradai/ui/conversation_screen.dart';
import 'package:tradai/ui/settings_screen.dart';
import 'package:tradai/ui/speaker_panel.dart';

import '../conversation/fakes.dart';
import '../link/fakes.dart' show FakeDiscovery, FakeNetwork;

import 'package:tradai/pipeline/listen_worker.dart';

void main() {
  late Directory dir;
  late AppServices services;
  late FakeListen listen;
  late FakeAudio audio;
  late FakeSpeak speak;

  /// Builds the services with fakes; [installed] decides whether the packs
  /// of Spanish and English are on disk.
  Future<void> setUpServices(WidgetTester tester, {required bool installed}) {
    return tester.runAsync(() async {
      dir = Directory.systemTemp.createTempSync('tradai_screen_test');
      final SettingsStore settings = await settingsStoreIn(dir.path);
      final PackStore packs = installed
          ? await installedPackStore('${dir.path}/packs')
          : PackStore('${dir.path}/packs');
      listen = FakeListen();
      speak = FakeSpeak();
      final controller = ConversationController(
        settings: settings,
        packs: packs,
        audio: audio = FakeAudio(),
        listenFactory: (_) async => listen,
        speakFactory: () async => speak,
      );
      services = AppServices(
        tier: DeviceTier.standard,
        totalRamBytes: 4 * 1024 * 1024 * 1024,
        packsDir: '${dir.path}/packs',
        settings: settings,
        packs: packs,
        controller: controller,
        link: LinkService(discovery: FakeDiscovery(FakeNetwork())),
      );
    });
  }

  Future<void> pumpScreen(WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 740) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        // Above the navigator, as in the app: the menu needs it too.
        builder: (context, child) =>
            AppScope(services: services, child: child!),
        home: const ConversationScreen(),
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

  testWidgets('shows two panels and the top one is rotated', (tester) async {
    await setUpServices(tester, installed: true);
    await pumpScreen(tester);

    expect(find.byType(SpeakerPanel), findsNWidgets(2));
    final rotated = find.ancestor(
      of: find.byType(SpeakerPanel).first,
      matching: find.byWidgetPredicate(
        (w) => w is RotatedBox && w.quarterTurns == 2,
      ),
    );
    expect(rotated, findsOneWidget);
    expect(
      find.ancestor(
        of: find.byType(SpeakerPanel).last,
        matching: find.byType(RotatedBox),
      ),
      findsNothing,
    );
  });

  testWidgets('each panel shows its language and its hint', (tester) async {
    await setUpServices(tester, installed: true);
    await pumpScreen(tester);

    // Defaults: Spanish on top, English at the bottom.
    expect(find.text('Español'), findsOneWidget);
    expect(find.text('English'), findsOneWidget);
    expect(find.text('Toca para hablar'), findsOneWidget);
    expect(find.text('Tap to speak'), findsOneWidget);
    expect(find.textContaining('Language packs needed'), findsNothing);
  });

  testWidgets('tapping a mic listens and shows the hint in its language', (
    tester,
  ) async {
    await setUpServices(tester, installed: true);
    await pumpScreen(tester);

    final topMic = find.descendant(
      of: find.byType(SpeakerPanel).first,
      matching: find.byIcon(Icons.mic),
    );
    await tester.tap(topMic);
    await tester.pump();
    await tester.pump();

    expect(services.controller.phase, ConversationPhase.listening);
    expect(find.text('Habla ahora'), findsOneWidget);
    expect(find.text('Tap to speak'), findsOneWidget);

    // A voice is detected: the hint and an empty caption show it.
    listen.controller.add(const ListenSpeechStarted());
    await tester.pump();
    await tester.pump();
    expect(find.text('Escuchando…'), findsOneWidget);
    expect(find.text('…'), findsOneWidget);
    expect(find.bySemanticsLabel('Terminar de hablar'), findsOneWidget);
  });

  testWidgets('the bar has two buttons; the menu names the other screens', (
    tester,
  ) async {
    await setUpServices(tester, installed: true);
    await pumpScreen(tester);

    expect(find.byTooltip('Swap languages'), findsOneWidget);
    expect(find.byTooltip('Menu'), findsOneWidget);
    expect(tester.widget<Badge>(find.byType(Badge)).isLabelVisible, isFalse);

    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
    for (final name in [
      'Automatic translation',
      'Connect to another phone',
      'Language packs',
      'Settings',
    ]) {
      expect(find.widgetWithText(ListTile, name), findsOneWidget);
    }
    // The two modes also say what they are for.
    expect(find.text('Each person uses their own phone.'), findsOneWidget);
    expect(find.textContaining('which language is spoken'), findsOneWidget);
    // Nothing is missing.
    expect(find.byType(Badge), findsOneWidget);

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(ConversationScreen), findsOneWidget);
    expect(find.text('Automatic translation'), findsNothing);
  });

  testWidgets('swapping exchanges the languages of the halves', (tester) async {
    await setUpServices(tester, installed: true);
    await pumpScreen(tester);
    await tester.tap(find.byTooltip('Swap languages'));
    await tester.pump();
    expect(services.settings.value.topLanguage, 'en');
    expect(services.settings.value.bottomLanguage, 'es');
  });

  testWidgets('missing packs show on the menu button and in the menu', (
    tester,
  ) async {
    await setUpServices(tester, installed: false);
    await pumpScreen(tester);
    final missing = services.packs
        .missing(services.controller.requiredPacks())
        .length;
    final button = tester.widget<Badge>(find.byType(Badge));
    expect(button.isLabelVisible, isTrue);
    expect(find.text('$missing'), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp('Menu. Language packs, $missing missing')),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.widgetWithText(ListTile, 'Language packs'),
        matching: find.text('$missing'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('shows the missing packs in each language, without the mic', (
    tester,
  ) async {
    await setUpServices(tester, installed: false);
    await pumpScreen(tester);

    expect(find.text('Language packs needed'), findsOneWidget);
    expect(find.text('Faltan paquetes de idioma'), findsOneWidget);
    expect(find.text('Language packs'), findsOneWidget);
    expect(find.text('Paquetes de idioma'), findsOneWidget);
    expect(tester.widget<Badge>(find.byType(Badge)).isLabelVisible, isTrue);
    // Nothing to start until the packs are there.
    expect(find.byIcon(Icons.mic), findsNothing);
    expect(find.text('Tap to speak'), findsNothing);
    expect(services.controller.phase, ConversationPhase.idle);
  });

  testWidgets('the mute button does not push the language aside', (
    tester,
  ) async {
    // Without the packs the language is above the notice, beside the button.
    await setUpServices(tester, installed: false);
    await pumpScreen(tester);

    for (final name in ['Español', 'English']) {
      final pill = find.ancestor(
        of: find.text(name),
        matching: find.byType(InkWell),
      );
      expect(tester.getCenter(pill).dx, moreOrLessEquals(180), reason: name);
    }
  });

  testWidgets('the language pill opens the choice in place of the turns', (
    tester,
  ) async {
    await setUpServices(tester, installed: true);
    await pumpScreen(tester);

    await tester.tap(find.text('English'));
    await tester.pump();
    expect(find.text('Français'), findsOneWidget);

    await tester.tap(find.text('Français'));
    await tester.pump();
    expect(services.settings.value.bottomLanguage, 'fr');
    expect(find.text('Deutsch'), findsNothing);
  });

  testWidgets('with large text on a small phone the way on is in sight', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568) * 3;
    tester.view.devicePixelRatio = 3;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await setUpServices(tester, installed: false);
    await pumpScreen(tester);

    // Both halves' buttons can be hit where they are, without scrolling.
    expect(find.byType(FilledButton).hitTestable(), findsNWidgets(2));
  });

  testWidgets('a screen reader gets each half in its own language', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await setUpServices(tester, installed: true);
    await pumpScreen(tester);

    for (final (label, language) in [
      ('Empezar a escuchar', 'es'),
      ('Start listening', 'en'),
    ]) {
      final mic = tester.getSemantics(find.bySemanticsLabel(label));
      expect(mic, isSemantics(isButton: true, hasTapAction: true));
      expect(mic.getSemanticsData().locale, Locale(language));
    }
    expect(find.byTooltip('Silenciar Español'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('each half has a mute button for its language', (tester) async {
    await setUpServices(tester, installed: true);
    await pumpScreen(tester);

    expect(find.byIcon(Icons.volume_up_outlined), findsNWidgets(2));
    await tester.tap(find.byTooltip('Mute English'));
    await tester.pump();

    expect(services.controller.isMuted(Side.bottom), isTrue);
    expect(services.controller.isMuted(Side.top), isFalse);
    expect(find.byIcon(Icons.volume_off), findsOneWidget);
    expect(find.byTooltip('Unmute English'), findsOneWidget);

    await tester.tap(find.byTooltip('Unmute English'));
    await tester.pump();
    expect(services.controller.isMuted(Side.bottom), isFalse);
  });

  testWidgets('shows turns and the live caption of the listening side', (
    tester,
  ) async {
    await setUpServices(tester, installed: true);
    await pumpScreen(tester);
    await services.controller.toggle(Side.bottom);
    await tester.pump();

    listen.controller.add(const ListenFinal('hello there', 'en'));
    await tester.pump();
    await tester.pump();
    // Own panel shows the source; the other panel shows it as the original.
    expect(find.text('hello there'), findsNWidgets(2));

    listen.controller.add(const ListenPartial('how are'));
    await tester.pump();
    await tester.pump();
    final caption = tester.widget<Text>(find.text('how are …'));
    expect(caption.style?.fontStyle, FontStyle.italic);
    expect(find.text('how are …'), findsOneWidget);
  });

  testWidgets('only the half that is spoken to shows the stop button', (
    tester,
  ) async {
    await setUpServices(tester, installed: true);
    await pumpScreen(tester);
    final controller = services.controller;
    Finder onHalf(Side side, Finder what) => find.descendant(
      of: find.byWidgetPredicate((w) => w is SpeakerPanel && w.side == side),
      matching: what,
    );
    Color frame(Side side) {
      final box = tester.widget<AnimatedContainer>(
        onHalf(side, find.byType(AnimatedContainer)).first,
      );
      final border = (box.decoration! as BoxDecoration).border! as Border;
      return border.top.color;
    }

    await controller.toggle(Side.bottom);
    await tester.pump();
    final listening = frame(Side.bottom);
    expect(listening.a, 1);
    expect(frame(Side.top).a, 0);

    listen.controller.add(const ListenFinal('hello there', 'en'));
    await tester.pump();
    await tester.pump();
    speak
      ..sentence(0, 0, 'hello there', 'hola')
      ..audio(0, 0);
    await tester.pump();
    await tester.pump();
    expect(controller.speaking, isTrue);
    expect(onHalf(Side.top, find.byIcon(Icons.stop_rounded)), findsOneWidget);
    expect(find.text('Hablando… toca para parar'), findsOneWidget);
    expect(onHalf(Side.bottom, find.byIcon(Icons.mic)), findsOneWidget);
    expect(find.text('The other person hears your words'), findsOneWidget);
    // Who is spoken to stands out, in another colour than who is listened to.
    expect(frame(Side.top).a, 1);
    expect(frame(Side.top), isNot(listening));
    expect(frame(Side.bottom).a, 0);

    // A tap on either half still interrupts and listens to it.
    await tester.tap(onHalf(Side.bottom, find.byIcon(Icons.mic)));
    await tester.pump();
    await tester.pump();
    expect(controller.speaking, isFalse);
    expect(controller.activeSide, Side.bottom);
    expect(find.text('Speak now'), findsOneWidget);
  });

  testWidgets('a start problem is shown in each language with its fix', (
    tester,
  ) async {
    await setUpServices(tester, installed: true);
    await pumpScreen(tester);
    listen.languageError = StateError('Load model failed: protobuf');
    await tester.runAsync(() => services.controller.toggle(Side.bottom));
    await tester.pump();

    expect(services.controller.phase, ConversationPhase.error);
    expect(find.text('A language pack is missing or damaged.'), findsOneWidget);
    expect(
      find.text('Falta un paquete de idioma o está dañado.'),
      findsOneWidget,
    );
    expect(find.text('Language packs'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);

    // Fixed: a new start clears the card.
    listen.languageError = null;
    await tester.runAsync(() => services.controller.toggle(Side.bottom));
    await tester.pump();
    expect(find.text('A language pack is missing or damaged.'), findsNothing);
    expect(find.text('Speak now'), findsOneWidget);
  });

  testWidgets('a microphone refused for good leads to the settings', (
    tester,
  ) async {
    await setUpServices(tester, installed: true);
    await pumpScreen(tester);
    audio
      ..permission = false
      ..refusedForGood = true;
    await tester.runAsync(() => services.controller.toggle(Side.bottom));
    await tester.pump();

    expect(find.textContaining("Allow it in the phone's settings"), findsOne);
    expect(find.textContaining('Permítelo en los ajustes'), findsOne);
    await tester.tap(find.text('Open settings'));
    expect(audio.settingsOpened, 1);
  });

  testWidgets('a failure is told in words, not as an exception', (
    tester,
  ) async {
    await setUpServices(tester, installed: true);
    await pumpScreen(tester);
    await services.controller.toggle(Side.bottom);
    listen.controller.add(const ListenError('Bad state: tensor 3 of 7'));
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('tensor'), findsNothing);
    expect(find.textContaining('went wrong while listening'), findsOne);
  });

  testWidgets('both halves say that a call pauses the conversation', (
    tester,
  ) async {
    await setUpServices(tester, installed: true);
    await pumpScreen(tester);
    await services.controller.toggle(Side.bottom);
    audio.focus.add(AudioFocus.paused);
    await tester.pump();
    await tester.pump();
    expect(find.text('Paused. It goes on by itself.'), findsOne);
    expect(find.text('En pausa. Seguirá sola.'), findsOne);
    audio.focus.add(AudioFocus.held);
    await tester.pump();
    await tester.pump();
    expect(find.text('Speak now'), findsOne);
  });

  testWidgets('speech that was not understood is pointed out', (tester) async {
    await setUpServices(tester, installed: true);
    await pumpScreen(tester);
    await services.controller.toggle(Side.bottom);
    await tester.pump();

    listen.controller.add(const ListenSpeechStarted());
    await tester.pump();
    // Real time passes between the two events.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 950)),
    );
    listen.controller.add(const ListenFinal('', 'en'));
    await tester.pump();
    await tester.pump();

    expect(
      find.text("Didn't catch that. Please say it again."),
      findsOneWidget,
    );
    // The hint goes away by itself.
    await tester.pump(ConversationController.hintDuration);
    await tester.pump();
    expect(find.text('Speak now'), findsOneWidget);
  });
}
