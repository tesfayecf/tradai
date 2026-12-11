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
       _clusters = _readVowelClusters(voice, packDir),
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

  /// The vowel pairs Piper 1.5 voices merge into one phoneme id, each with the
  /// private-use code point `tokens.txt` gives it (see
  /// `tool/piper/export_voice.py`); empty for older voices.
  final List<(List<int>, int)> _clusters;
  final sherpa.OfflineTts _tts;

  /// First private-use code point of the vowel clusters.
  static const int clusterBase = 0xE000;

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
    ).where((s) => s.isNotEmpty).map(_mergeClusters).toList();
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

  List<int> _mergeClusters(List<int> phonemes) {
    if (_clusters.isEmpty) return phonemes;
    final merged = <int>[];
    var i = 0;
    while (i < phonemes.length) {
      var matched = false;
      for (final (sequence, symbol) in _clusters) {
        if (i + sequence.length > phonemes.length) continue;
        var same = true;
        for (var j = 0; j < sequence.length; j++) {
          if (phonemes[i + j] != sequence[j]) {
            same = false;
            break;
          }
        }
        if (same) {
          merged.add(symbol);
          i += sequence.length;
          matched = true;
          break;
        }
      }
      if (!matched) merged.add(phonemes[i++]);
    }
    return merged;
  }

  /// Releases the native engine.
  void free() => _tts.free();

  static List<(List<int>, int)> _readVowelClusters(
    VoiceModel voice,
    String packDir,
  ) {
    try {
      final file = File(
        '$packDir${Platform.pathSeparator}${voice.modelConfig}',
      );
      final json = jsonDecode(file.readAsStringSync());
      if (json is Map<String, dynamic> && json['vowel_clusters'] is List) {
        final clusters = json['vowel_clusters'] as List;
        return [
          for (var i = 0; i < clusters.length; i++)
            (
              (clusters[i] as List).cast<String>().join().runes.toList(),
              clusterBase + i,
            ),
        ];
      }
    } on Object {
      // No clusters: an older voice.
    }
    return const [];
  }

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
