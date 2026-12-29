import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/catalog/catalog.dart';
import 'package:tradai/core/ort/ort_api.dart';
import 'package:tradai/pipeline/translation/marian_translator.dart';
import 'package:tradai/pipeline/translation/translator.dart';

/// Words a person says alone or a recognizer cuts off, as it writes them, that
/// the base models answered with figures and signs from the tables they learnt
/// from (`no` → `4.`, `kým` → `≥ 100.000 a < 200.000`; decision 0054).
const Map<(String, String), List<String>> _fragments = {
  ('sk', 'en'): ['na', 'mi', 'neho', 'nej', 'ňou'],
  ('en', 'sk'): ['trying', 'difference'],
  ('sk', 'es'): ['no', 'tom', 'mal', 'kým', 'mohli'],
  ('sk', 'fr'): ['pol', 'tým', 'tie', 'ňou', 'nebude'],
  ('fr', 'sk'): ['fois', 'plein'],
  // Through English: the first leg may write a bare word too.
  ('sk', 'it'): ['na', 'neho', 'nej'],
};

/// Figures and signs that none of the words above stands for.
final RegExp _figure = RegExp(r'[\p{N}≤≥<>±↓↑%/{}\\]', unicode: true);

void main() {
  final libraryPath = Platform.environment['TRADAI_ORT_LIB'];
  final root = Platform.environment['TRADAI_PACKS_ROOT'];
  final skip = libraryPath == null || root == null
      ? 'Set TRADAI_ORT_LIB (libonnxruntime) and TRADAI_PACKS_ROOT (folder with '
            'the installed mt-* packs)'
      : false;

  group('a word on its own is translated, not answered with figures:', () {
    late OrtRuntime ort;

    setUpAll(() => ort = OrtRuntime.open(libraryPath: libraryPath));
    tearDownAll(() => ort.dispose());

    for (final MapEntry(key: (from, to), value: words) in _fragments.entries) {
      test('$from to $to', () {
        final loaded = <String, MarianTranslator>{};
        addTearDown(() {
          for (final translator in loaded.values) {
            translator.dispose();
          }
        });
        final pivot = PivotTranslator(
          (a, b) => loaded.putIfAbsent(
            translationPackId(a, b),
            () => MarianTranslator('$root/${translationPackId(a, b)}', ort),
          ),
          Catalog.hasDirectTranslation,
        );
        final answers = {
          for (final word in words) word: pivot.translate(word, from, to),
        };
        expect(
          answers.values,
          everyElement(allOf(isNotEmpty, isNot(contains(_figure)))),
          reason: '$answers',
        );
      });
    }
  }, skip: skip);
}
