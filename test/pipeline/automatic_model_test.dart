// Opt-in: real speech of several languages, one after the other, through the
// real listen isolate in the automatic mode. Needs the variables of
// model_pipeline_test.dart (tool/model_tests.sh sets them) and
// TRADAI_FLEURS_ROOT, the folder with the `fleurs-*` test sets of DEVELOP.md.
// TRADAI_AUTOMATIC_CLIPS sets the clips per language.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/app/services.dart';
import 'package:tradai/catalog/catalog.dart';
import 'package:tradai/pipeline/audio_utils.dart';
import 'package:tradai/pipeline/listen_worker.dart';

final _env = Platform.environment;
final _packs = _env['TRADAI_PACKS_ROOT'];
final _fleurs = _env['TRADAI_FLEURS_ROOT'];
final _clips = int.parse(_env['TRADAI_AUTOMATIC_CLIPS'] ?? '3');

/// The first [_clips] recordings of [folder], 16 kHz 16-bit mono.
List<Float32List> _recordings(String folder) {
  final files =
      Directory('$_fleurs/$folder')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.wav'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  return [for (final f in files.take(_clips)) _samples(f.readAsBytesSync())];
}

Float32List _samples(Uint8List wav) {
  final view = ByteData.sublistView(wav);
  final format = view.getUint16(20, Endian.little);
  var at = 12;
  while (String.fromCharCodes(wav, at, at + 4) != 'data') {
    at += 8 + view.getUint32(at + 4, Endian.little);
  }
  final data = Uint8List.sublistView(wav, at + 8);
  if (format == 1) return pcm16ToFloat32(data);
  return Float32List.fromList([
    for (var i = 0; i + 4 <= data.length; i += 4)
      ByteData.sublistView(data).getFloat32(i, Endian.little),
  ]);
}

void main() {
  final missing = _packs == null || _fleurs == null;

  test(
    'each utterance is recognized in its language, others are refused',
    () async {
      const mappings = [
        LanguageMapping('es', 'en'),
        LanguageMapping('en', 'es'),
        LanguageMapping('ca', 'en'),
      ];
      final budgets = DeviceTier.standard.automaticBudgets(
        mappings,
        useNemotron: false,
      );
      final worker = await ListenWorker.spawn(
        ListenConfig(
          packsDir: _packs!,
          budgetBytes: budgets.listen,
          sherpaLibPath: _env['TRADAI_SHERPA_LIB'],
          ortLibPath: _env['TRADAI_ORT_LIB'],
          tinyAsrLibPath: _env['TRADAI_TINYASR_LIB'],
        ),
      );
      addTearDown(worker.dispose);
      final events = <ListenEvent>[];
      worker.events.listen(events.add);
      await worker.setLanguages([for (final m in mappings) m.from]);

      final sets = {
        'es': _recordings('fleurs-es_419'),
        'en': _recordings('fleurs-en'),
        'ca': _recordings('fleurs-ca'),
        'fr': _recordings('fleurs-fr_fr'),
      };
      var right = 0;
      var total = 0;
      for (var clip = 0; clip < _clips; clip++) {
        for (final MapEntry(key: language, value: clips) in sets.entries) {
          events.clear();
          final audio = concatFloat32([
            Float32List(16000),
            clips[clip],
            Float32List(24000),
          ]);
          for (var i = 0; i < audio.length; i += 1600) {
            worker.feed(
              Float32List.sublistView(
                audio,
                i,
                i + 1600 > audio.length ? audio.length : i + 1600,
              ),
            );
          }
          worker.flush();
          // Commands run in order: this one answers after all the audio.
          await worker.setLanguages([for (final m in mappings) m.from]);
          await Future<void>.delayed(Duration.zero);
          expect(events.whereType<ListenError>(), isEmpty);
          for (final event in events) {
            final heard = switch (event) {
              ListenFinal(:final text, :final language) => (language, text),
              ListenOtherLanguage(:final language) => ('not $language', ''),
              _ => null,
            };
            if (heard == null) continue;
            total++;
            final ok = heard.$1 == (language == 'fr' ? 'not fr' : language);
            if (ok) right++;
            stdout.writeln(
              '$language: ${ok ? 'ok' : 'WRONG'} ${heard.$1} '
              '${heard.$2}',
            );
          }
        }
      }
      stdout.writeln('$right of $total utterances right');
      expect(right / total, greaterThan(0.85));
    },
    skip: missing ? 'needs the models and FLEURS' : false,
    timeout: const Timeout(Duration(minutes: 5)),
  );
}
