import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import '../core/ort/ort_api.dart';

/// Which language an utterance is in, among those the user expects.
class LanguageGuess {
  /// Creates a guess.
  const LanguageGuess({
    required this.language,
    required this.share,
    required this.confidence,
    required this.likeliest,
  });

  /// Reads the guess from the log-probability of every language of the app
  /// ([scores], by code), choosing among [candidates].
  factory LanguageGuess.fromScores(
    Map<String, double> scores,
    Iterable<String> candidates,
  ) {
    final top = scores.values.reduce(math.max);
    double weight(String code) => math.exp(scores[code]! - top);
    String best(Iterable<String> codes) =>
        codes.reduce((a, b) => scores[b]! > scores[a]! ? b : a);
    final all = scores.keys.fold(0.0, (sum, code) => sum + weight(code));
    final expected = candidates.fold(0.0, (sum, code) => sum + weight(code));
    final language = best(candidates);
    return LanguageGuess(
      language: language,
      share: expected / all,
      // Every candidate can be so unlikely that its weight is zero.
      confidence: expected == 0 ? 0 : weight(language) / expected,
      likeliest: best(scores.keys),
    );
  }

  /// The most likely of the expected languages.
  final String language;

  /// How much of the probability of the languages of the app falls on the
  /// expected ones, 0 to 1. Languages the app lacks do not count: rare ones
  /// close to an expected one (Occitan, Belarusian) take probability from it.
  final double share;

  /// How sure [language] is against the other expected ones, 0 to 1.
  final double confidence;

  /// The most likely language of the app, expected or not.
  final String likeliest;

  /// Below this [share] the speech is in another language. On FLEURS it
  /// refuses 0.6 % of the right speech after 3 s of it and catches 97 % of the
  /// speech in the app's other languages (decision 0038).
  static const double minShare = 0.2;

  /// Whether the speech is in none of the expected languages.
  bool get isOther => share < minShare;

  /// Whether the guess is good enough to start recognizing before the
  /// utterance ends.
  bool get isSure => share >= 0.5 && confidence >= 0.9;
}

/// Tells the language of speech.
abstract interface class LanguageIdentifier {
  /// Guesses the language of [speech], 16 kHz mono, among [candidates].
  LanguageGuess identify(Float32List speech, List<String> candidates);

  /// Releases the native resources.
  void dispose();
}

/// SpeechBrain's ECAPA-TDNN trained on VoxLingua107 (Apache-2.0), trained
/// further on the languages of the app by `tool/lid/train_kaggle.py` and
/// exported by `tool/lid/export.py` to take raw audio and score 107 languages.
class EcapaLanguageIdentifier implements LanguageIdentifier {
  /// Loads the model of the pack folder [directory]; [languages] are the codes
  /// of the languages of the app.
  factory EcapaLanguageIdentifier(
    String directory,
    OrtRuntime ort, {
    required Iterable<String> languages,
  }) {
    String path(String file) => '$directory${Platform.pathSeparator}$file';
    final labels = File(path(labelsFileName)).readAsLinesSync();
    final indexes = <String, int>{};
    for (final code in languages) {
      final index = labels.indexOf(code);
      if (index < 0) throw StateError('The identifier does not know $code');
      indexes[code] = index;
    }
    return EcapaLanguageIdentifier._(
      ort.createSession(path(modelFileName)),
      indexes,
    );
  }

  EcapaLanguageIdentifier._(this._session, this._indexes);

  /// The model file of the pack.
  static const String modelFileName = 'model.int8.onnx';

  /// The file naming the model's outputs, one language code per line.
  static const String labelsFileName = 'labels.txt';

  final OrtSessionRunner _session;
  final Map<String, int> _indexes;

  @override
  LanguageGuess identify(Float32List speech, List<String> candidates) {
    final scores = _session
        .run(
          {
            'audio': OrtInput.float32(speech, [1, speech.length]),
          },
          const ['scores'],
        )['scores']!
        .data;
    return LanguageGuess.fromScores({
      for (final MapEntry(key: code, value: index) in _indexes.entries)
        code: scores[index],
    }, candidates);
  }

  @override
  void dispose() => _session.dispose();
}

/// The part of [audio] (16 kHz) from just before its first speech to just
/// after its last, at most [maxSamples] of it.
///
/// The recognizers get a second of audio before the speech, which tells the
/// identifier nothing and would dilute a short utterance. A frame is loud
/// above a tenth of the level only 5 % of the frames exceed; speech begins
/// where three in a row are.
Float32List trimToSpeech(Float32List audio, {required int maxSamples}) {
  const frame = 320;
  const before = 1600;
  const after = 3200;
  final count = audio.length ~/ frame;
  if (count < 3) return audio;
  final levels = Float64List(count);
  for (var i = 0; i < count; i++) {
    var sum = 0.0;
    for (var j = i * frame; j < (i + 1) * frame; j++) {
      sum += audio[j] * audio[j];
    }
    levels[i] = math.sqrt(sum / frame);
  }
  final sorted = Float64List.fromList(levels)..sort();
  final limit = 0.1 * sorted[((count - 1) * 0.95).round()];
  var first = -1;
  var last = -1;
  for (var i = 0; i + 2 < count; i++) {
    if (levels[i] > limit && levels[i + 1] > limit && levels[i + 2] > limit) {
      if (first < 0) first = i;
      last = i;
    }
  }
  if (first < 0) return Float32List(0);
  final start = math.max(0, first * frame - before);
  final end = math.min(audio.length, last * frame + after);
  return Float32List.sublistView(
    audio,
    start,
    math.min(end, start + maxSamples),
  );
}
