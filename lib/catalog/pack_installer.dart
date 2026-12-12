/// Downloads, extracts and removes language packs on disk.
library;

import 'dart:convert';
import 'dart:io';

import '../core/download/downloader.dart';
import '../core/download/tar_bz2.dart';
import 'catalog.dart';

/// Progress of one pack installation.
class InstallProgress {
  /// Creates a progress report.
  const InstallProgress({
    required this.packId,
    required this.stage,
    required this.received,
    required this.total,
  });

  /// Pack being installed.
  final String packId;

  /// `'download'` or `'extract'`.
  final String stage;

  /// Bytes done in this [stage]. For `'extract'` this is 0 while extracting
  /// and [total] once finished.
  final int received;

  /// Bytes of the stage.
  final int total;

  /// Fraction done, from 0 to 1.
  double get fraction => total <= 0 ? 0 : (received / total).clamp(0.0, 1.0);

  @override
  String toString() => 'InstallProgress($packId, $stage, $received/$total)';
}

/// Installs packs into `<packsDir>/<pack id>/`.
///
/// A pack is installed when its folder holds the `.installed` marker, which
/// is written last, after every download and extraction succeeded, and every
/// single-file source at the size the catalog gives. The size check notices a
/// pack whose files the catalog has replaced since it was installed.
class PackInstaller {
  /// Creates an installer for packs below [packsDir].
  ///
  /// [clientFactory] creates the HTTP client used for downloads (tests and
  /// proxies); the client is closed after each [install].
  PackInstaller(this.packsDir, {this._clientFactory});

  /// Folder holding all packs.
  final String packsDir;

  final HttpClient Function()? _clientFactory;

  /// Folder of the pack [id].
  String dirOf(String id) => '$packsDir/$id';

  File _marker(String id) => File('${dirOf(id)}/.installed');

  /// Whether [pack] is completely installed, in its current version.
  bool isInstalled(ModelPack pack) {
    if (!_marker(pack.id).existsSync()) return false;
    final dir = dirOf(pack.id);
    for (final source in pack.sources) {
      if (source case FileSource(:final path, :final bytes)) {
        final file = File('$dir/$path');
        if (!file.existsSync() || file.lengthSync() != bytes) return false;
      }
    }
    return true;
  }

  /// Installs [pack]; returns at once when it is already installed.
  ///
  /// Archives are downloaded to `<packsDir>/.downloads/` and extracted into
  /// the pack folder, single files are downloaded straight into it. Partial
  /// downloads resume. On failure the partial files stay for a retry and no
  /// `.installed` marker is written.
  ///
  /// Updating an older version of a pack downloads only the files that
  /// changed. For a pack made of single files only, files that are not among
  /// its sources (left by the older version) are deleted.
  ///
  /// Throws [DownloadCancelled] when [cancel] fires, [DownloadException] for
  /// network problems and [FormatException] for a broken archive.
  Future<void> install(
    ModelPack pack, {
    void Function(InstallProgress)? onProgress,
    CancelSignal? cancel,
  }) async {
    if (isInstalled(pack)) return;
    final dir = Directory(dirOf(pack.id));
    await dir.create(recursive: true);
    // An outdated pack loses its marker first, so that an interrupted update
    // does not count as installed.
    final marker = _marker(pack.id);
    if (marker.existsSync()) await marker.delete();
    final total = pack.downloadBytes;
    final client = _clientFactory?.call();
    try {
      var done = 0;
      for (var i = 0; i < pack.sources.length; i++) {
        final source = pack.sources[i];
        void report(int received, int _) => onProgress?.call(
          InstallProgress(
            packId: pack.id,
            stage: 'download',
            received: done + received,
            total: total,
          ),
        );
        switch (source) {
          case FileSource(:final path):
            _checkRelative(path);
            await downloadFile(
              Uri.parse(source.url),
              File('${dir.path}/$path'),
              expectedBytes: source.bytes,
              onProgress: report,
              cancel: cancel,
              client: client,
            );
          case ArchiveSource(:final topDir, :final skipPrefixes):
            final archive = File('$packsDir/.downloads/${pack.id}-$i.tar.bz2');
            await downloadFile(
              Uri.parse(source.url),
              archive,
              expectedBytes: source.bytes,
              onProgress: report,
              cancel: cancel,
              client: client,
            );
            if (cancel != null && cancel.isCancelled) {
              throw const DownloadCancelled();
            }
            onProgress?.call(
              InstallProgress(
                packId: pack.id,
                stage: 'extract',
                received: 0,
                total: source.bytes,
              ),
            );
            await extractTarBz2(
              archive.path,
              dir.path,
              topDir: topDir,
              skipPrefixes: skipPrefixes,
            );
            await archive.delete();
            onProgress?.call(
              InstallProgress(
                packId: pack.id,
                stage: 'extract',
                received: source.bytes,
                total: source.bytes,
              ),
            );
        }
        done += source.bytes;
      }
      if (pack.sources.every((s) => s is FileSource)) _removeStaleFiles(pack);
      await _writeMarker(pack.id);
      _removeIfEmpty(Directory('$packsDir/.downloads'));
    } finally {
      client?.close(force: true);
    }
  }

  /// Deletes the pack [id], including partial downloads.
  Future<void> remove(String id) async {
    final marker = _marker(id);
    if (marker.existsSync()) await marker.delete();
    final dir = Directory(dirOf(id));
    if (dir.existsSync()) await dir.delete(recursive: true);
    final downloads = Directory('$packsDir/.downloads');
    if (downloads.existsSync()) {
      for (final entry in downloads.listSync()) {
        final name = entry.uri.pathSegments.where((s) => s.isNotEmpty).last;
        if (name.startsWith('$id-')) entry.deleteSync(recursive: true);
      }
      _removeIfEmpty(downloads);
    }
  }

  /// Names of the pack folders on disk: real folders (not links) that sit
  /// directly in [packsDir], are not hidden (`.downloads`) and hold the
  /// `.installed` marker, which only an installation or an import writes.
  List<String> installedFolderNames() {
    final root = Directory(packsDir);
    if (!root.existsSync()) return const [];
    return [
      for (final entity in root.listSync(followLinks: false))
        if (entity is Directory)
          if (entity.uri.pathSegments.where((s) => s.isNotEmpty).last
              case final name when !name.startsWith('.'))
            if (File('${entity.path}/.installed').existsSync()) name,
    ]..sort();
  }

  /// Bytes used on disk by the files of the pack [id].
  int diskUsage(String id) {
    final dir = Directory(dirOf(id));
    if (!dir.existsSync()) return 0;
    var sum = 0;
    for (final entity in dir.listSync(recursive: true, followLinks: false)) {
      if (entity is File) sum += entity.lengthSync();
    }
    return sum;
  }

  /// Deletes the files in the folder of [pack] that are not among its
  /// sources.
  void _removeStaleFiles(ModelPack pack) {
    final dir = Directory(dirOf(pack.id));
    final keep = {
      for (final source in pack.sources)
        if (source is FileSource) '${dir.path}/${source.path}',
    };
    for (final entity in dir.listSync(recursive: true, followLinks: false)) {
      if (entity is File && !keep.contains(entity.path)) entity.deleteSync();
    }
  }

  Future<void> _writeMarker(String id) async {
    final marker = _marker(id);
    final temp = File('${marker.path}.tmp');
    await temp.writeAsString(
      jsonEncode({
        'id': id,
        'installedAt': DateTime.now().toUtc().toIso8601String(),
      }),
      flush: true,
    );
    await temp.rename(marker.path);
  }

  void _removeIfEmpty(Directory dir) {
    if (dir.existsSync() && dir.listSync().isEmpty) dir.deleteSync();
  }

  void _checkRelative(String path) {
    if (path.startsWith('/') || path.split('/').contains('..')) {
      throw ArgumentError.value(path, 'path', 'must stay inside the pack');
    }
  }
}
