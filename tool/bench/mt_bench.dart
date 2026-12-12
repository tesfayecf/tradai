// Translates sentences through a route of translation packs the way the app does, and times it, to
// compare a direct model with the route through English (decision 0033).
//
//   . tool/env.sh
//   TRADAI_ORT_LIB=<libonnxruntime.so> dart run tool/bench/mt_bench.dart \
//       <packs-dir> <pack[,pack...]> <sentences.txt> <out.txt> [count]
//
// The packs are applied in order: `mt-uk-es` is a direct route, `mt-uk-en,mt-en-es` the route
// through English. <sentences.txt> has one sentence per line (a FLORES devtest file); the first
// [count] are translated (all by default), one per line into <out.txt>, for chrF with sacrebleu. It
// prints the load time of the route and the mean, p90 and total of the translation times, after one
// warm-up sentence.
import 'dart:io';

import 'package:tradai/core/ort/ort_api.dart';
import 'package:tradai/pipeline/translation/marian_translator.dart';

void main(List<String> args) {
  if (args.length < 4) {
    stderr.writeln(
      'usage: mt_bench.dart packs-dir pack[,pack...] sentences.txt out.txt '
      '[count]',
    );
    exit(64);
  }
  final sep = Platform.pathSeparator;
  final ort = OrtRuntime.open(
    libraryPath: Platform.environment['TRADAI_ORT_LIB'],
  );
  final load = Stopwatch()..start();
  final route = [
    for (final pack in args[1].split(','))
      MarianTranslator('${args[0]}$sep$pack', ort),
  ];
  load.stop();
  var lines = File(args[2]).readAsLinesSync();
  if (args.length > 4) lines = lines.take(int.parse(args[4])).toList();

  String translate(String text) =>
      route.fold(text, (t, translator) => translator.translate(t));

  translate(lines.first);
  final times = <int>[];
  final out = <String>[];
  for (final line in lines) {
    final watch = Stopwatch()..start();
    out.add(translate(line));
    times.add(watch.elapsedMicroseconds);
  }
  File(args[3]).writeAsStringSync('${out.join('\n')}\n');
  final sorted = [...times]..sort();
  final total = times.fold(0, (a, b) => a + b);
  String ms(int us) => (us / 1000).toStringAsFixed(1);
  stdout.writeln(
    '${args[1]}: load ${load.elapsedMilliseconds} ms, ${lines.length} '
    'sentences, mean ${ms(total ~/ times.length)} ms, p90 '
    '${ms(sorted[(sorted.length * 9) ~/ 10])} ms, total ${ms(total)} ms',
  );
  for (final translator in route) {
    translator.dispose();
  }
  ort.dispose();
}
