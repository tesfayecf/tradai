import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

import '../catalog/catalog.dart';
import '../core/tinyasr/tinyasr_api.dart';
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
  ///
  /// [microseconds] replaces the clock an offline recognizer times its
  /// decodes with (a benchmark's simulated one), [edgeSilenceSeconds] the
  /// silence around each of them. [tinyAsrLibPath] is TinyASR's library file;
  /// null on Android, where it is part of the app.
  factory ListenRecognizer.fromPack(
    AsrModel model,
    String packDir, {
    String? language,
    double paddingSeconds = SherpaStreamingRecognizer.defaultPaddingSeconds,
    double decodeBudgetSeconds = defaultDecodeBudgetSeconds,
    double edgeSilenceSeconds = SilencePaddedDecoder.defaultSeconds,
    OfflineDecoder Function(OfflineDecoder decoder)? wrapDecoder,
    int Function()? microseconds,
    String? tinyAsrLibPath,
  }) {
    if (model.kind == AsrKind.streamingTransducer) {
      return SherpaStreamingRecognizer(
        model,
        packDir,
        language: language,
        paddingSeconds: paddingSeconds,
      );
    }
    final OfflineDecoder decoder;
    void Function(String language)? onLanguage;
    if (model.kind == AsrKind.tinyAsr) {
      final tiny = TinyAsrDecoder(
        model,
        packDir,
        language: language ?? model.languages.first,
        libraryPath: tinyAsrLibPath,
      );
      decoder = tiny;
      onLanguage = (language) => tiny.language = language;
    } else {
      decoder = SherpaOfflineDecoder(model, packDir);
    }
    return OfflineBufferedRecognizer(
      (wrapDecoder ?? (d) => d)(
        SilencePaddedDecoder(decoder, seconds: edgeSilenceSeconds),
      ),
      languages: model.languages,
      onLanguage: onLanguage,
      partialInterval: const Duration(milliseconds: 750),
      captionShare: model.captionShare,
      windowed: model.windowed
          ? WindowedDecoding(
              budget: Duration(
                microseconds: (decodeBudgetSeconds * 1000000).round(),
              ),
            )
          : null,
      microseconds: microseconds,
    );
  }

  /// How long after the detector ends a long utterance its final text may
  /// come, on a device too slow to decode a full window inside the pause.
  /// The windows shrink only beyond that: at half size they make 0.6 to 2.3
  /// points more word errors than the whole utterance decoded at once, at
  /// full size at most 1.2 (decision 0035).
  static const double finalTextGraceSeconds = 0.6;

  /// The decode allowed for the final text with the default settings: the
  /// detector's 0.8 s less the 0.2 s of quiet before the end is anticipated,
  /// plus [finalTextGraceSeconds].
  static const double defaultDecodeBudgetSeconds = 0.6 + finalTextGraceSeconds;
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
           // 17 % fewer word errors than greedy search in our benchmark
           // (decision 0017), except for Nemotron, which it hurt.
           decodingMethod: model.beamSearch
               ? 'modified_beam_search'
               : 'greedy_search',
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

/// What an [OfflineDecoder] recognized: the text and, when the model gives
/// them, the tokens that make it up with the second each starts at.
class OfflineDecoding {
  /// A result with only [text], or with [tokens] and their [timestamps].
  const OfflineDecoding(
    this.text, {
    this.tokens = const [],
    this.timestamps = const [],
  });

  /// The recognized text.
  final String text;

  /// The pieces of [text]; joined with nothing between them they give it
  /// (a piece that starts a word has its space).
  final List<String> tokens;

  /// Seconds from the start of the decoded audio at which each token starts;
  /// as many as [tokens], or none.
  final List<double> timestamps;
}

/// Decodes a whole utterance at once.
///
/// This is the part of an offline recognizer that holds the native model, so
/// [OfflineBufferedRecognizer] can be tested with a fake.
abstract interface class OfflineDecoder {
  /// Returns what was recognized in [samples], mono audio at [sampleRate].
  OfflineDecoding decode(Float32List samples, int sampleRate);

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
  OfflineDecoding decode(Float32List samples, int sampleRate) {
    final stream = _recognizer.createStream();
    try {
      stream.acceptWaveform(samples: samples, sampleRate: sampleRate);
      _recognizer.decode(stream);
      final result = _recognizer.getResult(stream);
      return OfflineDecoding(
        result.text,
        tokens: result.tokens,
        timestamps: result.timestamps,
      );
    } finally {
      stream.free();
    }
  }

  @override
  void free() => _recognizer.free();
}

/// An [OfflineDecoder] backed by TinyASR, whose one model recognizes a few
/// languages, one at a time (decision 0060).
class TinyAsrDecoder implements OfflineDecoder {
  /// Loads [model], an [AsrKind.tinyAsr] model, from the pack folder [packDir].
  TinyAsrDecoder(
    AsrModel model,
    String packDir, {
    required this.language,
    String? libraryPath,
  }) : _model = TinyAsrModel.load(
         _inPack(packDir, model.encoder),
         _inPack(packDir, model.detector!),
         libraryPath: libraryPath,
       );

  final TinyAsrModel _model;

  /// The language of the audio decoded next.
  String language;

  @override
  OfflineDecoding decode(Float32List samples, int sampleRate) {
    if (sampleRate != 16000) {
      throw ArgumentError.value(sampleRate, 'sampleRate', 'is not 16000');
    }
    final words = _model.recognize(samples, language);
    final tokens = [for (final w in words) w.joined ? w.text : ' ${w.text}'];
    return OfflineDecoding(
      tokens.join().trim(),
      tokens: tokens,
      timestamps: [for (final w in words) w.start],
    );
  }

  @override
  void free() => _model.dispose();
}

/// An [OfflineDecoder] that hears digital silence before and after the audio.
///
/// A NeMo model normalizes its features over the whole buffer. With room tone
/// up to both edges, as a phone records it, it loses first and last words;
/// with [seconds] of silence around the audio the word errors on FLEURS fell
/// by 0.6 to 2.4 points in Italian, Dutch, German and Spanish and rose in no
/// language (decision 0039).
class SilencePaddedDecoder implements OfflineDecoder {
  /// Wraps a decoder; [free] releases it.
  SilencePaddedDecoder(this._inner, {this.seconds = defaultSeconds});

  final OfflineDecoder _inner;

  /// The silence on each side of the audio.
  final double seconds;

  /// 0.5 s did no better over nine languages, and decodes more audio (decision
  /// 0039).
  static const double defaultSeconds = 0.2;

  @override
  OfflineDecoding decode(Float32List samples, int sampleRate) {
    final edge = (seconds * sampleRate).round();
    if (edge == 0) return _inner.decode(samples, sampleRate);
    final result = _inner.decode(
      Float32List(samples.length + 2 * edge)
        ..setRange(edge, edge + samples.length, samples),
      sampleRate,
    );
    // The times count from the start of the audio, not of the silence.
    final end = samples.length / sampleRate;
    return OfflineDecoding(
      result.text,
      tokens: result.tokens,
      timestamps: [
        for (final t in result.timestamps)
          (t - edge / sampleRate).clamp(0.0, end),
      ],
    );
  }

  @override
  void free() => _inner.free();
}

/// How [OfflineBufferedRecognizer] decodes a long utterance in windows.
///
/// Decoding the whole buffer again for every caption and for the final text
/// costs more the longer the utterance, and the final text is what the person
/// waits for. Once the audio in the buffer is longer than [trigger], the
/// tokens that have at least [margin] of audio after them are committed, the
/// buffer is cut to start [context] before the first token that is not, and
/// later decodes only cover that window. Short utterances never reach the
/// trigger and are decoded whole, as before.
///
/// On a slow device a window of that length no longer decodes within the
/// pause the detector waits anyway. The recognizer measures how long its
/// decodes take per second of audio and, when a window of [trigger] would take
/// more than [budget], scales the three settings down in proportion, never
/// below [floor] of what they are: it gives up some context to keep the wait
/// for the final text bounded. The budget includes a grace after the pause
/// (decision 0035), because smaller windows make more word errors.
class WindowedDecoding {
  /// Creates the settings; the defaults are the ones measured on FLEURS
  /// English (9.50 % word errors with and without windows on 300 utterances,
  /// a quarter less audio decoded at the end).
  const WindowedDecoding({
    this.trigger = const Duration(seconds: 8),
    this.margin = const Duration(seconds: 4),
    this.context = const Duration(seconds: 3),
    this.budget = const Duration(milliseconds: 1200),
    this.floor = 0.5,
  });

  /// Length of the buffered audio above which tokens are committed.
  final Duration trigger;

  /// Audio that must follow a token before it is committed.
  final Duration margin;

  /// Audio before the first uncommitted token kept for the next decodes.
  final Duration context;

  /// The decode allowed for the final text: what the detector's pause leaves
  /// after the recognizer is told to prepare the end (0.8 s less 0.2 s), and
  /// [ListenRecognizer.finalTextGraceSeconds] after it.
  final Duration budget;

  /// The smallest fraction of [trigger], [margin] and [context] used on a
  /// slow device.
  final double floor;

  double get _budget => budget.inMicroseconds / 1e6;
  double get _trigger => trigger.inMicroseconds / 1e6;
  double get _margin => margin.inMicroseconds / 1e6;
  double get _context => context.inMicroseconds / 1e6;
}

/// Turns an [OfflineDecoder] into a [StreamingRecognizer]: it buffers the
/// utterance's audio and decodes the buffer again for each caption.
///
/// [text] decodes at most once per [partialInterval] of new audio and
/// otherwise returns the last text, so live captions cost a bounded amount of
/// work; with a [captionShare] it also keeps the time spent on captions below
/// that share of the audio heard so far. [finish] decodes everything that was
/// buffered, unless [anticipateEnd] already did. With [windowed] a long
/// utterance is decoded in windows, so that no decode covers more than a few
/// seconds.
class OfflineBufferedRecognizer implements ListenRecognizer {
  /// Creates a recognizer over [decoder] for audio at [sampleRate].
  ///
  /// [languages] are the codes [setLanguage] accepts; null accepts any.
  /// [onLanguage] tells a decoder that needs it.
  OfflineBufferedRecognizer(
    this._decoder, {
    this.sampleRate = 16000,
    this.partialInterval = const Duration(milliseconds: 1200),
    this.captionShare,
    this.windowed,
    this.languages,
    this._onLanguage,
    int Function()? microseconds,
  }) : _micros = microseconds ?? (() => _clock.elapsedMicroseconds),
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

  /// How a long utterance is decoded in windows, or null to decode it whole.
  /// Needs a decoder that returns tokens with timestamps.
  final WindowedDecoding? windowed;

  // Only differences of it are used, so a monotonic clock is the right one:
  // a change of the wall clock must not make a decode look free or endless.
  static final Stopwatch _clock = Stopwatch()..start();

  final int Function() _micros;

  /// Languages [setLanguage] accepts, or null for any.
  final Set<String>? languages;

  final void Function(String language)? _onLanguage;

  final int _intervalSamples;
  int _captionMicros = 0;
  final List<Float32List> _chunks = [];

  // Windowed decoding: [_chunks] hold the audio from sample [_windowStart] of
  // the utterance on, everything before it was committed as [_committed]
  // tokens, the last one starting at [_committedLast] seconds and the next
  // one at [_committedUntil].
  int _windowStart = 0;
  // Seconds a decode takes per second of audio on this device, smoothed over
  // the decodes of at least a second so far; kept between utterances.
  double? _decodeCost;
  final List<String> _committed = [];
  double _committedLast = 0;
  double _committedUntil = 0;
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
    _onLanguage?.call(language);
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
    _windowStart = 0;
    _committed.clear();
    _committedLast = 0;
    _committedUntil = 0;
  }

  bool get _withinCaptionShare {
    final share = captionShare;
    return share == null ||
        _captionMicros <= share * 1e6 * _bufferedSamples / sampleRate;
  }

  /// Decodes the buffered audio. A [caption] decode (also the one ahead of
  /// the end) may commit text; the final one never does.
  String _decodeBuffer({bool caption = false}) {
    final audio = concatFloat32(_chunks);
    final start = _micros();
    final result = _decoder.decode(audio, sampleRate);
    final took = _micros() - start;
    if (caption) _captionMicros += took;
    if (windowed == null) return result.text;
    if (audio.length >= sampleRate) {
      final cost = took / 1e6 / (audio.length / sampleRate);
      final known = _decodeCost;
      _decodeCost = known == null ? cost : 0.7 * known + 0.3 * cost;
    }
    return _stitch(result, commit: caption);
  }

  /// The fraction of the window settings in use: 1 while a window of the
  /// trigger's length decodes within the budget, less on a slower device.
  double _windowScale(WindowedDecoding settings) {
    final cost = _decodeCost;
    if (cost == null) return 1;
    final full = cost * settings._trigger;
    return full <= settings._budget
        ? 1
        : math.max(settings.floor, settings._budget / full);
  }

  /// The text of the whole utterance from the committed tokens and a decode of
  /// the window; with [commit] it first commits the tokens that are old
  /// enough and cuts the buffer.
  String _stitch(OfflineDecoding result, {required bool commit}) {
    final settings = windowed!;
    final tokens = result.tokens;
    if (tokens.isEmpty || tokens.length != result.timestamps.length) {
      return _committed.isEmpty ? result.text : _committed.join().trim();
    }
    final offset = _windowStart / sampleRate;
    final times = [for (final t in result.timestamps) offset + t];
    var first = _committed.isEmpty ? 0 : _seam(tokens, times);
    final heard = _bufferedSamples / sampleRate;
    final scale = _windowScale(settings);
    if (commit && heard - offset > settings._trigger * scale) {
      final limit = heard - settings._margin * scale;
      var end = first;
      while (end < tokens.length && times[end] < limit) {
        end++;
      }
      if (end > first) {
        _committed.addAll(tokens.sublist(first, end));
        _committedLast = times[end - 1];
        _committedUntil = end < times.length ? times[end] : limit;
        _cutBufferBefore(_committedUntil - settings._context * scale);
        first = end;
      }
    }
    if (_committed.isEmpty) return result.text;
    return (_committed.join() + tokens.sublist(first).join()).trim();
  }

  /// Where in [tokens] (decoded from the window, starting at [times]) the
  /// tokens after the committed ones begin.
  ///
  /// The last committed tokens are looked for among them, at the same moment
  /// within 0.4 s; the closest match wins, three tokens before two before one.
  /// Without a match the first token at or after the committed time is used.
  int _seam(List<String> tokens, List<double> times) {
    for (final k in const [3, 2, 1]) {
      if (_committed.length < k) continue;
      final tail = _committed.sublist(_committed.length - k);
      int? found;
      var closest = 0.4;
      for (var i = 0; i + k <= tokens.length; i++) {
        var same = true;
        for (var j = 0; j < k && same; j++) {
          same = tokens[i + j] == tail[j];
        }
        if (!same) continue;
        final gap = (times[i + k - 1] - _committedLast).abs();
        if (gap <= closest) {
          closest = gap;
          found = i + k;
        }
      }
      if (found != null) return found;
    }
    final at = times.indexWhere((t) => t >= _committedUntil - 0.04);
    return at < 0 ? tokens.length : at;
  }

  /// Drops the buffered audio before [seconds] of the utterance.
  void _cutBufferBefore(double seconds) {
    final target = (seconds * sampleRate).round();
    var drop = target - _windowStart;
    if (drop <= 0) return;
    _windowStart = target;
    while (drop > 0 && _chunks.isNotEmpty) {
      final chunk = _chunks.first;
      if (chunk.length <= drop) {
        drop -= chunk.length;
        _chunks.removeAt(0);
      } else {
        _chunks[0] = Float32List.sublistView(chunk, drop);
        drop = 0;
      }
    }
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
