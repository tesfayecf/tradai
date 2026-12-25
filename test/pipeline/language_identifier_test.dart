import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/catalog/catalog.dart';
import 'package:tradai/core/ort/ort_api.dart';
import 'package:tradai/pipeline/language_identifier.dart';

void main() {
  group('LanguageGuess', () {
    const scores = {'en': -0.2, 'es': -3.0, 'ca': -4.0, 'fr': -2.5};

    test('picks the best of the candidates', () {
      final guess = LanguageGuess.fromScores(scores, ['es', 'ca']);
      expect(guess.language, 'es');
      expect(guess.likeliest, 'en');
      expect(guess.confidence, closeTo(1 / (1 + math.exp(-1)), 1e-9));
    });

    test('speech outside the candidates is another language', () {
      expect(LanguageGuess.fromScores(scores, ['es', 'ca']).isOther, isTrue);
      final guess = LanguageGuess.fromScores(scores, ['en', 'ca']);
      expect(guess.isOther, isFalse);
      expect(guess.isSure, isTrue);
    });

    test('a small share of the probability is refused, a fair one is not', () {
      LanguageGuess guess(double share) => LanguageGuess.fromScores({
        'es': math.log(share),
        'en': math.log(1 - share),
      }, ['es']);
      expect(guess(0.18).isOther, isTrue);
      expect(guess(0.22).isOther, isFalse);
    });

    test('hopeless candidates give no NaN', () {
      final guess = LanguageGuess.fromScores({'en': 0, 'es': -5000}, ['es']);
      expect(guess.confidence, 0);
      expect(guess.isOther, isTrue);
      expect(guess.isSure, isFalse);
    });
  });

  group('trimToSpeech', () {
    Float32List audio(int quiet, int loud) =>
        Float32List(quiet + loud + quiet)..fillRange(quiet, quiet + loud, 0.3);

    test('cuts the silence around the speech', () {
      final speech = trimToSpeech(audio(16000, 32000), maxSamples: 80000);
      expect(speech.length, inInclusiveRange(32000, 36000));
      expect(speech[1600 + 400], closeTo(0.3, 1e-6));
    });

    test('keeps at most the asked length', () {
      expect(
        trimToSpeech(audio(16000, 96000), maxSamples: 80000),
        hasLength(80000),
      );
    });

    test('silence has no speech', () {
      expect(trimToSpeech(Float32List(16000), maxSamples: 80000), isEmpty);
    });
  });

  final packs = Platform.environment['TRADAI_PACKS_ROOT'];
  final ort = Platform.environment['TRADAI_ORT_LIB'];
  test('the model runs through the app\'s ONNX Runtime at every length', () {
    final runtime = OrtRuntime.open(libraryPath: ort);
    final identifier = EcapaLanguageIdentifier(
      '$packs/$languageIdPackId',
      runtime,
      languages: [for (final l in Catalog.languages) l.code],
    );
    final random = math.Random(1);
    for (final samples in [4800, 16000, 33333, 80000]) {
      final noise = Float32List.fromList([
        for (var i = 0; i < samples; i++) (random.nextDouble() - 0.5) * 0.1,
      ]);
      final guess = identifier.identify(noise, ['es', 'en']);
      expect(guess.share, inInclusiveRange(0, 1));
      expect(guess.confidence, inInclusiveRange(0.5, 1));
    }
    identifier.dispose();
    runtime.dispose();
  }, skip: packs == null || ort == null ? 'needs the models' : false);
}
