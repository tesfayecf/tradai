// Writes the synthesized speech the end-to-end test plays into the emulator's
// microphone (synthesized with the app's own voices, so its licence is theirs).
// Run it through the
// model-test environment (it lives outside test/, so the normal suite skips it):
//
//   tool/model_tests.sh <packs-dir> tool/e2e/speech_fixtures_test.dart
//
// It needs the voice packs listed below in <packs-dir> and writes 16 kHz mono
// 16-bit WAV files to tool/e2e/speech/.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;
import 'package:tradai/catalog/catalog.dart';
import 'package:tradai/pipeline/audio_utils.dart';
import 'package:tradai/pipeline/synthesizer.dart';

const sentences = {
  'en': 'Good morning. Where is the train station?',
  'es': 'Buenos días. ¿Dónde está la estación de tren?',
  'ca': "Bon dia. On és l'estació de tren?",
  'sk': 'Dobrý deň. Kde je železničná stanica?',
};

void main() {
  test('writes speech fixtures', () {
    final env = Platform.environment;
    final packs = env['TRADAI_PACKS_ROOT']!;
    sherpa.initBindings(env['TRADAI_SHERPA_LIB']!);
    Synthesizer.initializePhonemizer(
      espeakDataDir: env['TRADAI_ESPEAK_DATA']!,
      libraryDir: env['TRADAI_PHONEMIZE_LIB']!,
    );
    final out = Directory('tool/e2e/speech')..createSync(recursive: true);
    for (final MapEntry(key: code, value: text) in sentences.entries) {
      final voice = Catalog.voiceFor(code);
      final tts = Synthesizer(voice, '$packs/${voice.packId}');
      final samples = resampleLinear(
        tts.synthesize(
          text,
          speaker: Catalog.speakerFor(code, VoiceGender.female),
        ),
        tts.sampleRate,
        16000,
      );
      tts.free();
      File('${out.path}/$code.wav').writeAsBytesSync(_wav(samples));
    }
  });
}

Uint8List _wav(Float32List samples) {
  final data = ByteData(44 + samples.length * 2);
  void ascii(int at, String s) {
    for (var i = 0; i < s.length; i++) {
      data.setUint8(at + i, s.codeUnitAt(i));
    }
  }

  ascii(0, 'RIFF');
  data.setUint32(4, 36 + samples.length * 2, Endian.little);
  ascii(8, 'WAVE');
  ascii(12, 'fmt ');
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, 1, Endian.little); // PCM
  data.setUint16(22, 1, Endian.little); // mono
  data.setUint32(24, 16000, Endian.little);
  data.setUint32(28, 32000, Endian.little);
  data.setUint16(32, 2, Endian.little);
  data.setUint16(34, 16, Endian.little);
  ascii(36, 'data');
  data.setUint32(40, samples.length * 2, Endian.little);
  for (var i = 0; i < samples.length; i++) {
    final v = (samples[i].clamp(-1.0, 1.0) * 32767).round();
    data.setInt16(44 + i * 2, v, Endian.little);
  }
  return data.buffer.asUint8List();
}
