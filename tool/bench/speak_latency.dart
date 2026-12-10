// Measures how long the speak isolate takes from a request to the first spoken audio: translation
// and synthesis of the first sentence, the part of a turn that follows the recognizer's final text.
// It also times the cold load of the pair's models. Run it on two versions of the code to compare
// them like for like.
//
//   . tool/env.sh
//   dart run tool/bench/speak_latency.dart <packs-dir> <from> <to> <sentences.txt> <count> [slowdown]
//
// <sentences.txt> has one source sentence per line. Each is requested alone, one after the other, on a
// worker that already loaded the models. The latency is the time to the first `SpeakAudio`. The
// native libraries come from TRADAI_SHERPA_LIB, TRADAI_ORT_LIB, TRADAI_PHONEMIZE_LIB and
// TRADAI_ESPEAK_DATA (as in tool/model_tests.sh). [slowdown] only multiplies the printed times, to
// stand in for a slower device by assuming the work scales linearly.
import 'dart:async';
import 'dart:io';

import 'package:tradai/pipeline/speak_worker.dart';

String _folder(String path) =>
    path.endsWith('.so') ? File(path).parent.path : path;

Future<void> main(List<String> args) async {
  if (args.length < 5) {
    stderr.writeln(
      'usage: speak_latency.dart packs-dir from to sentences.txt count [slowdown]',
    );
    exit(64);
  }
  final env = Platform.environment;
  final from = args[1];
  final to = args[2];
  final sentences = File(args[3])
      .readAsLinesSync()
      .where((l) => l.trim().isNotEmpty)
      .take(int.parse(args[4]))
      .toList();
  final slow = args.length > 5 ? double.parse(args[5]) : 1.0;

  final worker = await SpeakWorker.spawn(
    SpeakConfig(
      packsDir: args[0],
      budgetBytes: 900 * 1024 * 1024,
      espeakDataDir: env['TRADAI_ESPEAK_DATA']!,
      ortLibPath: env['TRADAI_ORT_LIB'],
      sherpaLibPath: _folder(env['TRADAI_SHERPA_LIB']!),
      phonemizeLibPath: _folder(env['TRADAI_PHONEMIZE_LIB']!),
    ),
  );
  final clock = Stopwatch()..start();
  var started = 0;
  final first = <int, int>{};
  final done = <int, Completer<void>>{};
  final audioSeconds = <int, double>{};
  worker.events.listen((event) {
    if (event is SpeakAudio) {
      first.putIfAbsent(
        event.requestId,
        () => clock.elapsedMicroseconds - started,
      );
      audioSeconds[event.requestId] =
          (audioSeconds[event.requestId] ?? 0) +
          event.samples.length / event.sampleRate;
    } else if (event is SpeakDone || event is SpeakError) {
      done[event.requestId]?.complete();
    }
  });

  final load = Stopwatch()..start();
  await worker.preload(from, to);
  final loadMs = load.elapsedMilliseconds * slow;

  final latencies = <double>[];
  final lengths = <int>[];
  for (var i = 0; i < sentences.length; i++) {
    final completer = done[i] = Completer<void>();
    started = clock.elapsedMicroseconds;
    worker.request(SpeakRequest(id: i, text: sentences[i], from: from, to: to));
    await completer.future;
    latencies.add((first[i] ?? 0) / 1000 * slow);
    lengths.add(sentences[i].split(RegExp(r'\s+')).length);
  }
  await worker.dispose();

  double mean(Iterable<double> v) =>
      v.isEmpty ? double.nan : v.reduce((a, b) => a + b) / v.length;
  final short = [
    for (var i = 0; i < latencies.length; i++)
      if (lengths[i] <= 14) latencies[i],
  ];
  stdout.writeln(
    '$from->$to: cold load of the pair ${loadMs.toStringAsFixed(0)} ms; first audio '
    '${mean(latencies).toStringAsFixed(0)} ms over ${latencies.length} sentences, '
    '${mean(short).toStringAsFixed(0)} ms over the ${short.length} of up to 14 words '
    '(slowdown $slow)',
  );
}
