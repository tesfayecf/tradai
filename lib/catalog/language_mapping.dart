import 'package:flutter/foundation.dart';

/// In the automatic mode: what is said in [from] is translated into [to].
@immutable
class LanguageMapping {
  /// Creates the mapping.
  const LanguageMapping(this.from, this.to);

  /// The most mappings the automatic mode takes: each spoken language needs
  /// its recognizer, and a phone with 4 GB of RAM holds few of them
  /// (decision 0037).
  static const int max = 3;

  /// Language code of what is said.
  final String from;

  /// Language code of the translation.
  final String to;

  @override
  bool operator ==(Object other) =>
      other is LanguageMapping && other.from == from && other.to == to;

  @override
  int get hashCode => Object.hash(from, to);

  @override
  String toString() => '$from>$to';
}
