/// Splits [text] into sentences for translation and speech synthesis.
///
/// A sentence ends after `.`, `!`, `?` or `…` (together with any directly
/// following terminators and closing quotes or brackets) when whitespace or
/// the end of the text follows, so decimals such as `3.5` stay intact. The
/// CJK terminators `。`, `！` and `？` end a sentence even without a following
/// space. Pieces are trimmed, empty pieces are dropped, and a piece shorter
/// than three characters is merged into the previous piece (or into the next
/// one when it comes first).
List<String> splitSentences(String text) {
  final runes = text.runes.toList();
  final pieces = <String>[];
  var start = 0;
  var i = 0;
  while (i < runes.length) {
    final rune = runes[i];
    if (!_isTerminator(rune)) {
      i++;
      continue;
    }
    var end = i + 1;
    while (end < runes.length && _isTerminator(runes[end])) {
      end++;
    }
    final cjk = _isCjkTerminator(runes[end - 1]);
    while (end < runes.length && _isCloser(runes[end])) {
      end++;
    }
    if (cjk || end == runes.length || _isWhitespace(runes[end])) {
      pieces.add(String.fromCharCodes(runes, start, end));
      start = end;
    }
    i = end;
  }
  if (start < runes.length) {
    pieces.add(String.fromCharCodes(runes, start));
  }

  final result = <String>[];
  var carry = '';
  for (final piece in pieces) {
    final trimmed = piece.trim();
    if (trimmed.isEmpty) continue;
    if (trimmed.runes.length < 3) {
      if (result.isNotEmpty) {
        result[result.length - 1] = '${result.last} $trimmed';
      } else {
        carry = carry.isEmpty ? trimmed : '$carry $trimmed';
      }
      continue;
    }
    result.add(carry.isEmpty ? trimmed : '$carry $trimmed');
    carry = '';
  }
  if (carry.isNotEmpty) result.add(carry);
  return result;
}

bool _isTerminator(int rune) =>
    rune == 0x2E || // .
    rune == 0x21 || // !
    rune == 0x3F || // ?
    rune == 0x2026 || // …
    _isCjkTerminator(rune);

bool _isCjkTerminator(int rune) =>
    rune == 0x3002 || // 。
    rune == 0xFF01 || // ！
    rune == 0xFF1F; // ？

/// Closing quotes and brackets that stay with the sentence they close.
bool _isCloser(int rune) =>
    rune == 0x22 || // "
    rune == 0x27 || // '
    rune == 0x29 || // )
    rune == 0x5D || // ]
    rune == 0xBB || // »
    rune == 0x2019 || // ’
    rune == 0x201D || // ”
    rune == 0x300D || // 」
    rune == 0x300F || // 』
    rune == 0xFF09; // ）

bool _isWhitespace(int rune) =>
    rune == 0x20 ||
    (rune >= 0x09 && rune <= 0x0D) ||
    rune == 0xA0 ||
    rune == 0x3000 ||
    rune == 0x85;
