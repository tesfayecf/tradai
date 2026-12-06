import 'dart:typed_data';

import 'package:flutter/services.dart';

import '../../conversation/ports.dart';

/// What the platform tells us about the device and where app files live.
class DeviceInfo {
  /// Creates a [DeviceInfo].
  const DeviceInfo({
    required this.totalRamBytes,
    required this.packsDir,
    required this.supportDir,
    required this.cacheDir,
    required this.sdkInt,
    required this.abi,
  });

  /// Parses the map returned by the `deviceInfo` platform method.
  factory DeviceInfo.fromMap(Map<Object?, Object?> map) => DeviceInfo(
    totalRamBytes: map['totalRamBytes']! as int,
    packsDir: map['packsDir']! as String,
    supportDir: map['supportDir']! as String,
    cacheDir: map['cacheDir']! as String,
    sdkInt: map['sdkInt']! as int,
    abi: map['abi']! as String,
  );

  /// Total physical memory in bytes.
  final int totalRamBytes;

  /// Directory holding language packs; created by the platform.
  final String packsDir;

  /// Private directory for settings and other app data.
  final String supportDir;

  /// Private directory for temporary files.
  final String cacheDir;

  /// Android API level of the running system.
  final int sdkInt;

  /// Primary CPU ABI, for example `arm64-v8a`.
  final String abi;
}

/// What an import of language packs copied.
class ImportResult {
  /// Creates an [ImportResult].
  const ImportResult({
    required this.packs,
    required this.files,
    required this.bytes,
  });

  /// Parses the map returned by the `importPacks` platform method.
  factory ImportResult.fromMap(Map<Object?, Object?> map) => ImportResult(
    packs: map['packs']! as int,
    files: map['files']! as int,
    bytes: map['bytes']! as int,
  );

  /// Number of pack folders copied.
  final int packs;

  /// Number of files copied; files that were already there are not counted.
  final int files;

  /// Number of bytes copied.
  final int bytes;
}

/// How far an import of language packs has got.
class ImportProgress {
  /// Creates an [ImportProgress].
  const ImportProgress({required this.bytes, required this.files});

  /// Parses an event of the import channel.
  factory ImportProgress.fromMap(Map<Object?, Object?> map) =>
      ImportProgress(bytes: map['bytes']! as int, files: map['files']! as int);

  /// Bytes copied so far.
  final int bytes;

  /// Files copied so far.
  final int files;
}

/// Dart side of the native audio and device services (see `MainActivity.kt`).
///
/// Audio is float32 little-endian mono PCM in both directions.
class NativeBridge implements AudioPort {
  /// Creates a bridge; the channels default to the ones the platform registers.
  NativeBridge({MethodChannel? method, EventChannel? mic, EventChannel? import})
    : _method = method ?? const MethodChannel('tradai/native'),
      _mic = mic ?? const EventChannel('tradai/mic'),
      _import = import ?? const EventChannel('tradai/import');

  /// The bridge used by the app.
  static final NativeBridge instance = NativeBridge();

  final MethodChannel _method;
  final EventChannel _mic;
  final EventChannel _import;

  /// Asks for the microphone (and notification) permission and returns whether the microphone is
  /// allowed.
  @override
  Future<bool> ensureMicPermission() async =>
      await _method.invokeMethod<bool>('ensureMicPermission') ?? false;

  /// Reads the device information.
  Future<DeviceInfo> deviceInfo() async {
    final map = await _method.invokeMapMethod<Object?, Object?>('deviceInfo');
    return DeviceInfo.fromMap(map!);
  }

  /// Microphone frames of 1600 samples (100 ms at 16 kHz) while capture is running.
  ///
  /// Frames are dropped natively while the app is speaking and shortly after.
  @override
  Stream<Float32List> get micFrames => _mic.receiveBroadcastStream().map(
    (event) => _toFloat32(event as Uint8List),
  );

  /// Starts microphone capture and the foreground service that keeps it alive.
  @override
  Future<void> startCapture() => _method.invokeMethod<void>('startCapture');

  /// Stops microphone capture and the foreground service.
  @override
  Future<void> stopCapture() => _method.invokeMethod<void>('stopCapture');

  /// Plays [samples] at [sampleRate] and completes when playback ends.
  ///
  /// Returns true when the clip played to the end and false when it was stopped.
  @override
  Future<bool> play(Float32List samples, int sampleRate) async {
    final bytes = samples.buffer.asUint8List(
      samples.offsetInBytes,
      samples.lengthInBytes,
    );
    return await _method.invokeMethod<bool>('play', {
          'samples': bytes,
          'sampleRate': sampleRate,
        }) ??
        false;
  }

  /// Stops the clip being played, if any.
  @override
  Future<void> stopPlayback() => _method.invokeMethod<void>('stopPlayback');

  /// Keeps the screen on while the conversation is open.
  @override
  Future<void> setKeepScreenOn(bool on) =>
      _method.invokeMethod<void>('setKeepScreenOn', {'on': on});

  /// Lets the user pick a folder of language packs (or one pack) and copies it into the packs
  /// folder, without internet.
  ///
  /// Completes with null when the user cancels the picker. Progress arrives on [importProgress]
  /// meanwhile. Throws a [PlatformException] with code `IMPORT_PENDING` when an import is already
  /// running and `IMPORT_FAILED` when copying fails.
  Future<ImportResult?> importPacks() async {
    final map = await _method.invokeMapMethod<Object?, Object?>('importPacks');
    return map == null ? null : ImportResult.fromMap(map);
  }

  /// Progress of a running [importPacks], a few times per second.
  Stream<ImportProgress> get importProgress => _import
      .receiveBroadcastStream()
      .map((event) => ImportProgress.fromMap(event as Map<Object?, Object?>));

  static Float32List _toFloat32(Uint8List bytes) {
    if (bytes.offsetInBytes % Float32List.bytesPerElement != 0) {
      bytes = Uint8List.fromList(bytes);
    }
    return bytes.buffer.asFloat32List(
      bytes.offsetInBytes,
      bytes.lengthInBytes ~/ Float32List.bytesPerElement,
    );
  }
}
