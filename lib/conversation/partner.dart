/// The other phone of a linked conversation, as the controller sees it.
///
/// In a linked conversation each person has their own phone (and
/// headphones): each phone recognizes its own person and sends the text;
/// the phone that receives it translates it into its own person's language
/// and speaks it. This port is implemented by the link to the other phone
/// (`lib/link/`) and by fakes in tests.
library;

/// What the partner's phone reports.
sealed class PartnerEvent {
  const PartnerEvent();
}

/// The partner chose another language.
final class PartnerLanguageChanged extends PartnerEvent {
  /// Creates the event.
  const PartnerLanguageChanged(this.language);

  /// The partner's new language code.
  final String language;
}

/// The partner started or stopped talking.
final class PartnerSpeech extends PartnerEvent {
  /// Creates the event.
  const PartnerSpeech({required this.talking, this.level});

  /// Whether the partner talks now.
  final bool talking;

  /// How loud the partner's phone hears them, in dBFS, when known.
  final double? level;
}

/// The partner's phone started or stopped playing a translation through
/// its loudspeaker (it has no headphones): this phone's microphone hears it,
/// and must not take it for this phone's person.
final class PartnerAloud extends PartnerEvent {
  /// Creates the event.
  const PartnerAloud({required this.playing});

  /// Whether the partner's phone plays aloud now.
  final bool playing;
}

/// The words recognized so far in an utterance of the partner.
final class PartnerPartial extends PartnerEvent {
  /// Creates the event.
  const PartnerPartial(this.utterance, this.text, {this.level});

  /// The partner's number for the utterance.
  final int utterance;

  /// The words so far, in the partner's language.
  final String text;

  /// How loud the partner's phone hears them, in dBFS, when known.
  final double? level;
}

/// What the partner said, for this phone to translate and speak. The same
/// utterance may come again when the answer to it was lost.
final class PartnerFinal extends PartnerEvent {
  /// Creates the event.
  const PartnerFinal(
    this.utterance,
    this.text, {
    required this.language,
    required this.level,
    this.duration = Duration.zero,
  });

  /// The partner's number for the utterance.
  final int utterance;

  /// The recognized text.
  final String text;

  /// The language of [text].
  final String language;

  /// How loud the partner's phone heard it, in dBFS.
  final double level;

  /// How long the partner talked.
  final Duration duration;
}

/// What the partner's phone made of an utterance of this phone.
final class PartnerHeard extends PartnerEvent {
  /// Creates the event.
  const PartnerHeard(
    this.utterance, {
    this.translation = '',
    this.done = false,
    this.failed = false,
    this.dropped = false,
  });

  /// This phone's number for the utterance.
  final int utterance;

  /// The translation so far.
  final String translation;

  /// Whether the translation is complete.
  final bool done;

  /// Whether the partner's phone could not translate or speak it.
  final bool failed;

  /// Whether the partner's phone took it for its own person's voice,
  /// overheard by this phone, and ignored it.
  final bool dropped;
}

/// The partner's phone left, or cannot be reached any more: it answers
/// nothing from now on.
final class PartnerGone extends PartnerEvent {
  /// Creates the event.
  const PartnerGone();
}

/// The partner's phone.
abstract interface class PartnerLink {
  /// The name of the partner's phone.
  String get partnerName;

  /// The partner's language code.
  String get partnerLanguage;

  /// What the partner's phone reports.
  Stream<PartnerEvent> get events;

  /// Tells the partner this phone's person now speaks [language].
  void sendLanguage(String language);

  /// Tells the partner this phone's person started or stopped talking.
  void sendSpeech({required bool talking, double? level});

  /// Tells the partner this phone started or stopped playing a translation
  /// through its loudspeaker.
  void sendAloud({required bool playing});

  /// Sends the words recognized so far in [utterance].
  void sendPartial(int utterance, String text, {double? level});

  /// Sends the final text of [utterance], in [language], heard at [level]
  /// dBFS for [duration].
  void sendFinal(
    int utterance,
    String text, {
    required String language,
    required double level,
    required Duration duration,
  });

  /// Tells the partner what this phone made of their [utterance].
  void sendHeard(
    int utterance, {
    String translation = '',
    bool done = false,
    bool failed = false,
    bool dropped = false,
  });
}
