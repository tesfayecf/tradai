import 'dart:ffi';
import 'dart:io' show Platform;
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

/// Thrown when an ONNX Runtime call returns an error status.
class OrtException implements Exception {
  /// Creates an exception carrying the message reported by ONNX Runtime.
  const OrtException(this.message);

  /// The error message reported by ONNX Runtime.
  final String message;

  @override
  String toString() => 'OrtException: $message';
}

/// An input tensor for [OrtSessionRunner.run].
///
/// The data is copied into native memory for the duration of the call, so the
/// caller keeps ownership of the Dart list.
sealed class OrtInput {
  OrtInput._(List<int> shape, int length) : shape = List.unmodifiable(shape) {
    final count = shape.fold<int>(1, (product, dim) => product * dim);
    if (count != length) {
      throw ArgumentError.value(
        shape,
        'shape',
        'describes $count elements but the data has $length',
      );
    }
  }

  /// A tensor of 64-bit integers.
  factory OrtInput.int64(Int64List data, List<int> shape) =>
      _Int64Input(data, shape);

  /// A tensor of 32-bit floats.
  factory OrtInput.float32(Float32List data, List<int> shape) =>
      _Float32Input(data, shape);

  /// A tensor of booleans (one byte each in ONNX Runtime).
  factory OrtInput.boolean(List<bool> data, List<int> shape) =>
      _BoolInput(Uint8List.fromList([for (final b in data) b ? 1 : 0]), shape);

  /// The tensor dimensions.
  final List<int> shape;
}

final class _Int64Input extends OrtInput {
  _Int64Input(this.data, List<int> shape) : super._(shape, data.length);

  final Int64List data;
}

final class _Float32Input extends OrtInput {
  _Float32Input(this.data, List<int> shape) : super._(shape, data.length);

  final Float32List data;
}

final class _BoolInput extends OrtInput {
  _BoolInput(this.data, List<int> shape) : super._(shape, data.length);

  final Uint8List data;
}

/// A float tensor copied out of ONNX Runtime into Dart memory.
class OrtTensor {
  /// Creates a tensor with the given [shape] and row-major [data].
  const OrtTensor(this.shape, this.data);

  /// The tensor dimensions.
  final List<int> shape;

  /// The elements in row-major order.
  final Float32List data;
}

// ONNX Runtime constants (onnxruntime_c_api.h).
const int _apiVersion = 16;
const int _logLevelWarning = 2;
const int _optimizeAll = 99; // ORT_ENABLE_ALL
const int _elementTypeFloat = 1;
const int _elementTypeInt64 = 7;
const int _elementTypeBool = 9;
const int _arenaAllocator = 1; // OrtArenaAllocator
const int _memTypeDefault = 0; // OrtMemTypeDefault

// Indices of the functions in the OrtApi struct.
const int _indexGetErrorMessage = 2;
const int _indexCreateEnv = 3;
const int _indexCreateSession = 7;
const int _indexRun = 9;
const int _indexCreateSessionOptions = 10;
const int _indexSetOptimizationLevel = 23;
const int _indexSetIntraOpNumThreads = 24;
const int _indexSetInterOpNumThreads = 25;
const int _indexCreateTensorWithData = 49;
const int _indexGetTensorMutableData = 51;
const int _indexGetDimensionsCount = 61;
const int _indexGetDimensions = 62;
const int _indexGetTensorTypeAndShape = 65;
const int _indexCreateCpuMemoryInfo = 69;
const int _indexReleaseEnv = 92;
const int _indexReleaseStatus = 93;
const int _indexReleaseMemoryInfo = 94;
const int _indexReleaseSession = 95;
const int _indexReleaseValue = 96;
const int _indexReleaseTensorTypeAndShapeInfo = 99;
const int _indexReleaseSessionOptions = 100;
// Found with offsetof(OrtApi, SessionOptionsAppendExecutionProvider) in the
// header of ONNX Runtime 1.16 (API version 16), as for the others.
const int _indexAppendExecutionProvider = 216;

typedef _Handle = Pointer<Void>;
typedef _HandleOut = Pointer<Pointer<Void>>;
typedef _Names = Pointer<Pointer<Utf8>>;

typedef _ReleaseNative = Void Function(_Handle);
typedef _Release = void Function(_Handle);

typedef _ErrorMessageNative = Pointer<Utf8> Function(_Handle);
typedef _ErrorMessage = Pointer<Utf8> Function(_Handle);

typedef _CreateEnvNative = _Handle Function(Int32, Pointer<Utf8>, _HandleOut);
typedef _CreateEnv = _Handle Function(int, Pointer<Utf8>, _HandleOut);

typedef _CreateSessionNative = _Handle Function(
  _Handle,
  Pointer<Utf8>,
  _Handle,
  _HandleOut,
);
typedef _CreateSession = _Handle Function(
  _Handle,
  Pointer<Utf8>,
  _Handle,
  _HandleOut,
);

typedef _RunNative = _Handle Function(
  _Handle,
  _Handle,
  _Names,
  _HandleOut,
  Size,
  _Names,
  Size,
  _HandleOut,
);
typedef _Run = _Handle Function(
  _Handle,
  _Handle,
  _Names,
  _HandleOut,
  int,
  _Names,
  int,
  _HandleOut,
);

typedef _CreateOptionsNative = _Handle Function(_HandleOut);
typedef _CreateOptions = _Handle Function(_HandleOut);

typedef _AppendProviderNative = _Handle Function(
  _Handle,
  Pointer<Utf8>,
  _Names,
  _Names,
  Size,
);
typedef _AppendProvider = _Handle Function(
  _Handle,
  Pointer<Utf8>,
  _Names,
  _Names,
  int,
);

typedef _SetIntNative = _Handle Function(_Handle, Int32);
typedef _SetInt = _Handle Function(_Handle, int);

typedef _CreateTensorNative = _Handle Function(
  _Handle,
  Pointer<Void>,
  Size,
  Pointer<Int64>,
  Size,
  Int32,
  _HandleOut,
);
typedef _CreateTensor = _Handle Function(
  _Handle,
  Pointer<Void>,
  int,
  Pointer<Int64>,
  int,
  int,
  _HandleOut,
);

typedef _GetHandleNative = _Handle Function(_Handle, _HandleOut);
typedef _GetHandle = _Handle Function(_Handle, _HandleOut);

typedef _GetDimensionsCountNative = _Handle Function(_Handle, Pointer<Size>);
typedef _GetDimensionsCount = _Handle Function(_Handle, Pointer<Size>);

typedef _GetDimensionsNative = _Handle Function(_Handle, Pointer<Int64>, Size);
typedef _GetDimensions = _Handle Function(_Handle, Pointer<Int64>, int);

typedef _CreateMemoryInfoNative = _Handle Function(Int32, Int32, _HandleOut);
typedef _CreateMemoryInfo = _Handle Function(int, int, _HandleOut);

/// The subset of the ONNX Runtime C API that this app calls.
///
/// `OrtApi` is a struct of function pointers, so function `i` sits at byte
/// offset `i * sizeOf<Pointer>()`.
class _OrtApi {
  _OrtApi(Pointer<Pointer<NativeFunction<Void Function()>>> table)
    : _getErrorMessage = _at<_ErrorMessageNative>(
        table,
        _indexGetErrorMessage,
      ).asFunction<_ErrorMessage>(),
      _releaseStatus = _at<_ReleaseNative>(
        table,
        _indexReleaseStatus,
      ).asFunction<_Release>(),
      createEnv = _at<_CreateEnvNative>(
        table,
        _indexCreateEnv,
      ).asFunction<_CreateEnv>(),
      createSession = _at<_CreateSessionNative>(
        table,
        _indexCreateSession,
      ).asFunction<_CreateSession>(),
      run = _at<_RunNative>(table, _indexRun).asFunction<_Run>(),
      createSessionOptions = _at<_CreateOptionsNative>(
        table,
        _indexCreateSessionOptions,
      ).asFunction<_CreateOptions>(),
      setOptimizationLevel = _at<_SetIntNative>(
        table,
        _indexSetOptimizationLevel,
      ).asFunction<_SetInt>(),
      setIntraOpNumThreads = _at<_SetIntNative>(
        table,
        _indexSetIntraOpNumThreads,
      ).asFunction<_SetInt>(),
      setInterOpNumThreads = _at<_SetIntNative>(
        table,
        _indexSetInterOpNumThreads,
      ).asFunction<_SetInt>(),
      appendExecutionProvider = _at<_AppendProviderNative>(
        table,
        _indexAppendExecutionProvider,
      ).asFunction<_AppendProvider>(),
      createTensorWithData = _at<_CreateTensorNative>(
        table,
        _indexCreateTensorWithData,
      ).asFunction<_CreateTensor>(),
      getTensorMutableData = _at<_GetHandleNative>(
        table,
        _indexGetTensorMutableData,
      ).asFunction<_GetHandle>(),
      getDimensionsCount = _at<_GetDimensionsCountNative>(
        table,
        _indexGetDimensionsCount,
      ).asFunction<_GetDimensionsCount>(),
      getDimensions = _at<_GetDimensionsNative>(
        table,
        _indexGetDimensions,
      ).asFunction<_GetDimensions>(),
      getTensorTypeAndShape = _at<_GetHandleNative>(
        table,
        _indexGetTensorTypeAndShape,
      ).asFunction<_GetHandle>(),
      createCpuMemoryInfo = _at<_CreateMemoryInfoNative>(
        table,
        _indexCreateCpuMemoryInfo,
      ).asFunction<_CreateMemoryInfo>(),
      releaseEnv = _at<_ReleaseNative>(
        table,
        _indexReleaseEnv,
      ).asFunction<_Release>(),
      releaseMemoryInfo = _at<_ReleaseNative>(
        table,
        _indexReleaseMemoryInfo,
      ).asFunction<_Release>(),
      releaseSession = _at<_ReleaseNative>(
        table,
        _indexReleaseSession,
      ).asFunction<_Release>(),
      releaseValue = _at<_ReleaseNative>(
        table,
        _indexReleaseValue,
      ).asFunction<_Release>(),
      releaseTensorTypeAndShapeInfo = _at<_ReleaseNative>(
        table,
        _indexReleaseTensorTypeAndShapeInfo,
      ).asFunction<_Release>(),
      releaseSessionOptions = _at<_ReleaseNative>(
        table,
        _indexReleaseSessionOptions,
      ).asFunction<_Release>();

  static Pointer<NativeFunction<T>> _at<T extends Function>(
    Pointer<Pointer<NativeFunction<Void Function()>>> table,
    int index,
  ) => table[index].cast<NativeFunction<T>>();

  final _ErrorMessage _getErrorMessage;
  final _Release _releaseStatus;

  final _CreateEnv createEnv;
  final _CreateSession createSession;
  final _Run run;
  final _CreateOptions createSessionOptions;
  final _SetInt setOptimizationLevel;
  final _SetInt setIntraOpNumThreads;
  final _SetInt setInterOpNumThreads;
  final _AppendProvider appendExecutionProvider;
  final _CreateTensor createTensorWithData;
  final _GetHandle getTensorMutableData;
  final _GetDimensionsCount getDimensionsCount;
  final _GetDimensions getDimensions;
  final _GetHandle getTensorTypeAndShape;
  final _CreateMemoryInfo createCpuMemoryInfo;
  final _Release releaseEnv;
  final _Release releaseMemoryInfo;
  final _Release releaseSession;
  final _Release releaseValue;
  final _Release releaseTensorTypeAndShapeInfo;
  final _Release releaseSessionOptions;

  /// Throws an [OrtException] for a returned `OrtStatus*`; null means success.
  void check(_Handle status) {
    if (status == nullptr) return;
    final message = _getErrorMessage(status).toDartString();
    _releaseStatus(status);
    throw OrtException(message);
  }
}

/// A loaded ONNX Runtime library with its environment.
///
/// Create one per isolate. Dispose the sessions created from it before
/// disposing the runtime.
class OrtRuntime {
  OrtRuntime._(
    this._api,
    this.version,
    this._env,
    this._memoryInfo,
    this.xnnpack,
  );

  /// Loads the ONNX Runtime shared library and creates an environment.
  ///
  /// Without [libraryPath] the library that the app ships is used:
  /// `libonnxruntime.so` on Android and the process itself on iOS. Other
  /// platforms need an explicit path.
  ///
  /// With [xnnpack] every session tries the XNNPACK execution provider
  /// (ARM NEON and x86 kernels for float operators) and quietly keeps to
  /// the CPU provider when the library has none.
  factory OrtRuntime.open({String? libraryPath, bool xnnpack = false}) {
    final library = _loadLibrary(libraryPath);
    final getApiBase = library
        .lookupFunction<_Handle Function(), _Handle Function()>(
          'OrtGetApiBase',
        );
    final base = getApiBase().cast<Pointer<NativeFunction<Void Function()>>>();
    final getApi = base[0]
        .cast<NativeFunction<_Handle Function(Uint32)>>()
        .asFunction<_Handle Function(int)>();
    final getVersion = base[1]
        .cast<NativeFunction<Pointer<Utf8> Function()>>()
        .asFunction<Pointer<Utf8> Function()>();

    final apiTable = getApi(_apiVersion);
    if (apiTable == nullptr) {
      throw const OrtException(
        'The ONNX Runtime library does not support API version $_apiVersion',
      );
    }
    final api = _OrtApi(
      apiTable.cast<Pointer<NativeFunction<Void Function()>>>(),
    );

    final out = calloc<Pointer<Void>>();
    final logId = 'tradai'.toNativeUtf8();
    try {
      api.check(api.createEnv(_logLevelWarning, logId, out));
      final env = out.value;
      try {
        api.check(
          api.createCpuMemoryInfo(_arenaAllocator, _memTypeDefault, out),
        );
      } catch (_) {
        api.releaseEnv(env);
        rethrow;
      }
      return OrtRuntime._(
        api,
        getVersion().toDartString(),
        env,
        out.value,
        xnnpack,
      );
    } finally {
      calloc.free(logId);
      calloc.free(out);
    }
  }

  static DynamicLibrary _loadLibrary(String? path) {
    if (path != null) return DynamicLibrary.open(path);
    if (Platform.isAndroid) return DynamicLibrary.open('libonnxruntime.so');
    if (Platform.isIOS) return DynamicLibrary.process();
    throw UnsupportedError(
      'Pass libraryPath to load ONNX Runtime on ${Platform.operatingSystem}',
    );
  }

  final _OrtApi _api;
  final _Handle _env;
  final _Handle _memoryInfo;
  bool _disposed = false;

  /// Whether sessions try the XNNPACK execution provider.
  final bool xnnpack;

  /// The version string of the loaded library, for example `1.28.2`.
  final String version;

  /// Loads the ONNX model at [modelPath] into a new session.
  ///
  /// The session runs on the CPU with [intraOpThreads] threads.
  OrtSessionRunner createSession(String modelPath, {int intraOpThreads = 2}) {
    final api = _api;
    final options = calloc<Pointer<Void>>();
    final session = calloc<Pointer<Void>>();
    final path = modelPath.toNativeUtf8();
    try {
      api.check(api.createSessionOptions(options));
      try {
        api.check(api.setOptimizationLevel(options.value, _optimizeAll));
        api.check(api.setIntraOpNumThreads(options.value, intraOpThreads));
        api.check(api.setInterOpNumThreads(options.value, 1));
        if (xnnpack) _appendXnnpack(options.value, intraOpThreads);
        api.check(api.createSession(_env, path, options.value, session));
      } finally {
        api.releaseSessionOptions(options.value);
      }
      return OrtSessionRunner._(api, session.value, _memoryInfo);
    } finally {
      calloc.free(path);
      calloc.free(session);
      calloc.free(options);
    }
  }

  /// Adds XNNPACK to [options]; a library without it leaves them as they
  /// were.
  void _appendXnnpack(_Handle options, int threads) {
    final api = _api;
    final name = 'XNNPACK'.toNativeUtf8();
    final key = 'intra_op_num_threads'.toNativeUtf8();
    final value = '$threads'.toNativeUtf8();
    final keys = calloc<Pointer<Utf8>>()..value = key;
    final values = calloc<Pointer<Utf8>>()..value = value;
    try {
      api.check(api.appendExecutionProvider(options, name, keys, values, 1));
    } on OrtException {
      // Not built into this library: the CPU provider runs the model.
    } finally {
      calloc.free(values);
      calloc.free(keys);
      calloc.free(value);
      calloc.free(key);
      calloc.free(name);
    }
  }

  /// Releases the environment. Safe to call more than once.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _api.releaseMemoryInfo(_memoryInfo);
    _api.releaseEnv(_env);
  }
}

/// An ONNX model loaded into a session, ready to run.
class OrtSessionRunner {
  OrtSessionRunner._(this._api, this._session, this._memoryInfo);

  final _OrtApi _api;
  final _Handle _session;
  final _Handle _memoryInfo;
  bool _disposed = false;

  /// Runs the model on [inputs] (by input name) and returns the tensors named
  /// in [outputNames], copied into Dart memory. All outputs must be floats.
  ///
  /// With [lastRowOnly] each returned tensor holds only its last row (the
  /// final `shape.last` elements, with the shape reported as `[shape.last]`),
  /// which avoids copying a whole `[1, steps, vocabulary]` logits tensor when
  /// only the newest step is needed.
  Map<String, OrtTensor> run(
    Map<String, OrtInput> inputs,
    List<String> outputNames, {
    bool lastRowOnly = false,
  }) {
    if (_disposed) throw StateError('The session was disposed');
    final api = _api;
    final inputEntries = inputs.entries.toList();
    final inputCount = inputEntries.length;
    final outputCount = outputNames.length;

    final inputNamePtrs = <Pointer<Utf8>>[];
    final outputNamePtrs = <Pointer<Utf8>>[];
    final dataBuffers = <Pointer<NativeType>>[];
    final shapeBuffers = <Pointer<Int64>>[];
    final inputNameArray = calloc<Pointer<Utf8>>(inputCount);
    final outputNameArray = calloc<Pointer<Utf8>>(outputCount);
    final inputValues = calloc<Pointer<Void>>(inputCount);
    final outputValues = calloc<Pointer<Void>>(outputCount);
    final created = calloc<Pointer<Void>>();
    try {
      for (var i = 0; i < inputCount; i++) {
        final MapEntry(key: name, value: input) = inputEntries[i];
        final namePtr = name.toNativeUtf8();
        inputNamePtrs.add(namePtr);
        inputNameArray[i] = namePtr;

        final shape = calloc<Int64>(input.shape.length);
        shapeBuffers.add(shape);
        shape.asTypedList(input.shape.length).setAll(0, input.shape);

        final (
          Pointer<Void> data,
          int byteLength,
          int elementType,
        ) = switch (input) {
          // Buffers hold at least one element, so that an empty tensor (a
          // zero-length dimension) still gets a valid, non-null pointer.
          _Int64Input(:final data) => () {
            final buffer = calloc<Int64>(_atLeastOne(data.length));
            dataBuffers.add(buffer);
            buffer.asTypedList(data.length).setAll(0, data);
            return (buffer.cast<Void>(), data.length * 8, _elementTypeInt64);
          }(),
          _Float32Input(:final data) => () {
            final buffer = calloc<Float>(_atLeastOne(data.length));
            dataBuffers.add(buffer);
            buffer.asTypedList(data.length).setAll(0, data);
            return (buffer.cast<Void>(), data.length * 4, _elementTypeFloat);
          }(),
          _BoolInput(:final data) => () {
            final buffer = calloc<Uint8>(_atLeastOne(data.length));
            dataBuffers.add(buffer);
            buffer.asTypedList(data.length).setAll(0, data);
            return (buffer.cast<Void>(), data.length, _elementTypeBool);
          }(),
        };
        api.check(
          api.createTensorWithData(
            _memoryInfo,
            data,
            byteLength,
            shape,
            input.shape.length,
            elementType,
            created,
          ),
        );
        inputValues[i] = created.value;
      }
      for (var i = 0; i < outputCount; i++) {
        final namePtr = outputNames[i].toNativeUtf8();
        outputNamePtrs.add(namePtr);
        outputNameArray[i] = namePtr;
      }

      api.check(
        api.run(
          _session,
          nullptr,
          inputNameArray,
          inputValues,
          inputCount,
          outputNameArray,
          outputCount,
          outputValues,
        ),
      );

      return {
        for (var i = 0; i < outputCount; i++)
          outputNames[i]: _readTensor(outputValues[i], lastRowOnly),
      };
    } finally {
      for (var i = 0; i < inputCount; i++) {
        if (inputValues[i] != nullptr) api.releaseValue(inputValues[i]);
      }
      for (var i = 0; i < outputCount; i++) {
        if (outputValues[i] != nullptr) api.releaseValue(outputValues[i]);
      }
      for (final pointer in [
        ...inputNamePtrs,
        ...outputNamePtrs,
        ...dataBuffers,
        ...shapeBuffers,
        inputNameArray,
        outputNameArray,
        inputValues,
        outputValues,
        created,
      ]) {
        calloc.free(pointer);
      }
    }
  }

  static int _atLeastOne(int length) => length > 0 ? length : 1;

  OrtTensor _readTensor(_Handle value, bool lastRowOnly) {
    final api = _api;
    final infoOut = calloc<Pointer<Void>>();
    final rankOut = calloc<Size>();
    final dataOut = calloc<Pointer<Void>>();
    Pointer<Void> info = nullptr;
    Pointer<Int64> dims = nullptr;
    try {
      api.check(api.getTensorTypeAndShape(value, infoOut));
      info = infoOut.value;
      api.check(api.getDimensionsCount(info, rankOut));
      final rank = rankOut.value;
      dims = calloc<Int64>(rank);
      api.check(api.getDimensions(info, dims, rank));
      final shape = dims.asTypedList(rank).toList();
      api.check(api.getTensorMutableData(value, dataOut));

      final count = shape.fold<int>(1, (product, dim) => product * dim);
      final floats = dataOut.value.cast<Float>();
      if (lastRowOnly && rank > 0) {
        final row = shape.last;
        return OrtTensor([row], floats.asTypedList(count).sublist(count - row));
      }
      return OrtTensor(shape, Float32List.fromList(floats.asTypedList(count)));
    } finally {
      if (info != nullptr) api.releaseTensorTypeAndShapeInfo(info);
      if (dims != nullptr) calloc.free(dims);
      calloc.free(dataOut);
      calloc.free(rankOut);
      calloc.free(infoOut);
    }
  }

  /// Releases the session. Safe to call more than once.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _api.releaseSession(_session);
  }
}
