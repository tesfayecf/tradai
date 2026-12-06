import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/pipeline/translation/marian_translator.dart';

void main() {
  test('keeps one copy of a phrase repeated at the end', () {
    expect(trimRepeatedTail('我不明白,我不明白,我不明白,'), '我不明白,');
  });

  test('handles repeats with spaces', () {
    expect(trimRepeatedTail('No sé. No sé. No sé.'), 'No sé.');
  });

  test('returns null when nothing repeats', () {
    expect(trimRepeatedTail('Muchas gracias.'), isNull);
  });

  test('ignores short intended repeats', () {
    expect(trimRepeatedTail('muy muy'), isNull);
  });
}
