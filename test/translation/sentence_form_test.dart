import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/pipeline/translation/sentence_form.dart';

void main() {
  test('a bare word gets a capital letter and a full stop', () {
    expect(asSentence('no'), 'No.');
    expect(asSentence(' štrnásť škôl '), 'Štrnásť škôl.');
    expect(asSentence('Nosová dutina'), 'Nosová dutina.');
    expect(asSentence('так'), 'Так.');
    expect(asSentence('zrušili koncerty.'), 'Zrušili koncerty.');
  });

  test('a written sentence stays as it is', () {
    for (final text in [
      'Ako sa máš?',
      '¿Dónde está la estación?',
      'Dobre!',
      'No…',
      '„Ďakujem.“',
      'Povedal: „Nie.“',
      'Stojí to 3,50 €.',
      '5 km.',
    ]) {
      expect(asSentence(text), text);
    }
  });

  test('marks before the first letter and after the last one keep their '
      'place', () {
    expect(asSentence('¿dónde estás?'), '¿Dónde estás?');
    expect(asSentence('„aha“'), '„Aha“.');
    // The Slovak recognizer opens a quotation now and then and never ends it.
    expect(asSentence('„ká je predpoveď'), 'Ká je predpoveď.');
    expect(asSentence('áno,'), 'Áno.');
    expect(asSentence('pokiaľ ide o –'), 'Pokiaľ ide o.');
    expect(asSentence('„áno,“'), '„Áno.“');
    expect(asSentence('o 15'), 'O 15.');
  });

  test('text without letters or digits is left alone', () {
    for (final text in ['', '  ', '…', '- -']) {
      expect(asSentence(text), text);
    }
  });

  test('a scrap has no word, or a sign nobody says that the text lacks', () {
    for (final answer in [
      '≥ 1/100',
      '→ Eggs.',
      '♪ Oh ♪',
      '✔ Volveré',
      r'{\pos (192,210) }',
      "'0xle'.",
      '- - ->> Deures.',
      '- -',
      '',
    ]) {
      expect(isScrap(answer, 'ous'), isTrue, reason: answer);
    }
    for (final answer in [
      'Eggs.',
      'It is 30 °C, 50 % more: 7 €!',
      'Čo? „Áno“ – 2 + 2 = 4',
    ]) {
      expect(isScrap(answer, 'ous'), isFalse, reason: answer);
    }
    expect(isScrap('a > b', 'a > b'), isFalse);
  });

  test('the other form of a sentence is a fragment, and the reverse', () {
    expect(otherForm('Ous.'), 'ous');
    expect(otherForm('ous'), 'ous');
    expect(otherForm('De veritat?'), 'de veritat');
    expect(otherForm('Ous'), 'Ous');
    expect(otherForm('„vrátim sa“'), '"Vrátim sa".');
    expect(otherForm('…'), isNull);
    // A whole sentence would lose more than the sign costs.
    expect(otherForm('To je veta s viac slovami.'), isNull);
  });

  test('curly marks and long dashes get a plain form at any length', () {
    expect(
      otherForm('Сафарі — це, напевно, найбільша принада Африки.'),
      'Сафарі - це, напевно, найбільша принада Африки.',
    );
    expect(
      otherForm('„Je veľmi zlatá,“ povedal a odišiel domov.'),
      '"Je veľmi zlatá," povedal a odišiel domov.',
    );
  });
}
