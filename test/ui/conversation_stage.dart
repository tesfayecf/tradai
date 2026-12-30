// A conversation on the conversation screen, with a phone's font, and the lines
// of text that can be read on it: what the tests of what people can read
// share.
import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tradai/app/app.dart';
import 'package:tradai/app/services.dart';
import 'package:tradai/conversation/conversation_controller.dart';
import 'package:tradai/core/storage/settings_store.dart';
import 'package:tradai/link/link_service.dart';
import 'package:tradai/pipeline/listen_worker.dart';
import 'package:tradai/ui/conversation_list.dart';
import 'package:tradai/ui/conversation_screen.dart';
import 'package:tradai/ui/speaker_panel.dart';

import '../conversation/fakes.dart';
import '../link/fakes.dart' show FakeDiscovery, FakeNetwork;

/// A few words.
const shortText = 'It is there.';

/// A sentence of a normal length.
const sentenceText =
    'It is two streets away, on the right, next to the church.';

/// Longer than any screen.
const longText =
    'The train to the airport leaves every twenty minutes from platform '
    'three. You can buy the ticket from the machine next to the stairs. '
    'If the machine does not take your card, ask at the office on the other '
    'side of the hall. It is open until nine in the evening. The last train '
    'leaves at half past eleven, and after that there is a bus from the '
    'square in front of the station.';

/// What was said for the translation [text]: other words of the same length.
String sourceOf(String text) => text.replaceAll('e', 'é');

/// The conversation screen of one test.
class ConversationStage {
  static bool _fontLoaded = false;

  late AppServices services;
  late FakeListen listen;
  late FakeSpeak speak;
  late FakeAudio audio;

  /// Shows the screen on a phone of [size] with text at [textScale], the app
  /// set to [textSize].
  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(360, 740),
    double textScale = 1,
    TextSize textSize = TextSize.normal,
  }) async {
    // Letters as wide as a phone's; the test font's are twice as wide.
    final fonts =
        '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/'
        'material_fonts';
    await tester.runAsync(() async {
      if (!_fontLoaded) {
        final loader = FontLoader('Roboto');
        for (final name in ['Regular', 'Medium', 'Bold', 'Italic']) {
          loader.addFont(
            Future.value(
              ByteData.sublistView(
                File('$fonts/Roboto-$name.ttf').readAsBytesSync(),
              ),
            ),
          );
        }
        await loader.load();
        _fontLoaded = true;
      }
      final dir = Directory.systemTemp.createTempSync('tradai_text_test');
      addTearDown(() => dir.deleteSync(recursive: true));
      final settings = await settingsStoreIn(dir.path);
      await settings.update(settings.value.copyWith(textSize: textSize));
      final packs = await installedPackStore('${dir.path}/packs');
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
        link: LinkService(discovery: FakeDiscovery(FakeNetwork())),
      );
    });
    addTearDown(services.dispose);
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = size * 3;
    // The status bar and the navigation bar.
    tester.view.padding = const FakeViewPadding(top: 72, bottom: 48);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        theme: tradaiTheme(),
        home: AppScope(services: services, child: const ConversationScreen()),
      ),
    );
  }

  /// Lets the animations end.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  /// [side] says something whose translation is [translation], without a
  /// voice.
  Future<void> say(
    WidgetTester tester,
    Side side,
    List<String> translation, {
    bool done = true,
  }) async {
    final controller = services.controller;
    if (controller.activeSide != side) await controller.toggle(side);
    await tester.pump();
    listen.controller.add(
      ListenFinal(sourceOf(translation.join(' ')), controller.language(side)),
    );
    await tester.pump();
    await tester.pump();
    final id = controller.turns.last.id;
    for (final (i, sentence) in translation.indexed) {
      speak.sentence(id, i, sentence, sentence);
    }
    if (done) speak.done(id);
    await tester.pump();
    await tester.pump();
  }

  /// The person on top says [turns] sentences in one go.
  Future<void> sayOften(WidgetTester tester, int turns) async {
    await services.controller.toggle(Side.top);
    await tester.pump();
    for (var i = 0; i < turns; i++) {
      listen.controller.add(ListenFinal(sourceOf('$sentenceText $i'), 'es'));
    }
    await tester.pump();
    for (final turn in services.controller.turns) {
      speak
        ..sentence(turn.id, 0, '', '$sentenceText ${turn.id}')
        ..done(turn.id);
    }
    await tester.pump();
    await tester.pump();
  }

  /// The box of the text of the half of [side], and in its coordinates the
  /// lines of the newest entry's main text, which says [text].
  (RenderWholeLines, List<Rect>) linesOn(
    WidgetTester tester,
    Side side,
    String text,
  ) {
    final half = find.byWidgetPredicate(
      (w) => w is SpeakerPanel && w.side == side,
    );
    final view = tester.renderObject<RenderWholeLines>(
      find.descendant(
        of: half,
        matching: find.byElementPredicate(
          (e) => e is RenderObjectElement && e.renderObject is RenderWholeLines,
        ),
      ),
    );
    RenderParagraph? main;
    for (final element
        in find.descendant(of: half, matching: find.text(text)).evaluate()) {
      final paragraph = element.renderObject! as RenderParagraph;
      if (main == null || paragraph.size.height >= main.size.height) {
        main = paragraph;
      }
    }
    final toView = main!.getTransformTo(view);
    return (
      view,
      [
        for (final line in linesOf(main))
          MatrixUtils.transformRect(toView, line),
      ],
    );
  }

  /// No line of the half of [side] is cut by an edge of what is drawn.
  void expectNoCutLine(WidgetTester tester, RenderWholeLines view) {
    final (top, bottom) = view.band;
    void visit(RenderObject object) {
      if (object is RenderParagraph) {
        for (final line in linesOf(object)) {
          final rect = MatrixUtils.transformRect(
            object.getTransformTo(view),
            line,
          );
          for (final edge in [top, bottom]) {
            expect(
              rect.top < edge - 1 && rect.bottom > edge + 1,
              isFalse,
              reason: '"${object.text.toPlainText()}": $rect cut at $edge',
            );
          }
        }
        return;
      }
      object.visitChildren(visit);
    }

    visit(view);
  }
}
