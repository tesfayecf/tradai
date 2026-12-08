import 'dart:io';
import 'dart:typed_data';

import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

import '../catalog/catalog.dart';
import 'audio_utils.dart';
import 'punctuation/punctuator.dart';
import 'utterance_segmenter.dart';

/// Joins a pack folder and a file name relative to it.
String _inPack(String packDir, String file) =>
    '$packDir${Platform.pathSeparator}$file';

/// A [SpeechDetector] backed by sherpa-onnx's Silero voice activity detector.
///
/// sherpa-onnx bindings must be initialized in the current isolate before it
/// is created. Call [free] when it is no longer needed.
class SileroSpeechDetector implements SpeechDetector {
  /// Loads the Silero model at [modelPath] for 16 kHz audio.
  ///
  /// [minSilenceSeconds] is the silence that ends speech.
  SileroSpeechDetector(String modelPath, {double minSilenceSeconds = 0.8})
    : _vad = sherpa.VoiceActivityDetector(
        config: sherpa.VadModelConfig(
          sileroVad: sherpa.SileroVadModelConfig(
            model: modelPath,
            threshold: 0.5,
            minSilenceDuration: minSilenceSeconds,
            minSpeechDuration: 0.25,
            windowSize: 512,
            // Longer than the segmenter's own limit, so the detector never
            // splits speech by itself.
            maxSpeechDuration: 30,
          ),
          sampleRate: 16000,
          numThreads: 1,
          debug: false,
        ),
        bufferSizeInSeconds: 30,
      );

  /// Loads the detector described by [model] from the pack in [packDir].
  factory SileroSpeechDetector.fromPack(
    VadModel model,
    String packDir, {
    double minSilenceSeconds = 0.8,
  }) => SileroSpeechDetector(
    _inPack(packDir, model.model),
    minSilenceSeconds: minSilenceSeconds,
  );

  final sherpa.VoiceActivityDetector _vad;

  @override
  void accept(Float32List samples) {
    _vad.acceptWaveform(samples);
    // Only the detected flag is used; drop finished segments so they do not
    // pile up in the detector's queue.
    while (!_vad.isEmpty()) {
      _vad.pop();
    }
  }

  @override
  bool get isSpeech => _vad.isDetected();

  @override
  void reset() {
    _vad.reset();
    _vad.clear();
  }

  /// Releases the native detector.
  void free() => _vad.free();
}

/// A [StreamingRecognizer] that the listen worker can keep in its model
/// cache: it is told the language and freed when evicted.
abstract interface class ListenRecognizer implements StreamingRecognizer {
  /// Selects the language of the next audio, for models that need it. Throws
  /// an [ArgumentError] for a language the model does not support.
  void setLanguage(String language);

  /// Releases the native resources.
  void free();

  /// Loads the recognizer [model] from the pack folder [packDir].
  factory ListenRecognizer.fromPack(
    AsrModel model,
    String packDir, {
    String? language,
    double paddingSeconds = SherpaStreamingRecognizer.defaultPaddingSeconds,
    OfflineDecoder Function(OfflineDecoder decoder)? wrapDecoder,
  }) => switch (model.kind) {
    AsrKind.streamingTransducer => SherpaStreamingRecognizer(
      model,
      packDir,
      language: language,
      paddingSeconds: paddingSeconds,
    ),
    AsrKind.offlineNemoTransducer => OfflineBufferedRecognizer(
      (wrapDecoder ?? (d) => d)(SherpaOfflineDecoder(model, packDir)),
      languages: model.languages,
      partialInterval: const Duration(milliseconds: 500),
      captionShare: 1 / 6,
    ),
  };
}

/// A [StreamingRecognizer] backed by a sherpa-onnx streaming transducer.
///
/// sherpa-onnx bindings must be initialized in the current isolate before it
/// is created. Call [free] when it is no longer needed.
class SherpaStreamingRecognizer implements ListenRecognizer {
  /// Loads [model] from the pack folder [packDir].
  ///
  /// A multilingual model needs [language] (a code from
  /// [AsrModel.languages]); it is mapped through [AsrModel.languageOptions]
  /// to the value of the stream's `language` option. Single-language models
  /// ignore it.
  SherpaStreamingRecognizer(
    this.model,
    String packDir, {
    String? language,
    double paddingSeconds = defaultPaddingSeconds,
  }) : _paddingSamples = (_sampleRate * paddingSeconds).round(),
       _recognizer = sherpa.OnlineRecognizer(
         sherpa.OnlineRecognizerConfig(
           model: sherpa.OnlineModelConfig(
             transducer: sherpa.OnlineTransducerModelConfig(
               encoder: _inPack(packDir, model.encoder),
               decoder: _inPack(packDir, model.decoder),
               joiner: _inPack(packDir, model.joiner),
             ),
             tokens: _inPack(packDir, model.tokens),
             numThreads: 2,
             debug: false,
           ),
           // A beam of 8 hypotheses costs about 10 % more compute and made 2 to
           // 17 % fewer word errors than greedy search in our benchmark (decision 0017).
           decodingMethod: 'modified_beam_search',
           maxActivePaths: 8,
           // The voice activity detector ends utterances, not the recognizer.
           enableEndpoint: false,
         ),
       ) {
    _stream = _recognizer.createStream();
    if (model.isMultilingual) {
      setLanguage(language ?? model.languages.first);
    }
  }

  /// The model this recognizer runs.
  final AsrModel model;

  final sherpa.OnlineRecognizer _recognizer;
  late sherpa.OnlineStream _stream;
  String? _languageOption;

  static const int _sampleRate = 16000;

  /// Seconds of silence fed before the final result is read when the
  /// utterance ends. The streaming models lag by a chunk plus look-ahead:
  /// with the detector's 0.6 s of trailing silence plus 0.5 s the last
  /// syllables were missing in 1 of 10 runs, with 1.0 s or more in none of 20.
  static const double defaultPaddingSeconds = 1.5;

  final int _paddingSamples;

  /// Selects the language of a multilingual model for the next audio.
  ///
  /// Does nothing for single-language models. Throws an [ArgumentError] for a
  /// language the model does not support.
  @override
  void setLanguage(String language) {
    if (!model.isMultilingual) return;
    final option = model.languageOptions[language];
    if (option == null) {
      throw ArgumentError.value(
        language,
        'language',
        'is not supported by ${model.packId}',
      );
    }
    _languageOption = option;
    _stream.setOption(key: 'language', value: option);
  }

  @override
  void accept(Float32List samples) {
    _stream.acceptWaveform(samples: samples, sampleRate: _sampleRate);
  }

  // The quiet audio is decoded as it arrives; nothing to prepare.
  @override
  void anticipateEnd() {}

  @override
  void speechResumed() {}

  @override
  String get text {
    _decodeReady();
    return _recognizer.getResult(_stream).text;
  }

  @override
  String finish() {
    _stream.acceptWaveform(
      samples: Float32List(_paddingSamples),
      sampleRate: _sampleRate,
    );
    // Not inputFinished(): it did not recover the lost words and makes the
    // stream reject all later audio.
    _decodeReady();
    final result = _recognizer.getResult(_stream).text.trim();
    reset();
    return result;
  }

  /// Starts a fresh stream, so no undecoded audio of the previous utterance
  /// can leak into the next one (`OnlineRecognizer.reset` keeps it).
  @override
  void reset() {
    _stream.free();
    _stream = _recognizer.createStream();
    final option = _languageOption;
    if (option != null) _stream.setOption(key: 'language', value: option);
  }

  void _decodeReady() {
    while (_recognizer.isReady(_stream)) {
      _recognizer.decode(_stream);
    }
  }

  /// Releases the native stream and recognizer.
  @override
  void free() {
    _stream.free();
    _recognizer.free();
  }
}

/// Decodes a whole utterance at once.
///
/// This is the part of an offline recognizer that holds the native model, so
/// [OfflineBufferedRecognizer] can be tested with a fake.
abstract interface class OfflineDecoder {
  /// Returns the text of [samples], mono audio at [sampleRate].
  String decode(Float32List samples, int sampleRate);

  /// Releases the native model.
  void free();
}

/// An [OfflineDecoder] backed by a sherpa-onnx offline NeMo transducer, which
/// takes no language option.
///
/// sherpa-onnx bindings must be initialized in the current isolate before it
/// is created.
class SherpaOfflineDecoder implements OfflineDecoder {
  /// Loads [model], an [AsrKind.offlineNemoTransducer] model, from the pack
  /// folder [packDir].
  SherpaOfflineDecoder(AsrModel model, String packDir)
    : _recognizer = sherpa.OfflineRecognizer(
        sherpa.OfflineRecognizerConfig(
          model: sherpa.OfflineModelConfig(
            transducer: sherpa.OfflineTransducerModelConfig(
              encoder: _inPack(packDir, model.encoder),
              decoder: _inPack(packDir, model.decoder),
              joiner: _inPack(packDir, model.joiner),
            ),
            tokens: _inPack(packDir, model.tokens),
            modelType: 'nemo_transducer',
            numThreads: 2,
            debug: false,
          ),
        ),
      ) {
    assert(model.kind == AsrKind.offlineNemoTransducer);
  }

  final sherpa.OfflineRecognizer _recognizer;

  @override
  String decode(Float32List samples, int sampleRate) {
    final stream = _recognizer.createStream();
    try {
      stream.acceptWaveform(samples: samples, sampleRate: sampleRate);
      _recognizer.decode(stream);
      return _recognizer.getResult(stream).text;
    } finally {
      stream.free();
    }
  }

  @override
  void free() => _recognizer.free();
}

/// Turns an [OfflineDecoder] into a [StreamingRecognizer]: it buffers the
/// utterance's audio and decodes the whole buffer again for each caption.
///
/// [text] decodes at most once per [partialInterval] of new audio and
/// otherwise returns the last text, so live captions cost a bounded amount of
/// work; with a [captionShare] it also keeps the time spent on captions below
/// that share of the audio heard so far. [finish] decodes everything that was
/// buffered, unless [anticipateEnd] already did.
class OfflineBufferedRecognizer implements ListenRecognizer {
  /// Creates a recognizer over [decoder] for audio at [sampleRate].
  ///
  /// [languages] are the codes [setLanguage] accepts; null accepts any.
  OfflineBufferedRecognizer(
    this._decoder, {
    this.sampleRate = 16000,
    this.partialInterval = const Duration(milliseconds: 1200),
    this.captionShare,
    this.languages,
    int Function()? microseconds,
  }) : _micros = microseconds ?? (() => DateTime.now().microsecondsSinceEpoch),
       _intervalSamples =
           sampleRate * partialInterval.inMicroseconds ~/ 1000000;

  final OfflineDecoder _decoder;

  /// Sample rate of the audio fed in.
  final int sampleRate;

  /// The least new audio between two caption decodes.
  final Duration partialInterval;

  /// The most time, as a fraction of the audio heard so far in the utterance,
  /// that caption decodes may take, or null for no limit.
  ///
  /// A decode costs more the longer the utterance, so captions come quickly
  /// at the start and further apart later, and a slow device is not kept busy
  /// (with its microphone frames queueing up) by captions.
  final double? captionShare;

  final int Function() _micros;

  /// Languages [setLanguage] accepts, or null for any.
  final Set<String>? languages;

  final int _intervalSamples;
  int _captionMicros = 0;
  final List<Float32List> _chunks = [];
  int _bufferedSamples = 0;
  int _decodedAtSamples = 0;
  String _lastText = '';

  // The decode made ahead of the end of the utterance, valid while only quiet
  // audio follows it.
  String? _anticipated;

  /// Seconds of audio buffered for the current utterance.
  double get bufferedSeconds => _bufferedSamples / sampleRate;

  @override
  void setLanguage(String language) {
    final supported = languages;
    if (supported != null && !supported.contains(language)) {
      throw ArgumentError.value(language, 'language', 'is not supported');
    }
  }

  @override
  void accept(Float32List samples) {
    if (samples.isEmpty) return;
    // Copied: the caller may reuse its array.
    _chunks.add(Float32List.fromList(samples));
    _bufferedSamples += samples.length;
  }

  @override
  String get text {
    // After anticipateEnd only quiet audio arrives: the caption stands.
    if (_anticipated == null &&
        _bufferedSamples - _decodedAtSamples >= _intervalSamples &&
        _withinCaptionShare) {
      _lastText = _decodeBuffer(caption: true);
      _decodedAtSamples = _bufferedSamples;
    }
    return _lastText;
  }

  @override
  void anticipateEnd() {
    if (_bufferedSamples == 0 || _anticipated != null) return;
    final text = _decodeBuffer(caption: true);
    _anticipated = text.trim();
    // It is also the freshest caption.
    _lastText = text;
    _decodedAtSamples = _bufferedSamples;
  }

  @override
  void speechResumed() => _anticipated = null;

  @override
  String finish() {
    final result =
        _anticipated ?? (_bufferedSamples == 0 ? '' : _decodeBuffer().trim());
    reset();
    return result;
  }

  @override
  void reset() {
    _chunks.clear();
    _bufferedSamples = 0;
    _decodedAtSamples = 0;
    _lastText = '';
    _anticipated = null;
    _captionMicros = 0;
  }

  bool get _withinCaptionShare {
    final share = captionShare;
    return share == null ||
        _captionMicros <= share * 1e6 * _bufferedSamples / sampleRate;
  }

  String _decodeBuffer({bool caption = false}) {
    final start = _micros();
    final text = _decoder.decode(concatFloat32(_chunks), sampleRate);
    if (caption) _captionMicros += _micros() - start;
    return text;
  }

  @override
  void free() {
    reset();
    _decoder.free();
  }
}

/// A [ListenRecognizer] whose final texts get punctuation and capitals from a
/// [TextRestorer], for a recognizer that writes lower-case text without
/// punctuation. Live captions stay as the recognizer writes them.
///
/// When the restorer fails the recognizer's own text is returned, so a
/// broken model never loses what was said.
class PunctuatingRecognizer implements ListenRecognizer {
  /// Wraps [recognizer]; [free] releases both.
  PunctuatingRecognizer(this._recognizer, this._punctuator);

  final ListenRecognizer _recognizer;
  final TextRestorer _punctuator;

  @override
  void setLanguage(String language) => _recognizer.setLanguage(language);

  @override
  void accept(Float32List samples) => _recognizer.accept(samples);

  @override
  String get text => _recognizer.text;

  @override
  void anticipateEnd() => _recognizer.anticipateEnd();

  @override
  void speechResumed() => _recognizer.speechResumed();

  @override
  String finish() {
    final raw = _recognizer.finish();
    if (raw.trim().isEmpty) return raw;
    try {
      final restored = _punctuator.restore(raw).join(' ').trim();
      return restored.isEmpty ? raw : restored;
    } on Object {
      return raw;
    }
  }

  @override
  void reset() => _recognizer.reset();

  @override
  void free() {
    _recognizer.free();
    _punctuator.dispose();
  }
}
