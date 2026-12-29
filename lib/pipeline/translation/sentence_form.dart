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
/// translation (decision 0054). Recognizers leave out the capital, the mark or
/// both when a person says a word or two or stops in the middle.
///
/// A comma or a dash at the end becomes the full stop, and a quotation mark
/// without its other half (`„Koč`) goes. Text without letters or digits is
/// returned as it is.
String asSentence(String text) {
  final alone = _anyQuote.allMatches(text).length == 1;
  final trimmed = (alone ? text.replaceAll(_anyQuote, '') : text).trim();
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
final RegExp _anyQuote = RegExp('["„“”«»]');

/// Whether [answer] cannot be a translation of [text]: it has no letter and no
/// figure (`- -`), or a sign that nobody says and that [text] does not have,
/// such as `→`, `≥` or `{`, a scrap of a table or of a subtitle file.
///
/// A figure alone does not make a scrap: `30` is a right answer to `tridsať`.
bool isScrap(String answer, String text) =>
    !_word.hasMatch(answer) ||
    _signs.allMatches(answer).any((sign) => !text.contains(sign[0]!));

final RegExp _signs = RegExp(r'0x|[←-⇿≤≥±<>{}\\|^~•■-◿★☆♠-♯✓-✘]');

/// [text] in the form to try when its answer is a scrap ([isScrap]); null when
/// there is none that promises more.
///
/// Curly quotation marks and long dashes become plain ones, which some models
/// do not know (`„Áno.“` came back as `✔ Sí.`). A word or a few get the other
/// one of their two forms, as a sentence or as they are in a dictionary: what a
/// model answers oddly in one it nearly always knows in the other. A longer
/// text keeps its form, without which it is translated worse.
String? otherForm(String text) {
  final plain = text.replaceAll(_quotes, '"').replaceAll(_dashes, '-');
  if (plain != text) return asSentence(plain);
  if (text.trim().split(RegExp(r'\s+')).length > _fewWords) return null;
  if (asSentence(text) != text) return text;
  final bare = text.replaceFirst(RegExp(r'[.!?…]+\s*$'), '');
  return bare.isEmpty ? null : bare[0].toLowerCase() + bare.substring(1);
}

const int _fewWords = 4;
final RegExp _quotes = RegExp('[„“”«»]');
final RegExp _dashes = RegExp('[–—]');
