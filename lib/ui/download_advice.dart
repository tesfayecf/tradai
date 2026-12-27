/// What the person is told before a download starts: whether the phone has
/// room for it, and to use Wi-Fi rather than mobile data.
library;

import 'package:material_ui/material_ui.dart';

import '../catalog/catalog.dart';
import '../catalog/pack_store.dart';
import '../core/platform/native_bridge.dart';
import 'pack_names.dart';
import 'strings/app_strings.dart';

/// A download of at least this many bytes (50 MB) counts as large: on a
/// network that is not known to be unmetered the user is advised to use
/// Wi-Fi first. Most single packs (a voice, a recognizer) are below it; a
/// language pair's packs together are far above it.
const largeDownloadBytes = 50 * 1000000;

/// Free space a download leaves on the phone (20 MB), so that the last byte
/// of it does not stop everything else.
const spaceReserveBytes = 20 * 1000000;

/// Downloads the packs of [packs] that are missing, after the checks of this
/// file. Does nothing when the person decides against it.
Future<void> startDownload(
  BuildContext context, {
  required NativeBridge bridge,
  required PackStore store,
  required List<ModelPack> packs,
}) async {
  final needs = store.needs(packs);
  if (!await hasRoomFor(context, bridge: bridge, bytes: needs.space)) return;
  if (!context.mounted) return;
  final go = await confirmLargeDownload(
    context,
    bridge: bridge,
    bytes: needs.download,
    size: megabytes(needs.download),
  );
  if (go) await store.installAll(packs);
}

/// Whether the phone has [bytes] free. When it has not, says how much is
/// missing. When the phone does not know, the answer is yes: a download is
/// never blocked by a failed query, and running out later is told too.
Future<bool> hasRoomFor(
  BuildContext context, {
  required NativeBridge bridge,
  required int bytes,
}) async {
  final free = await bridge.freeBytes();
  final needed = bytes + spaceReserveBytes;
  if (free == null || free >= needed) return true;
  if (!context.mounted) return false;
  await showDialog<void>(
    context: context,
    builder: (context) {
      final strings = AppStrings.of(context);
      return AlertDialog(
        icon: const Icon(Icons.sd_card_alert_outlined),
        title: Text(strings.noSpaceTitle),
        content: Text(
          strings.noSpaceBody(megabytes(needed), megabytes(needed - free)),
        ),
        scrollable: true,
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(strings.dismiss),
          ),
        ],
      );
    },
  );
  return false;
}

/// Decides whether a download of [bytes] (shown as [size]) may start.
///
/// Below [largeDownloadBytes], or on an unmetered network, it returns true
/// at once. On a metered network it asks, and returns what the user chose.
/// When the phone cannot say (network unknown, query failed) it never blocks:
/// it shows the softer advice as a message and returns true.
Future<bool> confirmLargeDownload(
  BuildContext context, {
  required NativeBridge bridge,
  required int bytes,
  required String size,
}) async {
  if (bytes < largeDownloadBytes) return true;
  final cost = await bridge.networkCost();
  if (!context.mounted) return false;
  final strings = AppStrings.of(context);
  switch (cost) {
    case NetworkCost.unmetered:
      return true;
    case NetworkCost.unknown:
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(strings.largeDownloadUnknown(size))),
      );
      return true;
    case NetworkCost.metered:
      final proceed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(strings.largeDownloadTitle),
          content: Text(strings.largeDownloadMetered(size)),
          scrollable: true,
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(strings.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(strings.downloadAnyway),
            ),
          ],
        ),
      );
      return proceed ?? false;
  }
}

/// What a download that stopped for [failure] tells the person.
String failureText(AppStrings strings, DownloadFailure failure) =>
    switch (failure) {
      DownloadFailure.network || DownloadFailure.server => strings.failedServer,
      DownloadFailure.unavailable => strings.failedUnavailable,
      DownloadFailure.damaged => strings.failedDamaged,
      DownloadFailure.noSpace => strings.failedNoSpace,
      DownloadFailure.storage => strings.failedStorage,
    };

/// What a download that waits to try again tells the person.
String waitingText(AppStrings strings, DownloadFailure failure) =>
    switch (failure) {
      DownloadFailure.network => strings.waitingForNetwork,
      DownloadFailure.damaged => strings.waitingDamaged,
      _ => strings.waitingForServer,
    };
