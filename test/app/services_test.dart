import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/app/services.dart';
import 'package:tradai/ui/ui_strings.dart';

void main() {
  const gib = 1024 * 1024 * 1024;

  group('DeviceTier', () {
    test('is standard below 5.5 GiB and high from 5.5 GiB', () {
      expect(DeviceTier.forRam(4 * gib), DeviceTier.standard);
      expect(DeviceTier.forRam((5.5 * gib).toInt() - 1), DeviceTier.standard);
      expect(DeviceTier.forRam((5.5 * gib).toInt()), DeviceTier.high);
      expect(DeviceTier.forRam(8 * gib), DeviceTier.high);
    });

    test('budgets are split 45 % listen and 55 % speak', () {
      expect(DeviceTier.standard.budgetBytes, 520 * 1024 * 1024);
      expect(DeviceTier.high.budgetBytes, 1400 * 1024 * 1024);
      for (final tier in DeviceTier.values) {
        expect(
          tier.listenBudgetBytes + tier.speakBudgetBytes,
          tier.budgetBytes,
        );
        expect(tier.listenBudgetBytes, tier.budgetBytes * 45 ~/ 100);
      }
    });
  });

  test('UiStrings falls back to English', () {
    expect(UiStrings.of('de').tap, 'Zum Sprechen tippen');
    expect(UiStrings.of('xx').tap, 'Tap to speak');
  });
}
