/// What can go wrong in a conversation, in a form the screens can say in each
/// person's language.
library;

import 'package:flutter/foundation.dart';

/// What kind of [ConversationProblem] it is, so the screen can say it in
/// each person's language and offer the fix.
enum ProblemKind {
  /// A language pack is missing or cannot be loaded: reinstall it.
  packs,

  /// The microphone permission was refused.
  microphone,

  /// The microphone permission was refused for good: the phone asks no more,
  /// and only its settings can change it.
  microphoneBlocked,

  /// The microphone does not start, or stopped working.
  microphoneFailed,

  /// The recognizer failed.
  listening,

  /// A translation or its voice failed.
  translating,

  /// The translation could not be played.
  playback,

  /// Another app took the phone's sound: a tap takes it back.
  interrupted,

  /// This version of the app does not know the other phone's language.
  partnerLanguage,

  /// The other phone could not translate what was said here.
  partnerFailed,

  /// The other phone left before it translated what was said here.
  partnerLeft,

  /// Anything else.
  other,
}

/// Something that went wrong.
@immutable
class ConversationProblem {
  /// Creates the problem.
  const ConversationProblem(this.kind, this.message);

  /// What kind of problem it is.
  final ProblemKind kind;

  /// What went wrong, in English, for the log.
  final String message;

  @override
  String toString() => '${kind.name}: $message';
}

/// Writes [problem] to the phone's log. Never what people said.
void logProblem(Object problem) => problemLog('Tradai: $problem');

/// Where [logProblem] writes. Tests that make thousands of things go wrong
/// replace it.
@visibleForTesting
void Function(String line) problemLog = _print;

void _print(String line) => debugPrint(line);
