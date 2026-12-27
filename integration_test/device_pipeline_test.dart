// Runs the real speak and listen isolates on an Android device or emulator.
// `flutter test` reinstalls the app, which deletes its packs, so the test
// installs the packs it needs (about 270 MB; the device needs internet):
//
//   flutter test integration_test/device_pipeline_test.dart -d <device>
//
// It checks what unit tests cannot: that ONNX Runtime, sherpa-onnx and the
// phonemizer load on the device, and how long each stage takes there.
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tradai/catalog/catalog.dart';
import 'package:tradai/catalog/pack_installer.dart';
import 'package:tradai/core/platform/native_bridge.dart';
import 'package:tradai/core/storage/espeak_data.dart';
import 'package:tradai/pipeline/audio_utils.dart';
import 'package:tradai/pipeline/listen_worker.dart';
import 'package:tradai/pipeline/speak_worker.dart';

const _mb = 1024 * 1024;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('translates, speaks and recognizes on the device', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final info = await NativeBridge.instance.deviceInfo();
      final installer = PackInstaller(info.packsDir);
      for (final id in [
        vadPackId,
        spanishAsrPackId,
        'mt-en-es-2',
        'voice-es-3',
      ]) {
        await installer.install(Catalog.pack(id));
        expect(installer.isInstalled(Catalog.pack(id)), isTrue, reason: id);
      }
      final watch = Stopwatch()..start();
      final espeakDataDir = await EspeakData(info.supportDir).folder;
      final espeakMs = watch.elapsedMilliseconds;

      // Speak: English text to Spanish speech.
      watch.reset();
      final speak = await SpeakWorker.spawn(
        SpeakConfig(
          packsDir: info.packsDir,
          budgetBytes: 290 * _mb,
          espeakDataDir: espeakDataDir,
        ),
      );
      await speak.preload('en', 'es');
      final loadMs = watch.elapsedMilliseconds;
      watch.reset();

      final events = <SpeakEvent>[];
      final done = Completer<void>();
      final sub = speak.events.listen((event) {
        events.add(event);
        if (event is SpeakDone || event is SpeakError) done.complete();
      });
      speak.request(
        const SpeakRequest(
          id: 1,
          text: 'Good morning. Where is the train station?',
          from: 'en',
          to: 'es',
          speed: 1.0,
        ),
      );
      await done.future.timeout(const Duration(minutes: 2));
      final speakMs = watch.elapsedMilliseconds;
      await sub.cancel();
      await speak.dispose();

      final errors = events.whereType<SpeakError>().toList();
      expect(errors, isEmpty, reason: errors.map((e) => e.message).join());
      final sentences = events.whereType<SpeakSentence>().toList();
      final clips = events.whereType<SpeakAudio>().toList();
      expect(sentences, hasLength(2));
      expect(clips, hasLength(2));
      final translation = sentences.map((s) => s.translation).join(' ');
      expect(translation.toLowerCase(), contains('estación'));

      // Listen: the Spanish speech goes back through VAD and recognition.
      final rate = clips.first.sampleRate;
      final speech = resampleLinear(
        concatFloat32([for (final c in clips) c.samples]),
        rate,
        16000,
      );
      final silence = Float32List(16000);
      final audio = concatFloat32([silence, speech, silence, silence]);

      watch.reset();
      final listen = await ListenWorker.spawn(
        ListenConfig(
          packsDir: info.packsDir,
          budgetBytes: 230 * _mb,
          useNemotron: false,
        ),
      );
      await listen.setLanguage('es');
      final listenLoadMs = watch.elapsedMilliseconds;
      final finals = <String>[];
      final listenSub = listen.events.listen((event) {
        if (event is ListenFinal && event.text.trim().isNotEmpty) {
          finals.add(event.text);
        }
      });
      watch.reset();
      for (var i = 0; i + 1600 <= audio.length; i += 1600) {
        listen.feed(Float32List.sublistView(audio, i, i + 1600));
        // Real time is not needed; a short pause keeps the queue small.
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      listen.flush();
      final deadline = DateTime.now().add(const Duration(seconds: 60));
      while (finals.isEmpty && DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      final recognizeMs = watch.elapsedMilliseconds;
      await listenSub.cancel();
      await listen.dispose();

      final heard = finals.join(' ').toLowerCase();
      // ignore: avoid_print
      print(
        'device pipeline: translation "$translation"; heard "$heard"; '
        'phonemizer data ${espeakMs}ms, speak load ${loadMs}ms, speak ${speakMs}ms, listen load '
        '${listenLoadMs}ms, recognize ${recognizeMs}ms for '
        '${(speech.length / 16000).toStringAsFixed(1)}s of speech',
      );
      expect(heard, contains('estación'));
    });
  });
}
