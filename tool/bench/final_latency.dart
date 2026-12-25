// Measures how long the final text of an utterance takes to arrive once the voice activity detector
// has ended it, with the app's own detector, segmenter and recognizers, on recorded speech.
//
//   . tool/env.sh
//   dart run tool/bench/final_latency.dart <packs-dir> <language> <wav-dir> <count> \
//       [padding-seconds|-] [anticipate-seconds|off] [out.tsv|-] [slowdown] [peak:noise|-] \
//       [pre-roll-seconds]
//
// <wav-dir> holds 16 kHz WAV files (FLEURS test audio); the first <count> are used, each preceded
// by 0.5 s and followed by 2 s of silence. Audio goes in as 100 ms frames, like the microphone, and
// time is simulated: a frame is processed when it has "arrived" and the previous one is done, so
// work done during a pause (anticipating the end) is hidden in it and a decode that is still
// running delays what follows. The latency is the time from the end of the frame in which the
// detector ends the utterance until its final text exists. A pause inside a clip ends an utterance
// as in the app; the latency and the captions are those of a clip's first utterance, and the texts
// of all its utterances, joined, go to out.tsv (name, text, latency in ms) for scoring.
// [slowdown] multiplies every measured processing time, to stand in for a slower device (a phone)
// by assuming the work scales linearly (an offline decoder really takes that much longer, so the
// recognizer's own timing, which sets its caption interval, sees it). [peak:noise], for example
// 0.15:0.01, puts the speech in a room like a phone hears it: each clip is scaled so its loudest
// 100 ms frame has an RMS of `peak`, white noise of RMS `noise` is added, and the padding is the
// clip's own quietest half second looped (room tone) instead of digital silence, which would make
// every pause perfectly quiet. [pre-roll-seconds] is the audio before the detector reports speech
// that the recognizer gets too (the app's by default). Besides the wait it prints the compute per
// second of speech (everything the listen isolate does, detector included) and how the captions
// behave: the delay of the first one after the detector reports speech, and the median gap between
// caption changes. The native libraries come from TRADAI_SHERPA_LIB.
//
// With TRADAI_DECODE_COST, for example 0.03, an offline recognizer is told that each decode took that
// many seconds per second of audio (times [slowdown]) instead of timing it. Its captions and windows,
// which follow its decode times, then do not depend on how busy the computer is, and the texts of two
// runs compare like for like; the waits it prints are still measured.
//
// With TRADAI_EDGE_SILENCE, for example 0.2, an offline recognizer decodes the audio with that many
// seconds of digital silence before and after it.
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;
import 'package:tradai/catalog/catalog.dart';
import 'package:tradai/pipeline/listen_worker.dart';
import 'package:tradai/pipeline/recognizer.dart';
import 'package:tradai/pipeline/utterance_segmenter.dart';

const int _rate = 16000;
const int _frame = 1600;

void main(List<String> args) {
  if (args.length < 4) {
    stderr.writeln(
      'usage: final_latency.dart packs-dir language wav-dir count '
      '[padding-seconds|-] [anticipate-seconds|off] [out.tsv|-] [slowdown] '
      '[peak:noise|-] [pre-roll-seconds]',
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
  final slow = args.length > 7 ? double.parse(args[7]) : 1.0;
  final room = args.length > 8 && args[8] != '-'
      ? args[8].split(':').map(double.parse).toList()
      : null;
  final preRoll = args.length > 9
      ? double.parse(args[9])
      : ListenConfig.defaultPreRollSeconds;
  final rng = math.Random(7);
  final lib = Platform.environment['TRADAI_SHERPA_LIB']!;
  sherpa.initBindings(lib.endsWith('.so') ? File(lib).parent.path : lib);

  final model = Catalog.recognizerFor(language, useNemotron: false);
  final fixedCost = Platform.environment['TRADAI_DECODE_COST'];
  var simulatedMicros = 0;
  final edge = double.parse(Platform.environment['TRADAI_EDGE_SILENCE'] ?? '0');
  OfflineDecoder wrap(OfflineDecoder decoder) {
    final padded = edge > 0 ? _PaddedDecoder(decoder, edge) : decoder;
    var wrapped = slow > 1 ? _SlowDecoder(padded, slow) : padded;
    if (fixedCost != null) {
      final cost = double.parse(fixedCost) * slow;
      wrapped = _CostDecoder(wrapped, cost, (us) => simulatedMicros += us);
    }
    return wrapped;
  }

  final recognizer = ListenRecognizer.fromPack(
    model,
    '$packs/${model.packId}',
    language: language,
    paddingSeconds: padding,
    wrapDecoder: wrap,
    microseconds: fixedCost == null ? null : () => simulatedMicros,
  )..setLanguage(language);
  // An offline decode already took [slow] times as long; the rest is scaled here.
  final scale = model.kind == AsrKind.offlineNemoTransducer ? 1.0 : slow;
  final vad = SileroSpeechDetector.fromPack(
    Catalog.vad,
    '$packs/${Catalog.vad.packId}',
  );
  final segmenter = UtteranceSegmenter(
    vad,
    recognizer,
    preRoll: Duration(milliseconds: (preRoll * 1000).round()),
    anticipateAfter: anticipate,
  );

  final files =
      Directory(args[2])
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.wav'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  final out = args.length > 6 && args[6] != '-'
      ? File(args[6]).openWrite()
      : null;
  final latencies = <double>[];
  final firstCaption = <double>[];
  final gaps = <double>[];
  var busySeconds = 0.0;
  var speechSeconds = 0.0;
  final watch = Stopwatch();
  for (final file in files.take(count)) {
    final speech = _readWav(file.readAsBytesSync());
    final audio = room == null
        ? (Float32List(speech.length + _rate ~/ 2 + 2 * _rate)
            ..setRange(_rate ~/ 2, _rate ~/ 2 + speech.length, speech))
        : _inRoom(speech, room[0], room[1], rng);
    segmenter.reset();
    speechSeconds += speech.length / _rate;
    var previousDone = 0.0;
    final texts = <String>[];
    double? latency;
    double? started;
    double? lastCaption;
    for (var at = 0; at + _frame <= audio.length; at += _frame) {
      final arrived = (at + _frame) / _rate;
      watch
        ..reset()
        ..start();
      final events = segmenter.feed(
        Float32List.fromList(audio.sublist(at, at + _frame)),
      );
      watch.stop();
      final took = watch.elapsedMicroseconds / 1e6 * scale;
      busySeconds += took;
      final start = arrived > previousDone ? arrived : previousDone;
      previousDone = start + took;
      for (final event in events) {
        // Only the first utterance's wait and captions are timed.
        final first = latency == null;
        if (event is SpeechStarted && first) started = previousDone;
        if (event is PartialText && first) {
          if (lastCaption == null) {
            firstCaption.add((previousDone - (started ?? previousDone)) * 1000);
          } else {
            gaps.add((previousDone - lastCaption) * 1000);
          }
          lastCaption = previousDone;
        }
        if (event is UtteranceEnded) {
          texts.add(event.text);
          latency ??= (previousDone - arrived) * 1000;
        }
      }
    }
    texts.addAll(
      segmenter.flush().whereType<UtteranceEnded>().map((e) => e.text),
    );
    final text = texts.where((t) => t.isNotEmpty).join(' ');
    latencies.add(latency ?? double.nan);
    out?.writeln(
      '${file.uri.pathSegments.last}\t$text\t${latency?.round() ?? 'nan'}',
    );
  }
  await_(out);
  gaps.sort();
  final valid = latencies.where((l) => !l.isNaN).toList()..sort();
  final mean = valid.reduce((a, b) => a + b) / valid.length;
  stdout.writeln(
    '$language ${model.packId} pre-roll $preRoll padding $padding anticipate '
    '${anticipate?.inMilliseconds ?? 'off'} ms: ${valid.length} utterances, '
    'final text ${mean.toStringAsFixed(0)} ms after the end '
    '(median ${valid[valid.length ~/ 2].toStringAsFixed(0)}, '
    'p90 ${valid[(valid.length * 0.9).floor()].toStringAsFixed(0)}); '
    'compute ${(busySeconds / speechSeconds).toStringAsFixed(3)} of real time; '
    'first caption ${(firstCaption.reduce((a, b) => a + b) / firstCaption.length).toStringAsFixed(0)} ms '
    'after speech starts, median ${gaps[gaps.length ~/ 2].toStringAsFixed(0)} ms '
    'between caption changes (slowdown $slow)',
  );
  recognizer.free();
  vad.free();
}

void await_(IOSink? sink) => sink?.close();

double _rms(Float32List x, int from, int to) {
  var sum = 0.0;
  for (var i = from; i < to; i++) {
    sum += x[i] * x[i];
  }
  return math.sqrt(sum / (to - from));
}

/// [speech] as a phone in a room hears it, with 0.5 s before and 2 s after.
Float32List _inRoom(
  Float32List speech,
  double peak,
  double noise,
  math.Random rng,
) {
  var loudest = 0.0;
  for (var i = 0; i + _frame <= speech.length; i += _frame) {
    loudest = math.max(loudest, _rms(speech, i, i + _frame));
  }
  final gain = loudest > 0 ? peak / loudest : 1.0;
  final scaled = Float32List.fromList([for (final s in speech) s * gain]);
  // The room tone: the quietest half second of the clip.
  final tone = _rate ~/ 2;
  var quietest = 0;
  var quietestLevel = double.infinity;
  for (var i = 0; i + tone <= scaled.length; i += _frame) {
    final level = _rms(scaled, i, i + tone);
    if (level < quietestLevel) {
      quietestLevel = level;
      quietest = i;
    }
  }
  final before = _rate ~/ 2;
  final audio = Float32List(before + scaled.length + 2 * _rate);
  for (var i = 0; i < before; i++) {
    audio[i] = scaled[quietest + i % tone];
  }
  audio.setRange(before, before + scaled.length, scaled);
  for (var i = before + scaled.length; i < audio.length; i++) {
    audio[i] = scaled[quietest + i % tone];
  }
  if (noise > 0) {
    for (var i = 0; i < audio.length; i++) {
      final u = 1 - rng.nextDouble();
      final v = rng.nextDouble();
      audio[i] +=
          noise * math.sqrt(-2 * math.log(u)) * math.cos(2 * math.pi * v);
    }
  }
  return audio;
}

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

/// An [OfflineDecoder] that hears [seconds] of silence around the audio.
class _PaddedDecoder implements OfflineDecoder {
  _PaddedDecoder(this._inner, this.seconds);

  final OfflineDecoder _inner;
  final double seconds;

  @override
  OfflineDecoding decode(Float32List samples, int sampleRate) {
    final edge = (seconds * sampleRate).round();
    final result = _inner.decode(
      Float32List(samples.length + 2 * edge)
        ..setRange(edge, edge + samples.length, samples),
      sampleRate,
    );
    return OfflineDecoding(
      result.text,
      tokens: result.tokens,
      timestamps: [
        for (final t in result.timestamps)
          (t - seconds).clamp(0.0, samples.length / sampleRate),
      ],
    );
  }

  @override
  void free() => _inner.free();
}

/// Advances a simulated clock by a fixed cost per second of audio decoded.
class _CostDecoder implements OfflineDecoder {
  _CostDecoder(this._inner, this.cost, this.advance);

  final OfflineDecoder _inner;
  final double cost;
  final void Function(int microseconds) advance;

  @override
  OfflineDecoding decode(Float32List samples, int sampleRate) {
    final result = _inner.decode(samples, sampleRate);
    advance((samples.length / sampleRate * cost * 1e6).round());
    return result;
  }

  @override
  void free() => _inner.free();
}

/// An [OfflineDecoder] that takes [factor] times as long, by waiting.
class _SlowDecoder implements OfflineDecoder {
  _SlowDecoder(this._inner, this.factor);

  final OfflineDecoder _inner;
  final double factor;

  @override
  OfflineDecoding decode(Float32List samples, int sampleRate) {
    final watch = Stopwatch()..start();
    final result = _inner.decode(samples, sampleRate);
    final target = watch.elapsedMicroseconds * factor;
    while (watch.elapsedMicroseconds < target) {}
    return result;
  }

  @override
  void free() => _inner.free();
}
