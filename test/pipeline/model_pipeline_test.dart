// Opt-in tests that run the real speech models through the real sherpa-onnx,
// piper-phonemize and ONNX Runtime libraries.
//
// They are skipped unless all of these variables are set:
//   TRADAI_SHERPA_LIB      folder holding libsherpa-onnx-c-api.so
//   TRADAI_PHONEMIZE_LIB   folder holding libpiper_phonemize_core.so
//   TRADAI_ESPEAK_DATA     the espeak-ng-data folder
//   TRADAI_ORT_LIB         the libonnxruntime.so file (use the one that sits
//                          next to the sherpa-onnx library)
//   TRADAI_PACKS_ROOT      folder with the installed packs
// A path to a library file is accepted where a folder is expected.
import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;
import 'package:tradai/catalog/catalog.dart';
import 'package:tradai/pipeline/audio_utils.dart';
import 'package:tradai/pipeline/listen_worker.dart';
import 'package:tradai/pipeline/recognizer.dart';
import 'package:tradai/pipeline/speak_worker.dart';
import 'package:tradai/pipeline/synthesizer.dart';
import 'package:tradai/pipeline/utterance_segmenter.dart';

const _variables = [
  'TRADAI_SHERPA_LIB',
  'TRADAI_PHONEMIZE_LIB',
  'TRADAI_ESPEAK_DATA',
  'TRADAI_ORT_LIB',
  'TRADAI_PACKS_ROOT',
];

String? _env(String name) {
  final value = Platform.environment[name];
  return value == null || value.isEmpty ? null : value;
}

/// Timings go to stdout so they show up in the test output.
void _report(String message) => stdout.writeln(message);

String _folderOf(String path) =>
    path.endsWith('.so') ? File(path).parent.path : path;

String _packDir(String packId) =>
    '${_env('TRADAI_PACKS_ROOT')}${Platform.pathSeparator}$packId';

void _requirePacks(List<String> ids) {
  for (final id in ids) {
    expect(
      File('${_packDir(id)}${Platform.pathSeparator}.installed').existsSync(),
      isTrue,
      reason: 'pack $id is not installed in ${_env('TRADAI_PACKS_ROOT')}',
    );
  }
}

/// 16 kHz audio of [text] spoken by the voice of [language], padded with one
/// second of silence on each side.
({Float32List audio, double speechSeconds, double rtf}) _speak(
  String language,
  String text,
) {
  final voice = Catalog.voiceFor(language);
  final tts = Synthesizer(voice, _packDir(voice.packId));
  try {
    final watch = Stopwatch()..start();
    final samples = tts.synthesize(
      text,
      speaker: Catalog.speakerFor(language, VoiceGender.female),
    );
    watch.stop();
    final seconds = samples.length / tts.sampleRate;
    expect(samples, isNotEmpty);
    final rtf = watch.elapsedMicroseconds / 1e6 / seconds;
    _report(
      'TTS $language: ${seconds.toStringAsFixed(2)} s of speech in '
      '${watch.elapsedMilliseconds} ms (real-time factor '
      '${rtf.toStringAsFixed(2)}, ${tts.sampleRate} Hz)',
    );
    final resampled = resampleLinear(samples, tts.sampleRate, 16000);
    return (
      audio: _padWithSilence(resampled),
      speechSeconds: seconds,
      rtf: rtf,
    );
  } finally {
    tts.free();
  }
}

Float32List _padWithSilence(Float32List speech) =>
    concatFloat32([Float32List(16000), speech, Float32List(16000)]);

/// Frames of 100 ms.
Iterable<Float32List> _frames(Float32List audio) sync* {
  for (var i = 0; i < audio.length; i += 1600) {
    final end = i + 1600 > audio.length ? audio.length : i + 1600;
    yield Float32List.sublistView(audio, i, end);
  }
}

class _Run {
  _Run(this.events, this.elapsed);

  final List<SegmenterEvent> events;
  final Duration elapsed;

  List<String> get finals => [
    for (final e in events)
      if (e is UtteranceEnded) e.text,
  ];
}

_Run _recognize(UtteranceSegmenter segmenter, Float32List audio) {
  final events = <SegmenterEvent>[];
  final watch = Stopwatch()..start();
  for (final frame in _frames(audio)) {
    events.addAll(segmenter.feed(frame));
  }
  events.addAll(segmenter.flush());
  watch.stop();
  return _Run(events, watch.elapsed);
}

void _reportAsr(String label, _Run run, Float32List audio) {
  final seconds = audio.length / 16000;
  _report(
    'ASR $label: ${run.elapsed.inMilliseconds} ms for '
    '${seconds.toStringAsFixed(2)} s of audio '
    '(${(run.elapsed.inMilliseconds / seconds).toStringAsFixed(0)} ms per '
    'second), final: "${run.finals.join(' | ')}"',
  );
}

/// The median pitch, in hertz, of the voiced parts of [samples], by
/// autocorrelation over 40 ms windows; null when there is too little voice.
double? _medianPitch(Float32List samples, int sampleRate) {
  final window = (sampleRate * 0.04).round();
  final hop = (sampleRate * 0.02).round();
  final minLag = sampleRate ~/ 400;
  final maxLag = sampleRate ~/ 60;
  final pitches = <double>[];
  for (var i = 0; i + window + maxLag < samples.length; i += hop) {
    var energy = 0.0;
    for (var k = 0; k < window; k++) {
      energy += samples[i + k] * samples[i + k];
    }
    if (energy / window < 1e-4) continue;
    var best = 0.0;
    var bestLag = 0;
    for (var lag = minLag; lag <= maxLag; lag++) {
      var cross = 0.0;
      var shifted = 0.0;
      for (var k = 0; k < window; k++) {
        cross += samples[i + k] * samples[i + k + lag];
        shifted += samples[i + k + lag] * samples[i + k + lag];
      }
      final r = cross / math.sqrt(energy * shifted + 1e-12);
      if (r > best) {
        best = r;
        bestLag = lag;
      }
    }
    if (best > 0.75) pitches.add(sampleRate / bestLag);
  }
  if (pitches.length < 10) return null;
  pitches.sort();
  return pitches[pitches.length ~/ 2];
}

void main() {
  final missing = [
    for (final v in _variables)
      if (_env(v) == null) v,
  ];
  final skip = missing.isEmpty
      ? false
      : 'Set ${missing.join(', ')} to run the model tests.';

  setUpAll(() {
    if (missing.isNotEmpty) return;
    sherpa.initBindings(_folderOf(_env('TRADAI_SHERPA_LIB')!));
    Synthesizer.initializePhonemizer(
      espeakDataDir: _env('TRADAI_ESPEAK_DATA')!,
      libraryDir: _folderOf(_env('TRADAI_PHONEMIZE_LIB')!),
    );
  });

  /// Speaks [text] with the voice of [language], then recognizes it with
  /// [asrModel] through the segmenter and checks the text.
  void roundTrip({
    required String language,
    required String text,
    required AsrModel asrModel,
    required List<String> expected,
  }) {
    _requirePacks([vadPackId, Catalog.voiceFor(language).packId]);
    _requirePacks([asrModel.packId]);
    final spoken = _speak(language, text);
    final vad = SileroSpeechDetector.fromPack(Catalog.vad, _packDir(vadPackId));
    final asr = ListenRecognizer.fromPack(
      asrModel,
      _packDir(asrModel.packId),
      language: language,
    );
    try {
      final segmenter = UtteranceSegmenter(vad, asr);
      final run = _recognize(segmenter, spoken.audio);
      _reportAsr('${asrModel.packId} $language', run, spoken.audio);
      expect(run.finals, hasLength(1), reason: '${run.events}');
      final result = run.finals.single.toLowerCase();
      for (final word in expected) {
        expect(result, contains(word));
      }
      expect(run.events.first, isA<SpeechStarted>());
      expect(run.events.whereType<PartialText>(), isNotEmpty);

      // The recognizer must be reusable for a second utterance.
      final again = _recognize(segmenter, spoken.audio);
      expect(again.finals, hasLength(1), reason: '${again.events}');
      for (final word in expected) {
        expect(again.finals.single.toLowerCase(), contains(word));
      }
    } finally {
      asr.free();
      vad.free();
    }
  }

  group('round trip: TTS, VAD and streaming ASR', () {
    test(
      'English',
      () {
        roundTrip(
          language: 'en',
          text: 'Good morning, where is the train station?',
          asrModel: Catalog.recognizers['asr-en']!,
          expected: ['morning', 'station'],
        );
      },
      skip: skip,
      timeout: const Timeout(Duration(minutes: 3)),
    );

    test(
      'Spanish',
      () {
        roundTrip(
          language: 'es',
          text: '¿Dónde está la estación de tren?',
          asrModel: Catalog.recognizers['asr-es']!,
          expected: ['estación'],
        );
      },
      skip: skip,
      timeout: const Timeout(Duration(minutes: 3)),
    );

    test(
      'Nemotron English',
      () {
        roundTrip(
          language: 'en',
          text: 'Good morning, where is the train station?',
          asrModel: Catalog.recognizers[nemotronPackId]!,
          expected: ['morning', 'station'],
        );
      },
      skip: skip,
      timeout: const Timeout(Duration(minutes: 5)),
    );

    test(
      'Nemotron Spanish',
      () {
        roundTrip(
          language: 'es',
          text: '¿Dónde está la estación de tren?',
          asrModel: Catalog.recognizers[nemotronPackId]!,
          expected: ['estación'],
        );
      },
      skip: skip,
      timeout: const Timeout(Duration(minutes: 5)),
    );
  });

  group('Catalan and Slovak: voices and recognizers', () {
    const sentences = {
      'ca': (
        'On és l\'estació de tren? Voldria un cafè amb llet, si us plau.',
        ['estació', 'voldria', 'si us plau'],
      ),
      'sk': (
        'Kde je vlaková stanica? Poprosím si kávu s mliekom, ďakujem.',
        ['kde je', 'poprosím', 'ďakujem'],
      ),
    };

    for (final MapEntry(key: language, value: (text, _)) in sentences.entries) {
      test(
        'synthesizes $language',
        () {
          _requirePacks([Catalog.voiceFor(language).packId]);
          final spoken = _speak(language, text);
          // Speech, not silence: about 4 to 8 s of audio with real energy.
          expect(spoken.speechSeconds, inInclusiveRange(2.5, 12));
          var energy = 0.0;
          for (final x in spoken.audio) {
            energy += x * x;
          }
          expect(
            energy / spoken.audio.length,
            greaterThan(1e-4),
            reason: 'the audio is nearly silent',
          );
        },
        skip: skip,
        timeout: const Timeout(Duration(minutes: 3)),
      );

      // Catalan goes through the offline NeMo transducer, Slovak through its
      // streaming Zipformer. The Slovak model was trained partly on the Lili
      // corpus, the speaker of the Piper voice used here, so this round trip
      // says little about its accuracy on other voices.
      test(
        'round trip $language through its recognizer',
        () {
          roundTrip(
            language: language,
            text: text,
            asrModel: Catalog.recognizerFor(language, useNemotron: false),
            expected: sentences[language]!.$2,
          );
        },
        skip: skip,
        timeout: const Timeout(Duration(minutes: 5)),
      );
    }

    test(
      'ListenWorker loads the Catalan recognizer and switches back',
      () async {
        _requirePacks([vadPackId, catalanAsrPackId, 'asr-en', 'asr-sk']);
        final spoken = _speak('ca', sentences['ca']!.$1);
        final worker = await ListenWorker.spawn(
          ListenConfig(
            packsDir: _env('TRADAI_PACKS_ROOT')!,
            // The standard-tier listen budget (45 % of 520 MB).
            budgetBytes: 234 * 1000 * 1000,
            sherpaLibPath: _folderOf(_env('TRADAI_SHERPA_LIB')!),
          ),
        );
        final events = <ListenEvent>[];
        final subscription = worker.events.listen(events.add);
        try {
          final load = Stopwatch()..start();
          await worker.setLanguage('ca');
          _report(
            'ListenWorker ca (142 MB model) ready: ${load.elapsedMilliseconds} ms',
          );
          final decode = Stopwatch()..start();
          for (final frame in _frames(spoken.audio)) {
            worker.feed(frame);
          }
          worker.flush();
          await Future<void>.delayed(const Duration(milliseconds: 100));
          final end = events.whereType<ListenFinal>();
          for (var i = 0; i < 600 && end.isEmpty; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 100));
          }
          _report('ListenWorker ca: ${decode.elapsedMilliseconds} ms to final');
          expect(events.whereType<ListenError>(), isEmpty, reason: '$events');
          expect(end, hasLength(1), reason: '$events');
          expect(end.single.language, 'ca');
          _report('ListenWorker ca final: "${end.single.text}"');
          expect(end.single.text.toLowerCase(), contains('estació'));
          expect(events.whereType<ListenPartial>(), isNotEmpty);

          // Another language evicts it and still works.
          events.clear();
          await worker.setLanguage('en');
          await worker.setLanguage('sk');
          expect(events.whereType<ListenError>(), isEmpty, reason: '$events');
        } finally {
          await subscription.cancel();
          await worker.dispose();
        }
      },
      skip: skip,
      timeout: const Timeout(Duration(minutes: 5)),
    );
  });

  test(
    'SpeakWorker translates es to fr through English and speaks',
    () async {
      _requirePacks(['mt-es-en', 'mt-en-fr', Catalog.voiceFor('fr').packId]);
      final worker = await SpeakWorker.spawn(
        SpeakConfig(
          packsDir: _env('TRADAI_PACKS_ROOT')!,
          budgetBytes: 600 * 1024 * 1024,
          espeakDataDir: _env('TRADAI_ESPEAK_DATA')!,
          ortLibPath: _env('TRADAI_ORT_LIB'),
          sherpaLibPath: _folderOf(_env('TRADAI_SHERPA_LIB')!),
          phonemizeLibPath: _folderOf(_env('TRADAI_PHONEMIZE_LIB')!),
        ),
      );
      final events = <SpeakEvent>[];
      final finished = <int, Completer<void>>{
        7: Completer<void>(),
        8: Completer<void>(),
      };
      final clock = Stopwatch()..start();
      final stamps = <int>[];
      final subscription = worker.events.listen((event) {
        events.add(event);
        stamps.add(clock.elapsedMilliseconds);
        if (event is SpeakDone || event is SpeakError) {
          finished[event.requestId]?.complete();
        }
      });
      try {
        final preload = Stopwatch()..start();
        await worker.preload('es', 'fr');
        _report(
          'SpeakWorker preload es->fr: ${preload.elapsedMilliseconds} ms',
        );

        final watch = Stopwatch()..start();
        worker.request(
          const SpeakRequest(
            id: 7,
            text: 'Hola, ¿cómo estás? Me llamo Ana.',
            from: 'es',
            to: 'fr',
          ),
        );
        await finished[7]!.future.timeout(const Duration(minutes: 2));
        _report(
          'SpeakWorker request (2 sentences, models already loaded): '
          '${watch.elapsedMilliseconds} ms',
        );

        expect(events.whereType<SpeakError>(), isEmpty, reason: '$events');
        expect(events.every((e) => e.requestId == 7), isTrue);
        final sentences = events.whereType<SpeakSentence>().toList();
        final audio = events.whereType<SpeakAudio>().toList();
        expect(sentences, hasLength(2));
        expect(audio, hasLength(2));
        for (final s in sentences) {
          _report('  ${s.index}: "${s.source}" -> "${s.translation}"');
          expect(s.translation.trim(), isNotEmpty);
        }
        for (final a in audio) {
          expect(a.sampleRate, 22050);
          expect(a.samples, isNotEmpty);
        }
        expect(events.last, isA<SpeakDone>());
        // Each sentence is reported before its audio.
        expect(events.indexOf(sentences[0]) < events.indexOf(audio[0]), isTrue);

        // A second request on the warm worker.
        events.clear();
        stamps.clear();
        final warmStart = clock.elapsedMilliseconds;
        final warm = Stopwatch()..start();
        worker.request(
          const SpeakRequest(
            id: 8,
            text: 'Buenos días. ¿Dónde está la estación?',
            from: 'es',
            to: 'fr',
          ),
        );
        await finished[8]!.future.timeout(const Duration(minutes: 1));
        _report(
          'SpeakWorker second request, 2 sentences (translate + synthesize): '
          '${warm.elapsedMilliseconds} ms',
        );
        // Time between consecutive events: translation (sentence after the
        // previous step) and synthesis (audio after its sentence).
        var previous = warmStart;
        for (var i = 0; i < events.length; i++) {
          final event = events[i];
          if (event is SpeakSentence) {
            _report(
              '  sentence ${event.index}: translation '
              '${stamps[i] - previous} ms',
            );
          } else if (event is SpeakAudio) {
            _report(
              '  sentence ${event.index}: synthesis ${stamps[i] - previous} '
              'ms for ${(event.samples.length / event.sampleRate).toStringAsFixed(2)} s of audio',
            );
          }
          previous = stamps[i];
        }
        expect(events.last, isA<SpeakDone>());
      } finally {
        await subscription.cancel();
        await worker.dispose();
      }
    },
    skip: skip,
    timeout: const Timeout(Duration(minutes: 5)),
  );

  test(
    'SpeakWorker cancels between sentences and skips same-language '
    'translation',
    () async {
      _requirePacks([Catalog.voiceFor('en').packId]);
      final worker = await SpeakWorker.spawn(
        SpeakConfig(
          packsDir: _env('TRADAI_PACKS_ROOT')!,
          budgetBytes: 600 * 1024 * 1024,
          espeakDataDir: _env('TRADAI_ESPEAK_DATA')!,
          ortLibPath: _env('TRADAI_ORT_LIB'),
          sherpaLibPath: _folderOf(_env('TRADAI_SHERPA_LIB')!),
          phonemizeLibPath: _folderOf(_env('TRADAI_PHONEMIZE_LIB')!),
        ),
      );
      final events = <SpeakEvent>[];
      final finished = <int>{};
      final both = Completer<void>();
      final subscription = worker.events.listen((event) {
        events.add(event);
        if (event is SpeakAudio && event.requestId == 1 && event.index == 0) {
          worker.cancel(1);
        }
        if (event is SpeakDone) {
          finished.add(event.requestId);
          if (finished.length == 2) both.complete();
        }
      });
      try {
        worker.request(
          const SpeakRequest(
            id: 1,
            text: 'First sentence here. Second sentence here. Third one here.',
            from: 'en',
            to: 'en',
          ),
        );
        worker.request(
          const SpeakRequest(
            id: 2,
            text: 'Just one sentence.',
            from: 'en',
            to: 'en',
          ),
        );
        await both.future.timeout(const Duration(minutes: 2));
        final first = events.where((e) => e.requestId == 1);
        expect(first.whereType<SpeakAudio>().length, lessThan(3));
        expect(first.whereType<SpeakDone>().single.cancelled, isTrue);
        final sentences = events.whereType<SpeakSentence>().toList();
        expect(sentences.first.translation, sentences.first.source);
        expect(
          events.where((e) => e.requestId == 2).whereType<SpeakAudio>(),
          hasLength(1),
        );
        // FIFO: request 2 starts after request 1 is done.
        final doneOne = events.indexWhere(
          (e) => e is SpeakDone && e.requestId == 1,
        );
        final startTwo = events.indexWhere((e) => e.requestId == 2);
        expect(doneOne < startTwo, isTrue);
      } finally {
        await subscription.cancel();
        await worker.dispose();
      }
    },
    skip: skip,
    timeout: const Timeout(Duration(minutes: 3)),
  );

  test(
    'ListenWorker recognizes synthesized English in an isolate',
    () async {
      _requirePacks([vadPackId, 'asr-en', Catalog.voiceFor('en').packId]);
      final spoken = _speak('en', 'Good morning, where is the train station?');
      final worker = await ListenWorker.spawn(
        ListenConfig(
          packsDir: _env('TRADAI_PACKS_ROOT')!,
          budgetBytes: 400 * 1024 * 1024,
          sherpaLibPath: _folderOf(_env('TRADAI_SHERPA_LIB')!),
        ),
      );
      final events = <ListenEvent>[];
      final final_ = Completer<ListenFinal>();
      final subscription = worker.events.listen((event) {
        events.add(event);
        if (event is ListenFinal && !final_.isCompleted) final_.complete(event);
        if (event is ListenError && !final_.isCompleted) {
          final_.completeError(StateError(event.message));
        }
      });
      try {
        // Frames before a language is set are dropped.
        worker.feed(Float32List(1600));
        final load = Stopwatch()..start();
        await worker.setLanguage('en');
        _report('ListenWorker setLanguage en: ${load.elapsedMilliseconds} ms');
        final watch = Stopwatch()..start();
        for (final frame in _frames(spoken.audio)) {
          worker.feed(frame);
        }
        final result = await final_.future.timeout(const Duration(minutes: 1));
        _report(
          'ListenWorker: final after ${watch.elapsedMilliseconds} ms: '
          '"${result.text}"',
        );
        expect(result.language, 'en');
        expect(result.text.toLowerCase(), contains('morning'));
        expect(result.text.toLowerCase(), contains('station'));
        expect(events.first, isA<ListenSpeechStarted>());
        expect(events.whereType<ListenPartial>(), isNotEmpty);
      } finally {
        await subscription.cancel();
        await worker.dispose();
      }
    },
    skip: skip,
    timeout: const Timeout(Duration(minutes: 3)),
  );

  group('voices', () {
    const sentences = {
      'en': 'Good morning, how are you today? I would like a coffee please.',
      'es': 'Buenos días, ¿cómo estás hoy? Quisiera un café, por favor.',
      'fr': "Bonjour, comment allez-vous aujourd'hui ? Je voudrais un café.",
      'de':
          'Guten Morgen, wie geht es Ihnen heute? Ich hätte gern einen Kaffee.',
      'ca': 'Bon dia, com estàs avui? Voldria un cafè, si us plau.',
    };
    // The model cards do not say which voice is male: this keeps the
    // catalog's labels honest by measuring them (decision 0023).
    for (final MapEntry(key: language, value: text) in sentences.entries) {
      test(
        'the female voice of $language is higher than the male one',
        () {
          final pitch = <VoiceGender, double>{};
          for (final gender in VoiceGender.values) {
            final voice = Catalog.voiceFor(language, gender);
            _requirePacks([voice.packId]);
            final tts = Synthesizer(voice, _packDir(voice.packId));
            try {
              final samples = tts.synthesize(
                text,
                speaker: Catalog.speakerFor(language, gender),
              );
              final median = _medianPitch(samples, tts.sampleRate);
              expect(median, isNotNull, reason: '$language $gender');
              pitch[gender] = median!;
            } finally {
              tts.free();
            }
          }
          _report(
            'pitch $language: female ${pitch[VoiceGender.female]!.round()} Hz, '
            'male ${pitch[VoiceGender.male]!.round()} Hz',
          );
          expect(
            pitch[VoiceGender.female]!,
            greaterThan(pitch[VoiceGender.male]! + 30),
          );
        },
        skip: skip,
        timeout: const Timeout(Duration(minutes: 3)),
      );
    }
  });
}
