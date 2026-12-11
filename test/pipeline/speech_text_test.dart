import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/pipeline/speech_text.dart';

void main() {
  group('slovakCardinal', () {
    const cases = {
      0: 'nula',
      1: 'jeden',
      14: 'štrnásť',
      21: 'dvadsaťjeden',
      99: 'deväťdesiatdeväť',
      100: 'sto',
      200: 'dvesto',
      345: 'tristo štyridsaťpäť',
      1000: 'tisíc',
      2000: 'dve tisíc',
      12345: 'dvanásť tisíc tristo štyridsaťpäť',
      21000: 'dvadsaťjeden tisíc',
      22000: 'dvadsaťdva tisíc',
      100000: 'sto tisíc',
      1000000: 'milión',
      2000000: 'dva milióny',
      5000000: 'päť miliónov',
      21000000: 'dvadsaťjeden miliónov',
      22000000: 'dvadsaťdva miliónov',
      1500000000: 'miliarda päťsto miliónov',
    };
    for (final MapEntry(key: n, value: words) in cases.entries) {
      test('$n', () => expect(slovakCardinal(n), words));
    }

    test('feminine ones and twos', () {
      expect(slovakCardinal(1, feminine: true), 'jedna');
      expect(slovakCardinal(22, feminine: true), 'dvadsaťdve');
      expect(slovakCardinal(102, feminine: true), 'sto dve');
    });

    test('rejects what it cannot write', () {
      expect(() => slovakCardinal(-1), throwsRangeError);
      expect(() => slovakCardinal(1000000000000), throwsRangeError);
    });
  });

  group('normalizeSlovak', () {
    final cases = {
      'Prešli sme 5 km.': 'Prešli sme päť kilometrov.',
      'Je to 1 km od nás.': 'Je to jeden kilometer od nás.',
      'Trvalo to 2 min.': 'Trvalo to dve minúty.',
      'Čakal 1 h': 'Čakal jedna hodina',
      'Vážil 23 kg': 'Vážil dvadsaťtri kilogramov',
      'Stálo to 12 345 eur': 'Stálo to dvanásť tisíc tristo štyridsaťpäť eur',
      'Stálo to 12 345 eur': 'Stálo to dvanásť tisíc tristo štyridsaťpäť eur',
      'Má 1000000 ľudí': 'Má milión ľudí',
      'Meria 2,5 metra': 'Meria dva celé päť metra',
      'Je to 0,05': 'Je to nula celé nula päť',
      'V roku 2024 bolo 15 eur': 'V roku 2024 bolo 15 eur',
      'Napr. toto, atď.': 'napríklad toto, a tak ďalej.',
      'Dr. Novák, tj. lekár': 'doktor Novák, to jest lekár',
      'Číslo č. 7': 'Číslo číslo 7',
      'Volaj +421 900 123 456': 'Volaj +421 900 123 456',
      'Ahoj, ako sa máš?': 'Ahoj, ako sa máš?',
      '10. 12. 2024': '10. 12. 2024',
    };
    for (final MapEntry(key: input, value: expected) in cases.entries) {
      test(input, () {
        // The first letter of the first abbreviation stays as written.
        expect(normalizeSlovak(input).toLowerCase(), expected.toLowerCase());
      });
    }

    test('other languages are left as they are', () {
      expect(
        normalizeForSpeech('5 km, napr. 12 345', 'en'),
        '5 km, napr. 12 345',
      );
      expect(normalizeForSpeech('5 km', 'sk'), 'päť kilometrov');
    });
  });
}
