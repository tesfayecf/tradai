import 'dart:typed_data';

import 'audio_utils.dart';
import 'language_identifier.dart';
import 'utterance_segmenter.dart';

/// What an [AutomaticRecognizer] made of an utterance.
class AutomaticResult {
  /// Creates a result.
  const AutomaticResult(this.text, {this.language, this.otherLanguage});

  /// The final text, in [language]; empty when nothing was recognized.
  final String text;

  /// The expected language that was spoken; null when none was.
  final String? language;

  /// The language that was spoken instead of an expected one; null otherwise.
  final String? otherLanguage;
}

/// Recognizes utterances whose language is one of a few, not known before.
///
/// The audio is kept while a [LanguageIdentifier] listens to it. As soon as
/// that is sure of the language, the audio so far goes to that language's
/// recognizer and live captions start. When the speech ends the language is
/// checked once more on all of it: a first guess that was wrong is decoded
/// again by the right recognizer, and speech in a language nobody chose is
/// refused instead of being turned into nonsense. So is a short utterance whose
/// language is doubtful, once: the speaker is asked to say it again.
class AutomaticRecognizer implements StreamingRecognizer {
  /// Creates a recognizer for [languages]. [recognizerFor] returns the loaded
  /// recognizer of a language; it may unload the others, so one returned
  /// earlier is not used after another call.
  AutomaticRecognizer(
    this._identifier,
    this._recognizerFor, {
    required this.languages,
  });

  /// The languages that may be spoken.
  final List<String> languages;

  final LanguageIdentifier _identifier;
  final StreamingRecognizer Function(String language) _recognizerFor;

  static const int _rate = 16000;

  /// Audio before the first guess, the second before the speech included: about
  /// 2 s of speech, after which 94 % of the guesses among three languages are
  /// right.
  static const int _firstGuess = _rate * 5 ~/ 2;

  /// New audio between two guesses while none was sure.
  static const int _nextGuess = _rate;

  /// The speech a guess listens to at most: 99 % are right after 5 s, and
  /// more only takes longer.
  static const int maxSpeech = _rate * 5;

  /// Shorter sounds are not reported as another language: they may be a
  /// cough, and a guess on them is poor.
  static const int _minOther = _rate;

  /// Below this confidence a guess on less than [_enoughSpeech] is doubtful. On
  /// 1 s of speech among three languages, asking again removes 43 % of the
  /// wrong guesses and refuses 2.5 % of the utterances that were right
  /// (decision 0037).
  static const double _doubtful = 0.7;
  static const int _enoughSpeech = _rate * 3;

  /// The model needs a few frames of audio.
  static const int _minSpeech = _rate * 3 ~/ 10;

  /// New speech that makes the last guess worth repeating.
  static const int _newSpeech = _rate * 3 ~/ 10;

  final List<Float32List> _audio = [];
  int _samples = 0;
  int _guessedAt = 0;
  int _guessedSpeech = 0;
  LanguageGuess? _guess;

  // Whether the utterance before this one was refused as doubtful. The next is
  // taken as it is: a short answer said again would be as doubtful as before.
  bool _askedAgain = false;

  String? _language;
  StreamingRecognizer? _recognizer;
  String _caption = '';

  /// The language being recognized, once it is known.
  String? get language => _language;

  /// What [finish] found last.
  AutomaticResult get result => _result;
  AutomaticResult _result = const AutomaticResult('');

  @override
  void accept(Float32List samples) {
    // Copied: the caller may reuse its array.
    _audio.add(Float32List.fromList(samples));
    _samples += samples.length;
    final recognizer = _recognizer;
    if (recognizer != null) {
      recognizer.accept(samples);
      return;
    }
    final due = _guessedAt == 0 ? _firstGuess : _guessedAt + _nextGuess;
    if (_samples < due) return;
    _listen();
    final guess = _guess;
    if (guess == null) return;
    // After all the speech a guess listens to, the best one has to do.
    if (guess.isSure || (_guessedSpeech >= maxSpeech && !guess.isOther)) {
      _use(guess.language);
    }
  }

  @override
  String get text {
    final text = _recognizer?.text ?? '';
    if (text.trim().isNotEmpty) _caption = text;
    return text;
  }

  @override
  void anticipateEnd() {
    _decide();
    _recognizer?.anticipateEnd();
  }

  @override
  void speechResumed() => _recognizer?.speechResumed();

  @override
  String finish() {
    _decide();
    final guess = _guess;
    if (guess != null && !guess.isOther) {
      _askedAgain =
          !_askedAgain &&
          guess.confidence < _doubtful &&
          _guessedSpeech < _enoughSpeech;
      if (_askedAgain) {
        _drop();
        _clear();
        _result = const AutomaticResult('');
        return '';
      }
    }
    final recognizer = _recognizer;
    if (recognizer == null) {
      _result = AutomaticResult(
        '',
        otherLanguage: guess != null && _guessedSpeech >= _minOther
            ? guess.likeliest
            : null,
      );
    } else {
      final text = recognizer.finish().trim();
      _result = AutomaticResult(
        text.isEmpty ? _caption.trim() : text,
        language: _language,
      );
    }
    _recognizer = null;
    _clear();
    return _result.text;
  }

  @override
  void reset() {
    _drop();
    _clear();
  }

  /// Guesses the language of the speech so far, unless the last guess heard
  /// practically all of it.
  void _listen() {
    _guessedAt = _samples;
    if (_guessedSpeech >= maxSpeech) return;
    final speech = trimToSpeech(concatFloat32(_audio), maxSamples: maxSpeech);
    if (speech.length < _minSpeech) return;
    if (_guess != null && speech.length < _guessedSpeech + _newSpeech) return;
    _guess = _identifier.identify(speech, languages);
    _guessedSpeech = speech.length;
  }

  /// Settles the language of the utterance with everything that was said.
  void _decide() {
    _listen();
    final guess = _guess;
    if (guess == null) return;
    if (guess.isOther) {
      _drop();
    } else {
      _use(guess.language);
    }
  }

  void _use(String language) {
    if (_language == language && _recognizer != null) return;
    _drop();
    // It may still hold audio of an utterance that was abandoned.
    _recognizer = _recognizerFor(language)
      ..reset()
      ..accept(concatFloat32(_audio));
    _language = language;
  }

  void _drop() {
    _recognizer?.reset();
    _recognizer = null;
    _language = null;
    _caption = '';
  }

  void _clear() {
    _audio.clear();
    _samples = 0;
    _guessedAt = 0;
    _guessedSpeech = 0;
    _guess = null;
    _language = null;
    _caption = '';
  }
}
