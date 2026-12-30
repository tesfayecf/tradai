import 'package:tradai/catalog/catalog.dart';
import 'package:tradai/catalog/pack_store.dart';

/// A [PackStore] whose download a test puts in any state.
class FakePackStore extends PackStore {
  /// Creates a store for the packs in [packsDir].
  FakePackStore(super.packsDir);

  PackDownload? _shown;
  DownloadFailure? _failed;

  /// What was asked of it: `installAll <count>`, `cancel` or `retryNow`.
  final List<String> calls = [];

  /// Shows a running [download], or why the last one stopped.
  void show({PackDownload? download, DownloadFailure? failure}) {
    _shown = download;
    _failed = failure;
    notifyListeners();
  }

  @override
  PackDownload? get download => _shown;

  @override
  bool get busy => _shown != null;

  @override
  DownloadFailure? get failure => _failed;

  @override
  Future<void> installAll(List<ModelPack> packs) async =>
      calls.add('installAll ${packs.length}');

  @override
  void cancel() => calls.add('cancel');

  @override
  void retryNow() => calls.add('retryNow');
}

/// A download of what Spanish and English need, at [received] of 515 MB.
PackDownload spanishDownload({
  int received = 212000000,
  InstallStage stage = InstallStage.downloading,
  Duration? timeLeft = const Duration(seconds: 165),
  DownloadFailure? waitingFor,
}) {
  final packs = Catalog.requiredPacks('es', 'en', useNemotron: false);
  final total = packs.fold(0, (sum, p) => sum + p.downloadBytes);
  return PackDownload(
    packs: packs,
    current: packs[2].id,
    stage: stage,
    received: received,
    total: total,
    fraction: received / total,
    timeLeft: timeLeft,
    waitingFor: waitingFor,
  );
}
