import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/pipeline/automatic_recognizer.dart';
import 'package:tradai/pipeline/language_identifier.dart';
import 'package:tradai/pipeline/utterance_segmenter.dart';

/// Answers with the guesses it was given, the last one again and again.
class _Identifier implements LanguageIdentifier {
  _Identifier(this.guesses);

  final List<LanguageGuess> guesses;
  final List<int> heard = [];

  @override
  LanguageGuess identify(Float32List speech, List<String> candidates) {
    heard.add(speech.length);
    return guesses[heard.length <= guesses.length
        ? heard.length - 1
        : guesses.length - 1];
  }

  @override
  void dispose() {}
}

class _Recognizer implements StreamingRecognizer {
  _Recognizer(this.language);

  final String language;
  int samples = 0;
  int anticipated = 0;
  int resets = 0;
  bool silent = false;

  @override
  void accept(Float32List s) => samples += s.length;

  @override
  String get text => samples == 0 ? '' : '$language caption';

  @override
  void anticipateEnd() => anticipated++;

  @override
  void speechResumed() {}

  @override
  String finish() {
    final text = silent ? '' : '$language $samples';
    samples = 0;
    return text;
  }

  @override
  void reset() {
    resets++;
    samples = 0;
  }
}

LanguageGuess _sure(String language) => LanguageGuess(
  language: language,
  share: 1,
  confidence: 1,
  likeliest: language,
);

LanguageGuess _doubtful(String language) => LanguageGuess(
  language: language,
  share: 0.9,
  confidence: 0.5,
  likeliest: language,
);

LanguageGuess _unsure(String language) => LanguageGuess(
  language: language,
  share: 0.9,
  confidence: 0.8,
  likeliest: language,
);

LanguageGuess _other(String likeliest) => LanguageGuess(
  language: 'es',
  share: 0.01,
  confidence: 1,
  likeliest: likeliest,
);

void main() {
  late Map<String, _Recognizer> recognizers;

  AutomaticRecognizer automatic(_Identifier identifier) {
    recognizers = {
      for (final l in ['es', 'en', 'ca']) l: _Recognizer(l),
    };
    return AutomaticRecognizer(
      identifier,
      (language) => recognizers[language]!,
      languages: const ['es', 'en', 'ca'],
    );
  }

  /// [seconds] of loud audio in frames of 100 ms.
  void speak(AutomaticRecognizer r, double seconds) {
    for (var i = 0; i < (seconds * 10).round(); i++) {
      r.accept(Float32List(1600)..fillRange(0, 1600, 0.3));
    }
  }

  test('gives all the audio to the recognizer once it is sure', () {
    final r = automatic(_Identifier([_sure('en')]));
    speak(r, 2.4);
    expect(r.language, isNull);
    expect(r.text, isEmpty);
    speak(r, 0.1);
    expect(r.language, 'en');
    expect(r.text, 'en caption');
    speak(r, 0.5);
    expect(recognizers['en']!.samples, 48000);
    r.anticipateEnd();
    expect(recognizers['en']!.anticipated, 1);
    expect(r.finish(), 'en 48000');
    expect(r.result.language, 'en');
    expect(r.result.otherLanguage, isNull);
    expect(recognizers['es']!.samples, 0);
  });

  test('waits for more speech while it is not sure', () {
    final identifier = _Identifier([_unsure('es'), _sure('ca')]);
    final r = automatic(identifier);
    speak(r, 3);
    expect(r.language, isNull);
    speak(r, 0.5);
    expect(r.language, 'ca');
    expect(identifier.heard, [40000, 56000]);
  });

  test('takes the best guess after five seconds', () {
    final r = automatic(_Identifier([_unsure('es')]));
    speak(r, 5.5);
    expect(r.language, 'es');
  });

  test('decodes again when the whole utterance says another language', () {
    final r = automatic(_Identifier([_sure('es'), _sure('ca')]));
    speak(r, 2.5);
    expect(r.text, 'es caption');
    speak(r, 1);
    r.anticipateEnd();
    expect(r.language, 'ca');
    expect(recognizers['ca']!.anticipated, 1);
    expect(r.finish(), 'ca 56000');
    expect(r.result.language, 'ca');
    expect(recognizers['es']!.samples, 0);
  });

  test('never shows a caption of the wrong language as the result', () {
    final r = automatic(_Identifier([_sure('es'), _sure('ca')]));
    speak(r, 2.5);
    expect(r.text, 'es caption');
    speak(r, 1);
    recognizers['ca']!.silent = true;
    r.finish();
    expect(r.result.text, isEmpty);
  });

  test('keeps the last caption when the final text is empty', () {
    final r = automatic(_Identifier([_sure('es')]));
    speak(r, 2.5);
    expect(r.text, 'es caption');
    recognizers['es']!.silent = true;
    r.finish();
    expect(r.result.text, 'es caption');
    expect(r.result.language, 'es');
  });

  test('refuses speech in another language', () {
    final r = automatic(_Identifier([_other('fr')]));
    speak(r, 3);
    expect(r.finish(), isEmpty);
    expect(r.result.language, isNull);
    expect(r.result.otherLanguage, 'fr');
    expect(recognizers.values.every((x) => x.samples == 0), isTrue);
  });

  test('refuses at the end what it began to recognize', () {
    final r = automatic(_Identifier([_sure('es'), _other('it')]));
    speak(r, 3);
    expect(r.finish(), isEmpty);
    expect(r.result.otherLanguage, 'it');
    expect(recognizers['es']!.samples, 0);
  });

  test('a short utterance is identified at its end', () {
    final r = automatic(_Identifier([_unsure('en')]));
    speak(r, 0.5);
    r.finish();
    expect(r.result.text, 'en 8000');
    expect(r.result.language, 'en');
  });

  test('a doubtful short utterance is refused once, then taken', () {
    final r = automatic(_Identifier([_doubtful('en')]));
    speak(r, 1);
    expect(r.finish(), isEmpty);
    expect(r.result.language, isNull);
    expect(r.result.otherLanguage, isNull);
    expect(recognizers['en']!.samples, 0);
    speak(r, 1);
    expect(r.finish(), 'en 16000');
    expect(r.result.language, 'en');
    speak(r, 1);
    expect(r.finish(), isEmpty);
  });

  test('a doubtful long utterance is taken', () {
    final r = automatic(_Identifier([_doubtful('en')]));
    speak(r, 3);
    expect(r.finish(), 'en 48000');
  });

  test('a short noise is not reported as another language', () {
    final r = automatic(_Identifier([_other('fr')]));
    speak(r, 0.6);
    r.finish();
    expect(r.result.otherLanguage, isNull);
    expect(r.result.text, isEmpty);
  });

  test('silence at the end does not repeat the guess', () {
    final identifier = _Identifier([_sure('en')]);
    final r = automatic(identifier);
    speak(r, 2);
    r.anticipateEnd();
    for (var i = 0; i < 8; i++) {
      r.accept(Float32List(1600));
    }
    r.finish();
    expect(identifier.heard, hasLength(1));
  });

  test('utterances do not touch each other', () {
    final r = automatic(_Identifier([_sure('es'), _sure('en')]));
    speak(r, 1);
    expect(r.finish(), 'es 16000');
    speak(r, 1);
    expect(r.finish(), 'en 16000');
    speak(r, 1);
    r.reset();
    expect(r.finish(), isEmpty);
    expect(r.result.language, isNull);
  });
}
