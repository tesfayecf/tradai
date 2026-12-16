import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/app/services.dart';
import 'package:tradai/catalog/catalog.dart';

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
      for (final (a, b) in [('en', 'sk'), ('fr', 'sk')]) {
        final p = plan(a, b);
        expect(p.listen, standard.listenBudgetBytes, reason: '$a $b');
        expect(p.speak, standard.speakBudgetBytes, reason: '$a $b');
      }
    });

    test('gives the recognizers what they need when the rest still fits', () {
      for (final (a, b) in [('en', 'ca'), ('es', 'ca'), ('fr', 'ca')]) {
        final need = Catalog.memoryNeeds(a, b, useNemotron: false);
        final p = plan(a, b);
        expect(p.listen, greaterThanOrEqualTo(need.listen), reason: '$a $b');
        expect(p.speak, greaterThanOrEqualTo(need.speak), reason: '$a $b');
        expect(p.listen + p.speak, standard.budgetBytes);
      }
    });

    test('keeps both recognizers loaded when the speak side can hold its '
        'larger direction (decision 0032)', () {
      // Two offline recognizers (272 MB) against a 245 MB share, with a
      // speak side that needs more than the rest: it keeps one direction and
      // loads the other while its speaker talks.
      for (final (a, b) in [
        ('en', 'es'),
        ('en', 'fr'),
        ('en', 'de'),
        ('es', 'fr'),
        ('fr', 'ca'),
        ('ca', 'sk'),
      ]) {
        final need = Catalog.memoryNeeds(a, b, useNemotron: false);
        final p = plan(a, b);
        expect(p.listen, greaterThanOrEqualTo(need.listen), reason: '$a $b');
        expect(
          p.speak,
          greaterThanOrEqualTo(Catalog.directionNeed(a, b)),
          reason: '$a $b',
        );
        expect(
          p.speak,
          greaterThanOrEqualTo(Catalog.directionNeed(b, a)),
          reason: '$a $b',
        );
        expect(p.listen + p.speak, standard.budgetBytes);
      }
    });

    test('keeps the larger direction before the second recognizer', () {
      // Catalan and Ukrainian translate through English, and Catalan's
      // recognizer brings its punctuation model: Catalan → Ukrainian (a tiny
      // and a base model and the Ukrainian voice) leaves too little for both
      // recognizers. French and German fit since their tiny models
      // (decision 0033).
      final p = plan('ca', 'uk');
      final direction = Catalog.directionNeed('ca', 'uk');
      expect(p.speak, direction);
      expect(
        p.listen,
        lessThan(Catalog.memoryNeeds('ca', 'uk', useNemotron: false).listen),
      );
      final frDe = plan('fr', 'de');
      expect(
        frDe.listen,
        greaterThanOrEqualTo(
          Catalog.memoryNeeds('fr', 'de', useNemotron: false).listen,
        ),
      );
    });

    test('keeps the larger direction even below the fixed listen share '
        '(decision 0035)', () {
      // Two base translation models and a voice: Spanish → English → German
      // and → Slovak, German → English → Slovak, Slovak → English →
      // Ukrainian. Not holding one would load its models for every sentence.
      for (final (a, b) in [
        ('es', 'de'),
        ('es', 'sk'),
        ('de', 'sk'),
        ('sk', 'uk'),
      ]) {
        final p = plan(a, b);
        final direction = math.max(
          Catalog.directionNeed(a, b),
          Catalog.directionNeed(b, a),
        );
        expect(direction, greaterThan(standard.speakBudgetBytes));
        expect(p.speak, direction, reason: '$a $b');
        expect(p.listen, lessThan(standard.listenBudgetBytes), reason: '$a $b');
        expect(p.listen + p.speak, standard.budgetBytes);
      }
    });

    test('every pair holds its larger direction on the standard tier', () {
      final codes = [for (final l in Catalog.languages) l.code];
      for (final a in codes) {
        for (final b in codes) {
          if (a == b) continue;
          final need = Catalog.memoryNeeds(a, b, useNemotron: false);
          final direction = math.max(
            Catalog.directionNeed(a, b),
            Catalog.directionNeed(b, a),
          );
          expect(
            plan(a, b).speak,
            greaterThanOrEqualTo(math.min(need.speak, direction)),
            reason: '$a $b',
          );
        }
      }
    });

    test('takes the listen share below the fixed one only for a direction', () {
      // Slovak and English: the speak side needs more than it has, and its
      // larger direction fits in its fixed share.
      final p = plan('sk', 'en');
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
}
