// What people can read on the conversation screen: the newest translation,
// whole and from its top, on both halves, at the sizes of the phones and of
// the text people use.
import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tradai/app/app.dart';
import 'package:tradai/app/services.dart';
import 'package:tradai/conversation/conversation_controller.dart';
import 'package:tradai/link/link_service.dart';
import 'package:tradai/pipeline/listen_worker.dart';
import 'package:tradai/ui/conversation_list.dart';
import 'package:tradai/ui/conversation_screen.dart';
import 'package:tradai/ui/mic_button.dart';
import 'package:tradai/ui/speaker_panel.dart';

import '../conversation/fakes.dart';
import '../link/fakes.dart' show FakeDiscovery, FakeNetwork;

const _short = 'It is there.';
const _sentence = 'It is two streets away, on the right, next to the church.';
const _long =
    'The train to the airport leaves every twenty minutes from platform '
    'three. You can buy the ticket from the machine next to the stairs. '
    'If the machine does not take your card, ask at the office on the other '
    'side of the hall. It is open until nine in the evening. The last train '
    'leaves at half past eleven, and after that there is a bus from the '
    'square in front of the station.';

/// What was said for the translation [text]: other words of the same length.
String _source(String text) => text.replaceAll('e', 'é');

void main() {
  late AppServices services;
  late FakeListen listen;
  late FakeSpeak speak;
  late FakeAudio audio;

  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(360, 740),
    double textScale = 1,
  }) async {
    // Letters as wide as a phone's; the test font's are twice as wide.
    final fonts =
        '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/'
        'material_fonts';
    await tester.runAsync(() async {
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
      final dir = Directory.systemTemp.createTempSync('tradai_text_test');
      addTearDown(() => dir.deleteSync(recursive: true));
      final settings = await settingsStoreIn(dir.path);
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
      ListenFinal(_source(translation.join(' ')), controller.language(side)),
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

  final sizes = [
    (const Size(360, 740), 1.0),
    (const Size(320, 568), 1.0),
    (const Size(360, 740), 2.0),
    (const Size(320, 568), 2.0),
  ];

  for (final (size, scale) in sizes) {
    final name = '${size.width.round()} x ${size.height.round()}, text $scale';

    testWidgets('$name: the newest translation starts at its top', (
      tester,
    ) async {
      await open(tester, size: size, textScale: scale);
      for (final text in [_short, _sentence, _long]) {
        for (final speaker in Side.values) {
          await say(tester, speaker, [text]);
          await settle(tester);
          final (view, lines) = linesOn(tester, speaker.other, text);
          final (top, bottom) = view.band;
          expect(lines.first.top, greaterThanOrEqualTo(top), reason: text);
          expect(lines.first.bottom, lessThanOrEqualTo(bottom), reason: text);
          // At a glance: short sentences whole, long ones by three lines.
          final shown = lines.where((l) => l.bottom <= bottom + 0.5).length;
          expect(
            shown,
            greaterThanOrEqualTo(text == _long ? 3 : lines.length),
            reason: '$shown of ${lines.length} lines of "$text" show',
          );
          expectNoCutLine(tester, view);
        }
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('$name: so it does after 40 turns', (tester) async {
      await open(tester, size: size, textScale: scale);
      // Said in one go, as only the end matters.
      await services.controller.toggle(Side.top);
      await tester.pump();
      for (var i = 0; i < 39; i++) {
        listen.controller.add(ListenFinal(_source('$_sentence $i'), 'es'));
      }
      await tester.pump();
      for (final turn in services.controller.turns) {
        speak
          ..sentence(turn.id, 0, '', '$_sentence ${turn.id}')
          ..done(turn.id);
      }
      await tester.pump();
      await say(tester, Side.bottom, ['$_short 39']);
      await settle(tester);
      expect(services.controller.turns, hasLength(40));
      for (final (side, text) in [
        (Side.top, '$_short 39'),
        (Side.bottom, _source('$_short 39')),
      ]) {
        final (view, lines) = linesOn(tester, side, text);
        final (top, bottom) = view.band;
        expect(lines.first.top, greaterThanOrEqualTo(top));
        expect(lines.last.bottom, lessThanOrEqualTo(bottom));
        expectNoCutLine(tester, view);
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a long translation turns its pages while it is spoken', (
    tester,
  ) async {
    await open(tester);
    final sentences = _long.split('. ').map((s) => '$s.').toList();
    sentences.last = sentences.last.substring(0, sentences.last.length - 1);
    await say(tester, Side.top, sentences, done: false);
    final text = sentences.join(' ');
    final id = services.controller.turns.last.id;
    var (view, lines) = linesOn(tester, Side.bottom, text);
    expect(lines.last.bottom, greaterThan(view.size.height));
    expect(lines.first.top, greaterThanOrEqualTo(0));

    for (final (i, sentence) in sentences.indexed) {
      // Four seconds of voice for each sentence.
      speak.audio(id, i, 4 * 22050);
      await tester.pump();
      await tester.pump();
      final start = text.indexOf(sentence);
      for (var second = 0; second < 4; second++) {
        await tester.pump(const Duration(milliseconds: 500));
        (view, lines) = linesOn(tester, Side.bottom, text);
        final (top, bottom) = view.band;
        final spoken = tester
            .renderObject<RenderParagraph>(
              find.descendant(
                of: find.byType(SpeakerPanel).last,
                matching: find.text(text),
              ),
            )
            .getBoxesForSelection(
              TextSelection(
                baseOffset: start,
                extentOffset: start + sentence.length,
              ),
            );
        // The line being said, by the time that has passed.
        final said = lines
            .where(
              (l) =>
                  l.top - lines.first.top >= spoken.first.top - 1 &&
                  l.bottom - lines.first.top <= spoken.last.bottom + 9,
            )
            .toList();
        final line = said[(said.length * (second + 0.5) / 4).floor()];
        expect(line.top, greaterThanOrEqualTo(top - 1), reason: sentence);
        expect(line.bottom, lessThanOrEqualTo(bottom + 1), reason: sentence);
        expectNoCutLine(tester, view);
        await tester.pump(const Duration(milliseconds: 500));
      }
      audio.plays.last.complete(true);
      await tester.pump();
    }
    // The end was reached.
    expect(lines.last.bottom, lessThanOrEqualTo(view.size.height + 1));
  });

  testWidgets('people can scroll back; a new turn returns to the newest', (
    tester,
  ) async {
    await open(tester);
    for (var i = 0; i < 12; i++) {
      await say(tester, i.isEven ? Side.top : Side.bottom, ['$_sentence $i']);
    }
    await settle(tester);
    final list = find.descendant(
      of: find.byType(SpeakerPanel).last,
      matching: find.byType(ListView),
    );
    final position = tester
        .state<ScrollableState>(
          find.descendant(of: list, matching: find.byType(Scrollable)),
        )
        .position;
    expect(position.pixels, 0);
    await tester.drag(list, const Offset(0, 300));
    await settle(tester);
    // It stays there while the newest turn goes on ...
    final there = position.pixels;
    expect(there, greaterThan(200));
    speak.done(services.controller.turns.last.id);
    await settle(tester);
    expect(position.pixels, there);

    // ... and returns when somebody says something.
    await say(tester, Side.top, [_sentence]);
    await settle(tester);
    expect(position.pixels, 0);
    final (view, lines) = linesOn(tester, Side.bottom, _sentence);
    expect(lines.first.top, greaterThanOrEqualTo(view.band.$1));
  });

  for (final size in const [Size(360, 740), Size(320, 568)]) {
    testWidgets('while someone answers, the question stays in view on '
        '${size.width.round()} x ${size.height.round()}', (tester) async {
      await open(tester, size: size);
      await say(tester, Side.bottom, [_sentence]);
      await say(tester, Side.top, [_sentence]);
      await services.controller.toggle(Side.bottom);
      await tester.pump();
      listen.controller
        ..add(const ListenSpeechStarted())
        ..add(const ListenPartial(_long));
      await settle(tester);
      final (view, lines) = linesOn(tester, Side.bottom, _sentence);
      expect(lines.first.top, greaterThanOrEqualTo(view.band.$1 - 0.5));
      expectNoCutLine(tester, view);
      // Of what they say, the last words.
      expect(find.textContaining('of the station. …'), findsOneWidget);
      expect(find.textContaining('The train to the airport'), findsNothing);
    });
  }

  testWidgets('a turn is one element with both of its texts', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester);
    await say(tester, Side.top, [_short]);
    await settle(tester);
    final id = services.controller.turns.last.id;
    final turns = find.semantics
        .byPredicate((n) => n.identifier == 'turn-$id')
        .evaluate();
    expect(
      {for (final node in turns) node.label},
      {'$_short\n${_source(_short)}', '${_source(_short)}\n$_short'},
    );
    semantics.dispose();
  });

  testWidgets('a word wider than the line shrinks instead of breaking', (
    tester,
  ) async {
    await open(tester, size: const Size(320, 568), textScale: 2);
    const word = 'Geschwindigkeitsbegrenzung';
    await say(tester, Side.top, [word]);
    await settle(tester);
    final (_, lines) = linesOn(tester, Side.bottom, word);
    expect(lines, hasLength(1));
  });

  testWidgets('the button makes room for text and stays easy to hit', (
    tester,
  ) async {
    await open(tester);
    final button = find.byType(MicButton).last;
    expect(tester.getSize(button).width, MicButton.largeSize);
    await say(tester, Side.top, [_short]);
    await settle(tester);
    final size = tester.getSize(button);
    expect(size.width, lessThan(MicButton.largeSize));
    expect(size.shortestSide, greaterThanOrEqualTo(56));
  });
}
