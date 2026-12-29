import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/pipeline/translation/marian_translator.dart';

void main() {
  test('writes the letters that byte codes stand for', () {
    expect(restoreByteCodes('<0xC3><0x92>bviament.'), 'Òbviament.');
    expect(restoreByteCodes('Bras0xC30xADlia'), 'Brasília');
    expect(
      restoreByteCodes('el Chi<0xC5><0xA1>in<0xC4><0x8D>u'),
      'el Chišinču',
    );
    expect(
      restoreByteCodes('de 5 <0xE2><0x82><0xAC> a 10 <0xE2><0x82><0xAC>'),
      'de 5 € a 10 €',
    );
  });

  test('drops a letter that was cut in the middle', () {
    expect(restoreByteCodes('Au <0xC3>'), 'Au ');
    expect(restoreByteCodes('Au 0xC30xA00x'), 'Au à');
  });

  test('leaves every other text alone', () {
    for (final text in ['', 'Òbviament.', 'a 10 x 20', '0x41', '3 < 5']) {
      expect(restoreByteCodes(text), text);
    }
  });
}
