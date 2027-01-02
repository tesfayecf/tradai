// Measures what the first tap on the microphone waits for, and the first sentence after it: starting
// the listen and speak isolates and loading the models of a pair, cold, and the turn-over to the
// other language. Linux x64, with packs from tool/fetch_packs.dart.
//
//   . tool/env.sh
//   dart run tool/bench/first_tap.dart <packs-dir> <a> <b> [runs]
//
// The person of language <a> taps first. The native libraries come from TRADAI_SHERPA_LIB,
// TRADAI_ORT_LIB, TRADAI_TINYASR_LIB, TRADAI_PHONEMIZE_LIB and TRADAI_ESPEAK_DATA (as in tool/model_tests.sh). Prints the
// median of [runs] (3 when unset). The files are in the system's cache after the first run, which it
// leaves out; a phone reads them from its storage the first time.
import 'dart:async';
import 'dart:io';

import 'package:tradai/pipeline/listen_worker.dart';
import 'package:tradai/pipeline/speak_worker.dart';

String _folder(String path) =>
    path.endsWith('.so') ? File(path).parent.path : path;

const _mb = 1024 * 1024;

Future<void> main(List<String> args) async {
  if (args.length < 3) {
    stderr.writeln('usage: first_tap.dart packs-dir a b [runs]');
    exit(64);
  }
  final [packs, a, b, ...rest] = args;
  final runs = rest.isEmpty ? 3 : int.parse(rest.first);
  final env = Platform.environment;
  final sherpa = _folder(env['TRADAI_SHERPA_LIB']!);
  final times = <String, List<double>>{};

  for (var run = -1; run < runs; run++) {
    Future<T> timed<T>(String what, Future<T> Function() work) async {
      final watch = Stopwatch()..start();
      final result = await work();
      if (run >= 0) {
        (times[what] ??= []).add(watch.elapsedMicroseconds / 1000);
      }
      return result;
    }

    final (listen, speak) = await timed(
      'tap to ready: both isolates and the recognizer of $a',
      () async {
        final engines = await Future.wait<Object>([
          timed(
            '  listen isolate and voice detector',
            () => ListenWorker.spawn(
              ListenConfig(
                packsDir: packs,
                budgetBytes: 400 * _mb,
                sherpaLibPath: sherpa,
                tinyAsrLibPath: env['TRADAI_TINYASR_LIB'],
              ),
            ),
          ),
          timed(
            '  speak isolate',
            () => SpeakWorker.spawn(
              SpeakConfig(
                packsDir: packs,
                budgetBytes: 500 * _mb,
                espeakDataDir: env['TRADAI_ESPEAK_DATA']!,
                ortLibPath: env['TRADAI_ORT_LIB'],
                sherpaLibPath: sherpa,
                phonemizeLibPath: _folder(env['TRADAI_PHONEMIZE_LIB']!),
              ),
            ),
          ),
        ]);
        final listen = engines[0] as ListenWorker;
        // Somebody listens, as in the app: a worker nobody listened to did
        // not end its dispose (found with this bench).
        listen.events.listen(null);
        (engines[1] as SpeakWorker).events.listen(null);
        await timed('  recognizer of $a', () => listen.setLanguage(a));
        return (listen, engines[1] as SpeakWorker);
      },
    );
    await timed(
      'translation $a to $b',
      () => speak.preload(a, b, voice: false),
    );
    await timed('voice of $b', () => speak.preload(a, b));
    await timed('first turn-over to $b', () => listen.setLanguage(b));
    // As the app does it: loaded while the translation is spoken.
    final ahead = await ListenWorker.spawn(
      ListenConfig(
        packsDir: packs,
        budgetBytes: 400 * _mb,
        sherpaLibPath: sherpa,
      ),
    );
    ahead.events.listen(null);
    await ahead.loadAhead([a]);
    await timed('first tap, $a loaded ahead', () => ahead.setLanguage(a));
    await timed('  loading $b beside $a', () => ahead.loadAhead([b]));
    await timed('first turn-over, $b loaded ahead', () => ahead.setLanguage(b));
    await ahead.dispose();
    await timed(
      'translation $b to $a',
      () => speak.preload(b, a, voice: false),
    );
    await timed('voice of $a', () => speak.preload(b, a));
    await timed('later turn-over to $a', () => listen.setLanguage(a));
    await listen.dispose();
    await speak.dispose();
  }
  for (final MapEntry(:key, :value) in times.entries) {
    value.sort();
    stdout.writeln('${value[value.length ~/ 2].toStringAsFixed(0)} ms\t$key');
  }
  exit(0);
}
