import 'sentence_form.dart';

/// Translates text in one fixed direction, such as English to Spanish.
abstract interface class Translator {
  /// Translates one sentence or short passage.
  String translate(String text);

  /// Releases the native resources held by this translator.
  void dispose();
}

/// Routes a translation directly, or through English when no direct model
/// exists.
class PivotTranslator {
  /// Creates a router.
  ///
  /// [directionFor] returns the translator for a language pair that
  /// [hasDirect] reports as available, and for the two legs through English.
  /// The router does not dispose the translators it receives.
  PivotTranslator(this.directionFor, this.hasDirect);

  /// The language that links pairs without a direct model.
  static const String pivotLanguage = 'en';

  /// Returns the translator for the direction [from] to [to].
  final Translator Function(String from, String to) directionFor;

  /// Whether a direct model for [from] to [to] is available.
  final bool Function(String from, String to) hasDirect;

  /// Translates [text] from language [from] to language [to].
  ///
  /// Every model gets its text in the form of a written sentence
  /// ([asSentence]), the second leg through English too. When the answer has a
  /// stray sign ([hasStraySign]) the text is tried once more in its
  /// [otherForm], and that answer is taken if it has none.
  ///
  /// Returns [text] unchanged when both languages are the same. Throws a
  /// [StateError] when there is no direct model and either language is
  /// already English, since English cannot pivot through itself.
  String translate(String text, String from, String to) {
    if (from == to) return text;
    if (hasDirect(from, to)) return _leg(from, to, text);
    if (from == pivotLanguage || to == pivotLanguage) {
      throw StateError('No translation model from $from to $to');
    }
    final english = _leg(from, pivotLanguage, text);
    return _leg(pivotLanguage, to, english);
  }

  String _leg(String from, String to, String text) {
    final translator = directionFor(from, to);
    final answer = translator.translate(asSentence(text));
    if (!hasStraySign(answer, text)) return answer;
    final other = translator.translate(otherForm(text));
    return hasStraySign(other, text) ? answer : other;
  }
}
