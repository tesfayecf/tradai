import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../conversation/ports.dart';
import '../../link/discovery.dart';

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
    this.deviceName = 'Phone',
  });

  /// Parses the map returned by the `deviceInfo` platform method.
  factory DeviceInfo.fromMap(Map<Object?, Object?> map) => DeviceInfo(
    totalRamBytes: map['totalRamBytes']! as int,
    packsDir: map['packsDir']! as String,
    supportDir: map['supportDir']! as String,
    cacheDir: map['cacheDir']! as String,
    sdkInt: map['sdkInt']! as int,
    abi: map['abi']! as String,
    deviceName: switch (map['deviceName']) {
      final String name when name.trim().isNotEmpty => name.trim(),
      _ => 'Phone',
    },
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

  /// The phone's model, shown to the other phones when linking.
  final String deviceName;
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

/// What using the network the app's traffic goes through costs the user.
enum NetworkCost {
  /// Wi-Fi or another network the phone does not count as metered.
  unmetered,

  /// Mobile data, or a network the user or the carrier marked as metered.
  metered,

  /// The phone did not say: no network, or the query failed.
  unknown,
}

/// Dart side of the native audio, device and local network services (see
/// `MainActivity.kt`).
///
/// Audio is float32 little-endian mono PCM in both directions.
class NativeBridge implements AudioPort, LinkDiscovery {
  /// Creates a bridge; the channels default to the ones the platform registers.
  NativeBridge({
    MethodChannel? method,
    EventChannel? mic,
    EventChannel? import,
    EventChannel? link,
    EventChannel? route,
    EventChannel? focus,
    EventChannel? memory,
  }) : _method = method ?? const MethodChannel('tradai/native'),
       _mic = mic ?? const EventChannel('tradai/mic'),
       _import = import ?? const EventChannel('tradai/import'),
       _link = link ?? const EventChannel('tradai/link'),
       _route = route ?? const EventChannel('tradai/route'),
       _focus = focus ?? const EventChannel('tradai/focus'),
       _memory = memory ?? const EventChannel('tradai/memory');

  /// The bridge used by the app.
  static final NativeBridge instance = NativeBridge();

  final MethodChannel _method;
  final EventChannel _mic;
  final EventChannel _import;
  final EventChannel _link;
  final EventChannel _route;
  final EventChannel _focus;
  final EventChannel _memory;

  /// Asks for the microphone (and notification) permission and returns whether the microphone is
  /// allowed.
  @override
  Future<bool> ensureMicPermission() async =>
      await _method.invokeMethod<bool>('ensureMicPermission') ?? false;

  @override
  Future<bool> microphoneRefusedForGood() async =>
      await _method.invokeMethod<bool>('microphoneRefusedForGood') ?? false;

  @override
  Future<void> openAppSettings() =>
      _method.invokeMethod<void>('openAppSettings');

  /// Low memory, as Android reports it or `MemoryWatch.kt` finds out.
  @override
  Stream<void> get lowMemory => _memory.receiveBroadcastStream();

  /// Whether the network the app's traffic uses (the one the process is bound
  /// to while the link screen is open, else the default one) is metered.
  ///
  /// Never throws: any failure, including a platform without this method, is
  /// [NetworkCost.unknown].
  Future<NetworkCost> networkCost() async {
    try {
      return switch (await _method.invokeMethod<bool>('isUnmetered')) {
        true => NetworkCost.unmetered,
        false => NetworkCost.metered,
        null => NetworkCost.unknown,
      };
    } on Object {
      return NetworkCost.unknown;
    }
  }

  /// Free bytes where the language packs are kept, or null when the phone does
  /// not say. Never throws, for the same reason as [networkCost].
  Future<int?> freeBytes() async {
    try {
      return await _method.invokeMethod<int>('freeBytes');
    } on Object {
      return null;
    }
  }

  /// Whether the running download goes on when the app leaves the screen: the
  /// system accepted the service of [showDownload].
  ValueListenable<bool> get downloadInBackground => _downloadInBackground;
  final ValueNotifier<bool> _downloadInBackground = ValueNotifier(false);
  bool _downloadShown = false;

  /// Shows a running download in a notification, whose foreground service keeps
  /// the app alive in the background; called again it changes the
  /// notification. [percent] is how much is done, and [active] is false while
  /// the download only waits for a connection.
  ///
  /// Never throws: without the service a download still runs while the app is
  /// open.
  Future<void> showDownload({
    required String title,
    required String text,
    required int percent,
    required bool active,
  }) async {
    _downloadShown = true;
    bool accepted;
    try {
      accepted =
          await _method.invokeMethod<bool>('showDownload', {
            'title': title,
            'text': text,
            'percent': percent,
            'active': active,
          }) ??
          false;
    } on Object {
      accepted = false;
    }
    // The answer may come after the end.
    _downloadInBackground.value = accepted && _downloadShown;
  }

  /// The download ended. With a [title] and a [text] a notification stays
  /// that says how, for a person who left the app. Never throws.
  Future<void> endDownload({String? title, String? text}) async {
    _downloadShown = false;
    _downloadInBackground.value = false;
    try {
      await _method.invokeMethod<void>('endDownload', {
        'title': title,
        'text': text,
      });
    } on Object {
      // Nothing was shown.
    }
  }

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

  /// Stops microphone capture and keeps the foreground service, so capture can go on from the
  /// background.
  @override
  Future<void> pauseCapture() => _method.invokeMethod<void>('pauseCapture');

  /// Asks for audio focus (see `AudioFocus.kt`).
  @override
  Future<AudioFocus> requestFocus() async =>
      _audioFocus(await _method.invokeMethod<String>('requestAudioFocus'));

  @override
  Future<void> abandonFocus() =>
      _method.invokeMethod<void>('abandonAudioFocus');

  @override
  Stream<AudioFocus> get focusChanges =>
      _focus.receiveBroadcastStream().map(_audioFocus);

  static AudioFocus _audioFocus(Object? name) => switch (name) {
    'paused' => AudioFocus.paused,
    'lost' => AudioFocus.lost,
    _ => AudioFocus.held,
  };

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
  /// running, `IMPORT_NO_PICKER` when the phone cannot choose a folder, `IMPORT_NO_PACKS` when the
  /// folder has no packs, `IMPORT_NO_SPACE` when the phone is full and `IMPORT_FAILED` when copying
  /// fails for another reason.
  Future<ImportResult?> importPacks() async {
    final map = await _method.invokeMapMethod<Object?, Object?>('importPacks');
    return map == null ? null : ImportResult.fromMap(map);
  }

  /// Progress of a running [importPacks], a few times per second.
  Stream<ImportProgress> get importProgress => _import
      .receiveBroadcastStream()
      .map((event) => ImportProgress.fromMap(event as Map<Object?, Object?>));

  /// Where speech is heard: the current output first, then each change.
  @override
  Stream<AudioRoute> get routes => _route.receiveBroadcastStream().map((event) {
    final map = event is Map ? event : const <Object?, Object?>{};
    return AudioRoute(
      headphones: map['headphones'] == true,
      name: switch (map['name']) {
        final String name => name,
        _ => '',
      },
    );
  });

  /// With headphones the microphone stays on while the app speaks.
  @override
  Future<void> setFullDuplex(bool on) =>
      _method.invokeMethod<void>('setFullDuplex', {'on': on});

  /// Announces this phone on the local network (DNS-SD).
  @override
  Future<void> advertise(LinkAdvert advert) =>
      _method.invokeMethod<void>('linkAdvertise', {
        'name': 'Tradai ${advert.identity.id}',
        'port': advert.port,
        'attributes': advert.attributes,
      });

  @override
  Future<void> stopAdvertising() =>
      _method.invokeMethod<void>('linkStopAdvertising');

  /// The other phones on the local network; listening starts the search,
  /// cancelling stops it. A service that is not described in full is
  /// skipped: anything on the network can announce itself.
  @override
  Stream<DiscoveryEvent> browse() => _link
      .receiveBroadcastStream()
      .map(_discoveryEvent)
      .where((event) => event != null)
      .cast<DiscoveryEvent>();

  static DiscoveryEvent? _discoveryEvent(Object? event) {
    if (event is! Map) return null;
    final key = event['key'];
    if (key is! String) return null;
    if (event['event'] == 'lost') return ServiceLost(key);
    final host = event['host'];
    final port = event['port'];
    final attributes = event['attributes'];
    if (event['event'] != 'found' ||
        host is! String ||
        port is! int ||
        attributes is! Map) {
      return null;
    }
    return ServiceFound(
      DiscoveredService(
        key: key,
        host: host,
        port: port,
        attributes: {
          for (final MapEntry(:key, :value) in attributes.entries)
            if (key is String) key: value is String ? value : '',
        },
      ),
    );
  }

  /// The Wi-Fi router's address: a phone sharing its hotspot is the router
  /// of the phones connected to it.
  @override
  Future<String?> gateway() => _method.invokeMethod<String>('linkGateway');

  /// Keeps Wi-Fi awake and fast while linked, and makes sure the link uses
  /// Wi-Fi even when the phone's default network is mobile data.
  @override
  Future<void> setActive(bool active) =>
      _method.invokeMethod<void>('linkSetActive', {'on': active});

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
