/// The automatic mode: the phone listens to a few languages, finds out which
/// one is spoken and translates it into the language chosen for it.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app/services.dart';
import '../catalog/catalog.dart';
import '../conversation/conversation_controller.dart';
import '../core/storage/settings_store.dart';
import 'conversation_view.dart';
import 'large_text.dart';
import 'mic_button.dart';
import 'packs_screen.dart' show PacksScreen, megabytes;
import 'problem_text.dart';
import 'strings/app_strings.dart';

/// Replaces the mapping at [index] of [mappings] by one [from] a language
/// [to] another. A language chosen on both sides swaps them; the caller
/// offers no [from] that another mapping has.
List<LanguageMapping> changeMapping(
  List<LanguageMapping> mappings,
  int index, {
  String? from,
  String? to,
}) {
  final old = mappings[index];
  var changed = LanguageMapping(from ?? old.from, to ?? old.to);
  if (changed.from == changed.to) {
    changed = from != null
        ? LanguageMapping(from, old.from)
        : LanguageMapping(old.to, old.from);
    // The swapped source may be spoken in another mapping already: then
    // nothing changes.
    if (mappings.any((m) => m != old && m.from == changed.from)) {
      return mappings;
    }
  }
  return [...mappings]..[index] = changed;
}

/// [mappings] with one more: the first language nobody speaks yet, into the
/// language the first mapping translates into.
List<LanguageMapping> addMapping(List<LanguageMapping> mappings) {
  final to = mappings.first.to;
  final free = [
    for (final l in Catalog.languages)
      if (!mappings.any((m) => m.from == l.code)) l.code,
  ];
  final from = free.firstWhere((code) => code != to, orElse: () => free.first);
  return [
    ...mappings,
    LanguageMapping(from, from == to ? mappings.first.from : to),
  ];
}

/// The mappings, the conversation and one microphone.
///
/// Opening the screen turns the automatic mode on, leaving it turns it off.
class AutomaticScreen extends StatefulWidget {
  /// Creates the screen.
  const AutomaticScreen({super.key});

  @override
  State<AutomaticScreen> createState() => _AutomaticScreenState();
}

class _AutomaticScreenState extends State<AutomaticScreen> {
  ConversationController? _controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller != null) return;
    final controller = _controller = AppScope.of(context).controller;
    // The controller tells its listeners, which may not rebuild now.
    scheduleMicrotask(() {
      if (mounted) unawaited(controller.startAutomatic());
    });
  }

  @override
  void dispose() {
    final controller = _controller;
    if (controller != null) {
      scheduleMicrotask(() => unawaited(controller.endAutomatic()));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final strings = AppStrings.of(context);
    return Scaffold(
      appBar: AppBar(title: BarTitle(strings.automaticMode)),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge([
            services.controller,
            services.settings,
            services.packs,
          ]),
          builder: (context, _) {
            final controller = services.controller;
            if (!controller.automatic) return const SizedBox.shrink();
            final problem = controller.problem;
            final Widget? notice;
            if (!controller.ready) {
              final missing = services.packs.missing(
                controller.requiredPacks(),
              );
              notice = _Notice(
                icon: Icons.download_for_offline_outlined,
                title: strings.packsNeeded,
                detail: megabytes(
                  missing.fold(0, (sum, p) => sum + p.downloadBytes),
                ),
                openPacks: true,
              );
            } else if (problem != null) {
              notice = _Notice(
                icon: problemIcon(problem.kind),
                title: problemText(strings, problem.kind),
                openPacks: problem.kind == ProblemKind.packs,
                action: problem.kind == ProblemKind.microphoneBlocked
                    ? OpenSettingsButton(
                        controller: controller,
                        strings: strings,
                      )
                    : null,
                onRetry: () => controller.toggle(Side.bottom),
              );
            } else {
              notice = null;
            }
            final empty = controller.turns.isEmpty && !controller.hearing;
            // Large text on a small phone needs more of the screen for the
            // conversation.
            final height = MediaQuery.sizeOf(context).height;
            final tight = hasLargeText(context) && height < 700;
            return Column(
              children: [
                // Three languages in large text would leave no room for the
                // conversation: they scroll within a part of the screen.
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: height * (tight ? 0.3 : 0.4),
                  ),
                  child: SingleChildScrollView(
                    child: _Mappings(settings: services.settings),
                  ),
                ),
                Expanded(
                  child:
                      notice ??
                      (empty
                          ? _Hint(text: strings.automaticHint)
                          : ConversationView(
                              side: Side.bottom,
                              controller: controller,
                              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                            )),
                ),
                if (notice == null) _Mic(controller: controller),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// What is translated into what, one row each.
class _Mappings extends StatelessWidget {
  const _Mappings({required this.settings});

  final SettingsStore settings;

  void _set(List<LanguageMapping> mappings) => unawaited(
    settings.update(
      settings.value.copyWith(mappings: List.unmodifiable(mappings)),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final mappings = settings.value.mappings;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (i, m) in mappings.indexed)
                _MappingRow(
                  from: _LanguageMenu(
                    tooltip: strings.spokenLanguage,
                    selected: m.from,
                    codes: [
                      for (final l in Catalog.languages)
                        if (l.code == m.from ||
                            !mappings.any((o) => o.from == l.code))
                          l.code,
                    ],
                    onSelected: (code) =>
                        _set(changeMapping(mappings, i, from: code)),
                  ),
                  to: _LanguageMenu(
                    tooltip: strings.translatedInto,
                    selected: m.to,
                    codes: [
                      for (final l in Catalog.languages)
                        if (l.code != m.from) l.code,
                    ],
                    onSelected: (code) =>
                        _set(changeMapping(mappings, i, to: code)),
                  ),
                  remove: IconButton(
                    tooltip: strings.removeLanguage(
                      strings.languageName(m.from),
                    ),
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: mappings.length == 1
                        ? null
                        : () => _set([...mappings]..removeAt(i)),
                  ),
                ),
              if (mappings.length < LanguageMapping.max)
                TextButton.icon(
                  icon: const Icon(Icons.add),
                  label: Text(strings.addLanguage),
                  onPressed: () => _set(addMapping(mappings)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One language and what it is translated into: side by side, or one below
/// the other when large text would cut the names off.
class _MappingRow extends StatelessWidget {
  const _MappingRow({
    required this.from,
    required this.to,
    required this.remove,
  });

  final Widget from;
  final Widget to;
  final Widget remove;

  @override
  Widget build(BuildContext context) {
    final arrow = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Icon(
        Icons.arrow_forward,
        size: 20,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );
    return Row(
      children: hasLargeText(context)
          ? [
              Expanded(
                child: Column(
                  children: [
                    from,
                    Row(
                      children: [
                        arrow,
                        Expanded(child: to),
                      ],
                    ),
                  ],
                ),
              ),
              remove,
            ]
          : [Expanded(child: from), arrow, Expanded(child: to), remove],
    );
  }
}

class _LanguageMenu extends StatelessWidget {
  const _LanguageMenu({
    required this.tooltip,
    required this.selected,
    required this.codes,
    required this.onSelected,
  });

  final String tooltip;
  final String selected;
  final List<String> codes;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final strings = AppStrings.of(context);
    return PopupMenuButton<String>(
      tooltip: tooltip,
      initialValue: selected,
      onSelected: onSelected,
      itemBuilder: (context) => [
        for (final code in codes)
          PopupMenuItem(value: code, child: Text(strings.languageName(code))),
      ],
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            Expanded(
              // A long name gets smaller instead of losing its end.
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  strings.languageName(selected),
                  style: theme.textTheme.titleMedium,
                ),
              ),
            ),
            Icon(
              Icons.expand_more,
              size: 20,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

/// Why listening cannot start, and what helps.
class _Notice extends StatelessWidget {
  const _Notice({
    required this.icon,
    required this.title,
    required this.openPacks,
    this.detail,
    this.action,
    this.onRetry,
  });

  final IconData icon;
  final String title;
  final String? detail;
  final bool openPacks;

  /// What helps with this problem, besides trying again.
  final Widget? action;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final strings = AppStrings.of(context);
    final detail = this.detail;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 36, color: theme.colorScheme.primary),
            const SizedBox(height: 12),
            Text(
              title,
              style: theme.textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            if (detail != null) Text(detail),
            const SizedBox(height: 16),
            if (openPacks)
              FilledButton.icon(
                icon: const Icon(Icons.download),
                label: Text(strings.openPacks),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const PacksScreen()),
                ),
              ),
            ?action,
            if (onRetry != null)
              TextButton(onPressed: onRetry, child: Text(strings.retry)),
          ],
        ),
      ),
    );
  }
}

class _Mic extends StatelessWidget {
  const _Mic({required this.controller});

  final ConversationController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final strings = AppStrings.of(context);
    final listening = controller.phase == ConversationPhase.listening;
    final heard = controller.heardLanguage;
    final other = controller.otherLanguage;
    final MicState state;
    final String hint;
    var warn = false;
    if (controller.phase == ConversationPhase.preparing) {
      (state, hint) = (MicState.preparing, strings.preparing);
    } else if (controller.interrupted) {
      (state, hint) = (MicState.idle, strings.interruptedHint);
    } else if (controller.speaking && !controller.fullDuplex) {
      (state, hint) = (MicState.speaking, strings.speaking);
    } else if (listening && controller.hearing) {
      (state, hint) = (
        MicState.hearing,
        heard == null
            ? strings.listening
            : strings.hearingLanguage(strings.languageName(heard)),
      );
    } else if (listening && other != null) {
      (state, hint) = (
        MicState.waiting,
        strings.otherLanguage(strings.languageName(other)),
      );
      warn = true;
    } else if (listening && controller.notHeard != null) {
      (state, hint) = (MicState.waiting, strings.notHeard);
      warn = true;
    } else if (listening) {
      (state, hint) = (MicState.waiting, strings.speakNow);
    } else {
      (state, hint) = (MicState.idle, strings.tap);
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              liveRegion: true,
              // Larger than this, the hint pushes the conversation away.
              child: MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.5,
                child: Text(
                  hint,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: warn ? scheme.error : null,
                  ),
                  maxLines: 5,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          // In headphones the microphone stays on while the translation
          // plays, so stopping it has its own button.
          if (controller.speaking && controller.fullDuplex)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: IconButton.filledTonal(
                tooltip: strings.stopTranslation,
                icon: const Icon(Icons.stop_rounded),
                onPressed: controller.stopSpeaking,
              ),
            ),
          SizedBox.square(
            dimension: MicButton.outerSize,
            child: Center(
              child: MicButton(
                state: state,
                level: controller.inputLevel,
                onPressed: () => controller.tap(Side.bottom),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
