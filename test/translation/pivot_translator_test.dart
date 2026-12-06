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
    return '[$from>$to $text]';
  }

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
    expect(pivot.translate('hello', 'en', 'es'), '[en>es hello]');
    expect(calls, ['en>es']);
  });

  test('pivots through English when there is no direct model', () {
    expect(pivot.translate('hola', 'es', 'de'), '[en>de [es>en hola]]');
    expect(calls, ['es>en', 'en>de']);
  });

  test('fails when a pair with English has no direct model', () {
    expect(() => pivot.translate('hello', 'en', 'fr'), throwsStateError);
    expect(() => pivot.translate('bonjour', 'fr', 'en'), throwsStateError);
    expect(calls, isEmpty);
  });
}
