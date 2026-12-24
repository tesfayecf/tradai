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
import 'strings/app_strings.dart';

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
    final strings = AppStrings.of(context);
    final store = services.packs;
    final bridge = this.bridge ?? NativeBridge.instance;
    return Scaffold(
      appBar: AppBar(title: Text(strings.languagePacks)),
      body: ListenableBuilder(
        listenable: Listenable.merge([
          store,
          services.controller,
          services.settings,
        ]),
        builder: (context, _) {
          final required = services.controller.requiredPacks();
          final settings = services.settings.value;
          final top = strings.languageName(settings.topLanguage);
          final bottom = strings.languageName(settings.bottomLanguage);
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
                          services.controller.automatic
                              ? strings.neededForAutomatic
                              : strings.neededFor(top, bottom),
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          missing.isEmpty
                              ? strings.readyOffline
                              : strings.packsToDownload(
                                  missing.length,
                                  required.length,
                                  megabytes(missingBytes),
                                ),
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
                                      ? strings.allInstalled
                                      : strings.downloadAll(
                                          megabytes(missingBytes),
                                        ),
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
                                child: Text(strings.cancel),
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
                title: Text(strings.allPacks),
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
    PackKind.languageId => Icons.hearing,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final strings = AppStrings.of(context);
    final installed = store.isInstalled(pack.id);
    final progress = store.progressOf(pack.id);
    final error = installed ? null : store.errorOf(pack.id);
    final details = [
      megabytes(pack.downloadBytes),
      if (pack.highTierOnly) strings.phonesWithSixGb,
    ].join(' · ');
    final Widget subtitle;
    if (progress != null) {
      final percent = (progress.fraction * 100).round();
      final extracting = progress.stage == 'extract';
      subtitle = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(extracting ? strings.extracting : strings.downloading(percent)),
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
                Text(
                  strings.installed,
                  style: TextStyle(color: scheme.primary),
                ),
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
              tooltip: strings.delete,
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _confirmDelete(context),
            )
          : progress == null && enabled
          ? IconButton(
              tooltip: error != null ? strings.retry : strings.download,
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
    final strings = AppStrings.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(strings.deleteTitle(pack.title)),
        content: Text(strings.deleteFrees(megabytes(store.diskUsage(pack.id)))),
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
    final strings = AppStrings.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(strings.withoutInternet, style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              Text(
                strings.withoutInternetBody,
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
    final strings = AppStrings.of(context);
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
        message = strings.importedPacks(result.packs);
      }
    } on PlatformException catch (e) {
      message = strings.importFailed(e.message ?? e.code);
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
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        OutlinedButton.icon(
          icon: const Icon(Icons.folder_open),
          label: Text(strings.importFromFolder),
          onPressed: _importing ? null : _import,
        ),
        if (_importing)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(strings.copying(megabytes(_copiedBytes))),
          ),
      ],
    );
  }
}
