/// Downloading, listing and deleting language packs.
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/services.dart';
import '../catalog/catalog.dart';
import '../catalog/pack_store.dart';
import '../core/platform/native_bridge.dart';
import 'download_advice.dart';
import 'obsolete_packs.dart';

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
    final bridge = this.bridge ?? NativeBridge.instance;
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
            padding: const EdgeInsets.fromLTRB(0, 8, 0, 24),
            children: [
              // What this conversation needs, and the one action that gets
              // it, first.
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Needed for $top ↔ $bottom',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          missing.isEmpty
                              ? 'Ready to use offline.'
                              : '${missing.length} of ${required.length} '
                                    'packs to download '
                                    '(${megabytes(missingBytes)} in all).',
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: FilledButton.icon(
                                icon: Icon(
                                  missing.isEmpty
                                      ? Icons.check
                                      : Icons.download,
                                ),
                                label: Text(
                                  missing.isEmpty
                                      ? 'All installed'
                                      : 'Download all '
                                            '(${megabytes(missingBytes)})',
                                ),
                                onPressed: missing.isEmpty || store.busy
                                    ? null
                                    : () => _confirmThen(
                                        context,
                                        bridge,
                                        missingBytes,
                                        () => store.installAll(required),
                                      ),
                              ),
                            ),
                            if (store.busy) ...[
                              const SizedBox(width: 8),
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
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              for (final pack in required)
                _PackTile(
                  pack: pack,
                  store: store,
                  bridge: bridge,
                  enabled: true,
                ),
              ExpansionTile(
                title: const Text('All packs'),
                shape: const Border(),
                collapsedShape: const Border(),
                children: [
                  for (final pack in Catalog.packs.values)
                    _PackTile(
                      pack: pack,
                      store: store,
                      bridge: bridge,
                      enabled:
                          !pack.highTierOnly ||
                          services.tier == DeviceTier.high,
                    ),
                ],
              ),
              ObsoletePacksSection(store: store, formatBytes: megabytes),
              _InfoCard(bridge: bridge),
            ],
          );
        },
      ),
    );
  }
}

/// Advises Wi-Fi before a large download of [bytes], then runs [start]
/// unless the user cancels.
Future<void> _confirmThen(
  BuildContext context,
  NativeBridge bridge,
  int bytes,
  Future<void> Function() start,
) async {
  final go = await confirmLargeDownload(
    context,
    bridge: bridge,
    bytes: bytes,
    size: megabytes(bytes),
  );
  if (go) await start();
}

class _PackTile extends StatelessWidget {
  const _PackTile({
    required this.pack,
    required this.store,
    required this.bridge,
    required this.enabled,
  });

  final ModelPack pack;
  final PackStore store;
  final NativeBridge bridge;
  final bool enabled;

  static IconData _iconOf(PackKind kind) => switch (kind) {
    PackKind.vad => Icons.graphic_eq,
    PackKind.asr => Icons.mic_none,
    PackKind.translation => Icons.translate,
    PackKind.voice => Icons.record_voice_over_outlined,
    PackKind.punctuation => Icons.short_text,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final installed = store.isInstalled(pack.id);
    final progress = store.progressOf(pack.id);
    final error = installed ? null : store.errorOf(pack.id);
    final details = [
      megabytes(pack.downloadBytes),
      if (pack.highTierOnly) '6 GB+ phones',
    ].join(' · ');
    final Widget subtitle;
    if (progress != null) {
      final percent = (progress.fraction * 100).round();
      final extracting = progress.stage == 'extract';
      subtitle = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(extracting ? 'Extracting…' : 'Downloading… $percent %'),
          const SizedBox(height: 6),
          LinearProgressIndicator(
            value: extracting ? null : progress.fraction,
            borderRadius: BorderRadius.circular(2),
          ),
        ],
      );
    } else {
      subtitle = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(details),
              if (installed) ...[
                const Text(' · '),
                Text('Installed', style: TextStyle(color: scheme.primary)),
              ],
            ],
          ),
          if (error != null) Text(error, style: TextStyle(color: scheme.error)),
        ],
      );
    }
    return ListTile(
      enabled: enabled,
      leading: Icon(_iconOf(pack.kind)),
      title: Text(pack.title),
      subtitle: subtitle,
      trailing: installed
          ? IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _confirmDelete(context),
            )
          : progress == null && enabled
          ? IconButton(
              tooltip: error != null ? 'Try again' : 'Download',
              icon: Icon(error != null ? Icons.refresh : Icons.download),
              onPressed: store.busy
                  ? null
                  : () => _confirmThen(
                      context,
                      bridge,
                      pack.downloadBytes,
                      () => store.install(pack),
                    ),
            )
          : null,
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
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Without internet', style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              Text(
                'On a computer, prepare a packs folder with '
                'tool/fetch_packs.dart (see the README) and copy it to this '
                'phone, for example into Download. Then import it here.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              _ImportButton(bridge: bridge),
            ],
          ),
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
