import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/pipeline/sentence_splitter.dart';

void main() {
  test('splits English sentences', () {
    expect(splitSentences('Good morning. Where is the station? I am lost!'), [
      'Good morning.',
      'Where is the station?',
      'I am lost!',
    ]);
  });

  test('keeps a single sentence without terminator', () {
    expect(splitSentences('  hello there  '), ['hello there']);
  });

  test('keeps decimals and abbreviations without space intact', () {
    expect(splitSentences('It costs 3.5 euros. Really.'), [
      'It costs 3.5 euros.',
      'Really.',
    ]);
    expect(splitSentences('Version 1.2.3 is out'), ['Version 1.2.3 is out']);
  });

  test('keeps the ordinals of Slovak and German inside their sentence', () {
    for (final text in [
      'Výskum v 20. storočí ukázal nové druhy.',
      'Prídem 15. augusta.',
      '21. januára máme voľno',
    ]) {
      expect(splitSentences(text), [text]);
    }
    expect(splitSentences('Stojí to 20. Zoberiem si ho. Prídem o 5.'), [
      'Stojí to 20.',
      'Zoberiem si ho.',
      'Prídem o 5.',
    ]);
  });

  test('splits Spanish with inverted marks', () {
    expect(splitSentences('Hola, ¿cómo estás? Me llamo Ana.'), [
      'Hola, ¿cómo estás?',
      'Me llamo Ana.',
    ]);
    expect(splitSentences('¡Hola! ¿Qué tal? Bien.'), [
      '¡Hola!',
      '¿Qué tal?',
      'Bien.',
    ]);
  });

  test('splits after an ellipsis character and groups terminators', () {
    expect(splitSentences('Wait… what?! No way.'), [
      'Wait…',
      'what?!',
      'No way.',
    ]);
  });

  test('keeps closing quotes with their sentence', () {
    expect(splitSentences('He said "go!" Then he left.'), [
      'He said "go!"',
      'Then he left.',
    ]);
  });

  test('merges pieces shorter than three characters into the previous', () {
    expect(splitSentences('Really? No. A. Fine thing.'), [
      'Really?',
      'No. A.',
      'Fine thing.',
    ]);
    expect(splitSentences('Yes. Ok. Sure thing.'), [
      'Yes.',
      'Ok.',
      'Sure thing.',
    ]);
  });

  test('merges a short first piece into the next one', () {
    expect(splitSentences('1. First item.'), ['1. First item.']);
  });

  test('drops empty text and whitespace', () {
    expect(splitSentences(''), isEmpty);
    expect(splitSentences('  \n '), isEmpty);
  });
}
