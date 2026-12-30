// Random sequences of events against the conversation controller: whatever
// happens, in any order, the conversation must not stay stuck and must not
// lose what was said.
//
// Every sequence comes from a seed. A failure prints the seed and the
// shortest sequence found that still fails. More seeds, or one:
//
//   TRADAI_RANDOM_RUNS=20000 flutter test test/conversation/random_events_test.dart
//   TRADAI_RANDOM_SEED=17 flutter test test/conversation/random_events_test.dart
import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/catalog/catalog.dart';
import 'package:tradai/conversation/conversation_controller.dart';
import 'package:tradai/conversation/partner.dart';
import 'package:tradai/conversation/problem.dart';
import 'package:tradai/core/storage/settings_store.dart';

import 'simulated_phone.dart';

/// What can happen, and how often against the others.
enum Event {
  tap(10),
  toggle(2),
  stop(2),
  stopSpeaking(2),
  word(14),
  silence(10),
  cough(2),
  speakStep(16),
  clipEnds(12),
  wait(4),
  hold(4),
  release(6),
  languages(2),
  options(2),
  mute(2),
  replay(2),
  startFails(2),
  playFails(1),
  recorderBreaks(1),
  permission(1),
  packs(1),
  languageFails(1),
  factoryFails(1),
  recognitionFails(1),
  listenDies(1),
  speakFails(1),
  speakDies(1),
  headphones(2),
  callBegins(3),
  callEnds(4),
  musicBegins(1),
  memoryLow(1),
  link(2),
  linkEnds(2),
  partnerSays(4),
  partnerTalks(2),
  partnerAnswers(3),
  automatic(1),
  automaticEnds(1),
  dispose(0);

  const Event(this.weight);

  final int weight;

  static final List<Event> _bag = [
    for (final e in values)
      for (var i = 0; i < e.weight; i++) e,
  ];

  static Event random(Random random) => _bag[random.nextInt(_bag.length)];
}

/// An event with a number that decides its details, so a sequence means the
/// same after some of its steps are left out.
typedef Step = (Event, int);

List<Step> _sequence(int seed) {
  final random = Random(seed);
  return [
    for (var i = 10 + random.nextInt(90); i > 0; i--)
      (Event.random(random), random.nextInt(1 << 16)),
  ];
}

/// One phone, one conversation, and the rules it must keep.
class World extends SimulatedPhone {
  bool disposed = false;
  int _word = 1;

  /// How often the conversation was cleared (another mode began or ended).
  int modeChanges = 0;

  void _call(Future<void> Function() action) =>
      time.run(() => unawaited(action()));

  void apply(Step step) {
    final (event, value) = step;
    final side = Side.values[value % 2];
    switch (event) {
      case Event.tap:
        _call(() => controller.tap(side));
      case Event.toggle:
        _call(() => controller.toggle(side));
      case Event.stop:
        _call(controller.stop);
      case Event.stopSpeaking:
        _call(controller.stopSpeaking);
      case Event.word:
        time.run(() => audio.hear(wordFrame(_word++)));
      case Event.cough:
        time.run(() {
          audio
            ..hear(wordFrame(0))
            ..hear(silentFrame());
        });
      case Event.silence:
        time.run(() => audio.hear(silentFrame()));
      case Event.speakStep:
        time.run(() => speak?.step());
      case Event.clipEnds:
        time.run(audio.finishClip);
      case Event.wait:
        break; // [run] moves the clock.
      case Event.hold:
        _lane(value).hold();
      case Event.release:
        final lane = _lane(value);
        time.run(lane.release);
      case Event.languages:
        const pairs = [
          ('es', 'en'),
          ('en', 'es'),
          ('fr', 'en'),
          ('es', 'de'),
          ('ca', 'sk'),
        ];
        final (top, bottom) = pairs[value % pairs.length];
        time.run(
          () => settings.update(
            settings.value.copyWith(topLanguage: top, bottomLanguage: bottom),
          ),
        );
      case Event.options:
        final now = settings.value;
        time.run(
          () => settings.update(switch (value % 4) {
            0 => now.copyWith(handsFree: !now.handsFree),
            1 => now.copyWith(pause: PauseLength.values[value % 3]),
            2 => now.copyWith(voice: VoiceGender.values[value ~/ 4 % 2]),
            _ => now.copyWith(
              mappings: [
                const LanguageMapping('es', 'en'),
                if (value % 8 < 4) const LanguageMapping('en', 'fr'),
              ],
            ),
          }),
        );
      case Event.mute:
        time.run(() => controller.setMuted(side, !controller.isMuted(side)));
      case Event.replay:
        final turns = controller.turns;
        if (turns.isEmpty) return;
        final turn = turns[value % turns.length];
        time.run(() {
          if (controller.canReplay(turn)) controller.replay(turn);
        });
      case Event.startFails:
        audio.startFails = value.isEven;
      case Event.playFails:
        audio.playFails = value.isEven;
      case Event.recorderBreaks:
        time.run(audio.breakCapture);
      case Event.permission:
        audio.permission = value.isEven;
      case Event.packs:
        packs.missingLanguage = const [null, 'es', 'en'][value % 3];
      case Event.languageFails:
        listen?.languageFails = value.isEven;
      case Event.factoryFails:
        factoryFails = value.isEven;
      case Event.recognitionFails:
        time.run(() => listen?.fail());
      case Event.listenDies:
        time.run(() => listen?.die());
      case Event.speakFails:
        speak?.fails = value.isEven;
      case Event.speakDies:
        time.run(() => speak?.die());
      case Event.headphones:
        time.run(() => audio.setRoute(AudioRoute(headphones: value.isEven)));
      case Event.callBegins:
        time.run(audio.callBegins);
      case Event.callEnds:
        time.run(audio.callEnds);
      case Event.musicBegins:
        time.run(audio.musicBegins);
      case Event.memoryLow:
        time.run(() => audio.memory.add(null));
      case Event.link:
        modeChanges++;
        final other = newPartner();
        _call(() => controller.startLinked(other));
      case Event.linkEnds:
        modeChanges++;
        _call(controller.endLinked);
      case Event.partnerSays:
        time.run(() => partner?.say('partner${_word++}'));
      case Event.partnerTalks:
        time.run(
          () => partner?.emit(switch (value % 5) {
            0 => const PartnerSpeech(talking: true, level: -20),
            1 => const PartnerSpeech(talking: false),
            2 => const PartnerPartial(9999, 'hola'),
            3 => PartnerAloud(playing: value % 2 == 0),
            _ => const PartnerLanguageChanged('es'),
          }),
        );
      case Event.partnerAnswers:
        time.run(
          () =>
              partner?.answer(failed: value % 7 == 0, dropped: value % 7 == 1),
        );
      case Event.automatic:
        modeChanges++;
        _call(controller.startAutomatic);
      case Event.automaticEnds:
        modeChanges++;
        _call(controller.endAutomatic);
      case Event.dispose:
        disposed = true;
        time.run(controller.dispose);
    }
  }

  Lane _lane(int value) => switch (value % 6) {
    0 => audio.platform,
    1 => audio.permissionDialog,
    2 => listenFactory,
    3 => speakFactory,
    _ => listen?.isolate ?? listenFactory,
  };

  void check(bool holds, String rule) {
    if (!holds) throw _Broken('$rule\n  ${describe()}');
  }

  String describe() =>
      'phase ${controller.phase.name}, active ${controller.activeSide?.name}, '
      'speaking ${controller.speaking}, hearing ${controller.hearing}, '
      'linked ${controller.linked}, automatic ${controller.automatic}, '
      'capturing ${audio.capturing}, clip ${audio.clip != null}, '
      'problem ${controller.problem?.message}, '
      'last error ${controller.lastError}, '
      'turns ${[for (final t in controller.turns) '${t.source}:${t.status.name}']}';

  bool get _wantsCapture =>
      controller.phase == ConversationPhase.preparing ||
      controller.phase == ConversationPhase.listening;

  /// What must hold whenever nothing is on its way.
  void checkAlways() {
    if (time.errors.isNotEmpty) {
      final (error, stack) = time.errors.first;
      final trace = '$stack'.split('\n').take(12).join('\n');
      throw _Broken('an error nobody handled: $error\n$trace');
    }
    if (disposed) return;
    final phase = controller.phase;
    check(
      controller.turns.length <= ConversationController.maxTurns,
      'at most ${ConversationController.maxTurns} turns are kept',
    );
    check(
      (controller.activeSide != null) == _wantsCapture,
      'a side is active exactly while the phone listens or prepares to',
    );
    check(
      phase != ConversationPhase.error || controller.problem != null,
      'a start that failed says why',
    );
    check(
      audio.clip == null || controller.speaking || !audio.platform.idle,
      'the app knows that it speaks',
    );
    check(
      audio.clip == null || audio.focusHeld || !audio.platform.idle,
      'nothing plays while the sound is somebody else\'s',
    );
    if (!quiet) return;
    check(
      controller.interrupted == audio.focusAwaited,
      'the conversation waits exactly while the sound is somebody else\'s',
    );
    check(
      audio.focusHeld || audio.focusAwaited || !_wantsCapture,
      'the phone listens only with the sound',
    );
    check(
      audio.capturing == (_wantsCapture && !controller.interrupted),
      'the microphone is on exactly while the phone listens or prepares to',
    );
    check(
      audio.screenOn == _wantsCapture,
      'the screen stays on exactly while the phone listens',
    );
    check(
      phase != ConversationPhase.preparing,
      'preparing ends once everything answered',
    );
    if (phase == ConversationPhase.listening) {
      final engine = listen;
      check(engine != null && engine.alive, 'a recognizer that lives listens');
      check(
        !audio.broken || controller.interrupted,
        'the microphone that is listened to works',
      );
      final expected = controller.automatic
          ? settings.value.mappings.map((m) => m.from).join('+')
          : controller.language(controller.activeSide!);
      check(
        engine!.language == expected,
        'the recognizer listens to $expected, not ${engine.language}',
      );
      check(controller.problem == null, 'no problem is shown while listening');
    }
    check(
      audio.nativeFullDuplex == controller.fullDuplex,
      'the platform agrees about full duplex',
    );
    check(
      listens.where((l) => !l.disposed).length <= 1 &&
          speaks.where((s) => !s.disposed).length <= 1,
      'one engine of each kind at most',
    );
  }

  /// What must hold once everything pending is over.
  void checkAtRest() {
    checkAlways();
    check(quiet, 'nothing is held');
    check(!controller.speaking, 'speaking ends');
    check(!controller.interrupted, 'an interruption ends');
    check(
      audio.focusHeld == _wantsCapture && !audio.focusAwaited,
      'the sound is given back when nobody listens',
    );
    check(!controller.hearing, 'an utterance ends');
    check(controller.partial.isEmpty, 'a caption ends');
    check(controller.busy.isEmpty, 'nothing stays translating');
    for (final turn in controller.turns) {
      check(
        turn.status == TurnStatus.done || turn.status == TurnStatus.failed,
        '"${turn.source}" ends',
      );
    }
    check(
      controller.notHeard == null && controller.handedOver == null,
      'the hints go away',
    );
    if (modeChanges == 0) {
      for (final engine in listens) {
        for (final word in engine.lost.where((word) => word != 0)) {
          check(
            shown.any((text) => text.split(' ').contains('word$word')),
            '"word$word" is not lost',
          );
        }
        for (final text in engine.finals) {
          check(shown.contains(text), '"$text" is shown');
        }
      }
    }
    check(!(partner?.aloud ?? false), 'the partner knows it is quiet again');
  }

  /// A tap on [side] must lead somewhere: it listens, or says why not.
  Future<void> checkTap(Side side) async {
    if ((controller.linked || controller.automatic) && side == Side.top) return;
    final listened =
        controller.phase == ConversationPhase.listening &&
        controller.activeSide == side;
    apply((Event.tap, side.index));
    await time.settle();
    if (listened) {
      check(controller.phase == ConversationPhase.idle, 'a tap stops');
      apply((Event.tap, side.index));
      await time.settle();
    }
    check(
      controller.phase == ConversationPhase.listening &&
          controller.activeSide == side,
      'a tap on ${side.name} makes it listen when nothing is broken',
    );
    checkAlways();
    // And it hears: what is said now becomes a turn.
    final word = _word++;
    time.run(
      () => audio
        ..hear(wordFrame(word))
        ..hear(silentFrame()),
    );
    await time.settle();
    check(shown.contains('word$word'), 'what is said after a tap is shown');
    await comeToRest();
    checkAtRest();
  }

  /// Everything the controller held is given back.
  Future<void> checkDisposed() async {
    if (!disposed) apply((Event.dispose, 0));
    await time.settle();
    time.run(() {
      audio.platform.release();
      listenFactory.release();
      speakFactory.release();
      for (final engine in listens) {
        engine.isolate.release();
      }
      audio.finishClip();
    });
    await time.advance(const Duration(seconds: 90));
    checkAlways();
    check(!audio.capturing, 'the microphone is off at the end');
    check(!audio.screenOn, 'the screen may go off at the end');
    check(!audio.nativeFullDuplex, 'full duplex is off at the end');
    check(
      !audio.focusHeld && !audio.focusAwaited && !audio.service,
      'the sound and the service are given back at the end',
    );
    check(audio.micListeners == 0, 'nobody listens to the microphone');
    check(!audio.routeListened, 'nobody listens to the route');
    check(!(partner?.listened ?? false), 'nobody listens to the partner');
    check(
      listens.every((l) => l.disposed) && speaks.every((s) => s.disposed),
      'every engine is freed',
    );
    check(time.pendingTimers == 0, 'no timer is left');
  }
}

class _Broken implements Exception {
  _Broken(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Runs [steps]; returns what broke, or null.
Future<String?> _run(List<Step> steps) async {
  final world = World();
  try {
    for (final step in steps) {
      world.apply(step);
      await world.time.advance(
        step.$1 == Event.wait
            ? Duration(milliseconds: step.$2 % 6000)
            : Duration.zero,
      );
      world.checkAlways();
    }
    if (!world.disposed) {
      await world.comeToRest();
      world.checkAtRest();
      for (final side in Side.values) {
        await world.checkTap(side);
      }
    }
    await world.checkDisposed();
    return null;
  } on _Broken catch (e) {
    return e.message;
  } finally {
    if (!world.disposed) world.time.run(world.controller.dispose);
  }
}

/// The rule that broke, without its details.
String _rule(String message) => message
    .split('\n')
    .first
    .replaceAll(RegExp(r'"[^"]*"|\[[^\]]*\]|\d+'), '…');

/// Leaves out what [steps] does not need to break the same rule.
Future<List<Step>> _shrink(List<Step> steps, String broken) async {
  Future<bool> fails(List<Step> candidate) async {
    final message = await _run(candidate);
    return message != null && _rule(message) == _rule(broken);
  }

  var current = steps;
  for (var size = current.length ~/ 2; size >= 1; size ~/= 2) {
    for (var at = 0; at + size <= current.length;) {
      final candidate = [...current]..removeRange(at, at + size);
      if (await fails(candidate)) {
        current = candidate;
      } else {
        at += size;
      }
    }
  }
  return current;
}

void main() {
  // What goes wrong is written to the log, thousands of times here.
  problemLog = (_) {};
  final environment = Platform.environment;
  final single = int.tryParse(environment['TRADAI_RANDOM_SEED'] ?? '');
  final runs = int.tryParse(environment['TRADAI_RANDOM_RUNS'] ?? '') ?? 200;

  test('random events never leave the conversation stuck', () async {
    final failures = <String, (int, String)>{};
    final seeds = single == null ? Iterable<int>.generate(runs) : [single];
    for (final seed in seeds) {
      final message = await _run(_sequence(seed));
      if (message == null) continue;
      failures.putIfAbsent(_rule(message), () => (seed, message));
      if (failures.length >= 12) break;
    }
    final report = StringBuffer();
    for (final (seed, message) in failures.values) {
      final steps = await _shrink(_sequence(seed), message);
      report
        ..writeln('seed $seed: ${await _run(steps) ?? message}')
        ..writeln(
          '  after: ${steps.map((s) => '${s.$1.name} ${s.$2}').join(', ')}',
        )
        ..writeln();
    }
    expect(failures, isEmpty, reason: '$report');
  }, timeout: Timeout(Duration(minutes: runs > 1000 ? 30 : 1)));
}
