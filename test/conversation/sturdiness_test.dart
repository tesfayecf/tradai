// Overlapping taps, slow or failing parts of the phone and changes in the
// middle of a sentence: what the random events (random_events_test.dart)
// found, one test each.
import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/conversation/conversation_controller.dart';
import 'package:tradai/conversation/problem.dart';
import 'package:tradai/core/storage/settings_store.dart';

import 'simulated_phone.dart';

void main() {
  late SimulatedPhone phone;
  late ConversationController controller;
  late SimulatedAudio audio;

  setUp(() {
    problemLog = (_) {};
    phone = SimulatedPhone();
    controller = phone.controller;
    audio = phone.audio;
  });

  tearDown(() {
    phone.time.run(controller.dispose);
    expect(phone.time.errors, isEmpty);
  });

  Future<void> tap(Side side) => phone.act(() => controller.tap(side));

  /// Whoever is listened to says [words]; [end] finishes the sentence.
  Future<void> say(List<int> words, {bool end = false}) => phone.act(() {
    for (final word in words) {
      audio.hear(wordFrame(word));
    }
    if (end) audio.hear(silentFrame());
  });

  /// The engine works for a while; no clip ends.
  Future<void> speakSteps(int count) async {
    for (var i = 0; i < count; i++) {
      await phone.act(() => phone.speak!.step());
    }
  }

  Future<void> change(AppSettings Function(AppSettings) edit) =>
      phone.act(() => phone.settings.update(edit(phone.settings.value)));

  List<String> texts() => [for (final t in controller.turns) t.source];

  void expectListening(Side side) {
    expect(controller.phase, ConversationPhase.listening);
    expect(controller.activeSide, side);
    expect(controller.problem, isNull);
    expect(audio.capturing, isTrue);
    expect(audio.broken, isFalse);
    expect(audio.screenOn, isTrue);
    expect(phone.listen!.alive, isTrue);
  }

  void expectStopped(ProblemKind kind) {
    expect(controller.phase, ConversationPhase.error);
    expect(controller.activeSide, isNull);
    expect(controller.problem?.kind, kind);
    expect(audio.capturing, isFalse);
    expect(audio.screenOn, isFalse);
  }

  group('the microphone follows the last wish', () {
    test('when it fails to start for two taps at once', () async {
      audio.startFails = true;
      audio.platform.hold();
      await tap(Side.top);
      await tap(Side.bottom);
      await phone.act(audio.platform.release);
      // It used to "listen" without a microphone.
      expectStopped(ProblemKind.microphoneFailed);
    });

    test('when it is stopped and started before the phone answers', () async {
      audio.platform.hold();
      await phone.act(controller.stop);
      await tap(Side.top);
      await tap(Side.bottom);
      await phone.act(audio.platform.release);
      // The end of the stop used to let the screen go off.
      expectListening(Side.bottom);
    });

    test('when it is stopped while it starts', () async {
      audio.platform.hold();
      await tap(Side.top);
      await phone.act(controller.stop);
      await phone.act(audio.platform.release);
      expect(controller.phase, ConversationPhase.idle);
      expect(audio.capturing, isFalse);
      expect(audio.screenOn, isFalse);
    });

    test('when the recorder breaks it is started again', () async {
      await tap(Side.top);
      await phone.act(audio.breakCapture);
      expectListening(Side.top);
      await say([1], end: true);
      expect(texts(), ['word1']);
    });

    test('when it breaks again at once the person is told', () async {
      await tap(Side.top);
      await phone.act(audio.breakCapture);
      await phone.act(audio.breakCapture);
      expectStopped(ProblemKind.microphoneFailed);
      // Once in a while is not a reason to stop.
      await tap(Side.top);
      for (var i = 0; i < 3; i++) {
        await phone.act(audio.breakCapture);
        await phone.time.advance(const Duration(seconds: 11));
      }
      expectListening(Side.top);
    });

    test('when the recorder breaks for good the person is told', () async {
      await tap(Side.top);
      audio.startFails = true;
      await phone.act(audio.breakCapture);
      expectStopped(ProblemKind.microphoneFailed);
    });
  });

  group('a start that is refused', () {
    test('waits with a second tap for the same permission question', () async {
      audio.permissionDialog.hold();
      await tap(Side.top);
      await tap(Side.top);
      await phone.act(audio.permissionDialog.release);
      // The second tap used to fail because a question was already open, and
      // the answer to the first one was ignored.
      expectListening(Side.top);
    });

    test('ends listening on the other side', () async {
      await tap(Side.top);
      audio.permission = false;
      await tap(Side.bottom);
      expectStopped(ProblemKind.microphone);
    });

    test('ends the preparing of the other side', () async {
      phone.listenFactory.hold();
      await tap(Side.top);
      expect(controller.phase, ConversationPhase.preparing);
      phone.packs.missingLanguage = 'en';
      await tap(Side.bottom);
      await phone.act(phone.listenFactory.release);
      // It used to stay "preparing" for ever.
      expectStopped(ProblemKind.packs);
    });
  });

  group('what was being said is kept', () {
    test('when the sides change twice at once', () async {
      await tap(Side.top);
      await say([1, 2]);
      audio.platform.hold();
      await tap(Side.bottom);
      await tap(Side.top);
      await phone.act(audio.platform.release);
      expect(texts(), ['word1 word2']);
      expectListening(Side.top);
    });

    test('when the pause setting changes', () async {
      await tap(Side.top);
      await say([1, 2]);
      await change((s) => s.copyWith(pause: PauseLength.long));
      expect(texts(), ['word1 word2']);
      expectListening(Side.top);
      expect(phone.listens, hasLength(2));
    });

    test('when the pause setting changes while the engine starts', () async {
      phone.listenFactory.hold();
      await tap(Side.top);
      await change((s) => s.copyWith(pause: PauseLength.long));
      expect(controller.phase, ConversationPhase.preparing);
      await phone.act(phone.listenFactory.release);
      expectListening(Side.top);
      await say([1], end: true);
      expect(texts(), ['word1']);
      expect(phone.listens.where((l) => !l.disposed), hasLength(1));
    });

    test('when the engine before never says that it ended', () async {
      await tap(Side.top);
      phone.listen!.neverEnds = true;
      await say([1]);
      await change((s) => s.copyWith(pause: PauseLength.long));
      expect(texts(), ['word1']);
      expect(controller.phase, ConversationPhase.preparing);
      await phone.time.advance(const Duration(seconds: 11));
      expectListening(Side.top);
    });

    test('when the other person changes their language', () async {
      await tap(Side.top);
      await say([1]);
      await change((s) => s.copyWith(bottomLanguage: 'de'));
      expect(controller.hearing, isTrue, reason: 'not interrupted');
      await say([2], end: true);
      expect(texts(), ['word1 word2']);
      expect(phone.speak!.requests.single.to, 'de');
    });

    test('with its language, when the languages change', () async {
      phone.settings.update(const AppSettings(handsFree: false));
      await tap(Side.top);
      await say([1]);
      // The final text is on its way when Spanish becomes French.
      phone.listen!.isolate.hold();
      await phone.act(controller.finishUtterance);
      await phone.act(controller.stop);
      await change((s) => s.copyWith(topLanguage: 'fr'));
      await phone.act(phone.listen!.isolate.release);
      expect(phone.speak!.requests.single.from, 'es');
    });

    test('when the headphones go away', () async {
      final partner = phone.newPartner();
      audio.setRoute(const AudioRoute(headphones: true));
      await phone.act(() => controller.startLinked(partner));
      await phone.act(() => partner.say('hola'));
      await speakSteps(2);
      expect(controller.speaking, isTrue);
      await say([1]);
      await phone.act(
        () => audio.setRoute(const AudioRoute(headphones: false)),
      );
      expect(controller.speaking, isFalse);
      await say([2], end: true);
      // The utterance used to be dropped, and the button to stay in the state
      // of somebody talking.
      expect(partner.finals, ['word1 word2']);
      expect(controller.hearing, isFalse);
    });
  });

  group('changing the mode', () {
    test('when a waiting tap is answered in the middle of it', () async {
      await phone.act(audio.callBegins);
      await tap(Side.bottom);
      audio.platform.hold();
      await tap(Side.bottom);
      await phone.act(audio.callEnds);
      await phone.act(controller.startAutomatic);
      audio.startFails = true;
      await phone.act(audio.platform.release);
      // It used to start before the change was over, which then erased why
      // the start had failed.
      expect(controller.automatic, isTrue);
      expectStopped(ProblemKind.microphoneFailed);
    });

    test('linking twice handles what the partner says once', () async {
      final partner = phone.newPartner();
      audio.platform.hold();
      await phone.act(() => controller.startLinked(partner));
      await phone.act(() => controller.startLinked(partner));
      await phone.act(audio.platform.release);
      await phone.act(() => partner.say('hola'));
      expect(texts(), ['hola']);
    });

    test('a link that ends while it starts is over', () async {
      final partner = phone.newPartner();
      await tap(Side.top);
      audio.platform.hold();
      await phone.act(() => controller.startLinked(partner));
      await phone.act(controller.endLinked);
      await phone.act(audio.platform.release);
      // It used to go on listening for a screen that was gone.
      expect(controller.linked, isFalse);
      expect(controller.phase, ConversationPhase.idle);
      expect(partner.listened, isFalse);
      expect(audio.capturing, isFalse);
    });

    test('an automatic mode that ends while it starts is over', () async {
      await tap(Side.top);
      audio.platform.hold();
      await phone.act(controller.startAutomatic);
      await phone.act(controller.endAutomatic);
      await phone.act(audio.platform.release);
      expect(controller.automatic, isFalse);
      await tap(Side.top);
      expectListening(Side.top);
    });

    test('a tap meanwhile is meant for the new mode', () async {
      final partner = phone.newPartner();
      phone.packs.missingLanguage = 'en';
      audio.setRoute(const AudioRoute(headphones: true));
      await phone.act(() => controller.startLinked(partner));
      audio.platform.hold();
      await phone.act(controller.endLinked);
      await tap(Side.bottom);
      await phone.act(audio.platform.release);
      // The end of the change used to take the reason away.
      expect(controller.linked, isFalse);
      expect(controller.problem?.kind, ProblemKind.packs);
    });

    test('the last words of one conversation do not start the next', () async {
      await tap(Side.bottom);
      await say([1]);
      final partner = phone.newPartner();
      final isolate = phone.listen!.isolate..hold();
      await phone.act(() => controller.startLinked(partner));
      await phone.act(isolate.release);
      await say([2], end: true);
      // They used to be sent to the phone that was linked meanwhile.
      expect(partner.finals, ['word2']);
      expect(texts(), ['word2']);
    });

    test('a disposed controller does not start listening', () async {
      final partner = phone.newPartner();
      audio.platform.hold();
      await phone.act(() => controller.startLinked(partner));
      await phone.act(controller.dispose);
      await phone.act(audio.platform.release);
      expect(audio.capturing, isFalse);
      expect(partner.listened, isFalse);
      expect(audio.routeListened, isFalse);
    });
  });

  group('speaking', () {
    test('goes on for a clip that comes while the last one stops', () async {
      await change((s) => s.copyWith(handsFree: false));
      await tap(Side.top);
      await say([1], end: true);
      await speakSteps(2);
      await phone.act(phone.audio.finishClip);
      await speakSteps(8);
      await phone.act(phone.audio.finishClip);
      await phone.act(phone.audio.finishClip);
      expect(controller.speaking, isFalse);
      final turn = controller.turns.single;
      await phone.act(() => controller.replay(turn));
      audio.platform.hold();
      await phone.act(controller.stopSpeaking);
      await phone.act(() => controller.replay(turn));
      await phone.act(audio.platform.release);
      // It used to play without knowing, so a tap did not stop it.
      expect(audio.clip, isNotNull);
      expect(controller.speaking, isTrue);
    });

    test('a replay asks for the sound that was given back', () async {
      await change((s) => s.copyWith(handsFree: false));
      await tap(Side.top);
      await say([1], end: true);
      await speakSteps(3);
      await phone.act(audio.finishClip);
      final turn = controller.turns.single;
      await phone.act(() => controller.replay(turn));
      audio.platform.hold();
      // The clip still plays when everything is stopped and asked for again.
      await phone.act(controller.stop);
      await phone.act(controller.stopSpeaking);
      await phone.act(() => controller.replay(turn));
      await phone.act(audio.platform.release);
      expect(audio.clip, isNotNull);
      expect(audio.focusHeld, isTrue);
    });

    test('muting a language silences a replay too', () async {
      await tap(Side.top);
      await say([1], end: true);
      await speakSteps(3);
      await phone.act(phone.audio.finishClip);
      await phone.act(() => controller.replay(controller.turns.single));
      expect(audio.clip, isNotNull);
      await phone.act(() => controller.setMuted(Side.bottom, true));
      expect(audio.clip, isNull);
      expect(controller.speaking, isFalse);
    });
  });

  test('a second tap stops when the end of a sentence never comes', () async {
    await tap(Side.top);
    await say([1]);
    phone.listen!.isolate.hold();
    await tap(Side.top);
    expect(controller.phase, ConversationPhase.listening);
    await tap(Side.top);
    expect(controller.phase, ConversationPhase.idle);
    await phone.act(phone.listen!.isolate.release);
    expect(texts(), ['word1']);
  });

  group('a recognizer', () {
    test('that failed in a sentence keeps the words it had', () async {
      await tap(Side.top);
      await say([1, 2]);
      await phone.act(phone.listen!.fail);
      expect(texts(), ['word1 word2']);
      expect(controller.hearing, isFalse);
      expect(controller.lastError, contains('bad tensor'));
      expectListening(Side.top);
    });
  });

  group('a call or an alarm', () {
    test('pauses listening, which goes on when it is over', () async {
      await tap(Side.top);
      await say([1]);
      await phone.act(audio.callBegins);
      expect(controller.interrupted, isTrue);
      expect(controller.activeSide, Side.top);
      expect(audio.capturing, isFalse);
      expect(audio.service, isTrue, reason: 'to go on in the background');
      expect(texts(), ['word1'], reason: 'what was said is translated');

      await phone.act(audio.callEnds);
      expect(controller.interrupted, isFalse);
      expectListening(Side.top);
      await say([2], end: true);
      expect(texts(), ['word1', 'word2']);
    });

    test('pauses the translation, which starts its sentence again', () async {
      await tap(Side.top);
      // The first turn has one sentence, the second two.
      await say([1], end: true);
      await say([2], end: true);
      await speakSteps(3);
      await phone.act(audio.finishClip);
      await speakSteps(2);
      expect(audio.clip, isNotNull);
      await phone.act(audio.callBegins);
      expect(audio.clip, isNull);
      // The rest is translated and synthesized meanwhile.
      await speakSteps(3);
      expect(audio.clip, isNull);
      expect(controller.turns.last.translations, hasLength(2));

      await phone.act(audio.callEnds);
      expect(audio.clip, isNotNull);
      expect(controller.speaking, isTrue);
      await phone.act(audio.finishClip);
      expect(audio.clip, isNotNull, reason: 'both sentences are heard');
      await phone.act(audio.finishClip);
      expect(controller.speaking, isFalse);
      expect(controller.turns.last.status, TurnStatus.done);
      // And the other person answers, as without the call.
      expectListening(Side.bottom);
    });

    test('that is on already: the conversation starts after it', () async {
      audio.callBegins();
      await tap(Side.top);
      expect(controller.interrupted, isTrue);
      expect(controller.phase, ConversationPhase.listening);
      expect(audio.capturing, isFalse);
      await phone.act(audio.callEnds);
      expectListening(Side.top);
    });

    test('a tap during a call stops, as nothing can go on', () async {
      await tap(Side.top);
      await phone.act(audio.callBegins);
      await tap(Side.top);
      expect(controller.phase, ConversationPhase.idle);
      expect(controller.interrupted, isFalse);
      expect(audio.focusAwaited, isFalse);
      await phone.act(audio.callEnds);
      expect(controller.phase, ConversationPhase.idle);
      expect(audio.capturing, isFalse);
    });

    test('a tap during an alarm takes the sound back', () async {
      await tap(Side.top);
      await phone.act(audio.alarmBegins);
      expect(controller.interrupted, isTrue);
      await tap(Side.top);
      expect(controller.interrupted, isFalse);
      expectListening(Side.top);
    });

    test('that ends when the microphone is gone is a problem', () async {
      await tap(Side.top);
      await phone.act(audio.callBegins);
      audio.startFails = true;
      await phone.act(audio.callEnds);
      expectStopped(ProblemKind.microphoneFailed);
    });

    test('linked: what the partner says waits, at most ten turns', () async {
      final partner = phone.newPartner();
      await phone.act(() => controller.startLinked(partner));
      await phone.act(audio.callBegins);
      for (var i = 0; i < 14; i++) {
        await phone.act(() => partner.say('turn $i'));
      }
      await speakSteps(200);
      expect(audio.clip, isNull);
      expect(partner.heard, hasLength(14), reason: 'the partner is answered');
      await phone.act(audio.callEnds);
      var clips = 0;
      while (audio.clip != null) {
        clips++;
        await phone.act(audio.finishClip);
      }
      // Turns have one, two or three sentences; the last ten are 4 to 13.
      expect(
        clips,
        [for (var i = 4; i < 14; i++) i % 3 + 1].reduce((a, b) => a + b),
      );
      for (final turn in controller.turns) {
        expect(turn.status, TurnStatus.done);
      }
    });

    test('the automatic mode waits and goes on too', () async {
      await phone.act(controller.startAutomatic);
      await tap(Side.bottom);
      await phone.act(audio.callBegins);
      expect(controller.interrupted, isTrue);
      await phone.act(audio.callEnds);
      expectListening(Side.bottom);
    });
  });

  group('another app that takes the sound', () {
    test('stops the conversation, which says so', () async {
      await tap(Side.top);
      await say([1]);
      await phone.act(audio.musicBegins);
      expectStopped(ProblemKind.interrupted);
      // What was said is translated, and not spoken into the music.
      await speakSteps(10);
      expect(controller.turns.single.translations, isNotEmpty);
      expect(controller.turns.single.status, TurnStatus.done);
      expect(audio.clip, isNull);
      expect(audio.focusHeld, isFalse);
      // It can still be heard.
      await phone.act(() => controller.replay(controller.turns.single));
      expect(audio.clip, isNotNull);
      expect(audio.focusHeld, isTrue);
    });

    test('and a tap takes it back', () async {
      await tap(Side.top);
      await phone.act(audio.musicBegins);
      await tap(Side.top);
      expectListening(Side.top);
      await say([1], end: true);
      await speakSteps(2);
      expect(audio.clip, isNotNull);
    });
  });

  test('the sound is given back when the last word was spoken', () async {
    await tap(Side.top);
    await say([1], end: true);
    await phone.act(controller.stop);
    expect(audio.focusHeld, isTrue, reason: 'the translation is to come');
    await phone.comeToRest();
    expect(audio.focusHeld, isFalse);
  });

  group('an isolate that dies', () {
    test('listening goes on with another one, and nobody is told', () async {
      await tap(Side.top);
      await say([1, 2]);
      await phone.act(phone.listen!.die);
      expectListening(Side.top);
      expect(controller.lastError, isNull);
      expect(phone.listens, hasLength(2));
      expect(phone.listens.first.disposed, isTrue);
      // The words that were shown are kept, and the next ones are heard.
      await say([3], end: true);
      expect(texts(), ['word1 word2', 'word3']);
    });

    test('that owed the last words gives those that were shown', () async {
      await tap(Side.top);
      await say([1, 2]);
      final dying = phone.listen!..isolate.hold();
      await phone.act(controller.stop);
      await phone.act(dying.die);
      expect(texts(), ['word1 word2']);
      expect(controller.phase, ConversationPhase.idle);
    });

    test('while a language loads, it is started again too', () async {
      phone.listenFactory.hold();
      await tap(Side.top);
      await phone.act(phone.listenFactory.release);
      phone.listen!.isolate.hold();
      await tap(Side.bottom);
      expect(controller.phase, ConversationPhase.preparing);
      await phone.act(phone.listen!.die);
      expectListening(Side.bottom);
    });

    test('a recognizer that dies again at once is a problem', () async {
      await tap(Side.top);
      await phone.act(phone.listen!.die);
      await phone.act(phone.listen!.die);
      expectStopped(ProblemKind.listening);
      expect(phone.listens, hasLength(2), reason: 'no endless loop');
      // A tap tries again.
      await tap(Side.top);
      expectListening(Side.top);
    });

    test('a recognizer that understood something may die again', () async {
      await tap(Side.top);
      for (var i = 1; i <= 3; i++) {
        await phone.act(phone.listen!.die);
        await say([i], end: true);
      }
      expectListening(Side.top);
      expect(texts(), ['word1', 'word2', 'word3']);
    });

    test('while nobody listens, the next tap starts another', () async {
      await tap(Side.top);
      await phone.act(controller.stop);
      await phone.act(phone.listen!.die);
      expect(controller.phase, ConversationPhase.idle);
      expect(controller.problem, isNull);
      await tap(Side.top);
      expectListening(Side.top);
    });

    test('the automatic mode goes on too', () async {
      await phone.act(controller.startAutomatic);
      await tap(Side.bottom);
      await phone.act(phone.listen!.die);
      expectListening(Side.bottom);
      expect(phone.listen!.language, 'es+en');
    });

    test('turns in flight are asked again, from where they were', () async {
      await change((s) => s.copyWith(handsFree: false));
      await tap(Side.top);
      // The second turn has two sentences.
      await say([1], end: true);
      await say([2], end: true);
      await speakSteps(3);
      await phone.act(phone.audio.finishClip);
      // The second one was translated and spoken up to its first sentence.
      await speakSteps(2);
      await phone.act(phone.speak!.die);
      expect(phone.speaks, hasLength(2));
      expect(phone.speak!.requests.single.text, 'word2');
      expect(phone.speak!.requests.single.firstSentence, 1);
      expect(controller.lastError, isNull);
      await phone.comeToRest();
      final turn = controller.turns.last;
      expect(turn.status, TurnStatus.done);
      expect(turn.translations, hasLength(2));
      expect(controller.canReplay(turn), isTrue);
    });

    test('a text that ends every isolate fails alone', () async {
      await change((s) => s.copyWith(handsFree: false));
      await tap(Side.top);
      await say([1], end: true);
      await say([2], end: true);
      await phone.act(phone.speak!.die);
      await phone.act(phone.speak!.die);
      expect(controller.turns.first.status, TurnStatus.failed);
      expect(controller.lastError, 'Stack overflow');
      await phone.comeToRest();
      expect(controller.turns.last.status, TurnStatus.done);
      expect(phone.speaks, hasLength(3));
    });

    test('linked, the partner still gets their answer', () async {
      final partner = phone.newPartner();
      await phone.act(() => controller.startLinked(partner));
      final utterance = partner.say('hola');
      await phone.time.settle();
      await phone.act(phone.speak!.die);
      expect(partner.heard, isEmpty);
      await phone.comeToRest();
      expect(partner.heard, {utterance: 'done'});
    });

    test('a turn that was stopped is not asked again', () async {
      await tap(Side.top);
      await say([1], end: true);
      await phone.act(controller.stopSpeaking);
      await phone.act(phone.speak!.die);
      await tap(Side.bottom);
      expect(phone.speak!.requests, isEmpty);
      expect(controller.turns.single.status, TurnStatus.done);
    });
  });
}
