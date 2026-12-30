/// The data of the phonemizer (espeak-ng), copied from the app's assets to
/// a folder, because the native library reads files.
library;

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:piper_phonemize/piper_phonemize.dart' as piper;

/// Copies the phonemizer's data once and says where it is.
///
/// The package has a function for this, `extractEspeakNgData`, but it takes
/// a folder that exists for a complete one: when the first start of the app
/// was interrupted, or the storage was full, the rest of the files stayed
/// missing for good. Here the files go to a temporary folder that gets its
/// final name when all of them are written (decision 0052).
class EspeakData {
  /// Creates the data below [supportDir]; [bundle] holds the assets.
  EspeakData(this.supportDir, {AssetBundle? bundle})
    : _bundle = bundle ?? rootBundle;

  /// The version of `piper_phonemize` the data belongs to. A new version
  /// brings new data, so it is part of the folder's name; a test compares it
  /// with `pubspec.lock`.
  static const String version = '1.6.1';

  static const String _assets = 'packages/piper_phonemize/espeak-ng-data/';

  /// The app's private folder.
  final String supportDir;

  final AssetBundle _bundle;
  Future<String>? _ready;

  /// The folder with the complete data. The first call copies it when it is
  /// not there yet; after a failure the next call tries again.
  Future<String> get folder {
    final ready = _ready ??= _prepare();
    return ready.onError<Object>((error, stack) {
      if (identical(_ready, ready)) _ready = null;
      Error.throwWithStackTrace(error, stack);
    });
  }

  Future<String> _prepare() async {
    final target = Directory('$supportDir/espeak-$version');
    if (await target.exists()) return target.path;
    final assets = [
      for (final asset in (await AssetManifest.loadFromAssetBundle(
        _bundle,
      )).listAssets())
        if (asset.startsWith(_assets)) asset,
    ];
    // Not expected: the manifest lists the assets of packages too.
    if (assets.isEmpty) return piper.extractEspeakNgData();
    final partial = Directory('$supportDir/espeak-partial');
    if (await partial.exists()) await partial.delete(recursive: true);
    for (final asset in assets) {
      final data = await _bundle.load(asset);
      final file = File('${partial.path}/${asset.substring(_assets.length)}');
      await file.parent.create(recursive: true);
      await file.writeAsBytes(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        // On the disk before the folder counts as complete.
        flush: true,
      );
    }
    await partial.rename(target.path);
    await _removeOlder(target.path);
    return target.path;
  }

  /// Deletes the data of other versions and what `extractEspeakNgData` left.
  Future<void> _removeOlder(String keep) async {
    await for (final entity in Directory(supportDir).list()) {
      final name = entity.uri.pathSegments.where((s) => s.isNotEmpty).last;
      if (entity is! Directory || entity.path == keep) continue;
      if (name == 'espeak-ng-data' || name.startsWith('espeak-')) {
        await entity.delete(recursive: true);
      }
    }
  }
}
