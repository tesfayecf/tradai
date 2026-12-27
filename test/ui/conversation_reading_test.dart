// How the text of a conversation behaves: a long translation follows the voice,
// people scroll back, answer, copy and listen again.
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tradai/conversation/conversation_controller.dart';
import 'package:tradai/pipeline/listen_worker.dart';
import 'package:tradai/ui/mic_button.dart';
import 'package:tradai/ui/speaker_panel.dart';

import 'conversation_stage.dart';

void main() {
  late ConversationStage stage;
  setUp(() => stage = ConversationStage());

  testWidgets('a long translation turns its pages while it is spoken', (
    tester,
  ) async {
    await stage.open(tester);
    final sentences = longText.split('. ').map((s) => '$s.').toList();
    sentences.last = sentences.last.substring(0, sentences.last.length - 1);
    await stage.say(tester, Side.top, sentences, done: false);
    final text = sentences.join(' ');
    final id = stage.services.controller.turns.last.id;
    var (view, lines) = stage.linesOn(tester, Side.bottom, text);
    expect(lines.last.bottom, greaterThan(view.size.height));
    expect(lines.first.top, greaterThanOrEqualTo(0));

    for (final (i, sentence) in sentences.indexed) {
      // Four seconds of voice for each sentence.
      stage.speak.audio(id, i, 4 * 22050);
      await tester.pump();
      await tester.pump();
      final start = text.indexOf(sentence);
      for (var second = 0; second < 4; second++) {
        await tester.pump(const Duration(milliseconds: 500));
        (view, lines) = stage.linesOn(tester, Side.bottom, text);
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
        stage.expectNoCutLine(tester, view);
        await tester.pump(const Duration(milliseconds: 500));
      }
      stage.audio.plays.last.complete(true);
      await tester.pump();
    }
    // The end was reached.
    expect(lines.last.bottom, lessThanOrEqualTo(view.size.height + 1));
  });

  testWidgets('people can scroll back; a new turn returns to the newest', (
    tester,
  ) async {
    await stage.open(tester);
    for (var i = 0; i < 12; i++) {
      await stage.say(tester, i.isEven ? Side.top : Side.bottom, [
        '$sentenceText $i',
      ]);
    }
    await stage.settle(tester);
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
    await stage.settle(tester);
    // It stays there while the newest turn goes on ...
    final there = position.pixels;
    expect(there, greaterThan(200));
    stage.speak.done(stage.services.controller.turns.last.id);
    await stage.settle(tester);
    expect(position.pixels, there);

    // ... and returns when somebody says something.
    await stage.say(tester, Side.top, [sentenceText]);
    await stage.settle(tester);
    expect(position.pixels, 0);
    final (view, lines) = stage.linesOn(tester, Side.bottom, sentenceText);
    expect(lines.first.top, greaterThanOrEqualTo(view.band.$1));
  });

  for (final size in const [Size(360, 740), Size(320, 568)]) {
    testWidgets('while someone answers, the question stays in view on '
        '${size.width.round()} x ${size.height.round()}', (tester) async {
      await stage.open(tester, size: size);
      await stage.say(tester, Side.bottom, [sentenceText]);
      await stage.say(tester, Side.top, [sentenceText]);
      await stage.services.controller.toggle(Side.bottom);
      await tester.pump();
      stage.listen.controller
        ..add(const ListenSpeechStarted())
        ..add(const ListenPartial(longText));
      await stage.settle(tester);
      final (view, lines) = stage.linesOn(tester, Side.bottom, sentenceText);
      expect(lines.first.top, greaterThanOrEqualTo(view.band.$1 - 0.5));
      stage.expectNoCutLine(tester, view);
      // Of what they say, the last words.
      expect(find.textContaining('of the station. …'), findsOneWidget);
      expect(find.textContaining('The train to the airport'), findsNothing);
    });
  }

  testWidgets('a turn is one element with both of its texts', (tester) async {
    final semantics = tester.ensureSemantics();
    await stage.open(tester);
    await stage.say(tester, Side.top, [shortText]);
    await stage.settle(tester);
    final id = stage.services.controller.turns.last.id;
    final turns = find.semantics
        .byPredicate((n) => n.identifier == 'turn-$id')
        .evaluate();
    expect(
      {for (final node in turns) node.label},
      {
        '$shortText\n${sourceOf(shortText)}',
        '${sourceOf(shortText)}\n$shortText',
      },
    );
    semantics.dispose();
  });

  testWidgets('holding a text copies it and says so in that half', (
    tester,
  ) async {
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await stage.open(tester);
    await stage.say(tester, Side.bottom, [sentenceText]);
    await stage.settle(tester);
    final top = find.byType(SpeakerPanel).first;

    // Spanish is spoken on top: the translation, large.
    await tester.longPress(
      find.descendant(of: top, matching: find.text(sentenceText)),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(copied, [sentenceText]);
    expect(
      find.descendant(of: top, matching: find.text('Copiado')),
      findsOneWidget,
    );
    expect(find.text('Copied'), findsNothing);
    // It goes away by itself.
    await tester.pump(const Duration(seconds: 2));
    await stage.settle(tester);
    expect(find.text('Copiado'), findsNothing);

    // The original, small.
    await tester.longPress(
      find.descendant(of: top, matching: find.text(sourceOf(sentenceText))),
    );
    await tester.pump();
    expect(copied.last, sourceOf(sentenceText));

    // On the other half, what its person said.
    await tester.longPress(
      find.descendant(
        of: find.byType(SpeakerPanel).last,
        matching: find.text(sourceOf(sentenceText)),
      ),
    );
    await tester.pump();
    expect(copied, hasLength(3));
    expect(copied.last, sourceOf(sentenceText));
    expect(find.text('Copied'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('a tap on a turn plays it again', (tester) async {
    await stage.open(tester);
    await stage.say(tester, Side.top, [shortText], done: false);
    final id = stage.services.controller.turns.last.id;
    stage.speak
      ..audio(id, 0)
      ..done(id);
    await stage.settle(tester);
    stage.audio.plays.last.complete(true);
    await stage.settle(tester);
    expect(stage.audio.plays, hasLength(1));
    await tester.tap(
      find.descendant(
        of: find.byType(SpeakerPanel).last,
        matching: find.text(shortText),
      ),
    );
    await stage.settle(tester);
    expect(stage.audio.plays, hasLength(2));
  });

  testWidgets('a word wider than the line shrinks instead of breaking', (
    tester,
  ) async {
    await stage.open(tester, size: const Size(320, 568), textScale: 2);
    const word = 'Geschwindigkeitsbegrenzung';
    await stage.say(tester, Side.top, [word]);
    await stage.settle(tester);
    final (_, lines) = stage.linesOn(tester, Side.bottom, word);
    expect(lines, hasLength(1));
  });

  testWidgets('the button makes room for text and stays easy to hit', (
    tester,
  ) async {
    await stage.open(tester);
    final button = find.byType(MicButton).last;
    expect(tester.getSize(button).width, MicButton.largeSize);
    await stage.say(tester, Side.top, [shortText]);
    await stage.settle(tester);
    final size = tester.getSize(button);
    expect(size.width, lessThan(MicButton.largeSize));
    expect(size.shortestSide, greaterThanOrEqualTo(56));
  });
}
