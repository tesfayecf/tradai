import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/app/services.dart';
import 'package:tradai/catalog/catalog.dart';
import 'package:tradai/catalog/pack_store.dart';
import 'package:tradai/core/storage/settings_store.dart';

import '../conversation/fakes.dart';

void main() {
  const gib = 1024 * 1024 * 1024;

  group('the languages of a new installation', () {
    late Directory dir;
    late SettingsStore settings;

    setUp(() async {
      dir = Directory.systemTemp.createTempSync('tradai_first_languages');
      settings = await settingsStoreIn(dir.path);
    });
    tearDown(() => dir.deleteSync(recursive: true));

    (String, String) pair() =>
        (settings.value.topLanguage, settings.value.bottomLanguage);
    PackStore none() => PackStore('${dir.path}/packs');

    test('are the phone\'s, at the bottom, and English', () async {
      await chooseFirstLanguages(settings, none(), 'sk');
      expect(pair(), ('en', 'sk'));
      expect(settings.value.mappings, const [
        LanguageMapping('en', 'sk'),
        LanguageMapping('sk', 'en'),
      ]);
      // Kept, whatever language the phone has at the next start.
      final again = await settingsStoreIn(dir.path);
      await chooseFirstLanguages(again, none(), 'fr');
      expect(again.value, settings.value);
    });

    test('are Spanish and English on a phone in English or in a language '
        'the app lacks', () async {
      for (final language in ['en', 'ja']) {
        await chooseFirstLanguages(settings, none(), language);
        expect(pair(), ('es', 'en'), reason: language);
      }
    });

    test('stay as they are when packs are installed or something was '
        'saved', () async {
      final packs = await installedPackStore('${dir.path}/packs');
      await chooseFirstLanguages(settings, packs, 'sk');
      expect(pair(), ('es', 'en'));
      expect(settings.saved, isFalse);

      await settings.update(settings.value.copyWith(handsFree: false));
      await chooseFirstLanguages(settings, PackStore('${dir.path}/none'), 'sk');
      expect(pair(), ('es', 'en'));
    });
  });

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

  group('DeviceTier.automaticBudgets', () {
    final codes = [for (final l in Catalog.languages) l.code];
    final identifier = Catalog.pack(languageIdPackId).memoryBytes;

    test('always holds the largest direction and never exceeds the tier', () {
      for (final tier in DeviceTier.values) {
        for (final a in codes) {
          for (final b in codes) {
            for (final c in codes) {
              if (a == b || a == c || b == c) continue;
              final mappings = [
                LanguageMapping(a, b),
                LanguageMapping(b, a),
                LanguageMapping(c, a),
              ];
              final p = tier.automaticBudgets(mappings, useNemotron: false);
              expect(p.listen + p.speak + identifier, tier.budgetBytes);
              for (final m in mappings) {
                expect(
                  p.speak,
                  greaterThanOrEqualTo(Catalog.directionNeed(m.from, m.to)),
                  reason: '$mappings',
                );
              }
              // Room for any one recognizer. Catalan's with its punctuation
              // next to two base models lacks up to 6 MB: the cache then holds it
              // alone, over its budget by that.
              for (final m in mappings) {
                expect(
                  p.listen + 6000000,
                  greaterThanOrEqualTo(
                    Catalog.automaticListenNeed([m], useNemotron: false),
                  ),
                  reason: '$mappings',
                );
              }
            }
          }
        }
      }
    });

    test('keeps three of NVIDIA\'s recognizers on the high tier only', () {
      const mappings = [
        LanguageMapping('es', 'de'),
        LanguageMapping('de', 'es'),
        LanguageMapping('fr', 'de'),
      ];
      final need = Catalog.automaticListenNeed(mappings, useNemotron: false);
      int listen(DeviceTier tier) =>
          tier.automaticBudgets(mappings, useNemotron: false).listen;
      expect(listen(DeviceTier.high), need);
      expect(listen(DeviceTier.standard), lessThan(need));
      // Two of them do stay loaded.
      expect(
        listen(DeviceTier.standard),
        greaterThanOrEqualTo(
          Catalog.automaticListenNeed(
            mappings.sublist(0, 2),
            useNemotron: false,
          ),
        ),
      );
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

    test('has room for three recognizers in most sets with a smaller one '
        '(decision 0060)', () {
      const mappings = [
        LanguageMapping('es', 'en'),
        LanguageMapping('en', 'es'),
        LanguageMapping('uk', 'en'),
      ];
      expect(
        standard.automaticBudgets(mappings, useNemotron: false).listen,
        greaterThanOrEqualTo(
          Catalog.automaticListenNeed(mappings, useNemotron: false),
        ),
      );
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

    test('every pair keeps both recognizers and its larger direction loaded '
        '(decision 0040)', () {
      // Before the base translation models lost the rows they never use, six
      // pairs loaded a recognizer at every change of speaker (Spanish–German
      // and Slovak–Ukrainian among them).
      final codes = [for (final l in Catalog.languages) l.code];
      for (final a in codes) {
        for (final b in codes) {
          if (a == b) continue;
          final p = plan(a, b);
          expect(
            p.listen,
            greaterThanOrEqualTo(
              Catalog.memoryNeeds(a, b, useNemotron: false).listen,
            ),
            reason: '$a $b',
          );
          expect(p.listen + p.speak, standard.budgetBytes);
        }
      }
    });

    test('English and Spanish stay loaded whole, both directions '
        '(decision 0040)', () {
      final need = Catalog.memoryNeeds('en', 'es', useNemotron: false);
      final p = plan('en', 'es');
      expect(p.listen, greaterThanOrEqualTo(need.listen));
      expect(p.speak, greaterThanOrEqualTo(need.speak));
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
