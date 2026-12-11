/// Turns written text into what a voice should read: numbers, units and
/// abbreviations that the phonemizer reads badly are written out as words.
library;

/// The text of [text] as [language]'s voice should read it. Languages
/// without rules (all but Slovak so far) come back unchanged.
String normalizeForSpeech(String text, String language) =>
    language == 'sk' ? normalizeSlovak(text) : text;

const List<String> _ones = [
  'nula', 'jeden', 'dva', 'tri', 'štyri', 'päť', 'šesť', 'sedem', 'osem', //
  'deväť', 'desať', 'jedenásť', 'dvanásť', 'trinásť', 'štrnásť', 'pätnásť',
  'šestnásť', 'sedemnásť', 'osemnásť', 'devätnásť',
];

const List<String> _tens = [
  '', '', 'dvadsať', 'tridsať', 'štyridsať', 'päťdesiat', 'šesťdesiat', //
  'sedemdesiat', 'osemdesiat', 'deväťdesiat',
];

const List<String> _hundreds = [
  '', 'sto', 'dvesto', 'tristo', 'štyristo', 'päťsto', 'šesťsto', 'sedemsto', //
  'osemsto', 'deväťsto',
];

/// The Slovak words of [n] (0 to 999 999 999 999), one space between the
/// parts of a number over 99, none inside a number below 100 as in writing
/// (`dvadsaťpäť`). With [feminine], a final one and two are `jedna` and
/// `dve` (`jedna minúta`).
String slovakCardinal(int n, {bool feminine = false}) {
  if (n < 0 || n >= 1000000000000) {
    throw RangeError.range(n, 0, 999999999999, 'n');
  }
  if (n == 0) return _ones[0];
  final parts = <String>[];
  void group(int value, String one, String few, String many) {
    if (value == 0) return;
    final words = _below1000(value, feminine: false);
    if (value == 1) {
      parts.add(one);
    } else if (value >= 2 && value <= 4) {
      parts.add('$words $few');
    } else {
      parts.add('$words $many');
    }
  }

  group(n ~/ 1000000000 % 1000, 'miliarda', 'miliardy', 'miliárd');
  group(n ~/ 1000000 % 1000, 'milión', 'milióny', 'miliónov');
  final thousands = n ~/ 1000 % 1000;
  if (thousands == 1) {
    parts.add('tisíc');
  } else if (thousands > 1) {
    // Only two thousand has its own form: dve tisíc.
    parts.add('${_below1000(thousands, feminine: thousands == 2)} tisíc');
  }
  final rest = n % 1000;
  if (rest > 0) parts.add(_below1000(rest, feminine: feminine));
  return parts.join(' ');
}

/// 1 to 999; [feminine] makes a final one and two `jedna` and `dve`.
String _below1000(int n, {required bool feminine}) {
  final words = <String>[];
  if (n >= 100) words.add(_hundreds[n ~/ 100]);
  final rest = n % 100;
  if (rest >= 20) {
    final unit = rest % 10;
    words.add(
      _tens[rest ~/ 10] + (unit > 0 ? _unit(unit, feminine: feminine) : ''),
    );
  } else if (rest > 0) {
    words.add(_unit(rest, feminine: feminine));
  }
  return words.join(' ');
}

String _unit(int n, {required bool feminine}) {
  if (feminine && n == 1) return 'jedna';
  if (feminine && n == 2) return 'dve';
  return _ones[n];
}

/// Nominative singular, nominative plural for two to four, and genitive
/// plural for the rest , of a unit that follows a number.
class _Unit {
  const _Unit(this.one, this.few, this.many, {this.feminine = false});

  final String one;
  final String few;
  final String many;
  final bool feminine;

  String after(int n) {
    if (n == 1) return one;
    // Only two to four take the plural of two to four: dvadsaťdva
    // kilogramov, like tridsaťtri rokov.
    if (n >= 2 && n <= 4) return few;
    return many;
  }
}

const Map<String, _Unit> _units = {
  'km': _Unit('kilometer', 'kilometre', 'kilometrov'),
  'm': _Unit('meter', 'metre', 'metrov'),
  'cm': _Unit('centimeter', 'centimetre', 'centimetrov'),
  'mm': _Unit('milimeter', 'milimetre', 'milimetrov'),
  'kg': _Unit('kilogram', 'kilogramy', 'kilogramov'),
  'g': _Unit('gram', 'gramy', 'gramov'),
  'l': _Unit('liter', 'litre', 'litrov'),
  'min': _Unit('minúta', 'minúty', 'minút', feminine: true),
  'h': _Unit('hodina', 'hodiny', 'hodín', feminine: true),
};

/// Abbreviations that a phonemizer would spell letter by letter, with the
/// words they stand for. The full stop goes with them, except after `atď.`,
/// which ends sentences.
const Map<String, String> _abbreviations = {
  'napr.': 'napríklad',
  'atď.': 'a tak ďalej.',
  'resp.': 'respektíve',
  'tj.': 'to jest',
  't. j.': 'to jest',
  'č.': 'číslo',
  'str.': 'strana',
  'Ing.': 'inžinier',
  'Mgr.': 'magister',
  'Dr.': 'doktor',
  'MUDr.': 'doktor',
  'Prof.': 'profesor',
  'a. s.': 'akciová spoločnosť',
  'cca': 'približne',
  'pozn.': 'poznámka',
  'príp.': 'prípadne',
  'tel.': 'telefón',
  'ul.': 'ulica',
  'sv.': 'svätý',
};

/// [_abbreviations] and the same with a capital, for the start of a
/// sentence.
final Map<String, String> _allAbbreviations = {
  ..._abbreviations,
  for (final MapEntry(:key, :value) in _abbreviations.entries)
    if (key[0] == key[0].toLowerCase())
      '${key[0].toUpperCase()}${key.substring(1)}':
          '${value[0].toUpperCase()}${value.substring(1)}',
};

final RegExp _abbreviationPattern = RegExp(
  '(?<![\\p{L}\\p{N}])(${(_allAbbreviations.keys.toList()..sort((a, b) => b.length.compareTo(a.length))).map(RegExp.escape).join('|')})(?![\\p{L}\\p{N}])',
  unicode: true,
);

/// A country prefix such as `+421 ` before a run of digits: a telephone
/// number, which is not a number to read as one.
final RegExp _phonePrefix = RegExp(r'\+\d{1,4}[ \u00a0]$');

/// A number written with spaces (or no-break spaces) between groups of
/// three digits, not part of a longer run of digits or a telephone number.
final RegExp _grouped = RegExp(
  r'(?<![\d+,.])(\d{1,3}(?:[  ]\d{3})+)(?![\d]|[,.]\d)',
);

/// A whole number with a unit after it.
final RegExp _withUnit = RegExp(
  '(?<![\\d,.])(\\d+)[  ]?(${_units.keys.join('|')})(?![\\p{L}\\p{N}])',
  unicode: true,
);

/// A decimal number such as 2,5 or 0.25.
final RegExp _decimal = RegExp(r'(?<![\d,.])(\d+)[,.](\d{1,3})(?![\d])');

/// A whole number the phonemizer reads wrongly or not at all: from ten
/// thousand on (years and prices below that it reads well).
final RegExp _large = RegExp(r'(?<![\d,.+])(\d{5,12})(?![\d])');

/// Slovak [text] with its numbers, units and abbreviations written out.
String normalizeSlovak(String text) {
  var out = text.replaceAllMapped(_withUnit, (m) {
    final n = int.parse(m[1]!);
    if (n >= 1000000000000) return m[0]!;
    final unit = _units[m[2]!]!;
    return '${slovakCardinal(n, feminine: unit.feminine)} ${unit.after(n)}';
  });
  out = out.replaceAllMapped(_decimal, (m) {
    final whole = int.parse(m[1]!);
    final fraction = m[2]!;
    final zeros =
        fraction.length - fraction.replaceFirst(RegExp('^0+'), '').length;
    final value = int.parse(fraction);
    final spokenFraction = [
      for (var i = 0; i < zeros; i++) 'nula',
      if (value > 0) slovakCardinal(value),
    ].join(' ');
    return '${slovakCardinal(whole)} celé $spokenFraction';
  });
  out = out.replaceAllMapped(_grouped, (m) {
    if (_phonePrefix.hasMatch(m.input.substring(0, m.start))) return m[0]!;
    final n = int.parse(m[1]!.replaceAll(RegExp(r'[  ]'), ''));
    return slovakCardinal(n);
  });
  out = out.replaceAllMapped(_large, (m) => slovakCardinal(int.parse(m[1]!)));
  out = out.replaceAllMapped(
    _abbreviationPattern,
    (m) => _allAbbreviations[m[1]!]!,
  );
  return out;
}
