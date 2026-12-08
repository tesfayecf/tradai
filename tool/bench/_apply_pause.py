import re
ROOT='/home/tesfayecf/Programming/Projects/tradai/'
def sub(p,a,b,count=1):
    s=open(ROOT+p).read()
    assert s.count(a)==count,(p,a[:70],s.count(a))
    open(ROOT+p,'w').write(s.replace(a,b))

# ---------------------------------------------------------------- segmenter
U='lib/pipeline/utterance_segmenter.dart'
sub(U,"""  /// Whether speech is detected right now.
  ///
  /// It stays true through short pauses and turns false only after the
  /// detector's minimum silence duration.
  bool get isSpeech;
""","""  /// Whether speech is detected right now.
  ///
  /// It stays true through short pauses and turns false only after the
  /// detector's minimum silence duration.
  bool get isSpeech;

  /// Whether the audio has had no speech for a short while although
  /// [isSpeech] still holds: the utterance will probably end, unless speech
  /// returns. False when the detector does not watch for pauses.
  bool get isPausing;
""")
sub(U,"""  /// Tells the recognizer that the audio has gone quiet and the utterance
  /// will probably end soon, so it may do the work of [finish] ahead of time
  /// (an offline recognizer decodes the whole utterance now, while the
  /// detector still waits out the pause). Audio fed after this call and
  /// before [finish] is quiet; if speech returns, [speechResumed] follows.
  void anticipateEnd();""","""  /// Tells the recognizer that the speaker has paused and the utterance will
  /// probably end soon, so it may do the work of [finish] ahead of time (an
  /// offline recognizer decodes the whole utterance now, while the detector
  /// still waits out the pause). Audio fed after this call and before
  /// [finish] has no speech in it; if speech returns, [speechResumed]
  /// follows.
  void anticipateEnd();""")
sub(U,"import 'dart:math' as math;\n","")
sub(U,"""    Duration maxUtterance = const Duration(seconds: 20),
    Duration? anticipateAfter = const Duration(milliseconds: 200),
  }) : _anticipateSamples = anticipateAfter == null
           ? null
           : sampleRate * anticipateAfter.inMicroseconds ~/ 1000000,
       _preRollSamples = sampleRate * preRoll.inMicroseconds ~/ 1000000,""","""    Duration maxUtterance = const Duration(seconds: 20),
  }) : _preRollSamples = sampleRate * preRoll.inMicroseconds ~/ 1000000,""")
sub(U,"""  // Quiet that makes the segmenter call [StreamingRecognizer.anticipateEnd],
  // or null to never call it.
  final int? _anticipateSamples;

  /// A frame is quiet when its RMS is below this fraction of the loudest
  /// frame of the utterance...
  static const double _quietFraction = 0.12;

  /// ...and below this absolute level, so a noisy room never counts as quiet.
  static const double _quietCeiling = 0.02;

""","")
sub(U,"""  double _loudest = 0;
  int _quietSamples = 0;
  bool _anticipated = false;
""","""  bool _anticipated = false;
""")
sub(U,"""      _lastCaption = '';
      _loudest = 0;
      _quietSamples = 0;
      _anticipated = false;
      final preRoll = _takePreRoll();
      _utteranceSamples = preRoll.length + frame.length;
      _asr.accept(concatFloat32([preRoll, frame]));
      _trackQuiet(frame);
      _emitPartial(events);""","""      _lastCaption = '';
      _anticipated = false;
      final preRoll = _takePreRoll();
      _utteranceSamples = preRoll.length + frame.length;
      _asr.accept(concatFloat32([preRoll, frame]));
      _emitPartial(events);""")
sub(U,"""    _asr.accept(frame);
    _utteranceSamples += frame.length;
    _trackQuiet(frame);
    _emitPartial(events);""","""    _asr.accept(frame);
    _utteranceSamples += frame.length;
    _watchPause();
    _emitPartial(events);""")
sub(U,"""    _lastCaption = '';
    _loudest = 0;
    _quietSamples = 0;
    _anticipated = false;
  }

  /// Watches how long the utterance has been quiet: after the configured
  /// quiet the recognizer is told to prepare its final text, which hides its
  /// decoding time in the pause the detector waits out anyway.
  void _trackQuiet(Float32List frame) {
    final limit = _anticipateSamples;
    if (limit == null || frame.isEmpty) return;
    var sum = 0.0;
    for (final s in frame) {
      sum += s * s;
    }
    final level = math.sqrt(sum / frame.length);
    if (level > _loudest) _loudest = level;
    final quiet = level < _quietFraction * _loudest && level < _quietCeiling;
    if (!quiet) {
      _quietSamples = 0;
      if (_anticipated) {
        _anticipated = false;
        _asr.speechResumed();
      }
      return;
    }
    _quietSamples += frame.length;
    if (!_anticipated && _quietSamples >= limit) {
      _anticipated = true;
      _asr.anticipateEnd();
    }
  }
""","""    _lastCaption = '';
    _anticipated = false;
  }

  /// Follows the detector's pause: when the speaker has paused the recognizer
  /// is told to prepare its final text, which hides its decoding time in the
  /// pause the detector waits out anyway; when speech returns, to drop it.
  void _watchPause() {
    final pausing = _vad.isPausing;
    if (pausing == _anticipated) return;
    _anticipated = pausing;
    if (pausing) {
      _asr.anticipateEnd();
    } else {
      _asr.speechResumed();
    }
  }
""")
sub(U,"""    _ringFilled = 0;
    _loudest = 0;
    _quietSamples = 0;
    _anticipated = false;
  }

  void _remember(""","""    _ringFilled = 0;
    _anticipated = false;
  }

  void _remember(""")

# ------------------------------------------------------------ the detector
R='lib/pipeline/recognizer.dart'
sub(R,"""/// A [SpeechDetector] backed by sherpa-onnx's Silero voice activity detector.
///
/// sherpa-onnx bindings must be initialized in the current isolate before it
/// is created. Call [free] when it is no longer needed.
class SileroSpeechDetector implements SpeechDetector {
  /// Loads the Silero model at [modelPath] for 16 kHz audio.
  ///
  /// [minSilenceSeconds] is the silence that ends speech.
  SileroSpeechDetector(
    String modelPath, {
    double minSilenceSeconds = 0.8,
    double minSpeechSeconds = 0.25,
  }) : _vad = sherpa.VoiceActivityDetector(
        config: sherpa.VadModelConfig(
          sileroVad: sherpa.SileroVadModelConfig(
            model: modelPath,
            threshold: 0.5,
            minSilenceDuration: minSilenceSeconds,
            minSpeechDuration: minSpeechSeconds,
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
}""","""/// A [SpeechDetector] backed by sherpa-onnx's Silero voice activity detector.
///
/// sherpa-onnx bindings must be initialized in the current isolate before it
/// is created. Call [free] when it is no longer needed.
class SileroSpeechDetector implements SpeechDetector {
  /// Loads the Silero model at [modelPath] for 16 kHz audio.
  ///
  /// [minSilenceSeconds] is the silence that ends speech; after
  /// [pauseSeconds] of it, while speech has not ended yet, [isPausing] is
  /// true (once [watchPauses] is set).
  SileroSpeechDetector(
    String modelPath, {
    double minSilenceSeconds = 0.8,
    this.pauseSeconds = 0.2,
  }) : _modelPath = modelPath,
       _vad = _create(modelPath, minSilenceSeconds, 0.25);

  /// Loads the detector described by [model] from the pack in [packDir].
  factory SileroSpeechDetector.fromPack(
    VadModel model,
    String packDir, {
    double minSilenceSeconds = 0.8,
    double pauseSeconds = 0.2,
  }) => SileroSpeechDetector(
    _inPack(packDir, model.model),
    minSilenceSeconds: minSilenceSeconds,
    pauseSeconds: pauseSeconds,
  );

  static sherpa.VoiceActivityDetector _create(
    String modelPath,
    double minSilenceSeconds,
    double minSpeechSeconds,
  ) => sherpa.VoiceActivityDetector(
    config: sherpa.VadModelConfig(
      sileroVad: sherpa.SileroVadModelConfig(
        model: modelPath,
        threshold: 0.5,
        minSilenceDuration: minSilenceSeconds,
        minSpeechDuration: minSpeechSeconds,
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

  final String _modelPath;
  final sherpa.VoiceActivityDetector _vad;

  /// The silence, in seconds, after which [isPausing] becomes true.
  final double pauseSeconds;

  // A second detector that ends speech after [pauseSeconds] of silence
  // instead of the full minimum: created when pauses are first watched. The
  // loudness of the audio says little about a pause in a noisy room; the
  // detector's own verdict does (decision 0019).
  sherpa.VoiceActivityDetector? _pause;
  bool _watchPauses = false;

  /// Whether [isPausing] is kept up to date. It costs a second detector run
  /// over all the audio (about 0.2 % of a core), so it is for recognizers
  /// that use it.
  bool get watchPauses => _watchPauses;

  set watchPauses(bool value) {
    if (value == _watchPauses) return;
    _watchPauses = value;
    if (value) {
      // Speech short enough to be a click does not end a pause: 0.1 s.
      final detector = _pause ??= _create(_modelPath, pauseSeconds, 0.1);
      detector
        ..reset()
        ..clear();
    }
  }

  @override
  void accept(Float32List samples) {
    _feed(_vad, samples);
    if (_watchPauses) _feed(_pause!, samples);
  }

  // Only the detected flag is used; finished segments are dropped so they do
  // not pile up in the detector's queue.
  static void _feed(sherpa.VoiceActivityDetector vad, Float32List samples) {
    vad.acceptWaveform(samples);
    while (!vad.isEmpty()) {
      vad.pop();
    }
  }

  @override
  bool get isSpeech => _vad.isDetected();

  @override
  bool get isPausing =>
      _watchPauses && _vad.isDetected() && !_pause!.isDetected();

  @override
  void reset() {
    _vad
      ..reset()
      ..clear();
    _pause
      ?..reset()
      ..clear();
  }

  /// Releases the native detectors.
  void free() {
    _vad.free();
    _pause?.free();
  }
}""")

# ------------------------------------------------------------ listen worker
W='lib/pipeline/listen_worker.dart'
sub(W,"""    final vad = _vad ??= SileroSpeechDetector.fromPack(
      Catalog.vad,
      _packDir(Catalog.vad.packId),
      minSilenceSeconds: _config.minSilenceSeconds,
    );""","""    final vad = _vad ??= SileroSpeechDetector.fromPack(
      Catalog.vad,
      _packDir(Catalog.vad.packId),
      minSilenceSeconds: _config.minSilenceSeconds,
      pauseSeconds: _config.anticipateSeconds,
    );
    // Only an offline recognizer has a decode to prepare during the pause.
    vad.watchPauses =
        _config.anticipateSeconds > 0 &&
        model.kind == AsrKind.offlineNemoTransducer;""")
sub(W,"""      preRoll: const Duration(milliseconds: 600),
      anticipateAfter: _config.anticipateSeconds <= 0
          ? null
          : Duration(
              microseconds: (_config.anticipateSeconds * 1000000).round(),
            ),
    )..reset();""","""      preRoll: const Duration(milliseconds: 600),
    )..reset();""")
sub(W,"""  /// The quiet, in seconds, after which the recognizer prepares the final text
  /// in advance, so an offline recognizer's decode runs inside the pause the
  /// detector waits out; 0 turns it off (decision 0019).""","""  /// The pause, in seconds, after which the recognizer prepares the final text
  /// in advance, so an offline recognizer's decode runs inside the pause the
  /// detector waits out; 0 turns it off (decision 0019).""")
print('applied')
