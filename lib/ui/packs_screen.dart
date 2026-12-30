/// The language packs in plain words: what the conversation needs, one button
/// that downloads it and one bar that shows how far it is. The packs one by
/// one are behind "Details" (`packs_details.dart`).
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/services.dart';
import '../catalog/catalog.dart';
import '../catalog/pack_store.dart';
import '../conversation/conversation_controller.dart';
import '../core/platform/native_bridge.dart';
import 'download_advice.dart';
import 'download_texts.dart';
import 'large_text.dart';
import 'obsolete_packs.dart';
import 'pack_names.dart';
import 'packs_details.dart';
import 'strings/app_strings.dart';

export 'pack_names.dart' show megabytes;

/// Shows what the current languages need, and every pack there is.
class PacksScreen extends StatelessWidget {
  /// Creates the screen; [bridge] defaults to [NativeBridge.instance].
  const PacksScreen({super.key, this.bridge});

  /// The platform services: free space, the cost of the network and the
  /// import from a folder.
  final NativeBridge? bridge;

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final strings = AppStrings.of(context);
    final store = services.packs;
    final bridge = this.bridge ?? NativeBridge.instance;
    return Scaffold(
      appBar: AppBar(title: BarTitle(strings.languagePacks)),
      body: ListenableBuilder(
        listenable: Listenable.merge([
          store,
          services.controller,
          services.settings,
        ]),
        builder: (context, _) {
          final wanted = _Wanted.of(
            services.controller,
            services.settings.value.mappings,
            strings,
          );
          return ListView(
            padding: const EdgeInsets.fromLTRB(0, 8, 0, 24),
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: _DownloadCard(
                  wanted: wanted,
                  store: store,
                  bridge: bridge,
                ),
              ),
              const SizedBox(height: 8),
              PacksDetails(
                store: store,
                bridge: bridge,
                tier: services.tier,
                first: wanted.languages,
              ),
              ObsoletePacksSection(store: store, formatBytes: megabytes),
              _ImportSection(bridge: bridge),
            ],
          );
        },
      ),
    );
  }
}

/// What the conversation of the moment needs.
class _Wanted {
  const _Wanted({
    required this.title,
    required this.languages,
    required this.packs,
    required this.parts,
  });

  /// Reads it from the [controller]: a pair of languages, what this phone
  /// needs of a linked pair, or the [mappings] of the automatic mode.
  factory _Wanted.of(
    ConversationController controller,
    List<LanguageMapping> mappings,
    AppStrings strings,
  ) {
    final packs = controller.requiredPacks();
    final top = controller.language(Side.top);
    final bottom = controller.language(Side.bottom);
    final String title;
    final Set<String> languages;
    final Set<String> heard;
    if (controller.automatic) {
      title = strings.automaticMode;
      heard = {for (final m in mappings) m.from};
      languages = {...heard, for (final m in mappings) m.to};
    } else {
      title =
          '${languageTitle(strings, top)} ${controller.linked ? '→' : '↔'} '
          '${languageTitle(strings, bottom)}';
      languages = controller.linked ? {bottom} : {top, bottom};
      heard = languages;
    }
    return _Wanted(
      title: title,
      languages: languages,
      packs: packs,
      parts: packParts(strings, packs, languages: languages, heard: heard),
    );
  }

  final String title;
  final Set<String> languages;
  final List<ModelPack> packs;
  final List<PackPart> parts;
}

/// What is needed, whether it is there, and the one button to tap.
class _DownloadCard extends StatelessWidget {
  const _DownloadCard({
    required this.wanted,
    required this.store,
    required this.bridge,
  });

  final _Wanted wanted;
  final PackStore store;
  final NativeBridge bridge;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final strings = AppStrings.of(context);
    final download = store.download;
    final missing = store.missing(wanted.packs);
    final Widget action;
    if (download != null) {
      action = _Progress(download: download, store: store, bridge: bridge);
    } else if (missing.isEmpty) {
      action = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            strings.readyOffline,
            style: theme.textTheme.bodyMedium?.copyWith(color: scheme.primary),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            icon: const Icon(Icons.forum_outlined),
            label: Text(strings.startTalking, textAlign: TextAlign.center),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ],
      );
    } else {
      final left = store.needs(missing).download;
      final all = missing.fold(0, (sum, p) => sum + p.downloadBytes);
      final failure = store.failure;
      action = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (failure == null)
            Text(
              strings.downloadOnce,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            )
          else
            _Message(
              icon: Icons.error_outline,
              text: failureText(strings, failure),
              color: scheme.error,
            ),
          const SizedBox(height: 16),
          FilledButton.icon(
            icon: const Icon(Icons.download),
            label: Text(
              left < all
                  ? strings.continueDownload(megabytes(left))
                  : strings.downloadSize(megabytes(left)),
              textAlign: TextAlign.center,
            ),
            onPressed: () => startDownload(
              context,
              bridge: bridge,
              store: store,
              packs: wanted.packs,
            ),
          ),
        ],
      );
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(wanted.title, style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            // The action before the list, so that it is in sight on a small
            // phone with large text too.
            action,
            const SizedBox(height: 12),
            for (final part in wanted.parts)
              _PartRow(
                part: part,
                state: store.missing(part.packs).isEmpty
                    ? _PartState.ready
                    : part.packs.any((p) => p.id == download?.current)
                    ? _PartState.arriving
                    : _PartState.missing,
              ),
          ],
        ),
      ),
    );
  }
}

enum _PartState { missing, arriving, ready }

/// A language or the translation, with a tick once it is on the phone.
class _PartRow extends StatelessWidget {
  const _PartRow({required this.part, required this.state});

  final PackPart part;
  final _PartState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final strings = AppStrings.of(context);
    final detail = part.detail;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: MergeSemantics(
        child: Row(
          children: [
            Icon(part.icon, color: scheme.onSurfaceVariant),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(part.title, style: theme.textTheme.bodyLarge),
                  if (detail != null)
                    Text(
                      detail,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Semantics(
              label: switch (state) {
                _PartState.ready => strings.installed,
                _PartState.arriving => strings.downloadingLanguages,
                _PartState.missing => strings.notOnThisPhone,
              },
              child: SizedBox.square(
                dimension: 24,
                child: switch (state) {
                  _PartState.ready => Icon(
                    Icons.check_circle,
                    color: scheme.primary,
                  ),
                  _PartState.arriving => const Padding(
                    padding: EdgeInsets.all(3),
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  _PartState.missing => null,
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The running download: one bar for all of it.
class _Progress extends StatelessWidget {
  const _Progress({
    required this.download,
    required this.store,
    required this.bridge,
  });

  final PackDownload download;
  final PackStore store;
  final NativeBridge bridge;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final strings = AppStrings.of(context);
    final waitingFor = download.waitingFor;
    final time = waitingFor == null
        ? timeLeftText(strings, download.timeLeft)
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LinearProgressIndicator(
          value: download.fraction,
          semanticsLabel: strings.downloadingLanguages,
          minHeight: 8,
          borderRadius: BorderRadius.circular(4),
        ),
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 16,
          children: [
            Text(bytesText(strings, download)),
            if (time != null) Text(time),
          ],
        ),
        if (waitingFor != null) ...[
          const SizedBox(height: 8),
          _Message(
            icon: waitingFor == DownloadFailure.network
                ? Icons.wifi_off
                : Icons.hourglass_empty,
            text: waitingText(strings, waitingFor),
            color: theme.colorScheme.tertiary,
          ),
        ] else
          // Only when the system lets the download go on in the background.
          ValueListenableBuilder(
            valueListenable: bridge.downloadInBackground,
            builder: (context, inBackground, _) => inBackground
                ? Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      strings.otherAppsMeanwhile,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        const SizedBox(height: 12),
        if (waitingFor != null) ...[
          FilledButton.tonal(
            onPressed: store.retryNow,
            child: Text(strings.tryNow, textAlign: TextAlign.center),
          ),
          const SizedBox(height: 8),
        ],
        OutlinedButton.icon(
          icon: const Icon(Icons.pause),
          label: Text(strings.pauseDownload, textAlign: TextAlign.center),
          onPressed: store.cancel,
        ),
      ],
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text, required this.color});

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(icon, color: color, size: 20),
      const SizedBox(width: 12),
      Expanded(
        child: Semantics(
          liveRegion: true,
          child: Text(text, style: TextStyle(color: color)),
        ),
      ),
    ],
  );
}

/// Getting packs onto a phone without internet: a button, and the help for
/// the few who need it behind another.
class _ImportSection extends StatelessWidget {
  const _ImportSection({required this.bridge});

  final NativeBridge bridge;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 4, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: _ImportButton(bridge: bridge)),
          IconButton(
            tooltip: strings.withoutInternet,
            icon: const Icon(Icons.info_outline),
            onPressed: () => showDialog<void>(
              context: context,
              builder: (context) {
                final strings = AppStrings.of(context);
                return AlertDialog(
                  title: Text(strings.withoutInternet),
                  content: Text(strings.withoutInternetBody),
                  scrollable: true,
                  actions: [
                    FilledButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(strings.dismiss),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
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
      debugPrint('Import failed: $e');
      message = strings.importFailed(switch (e.code) {
        'IMPORT_NO_PACKS' => strings.importNoPacks,
        'IMPORT_NO_PICKER' => strings.importNoPicker,
        'IMPORT_NO_SPACE' => strings.failedNoSpace,
        _ => strings.failedStorage,
      });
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
