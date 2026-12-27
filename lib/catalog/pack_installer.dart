/// Downloads, extracts and removes language packs on disk.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import '../core/download/downloader.dart';
import '../core/download/tar_bz2.dart';
import 'catalog.dart';
import 'digests.dart';
import 'unpacked_sizes.dart';

/// What an installation is doing.
enum InstallStage {
  /// Bytes arrive.
  downloading,

  /// The connection dropped or the server is in trouble: the download goes on
  /// by itself after [InstallProgress.pause].
  waiting,

  /// A complete file is compared with its SHA-256.
  checking,

  /// An archive is being unpacked.
  unpacking,
}

/// Progress of one pack installation.
class InstallProgress {
  /// Creates a progress report.
  const InstallProgress({
    required this.packId,
    required this.stage,
    required this.received,
    required this.total,
    this.unpacked = 0,
    this.pause,
  });

  /// Pack being installed.
  final String packId;

  /// What is being done.
  final InstallStage stage;

  /// Bytes of the pack downloaded so far, those of an earlier attempt
  /// included.
  final int received;

  /// Bytes of the pack's download.
  final int total;

  /// Bytes unpacked so far, of all its archives ([PackInstaller.unpackBytes]).
  final int unpacked;

  /// The wait, while [stage] is [InstallStage.waiting].
  final DownloadPause? pause;

  @override
  String toString() =>
      'InstallProgress($packId, ${stage.name}, $received/$total)';
}

/// What installing packs still takes.
class InstallNeeds {
  /// Creates the needs.
  const InstallNeeds({required this.download, required this.space});

  /// Bytes to download, less what earlier attempts left on the phone.
  final int download;

  /// The most free space it needs at any moment: an archive exists at the
  /// same time as its unpacked copy and the files taken from it.
  final int space;
}

/// Installs packs into `<packsDir>/<pack id>/`.
///
/// A pack is installed when its folder holds the `.installed` marker, which
/// is written last, after every download and extraction succeeded, and every
/// single-file source at the size the catalog gives. The size check notices a
/// pack whose files the catalog has replaced since it was installed.
///
/// The SHA-256 of every file is checked once, when it has arrived; a pack
/// that is installed is never hashed again (decision 0048).
class PackInstaller {
  /// Creates an installer for packs below [packsDir].
  ///
  /// [clientFactory] creates the HTTP client used for downloads (tests and
  /// proxies); the client is closed after each [install]. [digest] gives the
  /// SHA-256 of what a URL holds and [retry] how a download tries again.
  PackInstaller(
    this.packsDir, {
    this._clientFactory,
    this._digest = digestOf,
    this._retry = const RetryPolicy(),
  });

  /// Folder holding all packs.
  final String packsDir;

  final HttpClient Function()? _clientFactory;
  final String? Function(String url) _digest;
  final RetryPolicy _retry;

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

  /// What installing [packs], one after the other, still takes. Nothing for
  /// the ones that are installed.
  InstallNeeds needs(Iterable<ModelPack> packs) {
    var download = 0;
    // Space used and freed from now on, in the order of an installation.
    var used = 0;
    var peak = 0;
    void use(int bytes) => peak = math.max(peak, used += bytes);

    for (final pack in packs) {
      if (isInstalled(pack)) continue;
      for (var i = 0; i < pack.sources.length; i++) {
        final source = pack.sources[i];
        final file = _fileOf(pack, i);
        final there = _lengthOf(file);
        final left = there == source.bytes
            ? 0
            : math.max(0, source.bytes - _lengthOf(File('${file.path}.part')));
        download += left;
        use(left);
        switch (source) {
          case FileSource():
            // An older version makes room when the new one is complete.
            if (there != source.bytes) used -= there;
          case ArchiveSource():
            final (:tar, :files) = unpackedSizeOf(source);
            use(tar);
            use(files);
            used -= tar + source.bytes;
        }
      }
    }
    return InstallNeeds(download: download, space: peak);
  }

  /// Bytes that unpacking the archives of [pack] writes, for its progress.
  static int unpackBytes(ModelPack pack) => pack.sources
      .whereType<ArchiveSource>()
      .fold(0, (sum, s) => sum + unpackedSizeOf(s).tar);

  /// Where the source [i] of [pack] is downloaded to.
  File _fileOf(ModelPack pack, int i) => switch (pack.sources[i]) {
    FileSource(:final path) => File('${dirOf(pack.id)}/$path'),
    ArchiveSource() => File('$packsDir/.downloads/${pack.id}-$i.tar.bz2'),
  };

  static int _lengthOf(File file) => file.existsSync() ? file.lengthSync() : 0;

  /// Installs [pack]; returns at once when it is already installed.
  ///
  /// Archives are downloaded to `<packsDir>/.downloads/` and extracted into
  /// the pack folder, single files are downloaded straight into it. Partial
  /// downloads resume, also by themselves when the connection drops, and
  /// damaged files are fetched again ([downloadFile]). On failure the partial
  /// files stay for a retry and no `.installed` marker is written.
  ///
  /// Updating an older version of a pack downloads only the files that
  /// changed. For a pack made of single files only, files that are not among
  /// its sources (left by the older version) are deleted.
  ///
  /// Throws [DownloadCancelled] when [cancel] fires and [DownloadException]
  /// on every other failure.
  Future<void> install(
    ModelPack pack, {
    void Function(InstallProgress)? onProgress,
    CancelSignal? cancel,
  }) async {
    if (isInstalled(pack)) return;
    final client = _clientFactory?.call();
    try {
      await _install(pack, onProgress ?? (_) {}, cancel, client);
    } on FileSystemException catch (e) {
      if (cancel?.isCancelled ?? false) throw const DownloadCancelled();
      throw DownloadException.storage(e);
    } finally {
      client?.close(force: true);
    }
  }

  Future<void> _install(
    ModelPack pack,
    void Function(InstallProgress) onProgress,
    CancelSignal? cancel,
    HttpClient? client,
  ) async {
    final dir = Directory(dirOf(pack.id));
    await dir.create(recursive: true);
    // An outdated pack loses its marker first, so that an interrupted update
    // does not count as installed.
    final marker = _marker(pack.id);
    if (marker.existsSync()) await marker.delete();
    // Of the sources that are finished.
    var done = 0;
    var unpacked = 0;
    // Of the current source.
    var received = 0;
    void report(
      InstallStage stage, {
      int unpacking = 0,
      DownloadPause? pause,
    }) => onProgress(
      InstallProgress(
        packId: pack.id,
        stage: stage,
        received: done + received,
        total: pack.downloadBytes,
        unpacked: unpacked + unpacking,
        pause: pause,
      ),
    );

    for (var i = 0; i < pack.sources.length; i++) {
      final source = pack.sources[i];
      if (source is FileSource) _checkRelative(source.path);
      final file = _fileOf(pack, i);
      await downloadFile(
        Uri.parse(source.url),
        file,
        expectedBytes: source.bytes,
        sha256: _digest(source.url),
        onProgress: (bytes, _) {
          received = bytes;
          report(InstallStage.downloading);
        },
        onPause: (pause) => report(InstallStage.waiting, pause: pause),
        onCheck: () {
          received = source.bytes;
          report(InstallStage.checking);
        },
        cancel: cancel,
        client: client,
        retry: _retry,
      );
      received = source.bytes;
      if (cancel?.isCancelled ?? false) throw const DownloadCancelled();
      if (source is ArchiveSource) {
        report(InstallStage.unpacking);
        final size = unpackedSizeOf(source).tar;
        try {
          await extractTarBz2(
            file.path,
            dir.path,
            topDir: source.topDir,
            skipPrefixes: source.skipPrefixes,
            onProgress: (bytes) => report(
              InstallStage.unpacking,
              unpacking: math.min(bytes, size),
            ),
          );
        } on FormatException catch (e) {
          // Not what was published, or read back wrong: fetch it anew.
          await file.delete();
          throw DownloadException(
            DownloadFailure.damaged,
            '${source.url}: ${e.message}',
          );
        }
        await file.delete();
        unpacked += size;
        report(InstallStage.unpacking);
      }
      done += source.bytes;
      received = 0;
    }
    if (pack.sources.every((s) => s is FileSource)) _removeStaleFiles(pack);
    await _writeMarker(pack.id);
    _removeIfEmpty(Directory('$packsDir/.downloads'));
  }

  /// Deletes the pack [id], including partial downloads.
  Future<void> remove(String id) async {
    final marker = _marker(id);
    if (marker.existsSync()) await marker.delete();
    final dir = Directory(dirOf(id));
    if (dir.existsSync()) await dir.delete(recursive: true);
    for (final file in _archivesOf(id)) {
      await file.delete();
    }
    _removeIfEmpty(Directory('$packsDir/.downloads'));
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

  /// Bytes used on disk by the files of the pack [id], those of an unfinished
  /// download included.
  int diskUsage(String id) {
    var sum = 0;
    final dir = Directory(dirOf(id));
    if (dir.existsSync()) {
      for (final entity in dir.listSync(recursive: true, followLinks: false)) {
        if (entity is File) sum += entity.lengthSync();
      }
    }
    for (final file in _archivesOf(id)) {
      sum += file.lengthSync();
    }
    return sum;
  }

  /// The archives of the pack [id] that are not unpacked yet.
  List<File> _archivesOf(String id) {
    final downloads = Directory('$packsDir/.downloads');
    // `<id>-<number>.tar.bz2`: another id may begin with this one.
    final name = RegExp('^${RegExp.escape(id)}-[0-9]+[.]tar');
    return [
      if (downloads.existsSync())
        for (final entry in downloads.listSync(followLinks: false))
          if (entry is File && name.hasMatch(entry.uri.pathSegments.last))
            entry,
    ];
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
