// Renders the screens in their main states to PNG files, for reviewing the
// design without a phone or an emulator. Opt-in: skipped unless SHOTS names
// an output folder (see DEVELOP.md, "Screenshots without a device"). The
// screen is a budget phone's, 360 x 740 dp; fonts come from the Flutter SDK.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tradai/app/app.dart';
import 'package:tradai/app/services.dart';
import 'package:tradai/catalog/pack_store.dart';
import 'package:tradai/conversation/conversation_controller.dart';
import 'package:tradai/pipeline/listen_worker.dart';
import 'package:tradai/ui/conversation_screen.dart';
import 'package:tradai/ui/packs_screen.dart';
import 'package:tradai/ui/settings_screen.dart';

import 'conversation/fakes.dart';

final _out = Platform.environment['SHOTS'];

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
  });

  late Directory dir;
  late AppServices services;
  late FakeListen listen;
  late FakeSpeak speak;
  late FakeAudio audio;

  Future<void> setUp(WidgetTester tester, {bool installed = true}) =>
      tester.runAsync(() async {
        dir = Directory.systemTemp.createTempSync('tradai_shots');
        addTearDown(() => dir.deleteSync(recursive: true));
        final settings = await settingsStoreIn(dir.path);
        final PackStore packs = installed
            ? await installedPackStore('${dir.path}/packs')
            : PackStore('${dir.path}/packs');
        listen = FakeListen();
        speak = FakeSpeak();
        audio = FakeAudio();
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
        );
      });

  Future<void> show(WidgetTester tester, Widget home) async {
    // A budget phone: 360 x 740 dp.
    tester.view.physicalSize = const Size(1080, 2220);
    tester.view.devicePixelRatio = 3;
    tester.view.padding = const FakeViewPadding(top: 72, bottom: 48);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: tradaiTheme(),
        builder: (context, child) =>
            AppScope(services: services, child: child!),
        home: RepaintBoundary(key: const ValueKey('shot'), child: home),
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
      final image = await boundary.toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$_out/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    });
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

  testWidgets('packs', (tester) async {
    await setUp(tester, installed: false);
    await show(tester, const PacksScreen());
    await shot(tester, '08-packs');
  }, skip: skip);

  testWidgets('settings', (tester) async {
    await setUp(tester);
    await show(tester, const SettingsScreen());
    await shot(tester, '09-settings');
  }, skip: skip);
}
