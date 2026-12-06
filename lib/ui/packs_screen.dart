/// Downloading, listing and deleting language packs.
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/services.dart';
import '../catalog/catalog.dart';
import '../catalog/pack_store.dart';
import '../core/platform/native_bridge.dart';

/// The size of [bytes] in megabytes, rounded up, for display.
String megabytes(int bytes) => '${(bytes / 1000000).ceil()} MB';

/// Lists the packs the current languages need and every pack there is.
class PacksScreen extends StatelessWidget {
  /// Creates the screen; [bridge] defaults to [NativeBridge.instance].
  const PacksScreen({super.key, this.bridge});

  /// The platform services that import packs from a folder.
  final NativeBridge? bridge;

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final store = services.packs;
    return Scaffold(
      appBar: AppBar(title: const Text('Language packs')),
      body: ListenableBuilder(
        listenable: Listenable.merge([
          store,
          services.controller,
          services.settings,
        ]),
        builder: (context, _) {
          final required = services.controller.requiredPacks();
          final settings = services.settings.value;
          final top = Catalog.language(settings.topLanguage).englishName;
          final bottom = Catalog.language(settings.bottomLanguage).englishName;
          final missing = store.missing(required);
          final missingBytes = missing.fold(
            0,
            (sum, p) => sum + p.downloadBytes,
          );
          return ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              _SectionTitle('Needed for $top ↔ $bottom'),
              for (final pack in required)
                _PackTile(pack: pack, store: store, enabled: true),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        icon: Icon(
                          missing.isEmpty ? Icons.check : Icons.download,
                        ),
                        label: Text(
                          missing.isEmpty
                              ? 'All installed'
                              : 'Download all (${megabytes(missingBytes)})',
                        ),
                        onPressed: missing.isEmpty || store.busy
                            ? null
                            : () => store.installAll(required),
                      ),
                    ),
                    if (store.busy) ...[
                      const SizedBox(width: 12),
                      OutlinedButton(
                        onPressed: () {
                          for (final id in Catalog.packs.keys) {
                            store.cancel(id);
                          }
                        },
                        child: const Text('Cancel'),
                      ),
                    ],
                  ],
                ),
              ),
              ExpansionTile(
                title: const Text('All packs'),
                children: [
                  for (final pack in Catalog.packs.values)
                    _PackTile(
                      pack: pack,
                      store: store,
                      enabled:
                          !pack.highTierOnly ||
                          services.tier == DeviceTier.high,
                    ),
                ],
              ),
              _InfoCard(bridge: bridge ?? NativeBridge.instance),
            ],
          );
        },
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );
}

class _PackTile extends StatelessWidget {
  const _PackTile({
    required this.pack,
    required this.store,
    required this.enabled,
  });

  final ModelPack pack;
  final PackStore store;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final installed = store.isInstalled(pack.id);
    final progress = store.progressOf(pack.id);
    final error = store.errorOf(pack.id);
    final size = megabytes(pack.downloadBytes);
    final Widget status;
    if (installed) {
      status = const Chip(
        avatar: Icon(Icons.check_circle_outline, size: 18),
        label: Text('Installed'),
      );
    } else if (progress != null) {
      final percent = (progress.fraction * 100).round();
      status = Chip(
        label: Text(
          progress.stage == 'extract' ? 'Extracting' : 'Downloading $percent %',
        ),
      );
    } else if (error != null) {
      status = Chip(
        avatar: Icon(Icons.error_outline, size: 18, color: scheme.error),
        label: const Text('Error'),
      );
    } else {
      status = const SizedBox.shrink();
    }
    return ListTile(
      enabled: enabled,
      title: Text(pack.title),
      subtitle: Text(
        [
          size,
          if (pack.highTierOnly) '6 GB+ phones',
          if (error != null && !installed) error,
        ].join(' · '),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          status,
          if (installed)
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _confirmDelete(context),
            )
          else if (progress == null && enabled)
            IconButton(
              tooltip: 'Download',
              icon: const Icon(Icons.download),
              onPressed: store.busy ? null : () => store.install(pack),
            ),
        ],
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete ${pack.title}?'),
        content: Text('This frees ${megabytes(store.diskUsage(pack.id))}.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed ?? false) await store.remove(pack.id);
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.bridge});

  final NativeBridge bridge;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.all(16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Without internet', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            const Text(
              'Prepare a packs folder on a computer with tool/fetch_packs.dart '
              'and copy it to this phone, for example by USB file transfer '
              'into Download. Then tap "Import from a folder" and pick it.',
            ),
            const SizedBox(height: 12),
            _ImportButton(bridge: bridge),
          ],
        ),
      ),
    );
  }
}

class _ImportButton extends StatefulWidget {
  const _ImportButton({required this.bridge});

  final NativeBridge bridge;

  @override
  State<_ImportButton> createState() => _ImportButtonState();
}

class _ImportButtonState extends State<_ImportButton> {
  bool _importing = false;
  int _copiedBytes = 0;

  Future<void> _import() async {
    final messenger = ScaffoldMessenger.of(context);
    final store = AppScope.of(context).packs;
    setState(() {
      _importing = true;
      _copiedBytes = 0;
    });
    final progress = widget.bridge.importProgress.listen((p) {
      if (mounted) setState(() => _copiedBytes = p.bytes);
    });
    String? message;
    try {
      final result = await widget.bridge.importPacks();
      if (result != null) {
        message = result.packs == 1
            ? 'Imported 1 pack'
            : 'Imported ${result.packs} packs';
      }
    } on PlatformException catch (e) {
      message = 'Import failed: ${e.message ?? e.code}';
    } finally {
      unawaited(progress.cancel());
    }
    await store.load();
    if (mounted) setState(() => _importing = false);
    if (message != null) {
      messenger.showSnackBar(SnackBar(content: Text(message)));
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      OutlinedButton.icon(
        icon: const Icon(Icons.folder_open),
        label: const Text('Import from a folder'),
        onPressed: _importing ? null : _import,
      ),
      if (_importing)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text('Copying… ${megabytes(_copiedBytes)}'),
        ),
    ],
  );
}
