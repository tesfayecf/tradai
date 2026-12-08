// Temporary: how often the segmenter anticipates the end, and why not.
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;
import 'package:tradai/catalog/catalog.dart';
import 'package:tradai/pipeline/recognizer.dart';
import 'package:tradai/pipeline/utterance_segmenter.dart';

const int _rate = 16000;
const int _frame = 1600;

class _Spy implements StreamingRecognizer {
  final events = <String>[];
  int frame = 0;
  @override
  void accept(Float32List samples) {}
  @override
  String get text => '';
  @override
  String finish() {
    events.add('F$frame');
    return '';
  }

  @override
  void reset() {}
  @override
  void anticipateEnd() => events.add('A$frame');
  @override
  void speechResumed() => events.add('R$frame');
}

void main(List<String> args) {
  final packs = args[0];
  final dir = args[1];
  final count = int.parse(args[2]);
  final noise = args.length > 3 ? double.parse(args[3]) : 0.0;
  final verbose = args.length > 4;
  final lib = Platform.environment['TRADAI_SHERPA_LIB']!;
  sherpa.initBindings(lib.endsWith('.so') ? File(lib).parent.path : lib);
  final vad = SileroSpeechDetector.fromPack(
    Catalog.vad,
    '$packs/${Catalog.vad.packId}',
  );
  final early = SileroSpeechDetector(
    '$packs/${Catalog.vad.packId}/${Catalog.vad.model}',
    minSilenceSeconds: double.parse(Platform.environment['EARLY'] ?? '0.2'),
    minSpeechSeconds: double.parse(Platform.environment['EMIN'] ?? '0.25'),
  );
  var earlyMicros = 0;
  var earlyFrames = 0;
  var vAnticipated = 0;
  var vLead = 0.0;
  var vResumes = 0;
  final spy = _Spy();
  final segmenter = UtteranceSegmenter(
    vad,
    spy,
    preRoll: const Duration(milliseconds: 600),
  );
  final files =
      Directory(dir)
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.wav'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  final rng = math.Random(7);
  var anticipated = 0;
  var total = 0;
  var lead = 0.0;
  var resumes = 0;
  var multi = 0;
  for (final file in files.take(count)) {
    final speech = _readWav(file.readAsBytesSync());
    final normTo = double.tryParse(Platform.environment['NORM'] ?? '');
    final tone = Platform.environment['TONE'] == '1';
    if (normTo != null) {
      var loud = 0.0;
      for (var i = 0; i + _frame <= speech.length; i += _frame) {
        var sum = 0.0;
        for (var j = i; j < i + _frame; j++) {
          sum += speech[j] * speech[j];
        }
        final r = math.sqrt(sum / _frame);
        if (r > loud) loud = r;
      }
      final gain = loud > 0 ? normTo / loud : 1.0;
      for (var i = 0; i < speech.length; i++) {
        speech[i] *= gain;
      }
    }
    final audio = Float32List(speech.length + _rate ~/ 2 + 2 * _rate)
      ..setRange(_rate ~/ 2, _rate ~/ 2 + speech.length, speech);
    if (tone) {
      // Room tone: the quietest half second of the clip, looped into the pads.
      var best = 0;
      var bestLevel = double.infinity;
      for (var i = 0; i + _rate ~/ 2 <= speech.length; i += _frame) {
        var sum = 0.0;
        for (var j = i; j < i + _rate ~/ 2; j++) {
          sum += speech[j] * speech[j];
        }
        if (sum < bestLevel) {
          bestLevel = sum;
          best = i;
        }
      }
      final len = _rate ~/ 2;
      for (var i = 0; i < _rate ~/ 2; i++) {
        audio[i] = speech[best + (i % len)];
      }
      for (var i = _rate ~/ 2 + speech.length; i < audio.length; i++) {
        audio[i] = speech[best + ((i - speech.length) % len)];
      }
    }
    if (noise > 0) {
      for (var i = 0; i < audio.length; i++) {
        // Box-Muller
        final u = 1 - rng.nextDouble();
        final v = rng.nextDouble();
        audio[i] += noise * math.sqrt(-2 * math.log(u)) * math.cos(2 * math.pi * v);
      }
    }
    segmenter.reset();
    early.reset();
    spy.events.clear();
    final vEvents = <String>[];
    var prevEarly = false;
    final levels = <double>[];
    var endFrame = -1;
    var startFrame = -1;
    var utterances = 0;
    for (var at = 0, k = 0; at + _frame <= audio.length; at += _frame, k++) {
      spy.frame = k;
      final frame = Float32List.fromList(audio.sublist(at, at + _frame));
      var sum = 0.0;
      for (final s in frame) {
        sum += s * s;
      }
      levels.add(math.sqrt(sum / frame.length));
      final events = segmenter.feed(frame);
      final t0 = DateTime.now().microsecondsSinceEpoch;
      early.accept(frame);
      earlyMicros += DateTime.now().microsecondsSinceEpoch - t0;
      earlyFrames++;
      final e = early.isSpeech;
      if (segmenter.inUtterance || events.any((x) => x is UtteranceEnded)) {
        if (prevEarly && !e) vEvents.add('A$k');
        if (!prevEarly && e && vEvents.isNotEmpty) vEvents.add('R$k');
      }
      prevEarly = e;
      for (final e in events) {
        if (e is SpeechStarted && startFrame < 0) startFrame = k;
        if (e is UtteranceEnded) {
          utterances++;
          if (endFrame < 0) endFrame = k;
        }
      }
      if (endFrame >= 0) break;
    }
    total++;
    if (endFrame < 0) {
      stdout.writeln('${file.uri.pathSegments.last} NOEND start $startFrame events ${spy.events}');
      continue;
    }
    // Anticipated for the end: the last A after the last R and before F.
    final ev = spy.events;
    final f = ev.lastIndexWhere((e) => e.startsWith('F'));
    var ok = false;
    var aFrame = -1;
    for (var i = f - 1; i >= 0; i--) {
      if (ev[i].startsWith('R')) break;
      if (ev[i].startsWith('A')) {
        ok = true;
        aFrame = int.parse(ev[i].substring(1));
        break;
      }
    }
    {
      var vOk = false;
      var vFrame = -1;
      for (var i = vEvents.length - 1; i >= 0; i--) {
        if (vEvents[i].startsWith('R')) break;
        if (vEvents[i].startsWith('A')) {
          vOk = true;
          vFrame = int.parse(vEvents[i].substring(1));
          break;
        }
      }
      vResumes += vEvents.where((e) => e.startsWith('R')).length;
      if (vOk) {
        vAnticipated++;
        vLead += (endFrame - vFrame) * 0.1;
      }
      if (verbose) stdout.writeln('   V events $vEvents ok=$vOk');
    }
    resumes += ev.where((e) => e.startsWith('R')).length;
    if (utterances > 1) multi++;
    if (ok) {
      anticipated++;
      lead += (endFrame - aFrame) * 0.1;
    }
    if (verbose || !ok) {
      final from = (endFrame - 9).clamp(0, levels.length - 1);
      final loud = levels.sublist(startFrame < 0 ? 0 : startFrame, endFrame + 1).fold<double>(0, math.max);
      stdout.writeln(
        '${file.uri.pathSegments.last} start $startFrame end $endFrame events $ev '
        'loudest ${loud.toStringAsFixed(3)} last10 '
        '${levels.sublist(from, endFrame + 1).map((l) => l.toStringAsFixed(3)).join(' ')}',
      );
    }
  }
  stdout.writeln(
    'noise $noise: anticipated $anticipated of $total, mean lead '
    '${(lead / (anticipated == 0 ? 1 : anticipated)).toStringAsFixed(2)} s, '
    'resumes $resumes',
  );
  stdout.writeln(
    'V(early ${Platform.environment['EARLY'] ?? '0.2'}): anticipated $vAnticipated of $total, mean lead '
    '${(vLead / (vAnticipated == 0 ? 1 : vAnticipated)).toStringAsFixed(2)} s, '
    'resumes $vResumes',
  );
  stdout.writeln(
    'Silero instance: ${(earlyMicros / 1e6 / (earlyFrames * 0.1)).toStringAsFixed(4)} of real time '
    '(${(earlyMicros / earlyFrames).toStringAsFixed(0)} us per 100 ms frame)',
  );
  vad.free();
  early.free();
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
