import 'dart:io';
import 'dart:typed_data';

import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

import '../catalog/catalog.dart';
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
  SileroSpeechDetector(String modelPath)
    : _vad = sherpa.VoiceActivityDetector(
        config: sherpa.VadModelConfig(
          sileroVad: sherpa.SileroVadModelConfig(
            model: modelPath,
            threshold: 0.5,
            minSilenceDuration: 0.6,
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
  factory SileroSpeechDetector.fromPack(VadModel model, String packDir) =>
      SileroSpeechDetector(_inPack(packDir, model.model));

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

/// A [StreamingRecognizer] backed by a sherpa-onnx streaming transducer.
///
/// sherpa-onnx bindings must be initialized in the current isolate before it
/// is created. Call [free] when it is no longer needed.
class SherpaStreamingRecognizer implements StreamingRecognizer {
  /// Loads [model] from the pack folder [packDir].
  ///
  /// A multilingual model needs [language] (a code from
  /// [AsrModel.languages]); it is mapped through [AsrModel.languageOptions]
  /// to the value of the stream's `language` option. Single-language models
  /// ignore it.
  SherpaStreamingRecognizer(this.model, String packDir, {String? language})
    : _recognizer = sherpa.OnlineRecognizer(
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
          decodingMethod: 'greedy_search',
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

  /// Silence fed before the final result is read. The streaming models lag
  /// by a chunk plus look-ahead: with the detector's 0.6 s of trailing
  /// silence plus 0.5 s the last syllables were missing in 1 of 10 runs, with
  /// 1.0 s or more in none of 20. Padding costs only a little decoding time.
  static const int _paddingSamples = _sampleRate * 3 ~/ 2;

  /// Selects the language of a multilingual model for the next audio.
  ///
  /// Does nothing for single-language models. Throws an [ArgumentError] for a
  /// language the model does not support.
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
  void free() {
    _stream.free();
    _recognizer.free();
  }
}
