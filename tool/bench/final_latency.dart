// Measures how long the final text of an utterance takes to arrive once the voice activity detector
// has ended it, with the app's own detector, segmenter and recognizers, on recorded speech.
//
//   . tool/env.sh
//   dart run tool/bench/final_latency.dart <packs-dir> <language> <wav-dir> <count> \
//       [padding-seconds|-] [anticipate-seconds|off] [out.tsv]
//
// <wav-dir> holds 16 kHz WAV files (FLEURS test audio); the first <count> are used, each preceded
// by 0.5 s and followed by 2 s of silence. Audio goes in as 100 ms frames, like the microphone, and
// time is simulated: a frame is processed when it has "arrived" and the previous one is done, so
// work done during a pause (anticipating the end) is hidden in it and a decode that is still
// running delays what follows. The latency is the time from the end of the frame in which the
// detector ends the utterance until its final text exists. The texts go to out.tsv (name, text,
// latency in ms) for scoring. The native libraries come from TRADAI_SHERPA_LIB.
import 'dart:io';
import 'dart:typed_data';

import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;
import 'package:tradai/catalog/catalog.dart';
import 'package:tradai/pipeline/recognizer.dart';
import 'package:tradai/pipeline/utterance_segmenter.dart';

const int _rate = 16000;
const int _frame = 1600;

void main(List<String> args) {
  if (args.length < 4) {
    stderr.writeln(
      'usage: final_latency.dart packs-dir language wav-dir count '
      '[padding-seconds|-] [anticipate-seconds|off] [out.tsv]',
    );
    exit(64);
  }
  final packs = args[0];
  final language = args[1];
  final count = int.parse(args[3]);
  final padding = args.length > 4 && args[4] != '-'
      ? double.parse(args[4])
      : SherpaStreamingRecognizer.defaultPaddingSeconds;
  final anticipate = args.length > 5 && args[5] != 'off'
      ? Duration(milliseconds: (double.parse(args[5]) * 1000).round())
      : null;
  final lib = Platform.environment['TRADAI_SHERPA_LIB']!;
  sherpa.initBindings(lib.endsWith('.so') ? File(lib).parent.path : lib);

  final model = Catalog.recognizerFor(language, useNemotron: false);
  final recognizer = ListenRecognizer.fromPack(
    model,
    '$packs/${model.packId}',
    language: language,
    paddingSeconds: padding,
  )..setLanguage(language);
  final vad = SileroSpeechDetector.fromPack(
    Catalog.vad,
    '$packs/${Catalog.vad.packId}',
  );
  final segmenter = UtteranceSegmenter(
    vad,
    recognizer,
    preRoll: const Duration(milliseconds: 600),
    anticipateAfter: anticipate,
  );

  final files =
      Directory(args[2])
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.wav'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  final out = args.length > 6 ? File(args[6]).openWrite() : null;
  final latencies = <double>[];
  final watch = Stopwatch();
  for (final file in files.take(count)) {
    final speech = _readWav(file.readAsBytesSync());
    final audio = Float32List(speech.length + _rate ~/ 2 + 2 * _rate)
      ..setRange(_rate ~/ 2, _rate ~/ 2 + speech.length, speech);
    segmenter.reset();
    var previousDone = 0.0;
    String? text;
    var latency = 0.0;
    for (
      var at = 0;
      at + _frame <= audio.length && text == null;
      at += _frame
    ) {
      final arrived = (at + _frame) / _rate;
      watch
        ..reset()
        ..start();
      final events = segmenter.feed(
        Float32List.fromList(audio.sublist(at, at + _frame)),
      );
      watch.stop();
      final start = arrived > previousDone ? arrived : previousDone;
      previousDone = start + watch.elapsedMicroseconds / 1e6;
      for (final event in events) {
        if (event is UtteranceEnded) {
          text = event.text;
          latency = (previousDone - arrived) * 1000;
        }
      }
    }
    if (text == null) {
      text = segmenter.flush().whereType<UtteranceEnded>().first.text;
      latency = double.nan;
    }
    latencies.add(latency);
    out?.writeln('${file.uri.pathSegments.last}\t$text\t${latency.round()}');
  }
  await_(out);
  final valid = latencies.where((l) => !l.isNaN).toList()..sort();
  final mean = valid.reduce((a, b) => a + b) / valid.length;
  stdout.writeln(
    '$language ${model.packId} padding $padding anticipate '
    '${anticipate?.inMilliseconds ?? 'off'} ms: ${valid.length} utterances, '
    'final text ${mean.toStringAsFixed(0)} ms after the end '
    '(median ${valid[valid.length ~/ 2].toStringAsFixed(0)}, '
    'p90 ${valid[(valid.length * 0.9).floor()].toStringAsFixed(0)})',
  );
  recognizer.free();
  vad.free();
}

void await_(IOSink? sink) => sink?.close();

Float32List _readWav(Uint8List bytes) {
  final data = ByteData.sublistView(bytes);
  var at = 12;
  var format = 1;
  var bits = 16;
  while (at + 8 <= bytes.length) {
    final id = String.fromCharCodes(bytes.sublist(at, at + 4));
    final size = data.getUint32(at + 4, Endian.little);
    if (id == 'fmt ') {
      format = data.getUint16(at + 8, Endian.little);
      bits = data.getUint16(at + 22, Endian.little);
    } else if (id == 'data') {
      final end = (at + 8 + size).clamp(0, bytes.length);
      final body = at + 8;
      if (format == 3 && bits == 32) {
        return Float32List.fromList([
          for (var i = body; i + 4 <= end; i += 4)
            data.getFloat32(i, Endian.little),
        ]);
      }
      return Float32List.fromList([
        for (var i = body; i + 2 <= end; i += 2)
          data.getInt16(i, Endian.little) / 32768,
      ]);
    }
    at += 8 + size + (size.isOdd ? 1 : 0);
  }
  throw const FormatException('no data chunk');
}
