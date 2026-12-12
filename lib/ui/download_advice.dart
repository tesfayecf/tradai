/// Advice before a large download: use Wi-Fi, not mobile data.
library;

import 'package:material_ui/material_ui.dart';

import '../core/platform/native_bridge.dart';
import 'strings/app_strings.dart';

/// A download of at least this many bytes (50 MB) counts as large: on a
/// network that is not known to be unmetered the user is advised to use
/// Wi-Fi first. Most single packs (a voice, a recognizer) are below it; a
/// language pair's packs together are far above it.
const largeDownloadBytes = 50 * 1000000;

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
