/// The data model of a conversation.
library;

import 'problem.dart';

/// One half of the screen and the person using it.
enum Side {
  /// The top half, rotated 180 degrees to face the other person.
  top,

  /// The bottom half.
  bottom;

  /// The opposite side.
  Side get other => this == top ? bottom : top;
}

/// What the conversation controller is doing.
enum ConversationPhase {
  /// Not listening.
  idle,

  /// Loading models for the side that was tapped.
  preparing,

  /// Capturing and recognizing speech.
  listening,

  /// Starting failed; see the controller's `problem`.
  error,
}

/// Where a [Turn] is in its way from recognized text to spoken translation.
enum TurnStatus {
  /// Waiting for the first translated sentence.
  translating,

  /// Translated audio is being produced or played.
  speaking,

  /// Everything was spoken (or the turn was stopped).
  done,

  /// Translation or synthesis failed; see [Turn.problem].
  failed,
}

/// One utterance of one speaker and its translation.
class Turn {
  /// Creates a turn that starts in [TurnStatus.translating].
  Turn({
    required this.id,
    required this.speaker,
    required this.from,
    required this.to,
    required this.source,
  });

  /// Identifier, also the id of the speak request.
  final int id;

  /// The side that spoke.
  final Side speaker;

  /// Language code of [source].
  final String from;

  /// Language code of the translation.
  final String to;

  /// The recognized text.
  final String source;

  /// The translation, one entry per sentence, filled as they arrive.
  final List<String> translations = [];

  /// Progress of the turn.
  TurnStatus status = TurnStatus.translating;

  /// What went wrong when [status] is [TurnStatus.failed].
  ConversationProblem? problem;

  /// The message of [problem], in English, for the log.
  String? get error => problem?.message;

  /// The translated sentences joined into one text.
  String get translation => translations.join(' ');
}
