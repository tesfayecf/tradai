// Times the Marian translator on several variants of a translation pack (for example the same model
// quantized in different ways) and compares what they translate.
//
//   . tool/env.sh
//   TRADAI_ORT_LIB=<libonnxruntime.so> dart run tool/bench/ort_bench.dart <sentences.txt> <rounds> <pack-dir>...
//
// <sentences.txt> has one source sentence per line. Each variant translates every sentence [rounds]
// times after one warm-up round; the variants take turns round by round, so a drifting machine does
// not favour one. The mean and the 90th percentile of the time per sentence are printed, and the
// translations of every variant are written to `<pack-dir>.out.txt` so a script can score them. Set
// TRADAI_ORT_XNNPACK=1 to ask for the XNNPACK execution provider (the libraries sherpa-onnx ships
// do not have it: the CPU provider runs the model instead, see decision 0024).
import 'dart:io';

import 'package:tradai/core/ort/ort_api.dart';
import 'package:tradai/pipeline/translation/marian_translator.dart';

void main(List<String> args) {
  if (args.length < 3) {
    stderr.writeln('usage: ort_bench.dart sentences.txt rounds pack-dir...');
    exit(64);
  }
  final sentences = File(args[0])
      .readAsLinesSync()
      .where((l) => l.trim().isNotEmpty)
      .toList();
  final rounds = int.parse(args[1]);
  final dirs = args.skip(2).toList();
  final ort = OrtRuntime.open(
    libraryPath: Platform.environment['TRADAI_ORT_LIB'],
    xnnpack: Platform.environment['TRADAI_ORT_XNNPACK'] == '1',
  );
  final translators = [for (final d in dirs) MarianTranslator(d, ort)];
  final times = [for (final _ in dirs) <double>[]];
  final texts = [for (final _ in dirs) <String>[]];
  for (var round = 0; round <= rounds; round++) {
    final order = [for (var i = 0; i < dirs.length; i++) i];
    if (round.isOdd) order.setAll(0, order.reversed.toList());
    for (final v in order) {
      final out = <String>[];
      for (final sentence in sentences) {
        final watch = Stopwatch()..start();
        out.add(translators[v].translate(sentence));
        watch.stop();
        if (round > 0) times[v].add(watch.elapsedMicroseconds / 1000);
      }
      texts[v] = out;
    }
  }
  stdout.writeln(
    'ONNX Runtime ${ort.version}, ${sentences.length} sentences x $rounds rounds',
  );
  for (var v = 0; v < dirs.length; v++) {
    final sorted = [...times[v]]..sort();
    final mean = sorted.reduce((a, b) => a + b) / sorted.length;
    final p90 = sorted[((sorted.length - 1) * 0.9).round()];
    var same = 0;
    for (var i = 0; i < sentences.length; i++) {
      if (texts[v][i] == texts[0][i]) same++;
    }
    stdout.writeln(
      '${dirs[v].split(Platform.pathSeparator).last}: '
      'mean ${mean.toStringAsFixed(2)} ms, p90 ${p90.toStringAsFixed(2)} ms, '
      '$same of ${sentences.length} texts equal the first variant',
    );
    File('${dirs[v]}.out.txt').writeAsStringSync('${texts[v].join('\n')}\n');
  }
  for (final t in translators) {
    t.dispose();
  }
  ort.dispose();
}
