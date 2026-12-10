import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/app/services.dart';
import 'package:tradai/catalog/catalog.dart';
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

  group('DeviceTier.budgetsFor', () {
    const mib = 1024 * 1024;
    final standard = DeviceTier.standard;

    ({int listen, int speak}) plan(String a, String b) =>
        standard.budgetsFor(a, b, useNemotron: false);

    test('keeps the fixed shares when the recognizers fit', () {
      for (final (a, b) in [('en', 'sk'), ('ca', 'sk'), ('es', 'sk')]) {
        final p = plan(a, b);
        expect(p.listen, standard.listenBudgetBytes, reason: '$a $b');
        expect(p.speak, standard.speakBudgetBytes, reason: '$a $b');
      }
    });

    test('gives the recognizers what they need when the rest still fits', () {
      for (final (a, b) in [('en', 'es'), ('en', 'ca'), ('es', 'ca')]) {
        final need = Catalog.memoryNeeds(a, b, useNemotron: false);
        final p = plan(a, b);
        expect(p.listen, greaterThanOrEqualTo(need.listen), reason: '$a $b');
        expect(p.speak, greaterThanOrEqualTo(need.speak), reason: '$a $b');
        expect(p.listen + p.speak, standard.budgetBytes);
      }
    });

    test('never takes the listen share below the fixed one', () {
      // Slovak and Spanish: the speak side needs more than it has.
      final p = plan('sk', 'es');
      expect(p.listen, greaterThanOrEqualTo(standard.listenBudgetBytes));
      expect(p.listen + p.speak, standard.budgetBytes);
    });

    test('shares total to the tier budget on the high tier too', () {
      final p = DeviceTier.high.budgetsFor('en', 'es', useNemotron: true);
      expect(p.listen + p.speak, DeviceTier.high.budgetBytes);
      expect(p.listen, greaterThanOrEqualTo(DeviceTier.high.listenBudgetBytes));
      expect(p.speak, greaterThan(100 * mib));
    });
  });

  test('UiStrings falls back to English', () {
    expect(UiStrings.of('de').tap, 'Zum Sprechen tippen');
    expect(UiStrings.of('xx').tap, 'Tap to speak');
  });
}
