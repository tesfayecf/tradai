/// The part of the packs screen behind "Details": every pack by language,
/// with its size, its technical name and a button to delete or download it.
library;

import 'package:material_ui/material_ui.dart';

import '../app/services.dart';
import '../catalog/catalog.dart';
import '../catalog/pack_store.dart';
import '../core/platform/native_bridge.dart';
import 'download_advice.dart';
import 'pack_names.dart';
import 'strings/app_strings.dart';

/// Every pack of the catalog, by language, folded together.
class PacksDetails extends StatelessWidget {
  /// Creates the section; the languages [first] stand at its top.
  const PacksDetails({
    super.key,
    required this.store,
    required this.bridge,
    required this.tier,
    required this.first,
  });

  /// The packs on the phone.
  final PackStore store;

  /// Asked for the free space and the cost of the network.
  final NativeBridge bridge;

  /// What the phone can run.
  final DeviceTier tier;

  /// Codes of the languages in use.
  final Iterable<String> first;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final groups = <String?, List<ModelPack>>{
      for (final code in {
        ...first,
        for (final language in Catalog.languages) language.code,
      })
        code: [],
      null: [],
    };
    for (final pack in Catalog.packs.values) {
      groups[languageOfPack(pack)]?.add(pack);
    }
    return ExpansionTile(
      title: Text(strings.details),
      subtitle: Text(strings.detailsHint),
      shape: const Border(),
      collapsedShape: const Border(),
      children: [
        for (final MapEntry(key: code, value: packs) in groups.entries)
          if (packs.isNotEmpty)
            _Group(
              title: code == null
                  ? strings.packsForAll
                  : languageTitle(strings, code),
              packs: packs,
              store: store,
              bridge: bridge,
              tier: tier,
            ),
      ],
    );
  }
}

/// The packs of one language.
class _Group extends StatelessWidget {
  const _Group({
    required this.title,
    required this.packs,
    required this.store,
    required this.bridge,
    required this.tier,
  });

  final String title;
  final List<ModelPack> packs;
  final PackStore store;
  final NativeBridge bridge;
  final DeviceTier tier;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final used = packs.fold(0, (sum, p) => sum + store.diskUsage(p.id));
        return ExpansionTile(
          title: Text(title),
          subtitle: Text(
            used == 0
                ? strings.notOnThisPhone
                : strings.onThisPhone(megabytes(used)),
          ),
          tilePadding: const EdgeInsets.only(left: 32, right: 16),
          childrenPadding: const EdgeInsets.only(left: 16, bottom: 8),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          shape: const Border(),
          collapsedShape: const Border(),
          children: [
            for (final pack in packs)
              _PackTile(
                pack: pack,
                name: packName(strings, pack),
                store: store,
                bridge: bridge,
                enabled: !pack.highTierOnly || tier == DeviceTier.high,
                onDelete: () => _confirmDelete(
                  context,
                  '$title: ${packName(strings, pack)}',
                  [pack],
                ),
              ),
            if (used > 0)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.delete_sweep_outlined),
                  label: Text(strings.removeAllObsolete(megabytes(used))),
                  onPressed: () => _confirmDelete(context, title, packs),
                ),
              ),
          ],
        );
      },
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    String name,
    List<ModelPack> packs,
  ) async {
    final bytes = packs.fold(0, (sum, p) => sum + store.diskUsage(p.id));
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        final strings = AppStrings.of(context);
        return AlertDialog(
          title: Text(strings.deleteTitle(name)),
          content: Text(strings.deleteFrees(megabytes(bytes))),
          scrollable: true,
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(strings.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(strings.delete),
            ),
          ],
        );
      },
    );
    if (!(confirmed ?? false)) return;
    for (final pack in packs) {
      if (store.isInstalled(pack.id) || store.diskUsage(pack.id) > 0) {
        await store.remove(pack.id);
      }
    }
  }
}

class _PackTile extends StatelessWidget {
  const _PackTile({
    required this.pack,
    required this.name,
    required this.store,
    required this.bridge,
    required this.enabled,
    required this.onDelete,
  });

  final ModelPack pack;
  final String name;
  final PackStore store;
  final NativeBridge bridge;
  final bool enabled;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final strings = AppStrings.of(context);
    final installed = store.isInstalled(pack.id);
    final Widget? action;
    if (installed) {
      action = IconButton(
        tooltip: strings.delete,
        icon: const Icon(Icons.delete_outline),
        onPressed: onDelete,
      );
    } else if (store.download?.current == pack.id) {
      action = SizedBox.square(
        dimension: 48,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: CircularProgressIndicator(
            strokeWidth: 2,
            semanticsLabel: strings.downloadingLanguages,
          ),
        ),
      );
    } else if (enabled) {
      action = IconButton(
        tooltip: strings.download,
        icon: const Icon(Icons.download),
        onPressed: store.busy
            ? null
            : () => startDownload(
                context,
                bridge: bridge,
                store: store,
                packs: [pack],
              ),
      );
    } else {
      action = null;
    }
    return ListTile(
      enabled: enabled,
      leading: Icon(packIcon(pack.kind)),
      title: Text(name),
      // One text, so that it wraps when it is large.
      subtitle: Text.rich(
        TextSpan(
          children: [
            TextSpan(text: megabytes(pack.downloadBytes)),
            if (pack.highTierOnly)
              TextSpan(text: ' · ${strings.phonesWithSixGb}'),
            if (installed) ...[
              const TextSpan(text: ' · '),
              TextSpan(
                text: strings.installed,
                style: TextStyle(color: scheme.primary),
              ),
            ],
            TextSpan(
              text: '\n${pack.id}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
      trailing: action,
    );
  }
}
