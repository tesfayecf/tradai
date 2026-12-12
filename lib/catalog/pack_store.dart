import 'package:flutter/foundation.dart';

import '../core/download/downloader.dart';
import 'catalog.dart';
import 'pack_installer.dart';

/// A pack folder on disk that the catalog no longer offers.
class ObsoletePack {
  /// Creates an [ObsoletePack].
  const ObsoletePack(this.id, this.bytes);

  /// Name of the folder in the packs folder, the id the pack once had.
  final String id;

  /// Bytes used on disk.
  final int bytes;
}

/// Installed packs and running installations, for the UI.
///
/// Wraps a [PackInstaller]. Listeners are told about every state change at
/// once, and about download progress at most five times per second.
class PackStore extends ChangeNotifier {
  /// Creates a store for packs in [packsDir]. Call [load] before use.
  PackStore(String packsDir, {PackInstaller? installer})
    : _installer = installer ?? PackInstaller(packsDir);

  final PackInstaller _installer;
  final Set<String> _installed = {};
  List<ObsoletePack> _obsolete = const [];
  final Map<String, InstallProgress> _progress = {};
  final Map<String, String> _errors = {};
  final Map<String, CancelSignal> _running = {};
  final Stopwatch _clock = Stopwatch()..start();
  int _lastNotify = -1000;
  bool _disposed = false;

  /// Reads which packs are installed from disk.
  Future<void> load() async {
    final found = <String>{
      for (final pack in Catalog.packs.values)
        if (_installer.isInstalled(pack)) pack.id,
    };
    _installed
      ..clear()
      ..addAll(found);
    _obsolete = [
      for (final name in _installer.installedFolderNames())
        if (!Catalog.packs.containsKey(name))
          ObsoletePack(name, _installer.diskUsage(name)),
    ];
    _notify();
  }

  /// Installed pack folders that are not in [Catalog.packs]: packs an earlier
  /// version offered and a later one replaced or dropped. Nothing uses them;
  /// the user decides whether to delete them ([removeObsolete]).
  List<ObsoletePack> get obsolete => _obsolete;

  /// Bytes the [obsolete] packs use together.
  int get obsoleteBytes => _obsolete.fold(0, (sum, p) => sum + p.bytes);

  /// Whether the pack [id] is installed.
  bool isInstalled(String id) => _installed.contains(id);

  /// Progress of the installation of [id], or null when none is running.
  InstallProgress? progressOf(String id) => _progress[id];

  /// The message of the last failed installation of [id], or null.
  String? errorOf(String id) => _errors[id];

  /// Whether an installation is running.
  bool get busy => _running.isNotEmpty;

  /// Folder of the pack [id].
  String dirOf(String id) => _installer.dirOf(id);

  /// Bytes used on disk by the pack [id].
  int diskUsage(String id) => _installer.diskUsage(id);

  /// The packs of [packs] that are not installed.
  List<ModelPack> missing(List<ModelPack> packs) => [
    for (final p in packs)
      if (!isInstalled(p.id)) p,
  ];

  /// Installs [pack]. Failures are not thrown; read them with [errorOf].
  /// Does nothing when the pack is installed or already being installed.
  Future<void> install(ModelPack pack) => _install(pack);

  /// Installs the packs of [packs] one after the other, skipping installed
  /// ones and stopping at the first error or cancellation.
  Future<void> installAll(List<ModelPack> packs) async {
    for (final pack in packs) {
      if (isInstalled(pack.id)) continue;
      if (!await _install(pack)) return;
    }
  }

  /// Stops the installation of [id]; downloaded bytes are kept for a resume.
  void cancel(String id) => _running[id]?.cancel();

  /// Deletes the pack [id].
  Future<void> remove(String id) async {
    _running[id]?.cancel();
    await _installer.remove(id);
    _installed.remove(id);
    _progress.remove(id);
    _errors.remove(id);
    _notify();
  }

  /// Deletes the obsolete pack [id]. Does nothing for an id that is not in
  /// [obsolete] or that the catalog offers, so a current pack is never
  /// deleted through this method.
  Future<void> removeObsolete(String id) async {
    if (Catalog.packs.containsKey(id)) return;
    if (!_obsolete.any((p) => p.id == id)) return;
    await _installer.remove(id);
    _obsolete = [
      for (final p in _obsolete)
        if (p.id != id) p,
    ];
    _notify();
  }

  /// Deletes every obsolete pack.
  Future<void> removeAllObsolete() async {
    for (final pack in List.of(_obsolete)) {
      await removeObsolete(pack.id);
    }
  }

  /// Returns whether the pack is installed afterwards.
  Future<bool> _install(ModelPack pack) async {
    final id = pack.id;
    if (isInstalled(id)) return true;
    if (_running.containsKey(id)) return false;
    final signal = CancelSignal();
    _running[id] = signal;
    _errors.remove(id);
    _notify();
    try {
      await _installer.install(
        pack,
        cancel: signal,
        onProgress: (p) {
          _progress[id] = p;
          _notify(throttled: true);
        },
      );
      _installed.add(id);
      return true;
    } on DownloadCancelled {
      return false;
    } on DownloadException catch (e) {
      _errors[id] = e.message;
      return false;
    } on Object catch (e) {
      _errors[id] = e.toString();
      return false;
    } finally {
      _running.remove(id);
      _progress.remove(id);
      _notify();
    }
  }

  void _notify({bool throttled = false}) {
    if (_disposed) return;
    final now = _clock.elapsedMilliseconds;
    if (throttled && now - _lastNotify < 200) return;
    _lastNotify = now;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    for (final signal in _running.values) {
      signal.cancel();
    }
    super.dispose();
  }
}
