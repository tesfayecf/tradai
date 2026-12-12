/// Advice before a large download: use Wi-Fi, not mobile data.
library;

import 'package:material_ui/material_ui.dart';

import '../core/platform/native_bridge.dart';

/// A download of at least this many bytes (50 MB) counts as large: on a
/// network that is not known to be unmetered the user is advised to use
/// Wi-Fi first. Most single packs (a voice, a recognizer) are below it; a
/// language pair's packs together are far above it.
const largeDownloadBytes = 50 * 1000000;

/// The words of the advice, all in one place so they can be translated.
class DownloadAdviceStrings {
  const DownloadAdviceStrings._();

  /// Title of the warning when the network is metered.
  static const title = 'Large download';

  /// Body of the warning when the network is metered; [size] is like "412 MB".
  static String metered(String size) =>
      'This is about $size. Use Wi-Fi to avoid mobile data charges.';

  /// Advice shown without asking when the phone cannot say what the network
  /// costs.
  static String unknown(String size) =>
      'This is about $size. Wi-Fi is recommended if your mobile data is '
      'limited.';

  /// Button that starts the download despite the warning.
  static const downloadAnyway = 'Download anyway';

  /// Button that gives up.
  static const cancel = 'Cancel';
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
  switch (cost) {
    case NetworkCost.unmetered:
      return true;
    case NetworkCost.unknown:
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(DownloadAdviceStrings.unknown(size))),
      );
      return true;
    case NetworkCost.metered:
      final proceed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text(DownloadAdviceStrings.title),
          content: Text(DownloadAdviceStrings.metered(size)),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text(DownloadAdviceStrings.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text(DownloadAdviceStrings.downloadAnyway),
            ),
          ],
        ),
      );
      return proceed ?? false;
  }
}
