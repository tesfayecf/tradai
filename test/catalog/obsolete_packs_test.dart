import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/catalog/catalog.dart';
import 'package:tradai/catalog/pack_store.dart';

/// Every pack id the catalog offered in an earlier version and no longer
/// offers, from running `Catalog.packs.keys` on each revision of
/// `lib/catalog/catalog.dart` (git history, 2026-12-12). Decision 0026 names
/// the voices; the rest come from dropping Chinese and Russian (decision
/// 0013) and from replacing the English and Catalan recognizers. Russian's
/// `asr-ru`, `mt-en-ru` and `mt-ru-en` are offered again (decision 0033): a
/// phone that kept the old ones updates them like any outdated pack.
const legacyPackIds = [
  'asr-en',
  'asr-omnilingual',
  'asr-zh',
  'mt-en-zh',
  'mt-zh-en',
  'voice-ca',
  'voice-ca-2',
  'voice-de',
  'voice-de-female',
  'voice-en',
  'voice-en-2',
  'voice-en-male',
  'voice-es',
  'voice-es-2',
  'voice-es-sharvard',
  'voice-fr',
  'voice-fr-male',
  'voice-ru',
  'voice-sk',
  'voice-zh',
];

void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('tradai_obsolete'));
  tearDown(() => dir.deleteSync(recursive: true));

  /// A pack folder with [bytes] of data; [marker] writes `.installed`.
  void makePack(String name, {int bytes = 1000, bool marker = true}) {
    final pack = Directory('${dir.path}/$name')..createSync(recursive: true);
    File('${pack.path}/model.onnx').writeAsBytesSync(List.filled(bytes, 1));
    if (marker) File('${pack.path}/.installed').writeAsStringSync('');
  }

  test('no legacy id is in the catalog', () {
    for (final id in legacyPackIds) {
      expect(Catalog.packs, isNot(contains(id)), reason: id);
    }
  });

  test('legacy folders are listed with their size, sorted', () async {
    makePack('voice-sk', bytes: 3000);
    makePack('voice-en-2', bytes: 2000);
    final store = PackStore(dir.path);
    await store.load();

    expect(store.obsolete.map((p) => p.id), ['voice-en-2', 'voice-sk']);
    // The marker is empty, so the size is the model file's.
    expect(store.obsolete.map((p) => p.bytes), [2000, 3000]);
    expect(store.obsoleteBytes, 5000);
  });

  test(
    'current packs, downloads, files and unmarked folders are not',
    () async {
      makePack(Catalog.packs.keys.first);
      makePack('.downloads');
      makePack('half-downloaded', marker: false);
      File('${dir.path}/stray.txt').writeAsStringSync('x');
      final store = PackStore(dir.path);
      await store.load();

      expect(store.obsolete, isEmpty);
    },
  );

  test('a missing packs folder is fine', () async {
    final store = PackStore('${dir.path}/nowhere');
    await store.load();
    expect(store.obsolete, isEmpty);
  });

  test('a link to a folder is never followed', () async {
    final outside = Directory.systemTemp.createTempSync('tradai_outside');
    addTearDown(() => outside.deleteSync(recursive: true));
    File('${outside.path}/keep.txt').writeAsStringSync('keep');
    File('${outside.path}/.installed').writeAsStringSync('');
    Link('${dir.path}/voice-fr').createSync(outside.path);
    final store = PackStore(dir.path);
    await store.load();

    expect(store.obsolete, isEmpty);
    await store.removeObsolete('voice-fr');
    expect(File('${outside.path}/keep.txt').existsSync(), isTrue);
  });

  test('removeObsolete deletes only that folder', () async {
    makePack('voice-sk');
    makePack('voice-fr');
    final current = Catalog.packs.keys.first;
    makePack(current);
    final store = PackStore(dir.path);
    await store.load();
    var notified = 0;
    store.addListener(() => notified++);

    await store.removeObsolete('voice-sk');

    expect(Directory('${dir.path}/voice-sk').existsSync(), isFalse);
    expect(Directory('${dir.path}/voice-fr').existsSync(), isTrue);
    expect(Directory('${dir.path}/$current').existsSync(), isTrue);
    expect(store.obsolete.map((p) => p.id), ['voice-fr']);
    expect(notified, greaterThan(0));
  });

  test('removeObsolete refuses a catalog pack and an unknown name', () async {
    final current = Catalog.packs.keys.first;
    makePack(current);
    makePack('half-downloaded', marker: false);
    final outside = Directory('${dir.parent.path}/tradai_outside_x')
      ..createSync();
    addTearDown(() => outside.deleteSync(recursive: true));
    final store = PackStore(dir.path);
    await store.load();

    await store.removeObsolete(current);
    await store.removeObsolete('half-downloaded');
    await store.removeObsolete('../tradai_outside_x');

    expect(Directory('${dir.path}/$current').existsSync(), isTrue);
    expect(Directory('${dir.path}/half-downloaded').existsSync(), isTrue);
    expect(outside.existsSync(), isTrue);
  });

  test('removeAllObsolete deletes them all and nothing else', () async {
    for (final id in legacyPackIds.take(5)) {
      makePack(id);
    }
    final current = Catalog.packs.keys.first;
    makePack(current);
    final store = PackStore(dir.path);
    await store.load();
    expect(store.obsolete, hasLength(5));

    await store.removeAllObsolete();

    expect(store.obsolete, isEmpty);
    expect(store.obsoleteBytes, 0);
    expect(Directory('${dir.path}/$current').existsSync(), isTrue);
    for (final id in legacyPackIds.take(5)) {
      expect(Directory('${dir.path}/$id').existsSync(), isFalse, reason: id);
    }
  });
}
