/// The binding of TinyASR's C API (decision 0060), from `include/tinyasr.h` at
/// the commit that `tool/tinyasr/build.sh` builds.
library;

import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

/// Thrown when TinyASR refuses a model, a language or a call.
class TinyAsrException implements Exception {
  /// Creates an exception with the reason TinyASR gave.
  const TinyAsrException(this.message);

  /// The reason.
  final String message;

  @override
  String toString() => 'TinyAsrException: $message';
}

/// A word TinyASR recognized.
class TinyAsrWord {
  /// Creates a word.
  const TinyAsrWord(this.text, this.start, {this.joined = false});

  /// The word with its punctuation.
  final String text;

  /// Seconds from the start of the audio at which it starts.
  final double start;

  /// Whether no space stands before it.
  final bool joined;
}

typedef _LoadC = Pointer<Void> Function(
  Pointer<Uint8>,
  Size,
  Pointer<Uint8>,
  Size,
  Pointer<Uint8>,
  Size,
);
typedef _Load = Pointer<Void> Function(
  Pointer<Uint8>,
  int,
  Pointer<Uint8>,
  int,
  Pointer<Uint8>,
  int,
);
typedef _FileNewC = Pointer<Void> Function(
  Pointer<Void>,
  Pointer<Utf8>,
  Uint32,
  Pointer<Uint8>,
  Size,
);
typedef _FileNew = Pointer<Void> Function(
  Pointer<Void>,
  Pointer<Utf8>,
  int,
  Pointer<Uint8>,
  int,
);

/// The functions of the library that are used.
class _Library {
  _Library(DynamicLibrary library)
    : version = library.lookupFunction<Uint32 Function(), int Function()>(
        'tinyasr_version',
      ),
      load = library.lookupFunction<_LoadC, _Load>('tinyasr_load'),
      free = library.lookupFunction<_FreeC, _Free>('tinyasr_free'),
      setThreads = library
          .lookupFunction<
            Void Function(Pointer<Void>, Uint32),
            void Function(Pointer<Void>, int)
          >('tinyasr_set_threads'),
      languageCount = library
          .lookupFunction<
            Uint32 Function(Pointer<Void>),
            int Function(Pointer<Void>)
          >('tinyasr_lang_count'),
      language = library
          .lookupFunction<
            Pointer<Utf8> Function(Pointer<Void>, Uint32),
            Pointer<Utf8> Function(Pointer<Void>, int)
          >('tinyasr_lang'),
      fileNew = library.lookupFunction<_FileNewC, _FileNew>('tinyasr_file_new'),
      filePush = library
          .lookupFunction<
            Void Function(Pointer<Void>, Pointer<Float>, Size),
            void Function(Pointer<Void>, Pointer<Float>, int)
          >('tinyasr_file_push'),
      fileFinish = library.lookupFunction<_FreeC, _Free>('tinyasr_file_finish'),
      fileNext = library
          .lookupFunction<
            Pointer<Utf8> Function(Pointer<Void>),
            Pointer<Utf8> Function(Pointer<Void>)
          >('tinyasr_file_next'),
      fileFree = library.lookupFunction<_FreeC, _Free>('tinyasr_file_free');

  final int Function() version;
  final _Load load;
  final _Free free;
  final void Function(Pointer<Void>, int) setThreads;
  final int Function(Pointer<Void>) languageCount;
  final Pointer<Utf8> Function(Pointer<Void>, int) language;
  final _FileNew fileNew;
  final void Function(Pointer<Void>, Pointer<Float>, int) filePush;
  final _Free fileFinish;
  final Pointer<Utf8> Function(Pointer<Void>) fileNext;
  final _Free fileFree;
}

typedef _FreeC = Void Function(Pointer<Void>);
typedef _Free = void Function(Pointer<Void>);

/// A TinyASR model: one file that recognizes a few languages, each utterance
/// in the one it is told. Call [dispose] when it is no longer needed.
class TinyAsrModel {
  TinyAsrModel._(this._library, this._models);

  /// The version of the C API this binding was written for.
  static const int apiVersion = 10;

  static const int _errorBytes = 512;

  /// Loads a recognizer and Silero's voice detector from the gzip files
  /// TinyASR publishes them as, to run on [threads] threads.
  ///
  /// [libraryPath] is the library file; null on Android, where it is part of
  /// the app. Throws a [TinyAsrException] for a file it cannot use.
  factory TinyAsrModel.load(
    String modelPath,
    String detectorPath, {
    String? libraryPath,
    int threads = 2,
  }) {
    final library = _Library(
      DynamicLibrary.open(libraryPath ?? 'libtinyasr.so'),
    );
    final version = library.version();
    if (version != apiVersion) {
      throw TinyAsrException('Version $version, not $apiVersion');
    }
    final error = calloc<Uint8>(_errorBytes);
    _Unpacked? model;
    _Unpacked? detector;
    try {
      model = _Unpacked.read(File(modelPath));
      detector = _Unpacked.read(File(detectorPath));
      final models = library.load(
        model.data,
        model.length,
        detector.data,
        detector.length,
        error,
        _errorBytes,
      );
      if (models == nullptr) {
        throw TinyAsrException(error.cast<Utf8>().toDartString());
      }
      library.setThreads(models, threads);
      return TinyAsrModel._(library, models);
    } finally {
      // TinyASR has copied what it needs.
      model?.free();
      detector?.free();
      calloc.free(error);
    }
  }

  final _Library _library;
  Pointer<Void> _models;

  Pointer<Void> get _loaded => _models == nullptr
      ? throw StateError('The TinyASR model is disposed')
      : _models;

  /// The codes of the languages the model recognizes.
  List<String> get languages => [
    for (var i = 0; i < _library.languageCount(_loaded); i++)
      _library.language(_loaded, i).toDartString(),
  ];

  /// The words in [samples], 16 kHz mono audio, spoken in [language].
  ///
  /// Throws a [TinyAsrException] for a language the model lacks.
  List<TinyAsrWord> recognize(Float32List samples, String language) {
    final models = _loaded;
    if (samples.isEmpty) return const [];
    return using((arena) {
      final error = arena<Uint8>(_errorBytes);
      final file = _library.fileNew(
        models,
        language.toNativeUtf8(allocator: arena),
        0, // The default beam of four.
        error,
        _errorBytes,
      );
      if (file == nullptr) {
        throw TinyAsrException(error.cast<Utf8>().toDartString());
      }
      try {
        final audio = arena<Float>(samples.length);
        audio.asTypedList(samples.length).setAll(0, samples);
        _library.filePush(file, audio, samples.length);
        _library.fileFinish(file);
        return [
          for (
            var piece = _library.fileNext(file);
            piece != nullptr;
            piece = _library.fileNext(file)
          )
            ...parseTinyAsrWords(piece.toDartString()),
        ];
      } finally {
        _library.fileFree(file);
      }
    });
  }

  /// Releases the model; later calls do nothing.
  void dispose() {
    final models = _models;
    if (models == nullptr) return;
    _models = nullptr;
    _library.free(models);
  }
}

/// The words in one of TinyASR's JSON answers.
List<TinyAsrWord> parseTinyAsrWords(String json) => [
  for (final word in (jsonDecode(json) as List).cast<Map<String, Object?>>())
    TinyAsrWord(
      word['text']! as String,
      (word['start']! as num).toDouble(),
      joined: word['join'] == true,
    ),
];

/// What a gzip file holds, in native memory: tens of megabytes that never
/// pass through the Dart heap.
class _Unpacked {
  _Unpacked._(this.data, this.length);

  factory _Unpacked.read(File file) {
    final input = file.openSync();
    Pointer<Uint8> data = nullptr;
    try {
      final packed = input.lengthSync();
      if (packed < 18) throw TinyAsrException('Not a gzip file: ${file.path}');
      // A gzip file ends with the size of what it holds.
      input.setPositionSync(packed - 4);
      final length = ByteData.sublistView(input.readSync(4))
          .getUint32(0, Endian.little);
      // Deflate packs at most about a thousand to one: a larger number is a
      // damaged file, not one to reserve memory for.
      if (length == 0 || length > packed * 1100) {
        throw TinyAsrException('Damaged: ${file.path}');
      }
      input.setPositionSync(0);
      data = malloc<Uint8>(length);
      final sink = _NativeSink(data.asTypedList(length), file.path);
      final unpack = gzip.decoder.startChunkedConversion(sink);
      while (true) {
        final chunk = input.readSync(1 << 20);
        if (chunk.isEmpty) break;
        unpack.add(chunk);
      }
      unpack.close();
      if (sink.written != length) {
        throw TinyAsrException('Damaged: ${file.path}');
      }
      return _Unpacked._(data, length);
    } on Object catch (e) {
      if (data != nullptr) malloc.free(data);
      if (e is FormatException) {
        throw TinyAsrException('Damaged: ${file.path}: ${e.message}');
      }
      rethrow;
    } finally {
      input.closeSync();
    }
  }

  final Pointer<Uint8> data;
  final int length;

  void free() => malloc.free(data);
}

class _NativeSink implements Sink<List<int>> {
  _NativeSink(this._target, this._path);

  final Uint8List _target;
  final String _path;
  int written = 0;

  @override
  void add(List<int> data) {
    if (written + data.length > _target.length) {
      throw TinyAsrException('Damaged: $_path');
    }
    _target.setAll(written, data);
    written += data.length;
  }

  @override
  void close() {}
}
