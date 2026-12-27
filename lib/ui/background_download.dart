/// Keeps a download of packs going while the app is in the background
/// (decision 0049).
library;

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../catalog/catalog.dart';
import '../catalog/pack_store.dart';
import '../core/platform/native_bridge.dart';
import 'download_texts.dart';
import 'strings/app_strings.dart';

/// Shows the running download of a [PackStore] in a notification of the
/// system, whose service keeps the app alive in the background, and says how
/// it ended when the person is elsewhere.
class BackgroundDownload {
  /// Creates it for the download of [packs] that [store] is about to run;
  /// the notification is in the language of [strings].
  BackgroundDownload({
    required this._store,
    required this._packs,
    required this._bridge,
    required this._strings,
  });

  /// Least time between two changes of the notification: Android drops
  /// updates that come faster than it likes.
  static const _interval = Duration(seconds: 1);

  final PackStore _store;
  final List<ModelPack> _packs;
  final NativeBridge _bridge;
  final AppStrings _strings;
  Timer? _pause;
  String? _shown;

  /// Runs [download] with the notification around it.
  Future<void> during(Future<void> Function() download) async {
    _store.addListener(_update);
    try {
      await download();
    } finally {
      _store.removeListener(_update);
      _pause?.cancel();
      await _end();
    }
  }

  void _update() {
    if (_pause != null) return;
    final download = _store.download;
    if (download == null) return;
    final text = progressText(_strings, download);
    final percent = (download.fraction * 100).floor();
    final active = download.stage != InstallStage.waiting;
    final state = '$text $percent $active';
    if (state == _shown) return;
    _shown = state;
    unawaited(
      _bridge.showDownload(
        title: _strings.downloadingLanguages,
        text: text,
        percent: percent,
        active: active,
      ),
    );
    _pause = Timer(_interval, () {
      _pause = null;
      _update();
    });
  }

  Future<void> _end() {
    final String? result;
    if (_store.failure case final failure?) {
      result = failureText(_strings, failure);
    } else if (_store.missing(_packs).isEmpty) {
      result = _strings.readyOffline;
    } else {
      // Paused by the person, who knows.
      result = null;
    }
    final away = switch (WidgetsBinding.instance.lifecycleState) {
      AppLifecycleState.hidden ||
      AppLifecycleState.paused ||
      AppLifecycleState.detached => true,
      _ => false,
    };
    return away && result != null
        ? _bridge.endDownload(title: _strings.languagePacks, text: result)
        : _bridge.endDownload();
  }
}
