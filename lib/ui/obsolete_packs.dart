/// Pack folders an earlier version of the app left on the phone.
library;

import 'package:material_ui/material_ui.dart';

import '../catalog/pack_store.dart';

/// The words of this section, all in one place so they can be translated.
class ObsoletePacksStrings {
  const ObsoletePacksStrings._();

  /// Heading of the section.
  static const title = 'No longer used';

  /// What the packs in the section are.
  static const explanation =
      'These packs come from an earlier version of the app and nothing uses '
      'them any more. Deleting them frees space.';

  /// Tooltip of the button that deletes one pack.
  static const delete = 'Delete';

  /// Title of the confirmation for one pack; [id] is the pack's folder name.
  static String deleteTitle(String id) => 'Delete $id?';

  /// Text of the confirmation; [size] is like "60 MB".
  static String frees(String size) => 'This frees $size.';

  /// Label of the button that deletes every pack of the section.
  static String removeAll(String size) => 'Remove all (frees $size)';

  /// Title of the confirmation for all of them.
  static const removeAllTitle = 'Remove all unused packs?';

  /// Button that gives up.
  static const cancel = 'Cancel';
}

/// The "No longer used" section of the packs screen: the pack folders that
/// the catalog no longer offers, each with its disk use and a delete button,
/// and one button for all. Nothing is deleted without a tap.
///
/// Shows nothing when [store] has no obsolete packs. [formatBytes] writes a
/// size for display.
class ObsoletePacksSection extends StatelessWidget {
  /// Creates the section.
  const ObsoletePacksSection({
    super.key,
    required this.store,
    required this.formatBytes,
  });

  /// The store that lists and deletes the packs.
  final PackStore store;

  /// Writes a number of bytes for display, for example "60 MB".
  final String Function(int bytes) formatBytes;

  @override
  Widget build(BuildContext context) {
    final obsolete = store.obsolete;
    if (obsolete.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
          child: Text(
            ObsoletePacksStrings.title,
            style: theme.textTheme.titleMedium,
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Text(
            ObsoletePacksStrings.explanation,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        for (final pack in obsolete)
          ListTile(
            leading: const Icon(Icons.folder_off_outlined),
            title: Text(pack.id),
            subtitle: Text(formatBytes(pack.bytes)),
            trailing: IconButton(
              tooltip: ObsoletePacksStrings.delete,
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _confirm(
                context,
                title: ObsoletePacksStrings.deleteTitle(pack.id),
                bytes: pack.bytes,
                remove: () => store.removeObsolete(pack.id),
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              icon: const Icon(Icons.delete_sweep_outlined),
              label: Text(
                ObsoletePacksStrings.removeAll(
                  formatBytes(store.obsoleteBytes),
                ),
              ),
              onPressed: () => _confirm(
                context,
                title: ObsoletePacksStrings.removeAllTitle,
                bytes: store.obsoleteBytes,
                remove: store.removeAllObsolete,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _confirm(
    BuildContext context, {
    required String title,
    required int bytes,
    required Future<void> Function() remove,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(ObsoletePacksStrings.frees(formatBytes(bytes))),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text(ObsoletePacksStrings.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text(ObsoletePacksStrings.delete),
          ),
        ],
      ),
    );
    if (confirmed ?? false) await remove();
  }
}
