// A conversation of 500 turns: what the app remembers and builds must not
// grow with its length.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tradai/app/services.dart';
import 'package:tradai/catalog/catalog.dart';
import 'package:tradai/conversation/conversation_controller.dart';
import 'package:tradai/conversation/problem.dart';
import 'package:tradai/link/link_service.dart';
import 'package:tradai/ui/conversation_view.dart';

import '../link/fakes.dart';
import 'simulated_phone.dart';

void main() {
  late SimulatedPhone phone;

  setUp(() {
    problemLog = (_) {};
    phone = SimulatedPhone();
  });

  tearDown(() {
    phone.time.run(phone.controller.dispose);
    expect(phone.time.errors, isEmpty);
  });

  /// Runs what was asked for to its end: every sentence is spoken.
  Future<void> speakAll() async {
    while (!(phone.speak?.idle ?? true) || phone.audio.clip != null) {
      await phone.act(() {
        phone.speak?.step();
        phone.audio.finishClip();
      });
    }
  }

  /// Somebody says word [i], with silence around it.
  Future<void> say(int i) => phone.act(
    () => phone.audio
      ..hear(silentFrame())
      ..hear(wordFrame(i))
      ..hear(silentFrame()),
  );

  /// Checks that nothing grew between two moments of a conversation, both long
  /// after everything has reached its limit.
  Future<void> expectFlat(Future<void> Function(int turn) turn) async {
    Map<String, int>? early;
    for (var i = 1; i <= 500; i++) {
      await turn(i);
      await phone.time.advance(const Duration(seconds: 5));
      if (i == 100) early = phone.controller.remembered;
    }
    final late = phone.controller.remembered;
    for (final MapEntry(:key, :value) in late.entries) {
      // The number of sentences differs from turn to turn, three at most.
      final slack = key == 'clips to replay'
          ? ConversationController.replayTurns * 3
          : 0;
      expect(value, lessThanOrEqualTo(early![key]! + slack), reason: key);
    }
    expect(late['turns'], ConversationController.maxTurns);
    expect(late['requests'], 0);
    expect(late['clips'], 0);
  }

  test('on one phone, with both people talking', () async {
    await phone.act(() => phone.controller.toggle(Side.top));
    await expectFlat((i) async {
      await say(i);
      await speakAll();
    });
    expect(phone.shown, hasLength(500));
  });

  test('on two linked phones', () async {
    final partner = phone.newPartner();
    await phone.act(() => phone.controller.startLinked(partner));
    await expectFlat((i) async {
      if (i.isEven) {
        await say(i);
        await phone.act(partner.answer);
      } else {
        await phone.act(() => partner.say('partner $i'));
        await speakAll();
      }
    });
    expect(phone.shown, hasLength(500));
  });

  test('in the automatic mode', () async {
    await phone.act(phone.controller.startAutomatic);
    await phone.act(() => phone.controller.toggle(Side.bottom));
    await expectFlat((i) async {
      await say(i);
      await speakAll();
    });
  });

  test('that is interrupted again and again', () async {
    await phone.act(() => phone.controller.toggle(Side.top));
    await expectFlat((i) async {
      await say(i);
      await phone.act(phone.speak!.step);
      if (i % 7 == 0) await phone.act(phone.controller.stopSpeaking);
      if (i % 11 == 0) await phone.act(phone.speak!.die);
      if (i % 13 == 0) await phone.act(phone.listen!.die);
      if (i % 17 == 0) {
        await phone.act(phone.audio.callBegins);
        await phone.act(phone.audio.callEnds);
      }
      await speakAll();
    });
  });

  testWidgets('the screen builds no more for 500 turns than for 60', (
    tester,
  ) async {
    final controller = phone.controller;
    // The view reads the text size from the settings.
    final services = AppServices(
      tier: DeviceTier.standard,
      totalRamBytes: 4 * 1024 * 1024 * 1024,
      packsDir: '',
      settings: phone.settings,
      packs: phone.packs,
      controller: controller,
      link: LinkService(discovery: FakeDiscovery(FakeNetwork())),
    );
    Widget view([Key? key]) => AppScope(
      services: services,
      child: MaterialApp(
        home: Scaffold(
          body: ConversationView(
            key: key,
            side: Side.top,
            controller: controller,
          ),
        ),
      ),
    );
    await tester.pumpWidget(view());
    int built() => find
        .byWidgetPredicate((_) => true, skipOffstage: false)
        .evaluate()
        .length;

    var turns = 0;
    Future<int> talk(int until) async {
      await tester.runAsync(() async {
        if (turns == 0) {
          await phone.act(() => controller.toggle(Side.top));
          await phone.act(() => controller.setMuted(Side.bottom, true));
        }
        while (turns < until) {
          await say(++turns);
        }
      });
      await tester.pumpWidget(view(ValueKey(turns)));
      await tester.pump(const Duration(seconds: 1));
      return built();
    }

    final early = await talk(60);
    final late = await talk(500);
    expect(late, lessThanOrEqualTo(early + early ~/ 10));
    // The newest turn is in view.
    expect(find.textContaining('word500'), findsWidgets);
  });
}
