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

  /// The microphone does not start, or stopped working.
  microphoneFailed,

  /// The recognizer failed.
  listening,

  /// A translation or its voice failed.
  translating,

  /// The translation could not be played.
  playback,

  /// This version of the app does not know the other phone's language.
  partnerLanguage,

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
void logProblem(Object problem) => debugPrint('Tradai: $problem');
