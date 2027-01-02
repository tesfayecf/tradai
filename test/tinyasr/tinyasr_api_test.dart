// The binding of TinyASR. The tests with the real library and a real model are
// skipped unless TRADAI_TINYASR_LIB (the library file) and TRADAI_PACKS_ROOT (a
// folder with the installed packs) are set: tool/model_tests.sh does.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/catalog/catalog.dart';
import 'package:tradai/core/tinyasr/tinyasr_api.dart';

void main() {
  test('words are read from the answer of the library', () {
    final words = parseTinyAsrWords(
      '[{"text":"Добрий","start":0.52,"end":0.9},'
      '{"text":"день,","start":1,"end":1.2},'
      '{"text":"!","start":1.2,"end":1.2,"join":true}]',
    );
    expect([for (final w in words) w.text], ['Добрий', 'день,', '!']);
    expect([for (final w in words) w.start], [0.52, 1.0, 1.2]);
    expect([for (final w in words) w.joined], [false, false, true]);
    expect(parseTinyAsrWords('[]'), isEmpty);
  });

  final library = Platform.environment['TRADAI_TINYASR_LIB'];
  final packs = Platform.environment['TRADAI_PACKS_ROOT'];
  group('with the real library', () {
    late Directory folder;
    late String detector;

    setUp(() {
      folder = Directory.systemTemp.createTempSync('tinyasr');
      detector = '$packs/$russianUkrainianAsrPackId/silero_vad.onnx.gz';
    });
    tearDown(() => folder.deleteSync(recursive: true));

    TinyAsrModel load(String path) =>
        TinyAsrModel.load(path, detector, libraryPath: library);

    test('every model of the catalog has the languages it is used for', () {
      for (final model in Catalog.recognizers.values) {
        if (model.kind != AsrKind.tinyAsr) continue;
        final loaded = load('$packs/${model.packId}/${model.encoder}');
        expect(loaded.languages, containsAll(model.languages));
        loaded.dispose();
      }
    });

    test('silence has no words, and a language it lacks is an error', () {
      final model = load('$packs/$russianUkrainianAsrPackId/en-ru-uk.tzf.gz');
      expect(model.recognize(Float32List(0), 'uk'), isEmpty);
      expect(model.recognize(Float32List(32000), 'uk'), isEmpty);
      expect(
        () => model.recognize(Float32List(16000), 'nl'),
        throwsA(isA<TinyAsrException>()),
      );
      model
        ..dispose()
        ..dispose();
      expect(() => model.recognize(Float32List(16000), 'uk'), throwsStateError);
    });

    test('a damaged file is an error, not a crash', () {
      File write(String name, List<int> bytes) =>
          File('${folder.path}/$name')..writeAsBytesSync(bytes);
      final whole = File('$packs/$russianUkrainianAsrPackId/en-ru-uk.tzf.gz')
          .readAsBytesSync();
      for (final file in [
        write('empty', const []),
        write('text', 'not a model at all, only text'.codeUnits),
        write('cut', whole.sublist(0, whole.length ~/ 2)),
        write('other', gzip.encode(List.filled(5000, 7))),
      ]) {
        expect(
          () => load(file.path).dispose(),
          throwsA(isA<TinyAsrException>()),
          reason: file.path,
        );
      }
    });
  }, skip: library == null || packs == null ? 'No TinyASR library' : false);
}
