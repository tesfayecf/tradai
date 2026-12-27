/// Memory-bounded extraction of `.tar.bz2` archives.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';

const _block = 512;
const _copyChunk = 1 << 20;
const _maxLongName = 1 << 16;

/// Extracts the `.tar.bz2` at [archivePath] into [destDir].
///
/// The single top-level folder [topDir] is stripped, so
/// `<topDir>/a/b.txt` becomes `<destDir>/a/b.txt`. Entries below one of
/// [skipPrefixes] (paths relative to [topDir], for example `test_wavs/`) are
/// not written. Symbolic links are ignored. An entry with an absolute path or
/// a `..` segment, or one outside [topDir], aborts the extraction with a
/// [FormatException], as does a corrupt archive.
///
/// The archive is first decompressed into a temporary `.tar` file inside
/// [destDir], which is then read entry by entry in 1 MB chunks and deleted at
/// the end, so memory use stays small whatever the archive size. All the work
/// runs in a separate isolate.
///
/// Decompressing takes nearly all the time; [onProgress] hears twice a second
/// how many bytes of the `.tar` file are written.
Future<void> extractTarBz2(
  String archivePath,
  String destDir, {
  required String topDir,
  List<String> skipPrefixes = const [],
  void Function(int tarBytes)? onProgress,
}) async {
  final skips = List<String>.unmodifiable(skipPrefixes);
  final tarFile = File(_tarPath(destDir));
  final progress = onProgress == null
      ? null
      : Timer.periodic(const Duration(milliseconds: 500), (_) {
          final written = tarFile.statSync();
          if (written.type == FileSystemEntityType.file) {
            onProgress(written.size);
          }
        });
  try {
    await Isolate.run(
      () => _extract(archivePath, destDir, topDir, skips),
      debugName: 'extractTarBz2',
    );
  } finally {
    progress?.cancel();
  }
}

/// The decompressed archive, while it exists.
String _tarPath(String destDir) => '$destDir/.extracting.tar';

void _extract(
  String archivePath,
  String destDir,
  String topDir,
  List<String> skipPrefixes,
) {
  Directory(destDir).createSync(recursive: true);
  final tarFile = File(_tarPath(destDir));
  try {
    _decompress(archivePath, tarFile.path);
    final reader = _TarReader(tarFile.path);
    try {
      reader.extractTo(destDir, topDir, skipPrefixes);
    } finally {
      reader.close();
    }
  } finally {
    if (tarFile.existsSync()) tarFile.deleteSync();
  }
}

void _decompress(String archivePath, String tarPath) {
  final input = InputFileStream(archivePath);
  final output = OutputFileStream(tarPath);
  try {
    final ok = BZip2Decoder().decodeStream(input, output, verify: true);
    if (!ok) {
      throw FormatException('Corrupt or truncated bzip2 data in $archivePath');
    }
  } finally {
    output.closeSync();
    input.closeSync();
  }
}

/// Sequential reader of a tar file on disk.
class _TarReader {
  _TarReader(String path) : _file = File(path).openSync();

  final RandomAccessFile _file;
  final Uint8List _header = Uint8List(_block);
  final Uint8List _buffer = Uint8List(_copyChunk);

  void close() => _file.closeSync();

  bool _readHeader() {
    final n = _file.readIntoSync(_header);
    if (n == 0) return false;
    if (n < _block) throw const FormatException('Truncated tar header');
    return true;
  }

  /// Skips [bytes] bytes exactly.
  void _skipRaw(int bytes) {
    if (bytes == 0) return;
    final target = _file.positionSync() + bytes;
    if (target > _file.lengthSync()) {
      throw const FormatException('Truncated tar entry');
    }
    _file.setPositionSync(target);
  }

  /// Skips the data of an entry of [size] bytes and its padding.
  void _skip(int size) => _skipRaw(_padded(size));

  Uint8List _readData(int size) {
    if (size > _maxLongName) {
      throw const FormatException('Oversized tar metadata entry');
    }
    final data = Uint8List(size);
    if (_file.readIntoSync(data) < size) {
      throw const FormatException('Truncated tar entry');
    }
    _skipRaw(_padded(size) - size);
    return data;
  }

  void extractTo(String destDir, String topDir, List<String> skipPrefixes) {
    final top = _clean(topDir);
    String? longName;
    String? paxPath;
    while (_readHeader()) {
      if (_isZero(_header)) {
        // End of archive marker; trailing data is ignored.
        return;
      }
      _verifyChecksum(_header);
      final size = _parseSize(_header);
      final type = _header[156];

      switch (type) {
        case 0x4c: // 'L': GNU long name for the next entry.
          longName = _cString(_readData(size), 0, size);
          continue;
        case 0x78: // 'x': pax extended header for the next entry.
          paxPath = _paxPath(_readData(size)) ?? paxPath;
          continue;
        case 0x67 || 0x4b: // 'g' pax global header, 'K' GNU long link.
          _skip(size);
          continue;
      }

      final name = longName ?? paxPath ?? _entryName(_header);
      longName = null;
      paxPath = null;

      final isFile = type == 0x30 || type == 0 || type == 0x37;
      final isDir = type == 0x35;
      if (!isFile && !isDir) {
        _skip(size); // Links, devices and the like are ignored.
        continue;
      }

      final relative = _relativePath(name, top, skipPrefixes, isDir: isDir);
      if (relative == null) {
        _skip(size);
        continue;
      }
      final target = '$destDir/$relative';
      if (isDir) {
        Directory(target).createSync(recursive: true);
      } else {
        File(target).parent.createSync(recursive: true);
        _copyEntry(target, size);
      }
      _skipRaw(_padded(size) - size);
    }
  }

  void _copyEntry(String target, int size) {
    final out = File(target).openSync(mode: FileMode.write);
    try {
      var remaining = size;
      while (remaining > 0) {
        final want = remaining < _buffer.length ? remaining : _buffer.length;
        final got = _file.readIntoSync(_buffer, 0, want);
        if (got <= 0) throw const FormatException('Truncated tar entry');
        out.writeFromSync(_buffer, 0, got);
        remaining -= got;
      }
      // On disk before the pack's marker is written, so a power loss cannot
      // leave an installed pack with unwritten model files.
      out.flushSync();
    } finally {
      out.closeSync();
    }
  }
}

int _padded(int size) => (size + _block - 1) ~/ _block * _block;

bool _isZero(Uint8List block) {
  for (final b in block) {
    if (b != 0) return false;
  }
  return true;
}

void _verifyChecksum(Uint8List h) {
  var sum = 0;
  for (var i = 0; i < _block; i++) {
    sum += (i >= 148 && i < 156) ? 0x20 : h[i];
  }
  final stored = _parseOctal(h, 148, 8);
  if (stored != sum) throw const FormatException('Bad tar header checksum');
}

int _parseSize(Uint8List h) {
  if (h[124] & 0x80 != 0) {
    // GNU base-256 encoding for sizes that do not fit in 11 octal digits.
    var value = h[124] & 0x7f;
    for (var i = 125; i < 136; i++) {
      value = (value << 8) | h[i];
    }
    return value;
  }
  return _parseOctal(h, 124, 12);
}

int _parseOctal(Uint8List h, int offset, int length) {
  var value = 0;
  var seen = false;
  for (var i = offset; i < offset + length; i++) {
    final c = h[i];
    if (c >= 0x30 && c <= 0x37) {
      value = value * 8 + (c - 0x30);
      seen = true;
    } else if (seen || (c != 0x20 && c != 0)) {
      break;
    }
  }
  return value;
}

String _cString(Uint8List bytes, int start, int end) {
  var stop = start;
  while (stop < end && bytes[stop] != 0) {
    stop++;
  }
  return utf8.decode(bytes.sublist(start, stop), allowMalformed: true);
}

/// Name of an entry from a ustar or GNU header (`prefix` + `name`).
String _entryName(Uint8List h) {
  final name = _cString(h, 0, 100);
  final isPosix =
      h[257] == 0x75 && // u
      h[258] == 0x73 && // s
      h[259] == 0x74 && // t
      h[260] == 0x61 && // a
      h[261] == 0x72 && // r
      h[262] == 0;
  if (!isPosix) return name;
  final prefix = _cString(h, 345, 500);
  return prefix.isEmpty ? name : '$prefix/$name';
}

/// The `path` record of a pax extended header, or null.
String? _paxPath(Uint8List data) {
  var pos = 0;
  while (pos < data.length) {
    var space = pos;
    while (space < data.length && data[space] != 0x20) {
      space++;
    }
    final length = int.tryParse(ascii.decode(data.sublist(pos, space)));
    if (length == null || length <= 0 || pos + length > data.length) break;
    final record = utf8.decode(
      data.sublist(space + 1, pos + length - 1),
      allowMalformed: true,
    );
    if (record.startsWith('path=')) return record.substring(5);
    pos += length;
  }
  return null;
}

/// Normalizes an archive path and rejects unsafe ones.
String _clean(String path) {
  final unified = path.replaceAll('\\', '/');
  if (unified.startsWith('/') || RegExp(r'^[A-Za-z]:').hasMatch(unified)) {
    throw FormatException('Absolute path in archive: $path');
  }
  final parts = <String>[];
  for (final part in unified.split('/')) {
    if (part == '..') throw FormatException('Unsafe path in archive: $path');
    if (part.isEmpty || part == '.') continue;
    parts.add(part);
  }
  return parts.join('/');
}

/// The path to write for [name], or null if the entry is skipped.
String? _relativePath(
  String name,
  String top,
  List<String> skipPrefixes, {
  required bool isDir,
}) {
  final cleaned = _clean(name);
  String relative;
  if (top.isEmpty) {
    relative = cleaned;
  } else if (cleaned == top) {
    return null;
  } else if (cleaned.startsWith('$top/')) {
    relative = cleaned.substring(top.length + 1);
  } else {
    throw FormatException('Archive entry outside "$top": $name');
  }
  if (relative.isEmpty) return null;
  final probe = isDir ? '$relative/' : relative;
  for (final prefix in skipPrefixes) {
    if (probe.startsWith(prefix)) return null;
  }
  return relative;
}
