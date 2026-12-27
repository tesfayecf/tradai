import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/core/storage/espeak_data.dart';

/// The app's assets, some of which fail to load.
class _Assets extends CachingAssetBundle {
  int loads = 0;

  /// Fails after this many files, as a phone whose storage is full would.
  int? failAfter;

  @override
  Future<ByteData> load(String key) {
    if (key.contains('espeak-ng-data')) {
      final limit = failAfter;
      if (limit != null && loads >= limit) {
        throw const FileSystemException('No space left on device');
      }
      loads++;
    }
    return rootBundle.load(key);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late _Assets assets;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('tradai_espeak');
    assets = _Assets();
  });
  tearDown(() => dir.deleteSync(recursive: true));

  List<String> folders() =>
      [for (final e in dir.listSync()) e.path.split('/').last]..sort();

  int files(String folder) =>
      Directory(folder).listSync(recursive: true).whereType<File>().length;

  test('copies every file once', () async {
    final folder = await EspeakData(dir.path, bundle: assets).folder;
    expect(assets.loads, greaterThan(300));
    expect(files(folder), assets.loads);
    for (final needed in ['phontab', 'phondata', 'phonindex', 'sk_dict']) {
      expect(File('$folder/$needed').lengthSync(), greaterThan(0));
    }
    expect(folders(), ['espeak-${EspeakData.version}']);

    final again = _Assets();
    expect(await EspeakData(dir.path, bundle: again).folder, folder);
    expect(again.loads, 0);
  });

  test('two callers at once share one copy', () async {
    final data = EspeakData(dir.path, bundle: assets);
    final both = await Future.wait([data.folder, data.folder]);
    expect(both[0], both[1]);
    expect(files(both[0]), assets.loads);
  });

  test('an interrupted copy does not count, and is done again', () async {
    assets.failAfter = 100;
    final data = EspeakData(dir.path, bundle: assets);
    await expectLater(data.folder, throwsA(isA<FileSystemException>()));
    expect(folders(), ['espeak-partial']);

    // There is space again: the same object tries again.
    assets
      ..failAfter = null
      ..loads = 0;
    final folder = await data.folder;
    expect(files(folder), assets.loads);
    expect(folders(), ['espeak-${EspeakData.version}']);
  });

  test('what an earlier version left, complete or not, is replaced', () async {
    File('${dir.path}/espeak-ng-data/phontab').createSync(recursive: true);
    File('${dir.path}/espeak-1.0.0/phontab').createSync(recursive: true);
    File('${dir.path}/settings.json').writeAsStringSync('{}');
    await EspeakData(dir.path, bundle: assets).folder;
    expect(folders(), ['espeak-${EspeakData.version}', 'settings.json']);
  });

  test('the version is that of the package', () {
    final lock = File('pubspec.lock').readAsLinesSync();
    final at = lock.indexOf('  piper_phonemize:');
    final version = lock.skip(at).firstWhere((l) => l.contains('version:'));
    expect(version, contains('"${EspeakData.version}"'));
  });
}
