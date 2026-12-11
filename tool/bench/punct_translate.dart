// Translates texts the way the app does, with or without the punctuation model in front, to measure
// what punctuation does to the translation of a language that does not have it yet.
//
//   . tool/env.sh
//   TRADAI_ORT_LIB=<libonnxruntime.so> dart run tool/bench/punct_translate.dart \
//       <packs-dir> <translation-pack> <plain|punct> <texts.txt> <out.txt>
//
// <texts.txt> has one source text per line. `plain` cuts each text into sentences with the app's
// sentence splitter and translates them (what happens to text without punctuation: one long
// sentence); `punct` first restores punctuation and capitals with the `punct-romance` pack, which
// also decides the sentence boundaries. The translations, one line per text, go to <out.txt>.
import 'dart:io';

import 'package:tradai/core/ort/ort_api.dart';
import 'package:tradai/pipeline/punctuation/punctuator.dart';
import 'package:tradai/pipeline/sentence_splitter.dart';
import 'package:tradai/pipeline/translation/marian_translator.dart';

void main(List<String> args) {
  if (args.length != 5 || !{'plain', 'punct'}.contains(args[2])) {
    stderr.writeln(
      'usage: punct_translate.dart packs-dir translation-pack plain|punct '
      'texts.txt out.txt',
    );
    exit(64);
  }
  final sep = Platform.pathSeparator;
  final ort = OrtRuntime.open(
    libraryPath: Platform.environment['TRADAI_ORT_LIB'],
  );
  final translator = MarianTranslator('${args[0]}$sep${args[1]}', ort);
  final punctuator = args[2] == 'punct'
      ? Punctuator('${args[0]}${sep}punct-romance', ort)
      : null;
  final out = <String>[];
  for (final text in File(args[3]).readAsLinesSync()) {
    final sentences = punctuator != null
        ? punctuator.restore(text)
        : splitSentences(text);
    out.add(sentences.map(translator.translate).join(' '));
  }
  File(args[4]).writeAsStringSync('${out.join('\n')}\n');
  translator.dispose();
  punctuator?.dispose();
  ort.dispose();
}
