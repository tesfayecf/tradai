// Opt-in tests that run the real speech models through the real sherpa-onnx,
// piper-phonemize and ONNX Runtime libraries.
//
// They are skipped unless all of these variables are set:
//   TRADAI_SHERPA_LIB      folder holding libsherpa-onnx-c-api.so
//   TRADAI_PHONEMIZE_LIB   folder holding libpiper_phonemize_core.so
//   TRADAI_ESPEAK_DATA     the espeak-ng-data folder
//   TRADAI_ORT_LIB         the libonnxruntime.so file (use the one that sits
//                          next to the sherpa-onnx library)
//   TRADAI_TINYASR_LIB     the libtinyasr.so file (tool/tinyasr/build.sh --linux)
//   TRADAI_PACKS_ROOT      folder with the installed packs
// A path to a library file is accepted where a folder is expected.
import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;
import 'package:tradai/catalog/catalog.dart';
import 'package:tradai/core/ort/ort_api.dart';
import 'package:tradai/pipeline/audio_utils.dart';
import 'package:tradai/pipeline/listen_worker.dart';
import 'package:tradai/pipeline/punctuation/punctuator.dart';
import 'package:tradai/pipeline/recognizer.dart';
import 'package:tradai/pipeline/speak_worker.dart';
import 'package:tradai/pipeline/synthesizer.dart';
import 'package:tradai/pipeline/utterance_segmenter.dart';

const _variables = [
  'TRADAI_SHERPA_LIB',
  'TRADAI_PHONEMIZE_LIB',
  'TRADAI_ESPEAK_DATA',
  'TRADAI_ORT_LIB',
  'TRADAI_TINYASR_LIB',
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
///
/// A voice loaded again says the same samples in one process, and only its next
/// utterances vary: [take] 1 is the second thing it says.
({Float32List audio, double speechSeconds, double rtf}) _speak(
  String language,
  String text, {
  int take = 0,
}) {
  final voice = Catalog.voiceFor(language);
  final tts = Synthesizer(voice, _packDir(voice.packId));
  try {
    final speaker = Catalog.speakerFor(language, VoiceGender.female);
    for (var i = 0; i < take; i++) {
      tts.synthesize(text, speaker: speaker);
    }
    final watch = Stopwatch()..start();
    final samples = tts.synthesize(text, speaker: speaker);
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

/// An [OfflineDecoder] that notes the length of every decode.
class _RecordingDecoder implements OfflineDecoder {
  _RecordingDecoder(this._inner, this.lengths);

  final OfflineDecoder _inner;
  final List<int> lengths;

  @override
  OfflineDecoding decode(Float32List samples, int sampleRate) {
    lengths.add(samples.length);
    return _inner.decode(samples, sampleRate);
  }

  @override
  void free() => _inner.free();
}

/// Word-level edit distance.
int _wordDistance(List<String> a, List<String> b) {
  var previous = List<int>.generate(b.length + 1, (j) => j);
  for (var i = 1; i <= a.length; i++) {
    final row = List<int>.filled(b.length + 1, 0)..[0] = i;
    for (var j = 1; j <= b.length; j++) {
      final cost = a[i - 1] == b[j - 1] ? 0 : 1;
      row[j] = [
        previous[j] + 1,
        row[j - 1] + 1,
        previous[j - 1] + cost,
      ].reduce((x, y) => x < y ? x : y);
    }
    previous = row;
  }
  return previous[b.length];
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
    int take = 0,
  }) {
    _requirePacks([vadPackId, Catalog.voiceFor(language).packId]);
    _requirePacks([asrModel.packId]);
    final spoken = _speak(language, text, take: take);
    final vad = SileroSpeechDetector.fromPack(Catalog.vad, _packDir(vadPackId));
    final asr = ListenRecognizer.fromPack(
      asrModel,
      _packDir(asrModel.packId),
      language: language,
      tinyAsrLibPath: _env('TRADAI_TINYASR_LIB'),
    );
    try {
      // The app's pre-roll: the detector reports speech a few tenths of a
      // second late and the default 0.4 s sometimes clipped the first word.
      final segmenter = UtteranceSegmenter(
        vad,
        asr,
        preRoll: Duration(
          microseconds: (ListenConfig.defaultPreRollSeconds * 1000000).round(),
        ),
      );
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
        expect(
          again.finals.single.toLowerCase(),
          contains(word),
          reason: '${again.events}',
        );
      }
    } finally {
      asr.free();
      vad.free();
    }
  }

  group('round trip: TTS, VAD and ASR', () {
    test(
      'English',
      () {
        roundTrip(
          language: 'en',
          text: 'Good morning, where is the train station?',
          asrModel: Catalog.recognizers[englishAsrPackId]!,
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
          asrModel: Catalog.recognizers[spanishAsrPackId]!,
          expected: ['estación'],
        );
      },
      skip: skip,
      timeout: const Timeout(Duration(minutes: 3)),
    );

    test(
      'French',
      () {
        roundTrip(
          language: 'fr',
          text: 'Où est la gare, s\'il vous plaît ?',
          asrModel: Catalog.recognizers[frenchAsrPackId]!,
          expected: ['gare'],
        );
      },
      skip: skip,
      timeout: const Timeout(Duration(minutes: 3)),
    );

    test(
      'German',
      () {
        roundTrip(
          language: 'de',
          text: 'Wo ist der Bahnhof, bitte?',
          asrModel: Catalog.recognizers[germanAsrPackId]!,
          expected: ['bahnhof'],
        );
      },
      skip: skip,
      timeout: const Timeout(Duration(minutes: 3)),
    );

    test(
      'Italian',
      () {
        roundTrip(
          language: 'it',
          text: "Dov'è la stazione dei treni, per favore?",
          asrModel: Catalog.recognizers['asr-it-3']!,
          expected: ['stazione'],
        );
      },
      skip: skip,
      timeout: const Timeout(Duration(minutes: 3)),
    );

    test(
      'Dutch',
      () {
        roundTrip(
          language: 'nl',
          text: 'Waar is het treinstation, alstublieft?',
          asrModel: Catalog.recognizers['asr-nl-3']!,
          // "treinstation" is sometimes heard as "reinstation".
          expected: ['station'],
        );
      },
      skip: skip,
      timeout: const Timeout(Duration(minutes: 3)),
    );

    test(
      'Russian',
      () {
        roundTrip(
          language: 'ru',
          text: 'Где находится железнодорожный вокзал?',
          asrModel: Catalog.recognizers[russianUkrainianAsrPackId]!,
          expected: ['вокзал'],
        );
      },
      skip: skip,
      timeout: const Timeout(Duration(minutes: 3)),
    );

    test(
      'Ukrainian',
      () {
        roundTrip(
          language: 'uk',
          text: 'Де знаходиться залізничний вокзал?',
          asrModel: Catalog.recognizers[russianUkrainianAsrPackId]!,
          // The Ukrainian voice is the hardest to understand (decision 0033):
          // the last word comes back as "вокзо" or "вобзол" from run to run.
          expected: ['залізничн'],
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

  test(
    'English: a long utterance decoded in windows reads the same as whole',
    () {
      final model = Catalog.recognizers[englishAsrPackId]!;
      _requirePacks([englishAsrPackId, Catalog.voiceFor('en').packId]);
      final spoken = _speak(
        'en',
        'Good morning. I would like to book a table for four people tomorrow '
            'evening, preferably near the window, because my grandmother is '
            'visiting from the north and she loves watching the traffic go by. If '
            'there is nothing free before eight in the evening, we can come a '
            'little later, but please tell me whether the kitchen is still open '
            'at that time, and whether you serve anything without meat. Also, '
            'is there a place where we can leave our coats?',
      );
      expect(spoken.speechSeconds, greaterThan(20));

      /// Feeds the audio as the segmenter would, asking for the caption after
      /// every frame, and returns the final text and the length of the
      /// longest decode, in seconds of audio.
      (String, double) run({required bool windowed}) {
        final lengths = <int>[];
        final recognizer = OfflineBufferedRecognizer(
          _RecordingDecoder(
            SilencePaddedDecoder(
              SherpaOfflineDecoder(model, _packDir(model.packId)),
            ),
            lengths,
          ),
          partialInterval: const Duration(milliseconds: 500),
          windowed: windowed ? const WindowedDecoding() : null,
        );
        try {
          for (final frame in _frames(spoken.audio)) {
            recognizer.accept(frame);
            recognizer.text;
          }
          final text = recognizer.finish();
          return (text, lengths.reduce((a, b) => a > b ? a : b) / 16000);
        } finally {
          recognizer.free();
        }
      }

      final whole = run(windowed: false);
      final windows = run(windowed: true);
      _report(
        'English windows: longest decode ${windows.$2.toStringAsFixed(1)} s '
        'against ${whole.$2.toStringAsFixed(1)} s whole\n'
        '  whole:   "${whole.$1}"\n  windows: "${windows.$1}"',
      );
      List<String> words(String text) => text
          .toLowerCase()
          .replaceAll(RegExp(r"[^a-z' ]"), ' ')
          .split(RegExp(r'\s+'))
          .where((w) => w.isNotEmpty)
          .toList();
      // 2 to 4 of about 80 words differ from run to run (the voice is
      // synthesized with noise). Against what was said, long utterances have
      // fewer errors in windows with silence around them (decision 0039).
      expect(_wordDistance(words(windows.$1), words(whole.$1)), lessThan(7));
      expect(words(windows.$1).length, greaterThan(50));
      expect(windows.$2, lessThan(whole.$2 * 0.6));
    },
    skip: skip,
    timeout: const Timeout(Duration(minutes: 5)),
  );

  group('Catalan and Slovak: voices and recognizers', () {
    const sentences = {
      'ca': (
        'On és l\'estació de tren? Voldria un cafè amb llet, si us plau.',
        ['estació', 'voldria', 'si us plau'],
      ),
      'sk': (
        'Kde je vlaková stanica? Poprosím si kávu s mliekom, ďakujem.',
        ['kde', 'poprosím', 'ďakujem'],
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
      var take = 0;
      test(
        'round trip $language through its recognizer',
        () {
          roundTrip(
            take: take++,
            language: language,
            text: text,
            asrModel: Catalog.recognizerFor(language, useNemotron: false),
            expected: sentences[language]!.$2,
          );
        },
        // The voice sounds a little different each time, and in about one run of
        // eight the Slovak recognizer mishears a word of it. Each try is another
        // take; a real fault fails all three.
        retry: 2,
        skip: skip,
        timeout: const Timeout(Duration(minutes: 5)),
      );
    }

    // Python reference: tool/punct/reference.py on the pack.
    test(
      'Punctuator restores Catalan text like the Python reference',
      () {
        _requirePacks([punctuationPackId]);
        final ort = OrtRuntime.open(libraryPath: _env('TRADAI_ORT_LIB'));
        final punctuator = Punctuator(_packDir(punctuationPackId), ort);
        try {
          for (final (text, expected) in [
            (
              "on és l'estació de tren voldria un cafè amb llet si us plau",
              [
                "On és l'estació de tren?",
                'Voldria un cafè amb llet, si us plau.',
              ],
            ),
            ('bon dia com estàs avui', ['Bon dia.', 'Com estàs avui?']),
            (
              'el romanticisme va tenir un component important de determinisme '
                  'cultural dibuixat per escriptors com goethe fichte i schlegel',
              [
                'El romanticisme va tenir un component important de '
                    'determinisme cultural, dibuixat per escriptors com Goethe, '
                    'Fichte i Schlegel.',
              ],
            ),
            (
              'què vols per sopar aquesta nit',
              ['Què vols per sopar aquesta nit?'],
            ),
            (
              'no ho sé potser anirem al cinema amb la maria i el joan demà',
              [
                'No ho sé.',
                'Potser anirem al cinema amb la Maria i el Joan demà.',
              ],
            ),
          ]) {
            expect(punctuator.restore(text), expected, reason: text);
          }
          expect(punctuator.restore('   '), isEmpty);
          // Text longer than the model's window is restored in parts.
          final long = List.filled(120, 'bon dia com estàs avui').join(' ');
          final sentences = punctuator.restore(long);
          expect(sentences.length, greaterThan(100));
          expect(
            sentences.join(' ').toLowerCase().replaceAll(RegExp('[.?,]'), ''),
            contains('bon dia'),
          );
          final watch = Stopwatch()..start();
          for (var i = 0; i < 20; i++) {
            punctuator.restore(
              'on és l\'estació de tren voldria un cafè amb llet',
            );
          }
          _report(
            'Punctuator: ${watch.elapsedMilliseconds / 20} ms per sentence',
          );
        } finally {
          punctuator.dispose();
          ort.dispose();
        }
      },
      skip: skip,
      timeout: const Timeout(Duration(minutes: 3)),
    );

    var catalanTake = 0;
    test(
      'ListenWorker loads the Catalan recognizer and switches back',
      () async {
        _requirePacks([
          vadPackId,
          catalanAsrPackId,
          punctuationPackId,
          englishAsrPackId,
          slovakAsrPackId,
        ]);
        final spoken = _speak('ca', sentences['ca']!.$1, take: catalanTake++);
        final worker = await ListenWorker.spawn(
          ListenConfig(
            tinyAsrLibPath: _env('TRADAI_TINYASR_LIB'),
            packsDir: _env('TRADAI_PACKS_ROOT')!,
            // The standard-tier listen budget (45 % of 520 MB).
            budgetBytes: 234 * 1000 * 1000,
            sherpaLibPath: _folderOf(_env('TRADAI_SHERPA_LIB')!),
            ortLibPath: _env('TRADAI_ORT_LIB'),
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
          // The recognizer writes lower case without punctuation; the
          // punctuation model adds capitals and marks.
          expect(end.single.text, startsWith('On'));
          expect(end.single.text, contains('?'));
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
      // Another take each time, as above: now and then "On" is heard as "Com".
      retry: 2,
      skip: skip,
      timeout: const Timeout(Duration(minutes: 5)),
    );
  });

  test(
    'Russian and Ukrainian share a model, and loading one ahead does not '
    'change who is listened to',
    () async {
      _requirePacks([vadPackId, russianUkrainianAsrPackId]);
      final spoken = _speak('uk', 'Де знаходиться залізничний вокзал?');
      final worker = await ListenWorker.spawn(
        ListenConfig(
          packsDir: _env('TRADAI_PACKS_ROOT')!,
          budgetBytes: 234 * 1000 * 1000,
          sherpaLibPath: _folderOf(_env('TRADAI_SHERPA_LIB')!),
          tinyAsrLibPath: _env('TRADAI_TINYASR_LIB'),
        ),
      );
      final events = <ListenEvent>[];
      final subscription = worker.events.listen(events.add);
      Future<ListenFinal> hear() async {
        events.clear();
        for (final frame in _frames(spoken.audio)) {
          worker.feed(frame);
        }
        worker.flush();
        for (
          var i = 0;
          i < 600 && events.whereType<ListenFinal>().isEmpty;
          i++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
        return events.whereType<ListenFinal>().single;
      }

      try {
        await worker.setLanguage('uk');
        final before = await hear();
        await worker.loadAhead(['ru']);
        final after = await hear();
        _report('uk: "${before.text}", after loading ru: "${after.text}"');
        expect(before.language, 'uk');
        // Ukrainian letters and words, not what a Russian ear makes of them.
        expect(before.text.toLowerCase(), contains('залізничн'));
        expect(after.text, before.text);
        // And the same model does listen to Russian when it is asked to.
        await worker.setLanguage('ru');
        final russian = await hear();
        _report('the same audio as Russian: "${russian.text}"');
        expect(russian.text, isNot(before.text));
        expect(events.whereType<ListenError>(), isEmpty, reason: '$events');
      } finally {
        await subscription.cancel();
        await worker.dispose();
      }
    },
    skip: skip,
    timeout: const Timeout(Duration(minutes: 3)),
  );

  test(
    'SpeakWorker translates es to fr through English and speaks',
    () async {
      _requirePacks(['mt-es-en-2', 'mt-en-fr', Catalog.voiceFor('fr').packId]);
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
    'SpeakWorker starts at the sentence it is asked for, and speaks on after '
    'its models were freed',
    () async {
      _requirePacks(['mt-es-en-2', Catalog.voiceFor('en').packId]);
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
      Completer<void>? done;
      final subscription = worker.events.listen((event) {
        events.add(event);
        if (event is SpeakDone || event is SpeakError) done?.complete();
      });
      Future<List<SpeakAudio>> speak(int id, int firstSentence) async {
        events.clear();
        done = Completer<void>();
        worker.request(
          SpeakRequest(
            id: id,
            text: 'Buenos días. ¿Dónde está la estación?',
            from: 'es',
            to: 'en',
            firstSentence: firstSentence,
          ),
        );
        await done!.future.timeout(const Duration(minutes: 1));
        expect(events.whereType<SpeakError>(), isEmpty, reason: '$events');
        return events.whereType<SpeakAudio>().toList();
      }

      try {
        expect((await speak(1, 0)).map((a) => a.index), [0, 1]);
        final rest = await speak(2, 1);
        expect(rest.map((a) => a.index), [1]);
        expect(events.whereType<SpeakSentence>().single.index, 1);
        worker.freeUnused(
          keep: (from: 'es', to: 'en', gender: VoiceGender.female),
        );
        expect(await speak(3, 0), hasLength(2));
        worker.freeUnused();
        expect(await speak(4, 0), hasLength(2));
      } finally {
        await subscription.cancel();
        await worker.dispose();
      }
    },
    skip: skip,
    timeout: const Timeout(Duration(minutes: 3)),
  );

  test(
    'ListenWorker listens on after its unused models were freed, and ends '
    'when nobody listened to it',
    () async {
      _requirePacks([
        vadPackId,
        englishAsrPackId,
        spanishAsrPackId,
        Catalog.voiceFor('en').packId,
      ]);
      final spoken = _speak('en', 'Good morning, where is the train station?');
      final config = ListenConfig(
        tinyAsrLibPath: _env('TRADAI_TINYASR_LIB'),
        packsDir: _env('TRADAI_PACKS_ROOT')!,
        budgetBytes: 400 * 1024 * 1024,
        sherpaLibPath: _folderOf(_env('TRADAI_SHERPA_LIB')!),
      );
      final worker = await ListenWorker.spawn(config);
      Completer<ListenFinal>? heard;
      final subscription = worker.events.listen((event) {
        if (event is ListenFinal) heard?.complete(event);
        if (event is ListenError) heard?.completeError(event.message);
      });
      Future<String> hear() async {
        heard = Completer();
        for (final frame in _frames(spoken.audio)) {
          worker.feed(frame);
        }
        final result = await heard!.future.timeout(const Duration(minutes: 1));
        return result.text.toLowerCase();
      }

      try {
        await worker.setLanguage('es');
        await worker.setLanguage('en');
        worker.freeUnused(listening: true);
        expect(await hear(), contains('station'));
        final again = Stopwatch()..start();
        await worker.setLanguage('es');
        _report('Spanish loaded again: ${again.elapsedMilliseconds} ms');
        worker.freeUnused(listening: false);
        await worker.setLanguage('en');
        expect(await hear(), contains('station'));
      } finally {
        await subscription.cancel();
        await worker.dispose();
      }

      final unheard = await ListenWorker.spawn(config);
      await unheard.setLanguage('en');
      await unheard.dispose().timeout(const Duration(seconds: 10));
      await expectLater(unheard.setLanguage('en'), throwsStateError);
    },
    skip: skip,
    timeout: const Timeout(Duration(minutes: 3)),
  );

  test(
    'ListenWorker recognizes synthesized English in an isolate',
    () async {
      _requirePacks([
        vadPackId,
        englishAsrPackId,
        Catalog.voiceFor('en').packId,
      ]);
      final spoken = _speak('en', 'Good morning, where is the train station?');
      final worker = await ListenWorker.spawn(
        ListenConfig(
          tinyAsrLibPath: _env('TRADAI_TINYASR_LIB'),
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
      'nl': 'Goedemorgen, hoe gaat het vandaag? Ik wil graag een koffie.',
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
          // Dutch's Nathalie speaks low for a woman: 152 Hz against Pim's
          // 139 Hz (decision 0033); the others are 50 Hz apart or more.
          expect(
            pitch[VoiceGender.female]!,
            greaterThan(
              pitch[VoiceGender.male]! + (language == 'nl' ? 10 : 30),
            ),
          );
        },
        skip: skip,
        timeout: const Timeout(Duration(minutes: 3)),
      );
    }

    // A language with one voice: its pitch is in the range of the gender the
    // catalog gives it (decision 0033).
    const single = {
      'it': (
        'Buongiorno, come stai oggi? Vorrei un caffè, per favore.',
        VoiceGender.female,
      ),
      'uk': (
        'Доброго ранку, як ваші справи? Я б хотіла каву.',
        VoiceGender.female,
      ),
      'ru': ('Доброе утро, как у вас дела? Я бы хотел кофе.', VoiceGender.male),
      'sk': ('Dobré ráno, ako sa máte? Poprosím si kávu.', VoiceGender.female),
    };
    for (final MapEntry(key: language, value: (text, gender))
        in single.entries) {
      test(
        'the only voice of $language is ${gender.name}',
        () {
          final voice = Catalog.voiceFor(language, gender);
          expect(Catalog.language(language).hasVoice(gender), isTrue);
          _requirePacks([voice.packId]);
          final tts = Synthesizer(voice, _packDir(voice.packId));
          try {
            final median = _medianPitch(tts.synthesize(text), tts.sampleRate);
            expect(median, isNotNull, reason: language);
            _report('pitch $language: ${gender.name} ${median!.round()} Hz');
            expect(
              median,
              // Russian's Denis measures 153 Hz, above the other male voices
              // (95 to 139 Hz) but well below the female ones (178 Hz and up).
              gender == VoiceGender.female ? greaterThan(165) : lessThan(160),
            );
          } finally {
            tts.free();
          }
        },
        skip: skip,
        timeout: const Timeout(Duration(minutes: 3)),
      );
    }
  });
}
