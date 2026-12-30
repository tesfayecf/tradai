import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/pipeline/translation/translator.dart';

class _Fake implements Translator {
  _Fake(this.from, this.to, this.calls);

  final String from;
  final String to;
  final List<String> calls;

  @override
  String translate(String text) {
    calls.add('$from>$to');
    return '[$from-$to $text]';
  }

  @override
  void dispose() {}
}

/// Remembers what it was given and answers with a bare word.
class _Bare implements Translator {
  _Bare(this.heard, this.answer);

  final List<String> heard;
  final String answer;

  @override
  String translate(String text) {
    heard.add(text);
    return answer;
  }

  @override
  void dispose() {}
}

/// Knows the answers to some texts.
class _Known implements Translator {
  _Known(this.answers);

  final Map<String, String> answers;

  @override
  String translate(String text) => answers[text]!;

  @override
  void dispose() {}
}

void main() {
  late List<String> calls;
  late PivotTranslator pivot;

  setUp(() {
    calls = [];
    const direct = {'en>es', 'es>en', 'en>de', 'de>en'};
    pivot = PivotTranslator(
      (from, to) => _Fake(from, to, calls),
      (from, to) => direct.contains('$from>$to'),
    );
  });

  test('returns the text unchanged for the same language', () {
    expect(pivot.translate('hola', 'es', 'es'), 'hola');
    expect(calls, isEmpty);
  });

  test('uses the direct model when there is one', () {
    expect(pivot.translate('Hello.', 'en', 'es'), '[en-es Hello.]');
    expect(calls, ['en>es']);
  });

  test('pivots through English when there is no direct model', () {
    expect(pivot.translate('Hola.', 'es', 'de'), '[en-de [Es-en Hola.]]');
    expect(calls, ['es>en', 'en>de']);
  });

  test('every model gets a written sentence, the second leg too', () {
    final heard = <String>[];
    final pivot = PivotTranslator(
      (from, to) => _Bare(heard, from == 'es' ? 'trying' : 'versuchen'),
      (from, to) => from == 'en' || to == 'en',
    );
    expect(pivot.translate('intentando', 'es', 'de'), 'versuchen');
    expect(heard, ['Intentando.', 'Trying.']);
  });

  test('a scrap is tried once more in the other form', () {
    String translate(String text, Map<String, String> answers) =>
        PivotTranslator(
          (from, to) => _Known(answers),
          (from, to) => true,
        ).translate(text, 'ca', 'en');

    expect(
      translate('Ous.', {'Ous.': '→ Eggs.', 'ous': 'the eggs'}),
      'the eggs',
    );
    // Nothing better: the first answer stays.
    expect(translate('Ous.', {'Ous.': '→ Eggs.', 'ous': '→'}), '→ Eggs.');
    expect(translate('Ous.', {'Ous.': '→ Eggs.', 'ous': ''}), '→ Eggs.');
    expect(translate('Ous.', {'Ous.': '', 'ous': 'the eggs'}), 'the eggs');
    // A figure is no scrap.
    expect(translate('trenta', {'Trenta.': '30', 'trenta': 'thirty'}), '30');
  });

  test('Ukrainian to Russian gets the text as it was heard', () {
    String translate(Map<String, String> answers) => PivotTranslator(
      (from, to) => _Known(answers),
      (from, to) => true,
    ).translate('так', 'uk', 'ru');

    expect(translate({'так': 'да'}), 'да');
    expect(translate({'так': '→', 'Так.': 'Да.'}), 'Да.');
  });

  test('fails when a pair with English has no direct model', () {
    expect(() => pivot.translate('hello', 'en', 'fr'), throwsStateError);
    expect(() => pivot.translate('bonjour', 'fr', 'en'), throwsStateError);
    expect(calls, isEmpty);
  });
}
