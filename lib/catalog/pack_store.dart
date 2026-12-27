import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../core/download/downloader.dart';
import 'catalog.dart';
import 'pack_installer.dart';
import 'time_left.dart';

export '../core/download/downloader.dart' show DownloadFailure;
export 'pack_installer.dart' show InstallNeeds, InstallStage;

/// A pack folder on disk that the catalog no longer offers.
class ObsoletePack {
  /// Creates an [ObsoletePack].
  const ObsoletePack(this.id, this.bytes);

  /// Name of the folder in the packs folder, the id the pack once had.
  final String id;

  /// Bytes used on disk.
  final int bytes;
}

/// What the running download of packs has got to.
class PackDownload {
  /// Creates a state of the download.
  const PackDownload({
    required this.packs,
    required this.current,
    required this.stage,
    required this.received,
    required this.total,
    required this.fraction,
    this.timeLeft,
    this.waitingFor,
  });

  /// The packs it installs, in order. Those that are done count as installed.
  final List<ModelPack> packs;

  /// Id of the pack being installed.
  final String current;

  /// What is being done.
  final InstallStage stage;

  /// Bytes downloaded, those of earlier attempts included.
  final int received;

  /// Bytes of all its downloads.
  final int total;

  /// How much of the whole work is done, unpacking included, from 0 to 1.
  final double fraction;

  /// The time it still takes, or null while that is not known.
  final Duration? timeLeft;

  /// What it waits for when [stage] is [InstallStage.waiting].
  final DownloadFailure? waitingFor;
}

/// Installed packs and the download of others, for the UI.
///
/// Wraps a [PackInstaller]. One download runs at a time. Listeners are told
/// about every change at once, and about its progress at most five times per
/// second.
class PackStore extends ChangeNotifier {
  /// Creates a store for packs in [packsDir]. Call [load] before use.
  PackStore(String packsDir, {PackInstaller? installer})
    : _installer = installer ?? PackInstaller(packsDir);

  static const _notifyInterval = Duration(milliseconds: 200);

  final PackInstaller _installer;
  final Set<String> _installed = {};
  List<ObsoletePack> _obsolete = const [];
  final Map<String, int> _diskUsage = {};
  PackDownload? _download;
  DownloadFailure? _failure;
  CancelSignal? _cancel;
  DownloadPause? _pause;
  Future<void> _running = Future.value();
  final Stopwatch _clock = Stopwatch()..start();
  Timer? _notifyLater;
  Duration _lastNotify = -_notifyInterval;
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
    _diskUsage.clear();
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

  /// The running download, or null.
  PackDownload? get download => _download;

  /// Whether a download is running.
  bool get busy => _download != null;

  /// Why the last download stopped, until another begins; null when it was
  /// finished or cancelled.
  DownloadFailure? get failure => _failure;

  /// Folder of the pack [id].
  String dirOf(String id) => _installer.dirOf(id);

  /// Bytes used on disk by the pack [id], an unfinished download included.
  int diskUsage(String id) => _diskUsage[id] ??= _installer.diskUsage(id);

  /// The packs of [packs] that are not installed.
  List<ModelPack> missing(List<ModelPack> packs) => [
    for (final p in packs)
      if (!isInstalled(p.id)) p,
  ];

  /// What installing [packs] still takes.
  InstallNeeds needs(List<ModelPack> packs) => _installer.needs(missing(packs));

  /// Installs [pack]; see [installAll].
  Future<void> install(ModelPack pack) => installAll([pack]);

  /// Installs the packs of [packs] one after the other, skipping installed
  /// ones and stopping at the first failure or at [cancel]. Failures are not
  /// thrown; read them with [failure]. Does nothing while another download
  /// runs.
  Future<void> installAll(List<ModelPack> packs) async {
    if (busy) return;
    final wanted = missing(packs);
    if (wanted.isEmpty) return;
    await (_running = _installAll(wanted));
  }

  Future<void> _installAll(List<ModelPack> packs) async {
    final cancel = _cancel = CancelSignal();
    final timeLeft = TimeLeft();
    final total = packs.fold(0, (sum, p) => sum + p.downloadBytes);
    final unpackTotal = packs.fold(
      0,
      (sum, p) => sum + PackInstaller.unpackBytes(p),
    );
    // What each pack has on the phone from earlier attempts: it counts as
    // received from the start, so the bar never goes back.
    final there = {
      for (final p in packs)
        p.id: p.downloadBytes - _installer.needs([p]).download,
    };
    var doneBytes = 0;
    var doneUnpacked = 0;

    void show(InstallProgress p) {
      if (p.pause?.failure == DownloadFailure.damaged) there[p.packId] = 0;
      final waiting = there.entries.where((e) => e.key != p.packId);
      final received =
          doneBytes +
          math.max<int>(p.received, there[p.packId]!) +
          waiting.fold<int>(0, (sum, e) => sum + e.value);
      final unpacked = doneUnpacked + p.unpacked;
      _pause = p.pause;
      switch (p.stage) {
        case InstallStage.downloading:
          timeLeft.downloaded(received, _clock.elapsed);
        case InstallStage.unpacking:
          timeLeft.unpacked(unpacked, _clock.elapsed);
        case InstallStage.waiting || InstallStage.checking:
          timeLeft.waiting();
      }
      _download = PackDownload(
        packs: packs,
        current: p.packId,
        stage: p.stage,
        received: received,
        total: total,
        fraction: (received + unpacked) / (total + unpackTotal),
        timeLeft: timeLeft.estimate(
          download: total - received,
          unpack: unpackTotal - unpacked,
        ),
        waitingFor: p.pause?.failure,
      );
      _notify(throttled: true);
    }

    _failure = null;
    show(
      InstallProgress(
        packId: packs.first.id,
        stage: InstallStage.downloading,
        received: 0,
        total: total,
      ),
    );
    _notify();
    try {
      for (final pack in packs) {
        await _installer.install(pack, cancel: cancel, onProgress: show);
        there.remove(pack.id);
        doneBytes += pack.downloadBytes;
        doneUnpacked += PackInstaller.unpackBytes(pack);
        _installed.add(pack.id);
        _diskUsage.remove(pack.id);
      }
    } on DownloadCancelled {
      // Asked for; what arrived stays for the next time.
    } on DownloadException catch (e) {
      debugPrint('$e');
      _failure = e.failure;
    } on Object catch (e) {
      debugPrint('Installing packs failed: $e');
      _failure = DownloadFailure.storage;
    } finally {
      for (final pack in packs) {
        _diskUsage.remove(pack.id);
      }
      _download = null;
      _cancel = null;
      _pause = null;
      _notify();
    }
  }

  /// Stops the download; what arrived is kept and the next one goes on from
  /// there.
  void cancel() => _cancel?.cancel();

  /// Tries again now instead of waiting for the end of the pause.
  void retryNow() => _pause?.resume();

  /// Deletes the pack [id] and what is there of its download, which is
  /// stopped first when it is running.
  Future<void> remove(String id) async {
    if (_download?.packs.any((p) => p.id == id && !isInstalled(id)) ?? false) {
      cancel();
      await _running;
    }
    await _installer.remove(id);
    _installed.remove(id);
    _diskUsage.remove(id);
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

  /// Tells the listeners, now or, when [throttled] and they just heard, at the
  /// end of the interval: the last state always arrives.
  void _notify({bool throttled = false}) {
    if (_disposed) return;
    final wait = _notifyInterval - (_clock.elapsed - _lastNotify);
    if (throttled && wait > Duration.zero) {
      _notifyLater ??= Timer(wait, _notify);
      return;
    }
    _notifyLater?.cancel();
    _notifyLater = null;
    _lastNotify = _clock.elapsed;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _notifyLater?.cancel();
    cancel();
    super.dispose();
  }
}
