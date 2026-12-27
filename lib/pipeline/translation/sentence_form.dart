/// Gives what a recognizer heard the form of a written sentence before it is
/// translated.
library;

/// Marks that may open a sentence before its first letter.
const String _openers = '¿¡"\'„“«»‚‘’([-–— ';

/// Marks that may follow the end of a sentence.
const String _closers = '"\'“”’»)] ';

/// [text] with a capital letter at the start and a mark at the end, if it
/// lacks them.
///
/// The Opus-MT models learnt from written text, where a bare `no` or `kým` is
/// a cell of a table: the base models answered such words with memorized
/// figures (`4.`, `≥ 100.000 a < 200.000`), and `No.` and `Kým.` with their
/// translation (decision 0053). Recognizers leave out the capital, the mark or
/// both when a person says a word or two or stops in the middle.
///
/// A comma or a dash at the end becomes the full stop. Text without letters
/// or digits is returned as it is.
String asSentence(String text) {
  final trimmed = text.trim();
  if (!_word.hasMatch(trimmed)) return text;

  var start = 0;
  while (_openers.contains(trimmed[start])) {
    start++;
  }
  final first = String.fromCharCode(trimmed.substring(start).runes.first);
  final capital =
      trimmed.substring(0, start) +
      first.toUpperCase() +
      trimmed.substring(start + first.length);

  var end = capital.length;
  while (_closers.contains(capital[end - 1])) {
    end--;
  }
  return switch (capital[end - 1]) {
    '.' || '!' || '?' || '…' || ':' => capital,
    ',' || ';' || '-' || '–' || '—' =>
      '${capital.substring(0, end - 1).trimRight()}.${capital.substring(end)}',
    _ => '$capital.',
  };
}

final RegExp _word = RegExp(r'[\p{L}\p{N}]', unicode: true);

/// Whether [answer] holds a sign that is no part of anything a person says,
/// such as `→`, `≥` or `{`, and that [text] does not have: a scrap of a table
/// or a subtitle file instead of a translation.
///
/// A figure is not one of them: `30` is a right answer to `tridsať`.
bool hasStraySign(String answer, String text) =>
    _signs.allMatches(answer).any((sign) => !text.contains(sign[0]!));

final RegExp _signs = RegExp(r'0x|[←-⇿≤≥±<>{}\\|^~•■-◿★☆♠-♯✓-✘]');

/// [text] in the form to try when its answer has a stray sign.
///
/// Curly and angled quotation marks become plain ones, which some models do not
/// know (`„Áno.“` came back as `✔ Sí.`). Otherwise a sentence becomes a bare
/// fragment, without the capital letter and the mark, and a fragment stays one:
/// what a model answers oddly in one form it nearly always knows in the other.
String otherForm(String text) {
  final plain = text.replaceAll(_quotes, '"');
  if (plain != text) return asSentence(plain);
  if (asSentence(text) != text) return text;
  final bare = text.replaceFirst(RegExp(r'[.!?…]+\s*$'), '');
  return bare.isEmpty ? text : bare[0].toLowerCase() + bare.substring(1);
}

final RegExp _quotes = RegExp('[„“”«»]');
