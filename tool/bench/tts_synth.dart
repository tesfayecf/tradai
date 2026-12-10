// Synthesizes a list of sentences with a Piper voice to 16-bit WAV files, the way the app does
// (piper_phonemize phonemes through sherpa-onnx), and prints the real-time factor. The scoring
// (recognizing the audio again) is done by `tts_score.py`. See DEVELOP.md, "Benchmarks".
//
//   . tool/env.sh
//   dart run tool/bench/tts_synth.dart <voice-folder> <espeak-voice> <sentences.txt> <out-dir> \
//       [noiseScale] [noiseScaleW]
//
// <voice-folder> holds one Piper `.onnx` voice, its `.onnx.json` and `tokens.txt`. The native
// libraries are taken from the same variables as `tool/model_tests.sh` (TRADAI_SHERPA_LIB,
// TRADAI_PHONEMIZE_LIB, TRADAI_ESPEAK_DATA).
import 'dart:io';
import 'dart:typed_data';

import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;
import 'package:tradai/catalog/catalog.dart';
import 'package:tradai/pipeline/synthesizer.dart';

void main(List<String> args) {
  if (args.length < 4) {
    stderr.writeln(
      'usage: tts_synth.dart voice-folder espeak-voice sentences.txt out-dir '
      '[noiseScale] [noiseScaleW]',
    );
    exit(64);
  }
  final folder = args[0];
  final model = Directory(folder)
      .listSync()
      .whereType<File>()
      .map((f) => f.uri.pathSegments.last)
      .firstWhere((n) => n.endsWith('.onnx'));
  final noise = args.length > 4
      ? double.parse(args[4])
      : Synthesizer.defaultNoiseScale;
  final noiseW = args.length > 5
      ? double.parse(args[5])
      : Synthesizer.defaultNoiseScaleW;
  String lib(String name) {
    final v = Platform.environment[name]!;
    return v.endsWith('.so') ? File(v).parent.path : v;
  }

  sherpa.initBindings(lib('TRADAI_SHERPA_LIB'));
  Synthesizer.initializePhonemizer(
    espeakDataDir: Platform.environment['TRADAI_ESPEAK_DATA']!,
    libraryDir: lib('TRADAI_PHONEMIZE_LIB'),
  );
  final voice = VoiceModel(
    packId: 'bench',
    model: model,
    modelConfig: '$model.json',
    tokens: 'tokens.txt',
    language: '',
    espeakVoice: args[1],
  );
  final tts = Synthesizer(
    voice,
    folder,
    noiseScale: noise,
    noiseScaleW: noiseW,
  );
  final sentences = File(args[2])
      .readAsLinesSync()
      .where((l) => l.trim().isNotEmpty)
      .toList();
  Directory(args[3]).createSync(recursive: true);
  var audioSeconds = 0.0;
  final watch = Stopwatch();
  for (var i = 0; i < sentences.length; i++) {
    watch.start();
    final samples = tts.synthesize(sentences[i]);
    watch.stop();
    audioSeconds += samples.length / tts.sampleRate;
    File('${args[3]}/$i.wav').writeAsBytesSync(_wav(samples, tts.sampleRate));
  }
  stdout.writeln(
    'rtf ${(watch.elapsedMicroseconds / 1e6 / audioSeconds).toStringAsFixed(3)} '
    'audio ${audioSeconds.toStringAsFixed(1)} s sentences ${sentences.length}',
  );
  tts.free();
}

Uint8List _wav(Float32List samples, int rate) {
  final data = ByteData(44 + samples.length * 2);
  void text(int at, String s) {
    for (var i = 0; i < s.length; i++) {
      data.setUint8(at + i, s.codeUnitAt(i));
    }
  }

  text(0, 'RIFF');
  data.setUint32(4, 36 + samples.length * 2, Endian.little);
  text(8, 'WAVEfmt ');
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, 1, Endian.little);
  data.setUint16(22, 1, Endian.little);
  data.setUint32(24, rate, Endian.little);
  data.setUint32(28, rate * 2, Endian.little);
  data.setUint16(32, 2, Endian.little);
  data.setUint16(34, 16, Endian.little);
  text(36, 'data');
  data.setUint32(40, samples.length * 2, Endian.little);
  for (var i = 0; i < samples.length; i++) {
    data.setInt16(
      44 + i * 2,
      (samples[i].clamp(-1.0, 1.0) * 32767).round(),
      Endian.little,
    );
  }
  return data.buffer.asUint8List();
}
