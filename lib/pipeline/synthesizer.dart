import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:piper_phonemize/piper_phonemize.dart' as piper;
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

import '../catalog/catalog.dart';

/// Speech synthesis with a Piper VITS voice.
///
/// Text is converted to phonemes with `piper_phonemize` (espeak-ng) and
/// handed to sherpa-onnx as code points, because sherpa-onnx 2.0 no longer
/// contains a phonemizer. Both libraries' bindings and
/// [initializePhonemizer] must have been initialized in the current isolate.
class Synthesizer {
  /// Loads [voice] from the pack folder [packDir].
  ///
  /// [noiseScale] and [noiseScaleW] set the randomness of the voice's
  /// prosody and phoneme durations: Piper's defaults are 0.667 and 0.8.
  Synthesizer(
    VoiceModel voice,
    String packDir, {
    double noiseScale = defaultNoiseScale,
    double noiseScaleW = defaultNoiseScaleW,
  }) : _espeakVoice = _readEspeakVoice(voice, packDir),
       _tts = sherpa.OfflineTts(
         sherpa.OfflineTtsConfig(
           model: sherpa.OfflineTtsModelConfig(
             vits: sherpa.OfflineTtsVitsModelConfig(
               model: '$packDir${Platform.pathSeparator}${voice.model}',
               tokens: '$packDir${Platform.pathSeparator}${voice.tokens}',
               noiseScale: noiseScale,
               noiseScaleW: noiseScaleW,
             ),
             numThreads: 2,
             debug: false,
           ),
         ),
       );

  /// The noise scale the voices use.
  static const double defaultNoiseScale = 0.667;

  /// The duration noise scale the voices use.
  static const double defaultNoiseScaleW = 0.8;

  static bool _phonemizerReady = false;

  /// Initializes the phonemizer in the current isolate; later calls do
  /// nothing.
  ///
  /// [espeakDataDir] is the extracted `espeak-ng-data` folder.
  /// [libraryDir] is the folder holding `libpiper_phonemize_core.so`; pass
  /// null on Android, where the library is found through the app's native
  /// library path.
  static void initializePhonemizer({
    required String espeakDataDir,
    String? libraryDir,
  }) {
    if (_phonemizerReady) return;
    piper.initBindings(libraryDir);
    if (piper.PiperPhonemize.initialize(espeakDataDir) < 0) {
      throw StateError('Failed to initialize espeak-ng from $espeakDataDir');
    }
    _phonemizerReady = true;
  }

  final String _espeakVoice;
  final sherpa.OfflineTts _tts;

  /// Sample rate of the audio this voice produces.
  int get sampleRate => _tts.sampleRate;

  /// Synthesizes [text] at the given [speed] (1.0 is normal), with the
  /// [speaker] of a multi-speaker voice.
  ///
  /// Returns an empty array when the text has nothing to say.
  Float32List synthesize(String text, {double speed = 1.0, int speaker = 0}) {
    if (!_phonemizerReady) {
      throw StateError('Call Synthesizer.initializePhonemizer first');
    }
    if (text.trim().isEmpty) return Float32List(0);
    // espeak-ng may emit empty trailing sentences; the engine rejects them.
    final sentences = piper.PiperPhonemize.phonemize(
      text,
      voice: _espeakVoice,
    ).where((s) => s.isNotEmpty).toList();
    if (sentences.isEmpty) return Float32List(0);
    final audio = _tts.generateWithConfig(
      text: '',
      config: sherpa.OfflineTtsGenerationConfig(
        sid: speaker,
        speed: speed,
        phonemeCodepoints: sentences,
      ),
    );
    return audio.samples;
  }

  /// Releases the native engine.
  void free() => _tts.free();

  static String _readEspeakVoice(VoiceModel voice, String packDir) {
    try {
      final file = File(
        '$packDir${Platform.pathSeparator}${voice.modelConfig}',
      );
      final json = jsonDecode(file.readAsStringSync());
      if (json is Map<String, dynamic>) {
        final espeak = json['espeak'];
        if (espeak is Map<String, dynamic>) {
          final name = espeak['voice'];
          if (name is String && name.isNotEmpty) return name;
        }
      }
    } on Object {
      // Fall back to the catalog value.
    }
    return voice.espeakVoice;
  }
}
