import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tradai/conversation/conversation_controller.dart';
import 'package:tradai/conversation/ports.dart' show AudioFocus;
import 'package:tradai/pipeline/listen_worker.dart';
import 'package:tradai/ui/conversation_screen.dart';

import 'fits.dart';

Widget _conversation() => const ConversationScreen();

/// The conversation screen, whose halves speak the languages of the two
/// people, not the one of the interface.
void main() => checkFits([
  FitCase('conversation, nothing said', _conversation, twoPeople: true),
  FitCase(
    'conversation, spoken to the top',
    _conversation,
    twoPeople: true,
    drive: (tester, talk) => talk.say(tester, Side.bottom),
  ),
  FitCase(
    'conversation, answering',
    _conversation,
    twoPeople: true,
    drive: (tester, talk) async {
      await talk.say(tester, Side.top);
      unawaited(talk.controller.stopSpeaking());
      await settleScreen(tester);
      unawaited(talk.controller.toggle(Side.bottom));
      await settleScreen(tester);
      talk.listen.controller
        ..add(const ListenSpeechStarted())
        ..add(const ListenPartial('It is two streets away, on the right'));
      await settleScreen(tester);
    },
  ),
  FitCase(
    'conversation, a problem',
    _conversation,
    twoPeople: true,
    drive: (tester, talk) async {
      talk.listen.languageError = StateError('Load model failed');
      await tester.runAsync(() => talk.controller.toggle(Side.bottom));
      await settleScreen(tester);
    },
  ),
  FitCase(
    'conversation, the microphone refused for good',
    _conversation,
    twoPeople: true,
    drive: (tester, talk) async {
      talk.audio
        ..permission = false
        ..refusedForGood = true;
      await tester.runAsync(() => talk.controller.toggle(Side.bottom));
      await settleScreen(tester);
    },
  ),
  FitCase(
    'conversation, a call',
    _conversation,
    twoPeople: true,
    drive: (tester, talk) async {
      await talk.say(tester, Side.top);
      talk.audio.focus.add(AudioFocus.paused);
      await settleScreen(tester);
    },
  ),
  FitCase(
    'conversation, packs missing',
    _conversation,
    twoPeople: true,
    installed: false,
  ),
  FitCase(
    'conversation, choosing a language',
    _conversation,
    twoPeople: true,
    drive: (tester, talk) async {
      if (find.byIcon(Icons.expand_less).evaluate().isEmpty) {
        await tester.tap(find.byIcon(Icons.expand_more).last);
      }
      await settleScreen(tester);
    },
  ),
  FitCase(
    'menu',
    _conversation,
    installed: false,
    drive: (tester, _) async {
      await tester.tap(find.byIcon(Icons.menu));
      await tester.pumpAndSettle();
    },
  ),
]);
