/// The messages of an established link, as JSON objects.
library;

import '../conversation/partner.dart';
import 'handshake.dart' show LinkProtocolException;

/// The longest text a message may carry.
const int maxMessageText = 4000;

double _level(double level) => level.isFinite
    ? double.parse(level.clamp(-120, 0).toStringAsFixed(1))
    : -120;

/// The phone's person now speaks [language].
Map<String, Object?> profileMessage(String language) => {
  't': 'profile',
  'lang': language,
};

/// The phone's person started or stopped talking.
Map<String, Object?> speechMessage({required bool talking, double? level}) => {
  't': 'speech',
  'on': talking,
  if (level != null) 'level': _level(level),
};

/// This phone started or stopped playing a translation aloud.
Map<String, Object?> aloudMessage({required bool playing}) => {
  't': 'aloud',
  'on': playing,
};

/// The words recognized so far in [utterance].
Map<String, Object?> partialMessage(
  int utterance,
  String text, {
  double? level,
}) => {
  't': 'partial',
  'u': utterance,
  'text': _clip(text),
  if (level != null) 'level': _level(level),
};

/// The final text of [utterance].
Map<String, Object?> finalMessage(
  int utterance,
  String text, {
  required String language,
  required double level,
  Duration duration = Duration.zero,
}) => {
  't': 'final',
  'u': utterance,
  'text': _clip(text),
  'lang': language,
  'level': _level(level),
  'ms': duration.inMilliseconds.clamp(0, 600000),
};

/// What this phone made of the other phone's [utterance].
Map<String, Object?> heardMessage(
  int utterance, {
  String translation = '',
  bool done = false,
  bool failed = false,
  bool dropped = false,
}) => {
  't': 'heard',
  'u': utterance,
  'text': _clip(translation),
  'done': done,
  if (failed) 'failed': true,
  if (dropped) 'dropped': true,
};

String _clip(String text) =>
    text.length > maxMessageText ? text.substring(0, maxMessageText) : text;

/// The event [json] carries; null for a message type this version does not
/// know (a newer phone may send more). Throws a [LinkProtocolException]
/// when a known message is malformed.
PartnerEvent? decodeSessionMessage(Map<String, Object?> json) {
  switch (json['t']) {
    case 'profile':
      return PartnerLanguageChanged(_language(json));
    case 'speech':
      final on = json['on'];
      if (on is! bool) throw const LinkProtocolException('bad speech');
      return PartnerSpeech(talking: on, level: _optionalLevel(json));
    case 'aloud':
      final on = json['on'];
      if (on is! bool) throw const LinkProtocolException('bad aloud');
      return PartnerAloud(playing: on);
    case 'partial':
      return PartnerPartial(
        _utterance(json),
        _text(json),
        level: _optionalLevel(json),
      );
    case 'final':
      return PartnerFinal(
        _utterance(json),
        _text(json),
        language: _language(json),
        level: _optionalLevel(json) ?? -120,
        duration: switch (json['ms']) {
          final int ms when ms >= 0 => Duration(milliseconds: ms),
          _ => Duration.zero,
        },
      );
    case 'heard':
      return PartnerHeard(
        _utterance(json),
        translation: _text(json),
        done: json['done'] == true,
        failed: json['failed'] == true,
        dropped: json['dropped'] == true,
      );
    default:
      return null;
  }
}

int _utterance(Map<String, Object?> json) {
  final u = json['u'];
  if (u is! int || u < 0) throw const LinkProtocolException('bad utterance');
  return u;
}

String _text(Map<String, Object?> json) {
  final text = json['text'];
  if (text is! String || text.length > maxMessageText) {
    throw const LinkProtocolException('bad text');
  }
  return text;
}

final RegExp _languageCode = RegExp(r'^[a-z]{2,3}$');

String _language(Map<String, Object?> json) {
  final language = json['lang'];
  if (language is! String || !_languageCode.hasMatch(language)) {
    throw const LinkProtocolException('bad language');
  }
  return language;
}

double? _optionalLevel(Map<String, Object?> json) {
  final level = json['level'];
  if (level == null) return null;
  if (level is! num || !level.isFinite) {
    throw const LinkProtocolException('bad level');
  }
  return level.toDouble().clamp(-120, 0);
}
