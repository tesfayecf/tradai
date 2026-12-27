// What people can read on the conversation screen: the newest translation,
// whole and from its top, on both halves, at the sizes of the phones and of
// the text people use.
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tradai/conversation/conversation_controller.dart';
import 'package:tradai/pipeline/listen_worker.dart';

import 'conversation_stage.dart';

void main() {
  late ConversationStage stage;
  setUp(() => stage = ConversationStage());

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
      await stage.open(tester, size: size, textScale: scale);
      for (final text in [shortText, sentenceText, longText]) {
        for (final speaker in Side.values) {
          await stage.say(tester, speaker, [text]);
          await stage.settle(tester);
          final (view, lines) = stage.linesOn(tester, speaker.other, text);
          final (top, bottom) = view.band;
          expect(lines.first.top, greaterThanOrEqualTo(top), reason: text);
          expect(lines.first.bottom, lessThanOrEqualTo(bottom), reason: text);
          // At a glance: short sentences whole, long ones by three lines.
          final shown = lines.where((l) => l.bottom <= bottom + 0.5).length;
          expect(
            shown,
            greaterThanOrEqualTo(text == longText ? 3 : lines.length),
            reason: '$shown of ${lines.length} lines of "$text" show',
          );
          stage.expectNoCutLine(tester, view);
        }
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('$name: so it does after 40 turns', (tester) async {
      await stage.open(tester, size: size, textScale: scale);
      // Said in one go, as only the end matters.
      await stage.services.controller.toggle(Side.top);
      await tester.pump();
      for (var i = 0; i < 39; i++) {
        stage.listen.controller.add(
          ListenFinal(sourceOf('$sentenceText $i'), 'es'),
        );
      }
      await tester.pump();
      for (final turn in stage.services.controller.turns) {
        stage.speak
          ..sentence(turn.id, 0, '', '$sentenceText ${turn.id}')
          ..done(turn.id);
      }
      await tester.pump();
      await stage.say(tester, Side.bottom, ['$shortText 39']);
      await stage.settle(tester);
      expect(stage.services.controller.turns, hasLength(40));
      for (final (side, text) in [
        (Side.top, '$shortText 39'),
        (Side.bottom, sourceOf('$shortText 39')),
      ]) {
        final (view, lines) = stage.linesOn(tester, side, text);
        final (top, bottom) = view.band;
        expect(lines.first.top, greaterThanOrEqualTo(top));
        expect(lines.last.bottom, lessThanOrEqualTo(bottom));
        stage.expectNoCutLine(tester, view);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
