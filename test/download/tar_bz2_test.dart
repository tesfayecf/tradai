import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/core/download/tar_bz2.dart';

void main() {
  late Directory work;

  setUp(() => work = Directory.systemTemp.createTempSync('tar_bz2_test'));
  tearDown(() => work.deleteSync(recursive: true));

  /// Creates `<work>/src/<top>/...` from [files] and archives it with the
  /// system `tar`; returns the archive path.
  String buildArchive(
    String top,
    Map<String, String> files, {
    List<String> extraArgs = const [],
    String? archiveName,
  }) {
    final src = Directory('${work.path}/src')..createSync();
    for (final entry in files.entries) {
      final file = File('${src.path}/$top/${entry.key}')
        ..createSync(recursive: true);
      file.writeAsStringSync(entry.value);
    }
    final archive = '${work.path}/${archiveName ?? '$top.tar.bz2'}';
    final result = Process.runSync('tar', [
      'cjf',
      archive,
      ...extraArgs,
      '-C',
      src.path,
      top,
    ]);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    return archive;
  }

  String read(String path) => File('${work.path}/out/$path').readAsStringSync();
  bool exists(String path) =>
      FileSystemEntity.typeSync('${work.path}/out/$path') !=
      FileSystemEntityType.notFound;

  test('extracts files, strips topDir and keeps nested directories', () async {
    final archive = buildArchive('pack-1', {
      'model.onnx': 'model-bytes',
      'tokens.txt': 'a 0\nb 1\n',
      'deep/er/file.txt': 'nested',
    });
    await extractTarBz2(archive, '${work.path}/out', topDir: 'pack-1');
    expect(read('model.onnx'), 'model-bytes');
    expect(read('tokens.txt'), 'a 0\nb 1\n');
    expect(read('deep/er/file.txt'), 'nested');
    expect(exists('pack-1'), isFalse);
    // The temporary tar is gone.
    expect(
      Directory('${work.path}/out').listSync().map((e) => e.path),
      isNot(contains(endsWith('.tar'))),
    );
  });

  test('handles names longer than 100 characters', () async {
    final longDir = List.filled(6, 'd' * 30).join('/');
    final longName = '${'f' * 120}.txt';
    final archive = buildArchive('top', {
      '$longDir/$longName': 'long',
      '$longDir/short.txt': 'short',
    });
    await extractTarBz2(archive, '${work.path}/out', topDir: 'top');
    expect(read('$longDir/$longName'), 'long');
    expect(read('$longDir/short.txt'), 'short');
  });

  test('handles names longer than 100 characters in pax format', () async {
    final longName = '${'p' * 150}.txt';
    final archive = buildArchive(
      'top',
      {longName: 'pax', 'a.txt': 'a'},
      extraArgs: ['--format=pax'],
    );
    await extractTarBz2(archive, '${work.path}/out', topDir: 'top');
    expect(read(longName), 'pax');
    expect(read('a.txt'), 'a');
  });

  test('joins the ustar prefix and name fields', () async {
    final dir = List.filled(3, 'u' * 40).join('/');
    final archive = buildArchive(
      'top',
      {'$dir/leaf.txt': 'ustar'},
      extraArgs: ['--format=ustar'],
    );
    await extractTarBz2(archive, '${work.path}/out', topDir: 'top');
    expect(read('$dir/leaf.txt'), 'ustar');
  });

  test('skips skipPrefixes', () async {
    final archive = buildArchive('top', {
      'keep.txt': 'keep',
      'test_wavs/0.wav': 'wav',
      'test_wavs/sub/1.wav': 'wav',
      'espeak-ng-data/voices/x': 'x',
      'espeak-data.txt': 'not skipped',
    });
    await extractTarBz2(
      archive,
      '${work.path}/out',
      topDir: 'top',
      skipPrefixes: ['test_wavs/', 'espeak-ng-data/'],
    );
    expect(read('keep.txt'), 'keep');
    expect(read('espeak-data.txt'), 'not skipped');
    expect(exists('test_wavs'), isFalse);
    expect(exists('espeak-ng-data'), isFalse);
  });

  test('extracts a file larger than the copy buffer', () async {
    final big = 'x' * (3 * 1024 * 1024 + 17);
    final archive = buildArchive('top', {'big.bin': big, 'after.txt': 'ok'});
    await extractTarBz2(archive, '${work.path}/out', topDir: 'top');
    expect(File('${work.path}/out/big.bin').lengthSync(), big.length);
    expect(read('after.txt'), 'ok');
  });

  test('rejects paths with ..', () async {
    final archive = buildArchive(
      'top',
      {'a.txt': 'a'},
      extraArgs: ['--transform', r's,^top/,top/../,'],
    );
    await expectLater(
      extractTarBz2(archive, '${work.path}/out', topDir: 'top'),
      throwsA(isA<FormatException>()),
    );
    expect(File('${work.path}/a.txt').existsSync(), isFalse);
  });

  test('rejects absolute paths', () async {
    final archive = buildArchive(
      'top',
      {'a.txt': 'a'},
      extraArgs: ['-P', '--transform', r's,^top/,/tmp/evil/,'],
    );
    await expectLater(
      extractTarBz2(archive, '${work.path}/out', topDir: 'top'),
      throwsA(isA<FormatException>()),
    );
  });

  test('rejects entries outside topDir', () async {
    final archive = buildArchive('other', {'a.txt': 'a'});
    await expectLater(
      extractTarBz2(archive, '${work.path}/out', topDir: 'top'),
      throwsA(isA<FormatException>()),
    );
  });

  test('a truncated archive fails and leaves no temporary tar', () async {
    final archive = buildArchive('top', {'a.txt': 'a' * 100000});
    final bytes = File(archive).readAsBytesSync();
    File(archive).writeAsBytesSync(bytes.sublist(0, bytes.length ~/ 2));
    await expectLater(
      extractTarBz2(archive, '${work.path}/out', topDir: 'top'),
      throwsA(anything),
    );
    expect(
      Directory('${work.path}/out')
          .listSync()
          .where((e) => e.path.endsWith('.tar')),
      isEmpty,
    );
  });
}
