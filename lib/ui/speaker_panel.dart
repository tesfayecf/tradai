/// One half of the conversation screen.
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/services.dart';
import '../catalog/catalog.dart';
import '../conversation/conversation_controller.dart';
import 'conversation_view.dart';
import 'language_selection.dart';
import 'mic_button.dart';
import 'packs_screen.dart' show PacksScreen, megabytes;
import 'strings/app_strings.dart';

/// The panel of one person: language selector, conversation, microphone.
class SpeakerPanel extends StatefulWidget {
  /// Creates the panel of [side].
  const SpeakerPanel({super.key, required this.side});

  /// Whose panel this is.
  final Side side;

  @override
  State<SpeakerPanel> createState() => _SpeakerPanelState();
}

class _SpeakerPanelState extends State<SpeakerPanel> {
  bool _picking = false;
  ConversationController? _controller;
  Side? _handedOver;

  Side get _side => widget.side;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = AppScope.of(context).controller;
    if (controller != _controller) {
      _controller?.removeListener(_onController);
      _controller = controller..addListener(_onController);
      _handedOver = controller.handedOver;
    }
  }

  @override
  void dispose() {
    _controller?.removeListener(_onController);
    super.dispose();
  }

  /// A short vibration when the turn passes to this side by itself, so the
  /// person notices without looking.
  void _onController() {
    final handedOver = _controller?.handedOver;
    if (handedOver != _handedOver && handedOver == _side) {
      unawaited(HapticFeedback.mediumImpact());
    }
    _handedOver = handedOver;
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: Listenable.merge([
        services.controller,
        services.settings,
        services.packs,
      ]),
      builder: (context, _) {
        final controller = services.controller;
        final code = controller.language(_side);
        final ready = controller.ready;
        final strings = AppStrings.forLanguage(code);
        final problem = controller.problem;
        final active =
            controller.activeSide == _side &&
            controller.phase != ConversationPhase.idle;
        final Widget body;
        if (!ready) {
          final bytes = services.packs
              .missing(controller.requiredPacks())
              .fold(0, (sum, p) => sum + p.downloadBytes);
          body = _Notice(
            icon: Icons.download_for_offline_outlined,
            title: strings.packsNeeded,
            detail: megabytes(bytes),
            actions: [_OpenPacksButton(label: strings.openPacks)],
          );
        } else if (problem != null) {
          body = _Notice(
            icon: problem.kind == ProblemKind.microphone
                ? Icons.mic_off_outlined
                : Icons.error_outline,
            iconColor: scheme.error,
            title: switch (problem.kind) {
              ProblemKind.packs => strings.packsProblem,
              ProblemKind.microphone => strings.micProblem,
              ProblemKind.other => problem.message,
            },
            actions: [
              if (problem.kind == ProblemKind.packs)
                _OpenPacksButton(label: strings.openPacks),
              // After the fix (packs reinstalled, permission granted).
              if (problem.kind == ProblemKind.packs)
                TextButton(
                  onPressed: () => controller.toggle(_side),
                  child: Text(strings.retry),
                )
              else
                FilledButton.tonalIcon(
                  icon: const Icon(Icons.refresh),
                  label: Text(strings.retry),
                  onPressed: () => controller.toggle(_side),
                ),
            ],
          );
        } else {
          body = ConversationView(side: _side, controller: controller);
        }
        // A notice brings its own action; the microphone would only repeat
        // it (or be disabled), and the half is short on small phones.
        final notice = !ready || problem != null;
        // Each half is a rounded card; the half whose turn it is is tinted
        // and outlined, so who should talk is visible from across a table.
        return AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
          width: double.infinity,
          margin: const EdgeInsets.fromLTRB(8, 0, 8, 8),
          decoration: BoxDecoration(
            color: active
                ? Color.alphaBlend(
                    scheme.primary.withValues(alpha: 0.08),
                    scheme.surfaceContainerLow,
                  )
                : scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(
              color: active
                  ? scheme.primary.withValues(alpha: 0.7)
                  : Colors.transparent,
              width: 2,
            ),
          ),
          child: Column(
            children: [
              _Header(
                code: code,
                picking: _picking,
                onTap: () => setState(() => _picking = !_picking),
                // Linked, the top half is the other phone, which speaks for
                // itself.
                muted: controller.linked && _side == Side.top
                    ? null
                    : controller.isMuted(_side),
                onMute: () =>
                    controller.setMuted(_side, !controller.isMuted(_side)),
              ),
              // The choice takes the place of the conversation while open.
              Expanded(
                child: _picking
                    ? _LanguagePicker(
                        selected: code,
                        onSelected: (c) {
                          setState(() => _picking = false);
                          selectLanguage(services.settings, _side, c);
                        },
                      )
                    : body,
              ),
              if (!notice)
                _MicSection(
                  side: _side,
                  controller: controller,
                  strings: strings,
                ),
            ],
          ),
        );
      },
    );
  }
}

/// The language of the half: a pill that opens the language choice.
class _Header extends StatelessWidget {
  const _Header({
    required this.code,
    required this.picking,
    required this.onTap,
    required this.muted,
    required this.onMute,
  });

  final String code;
  final bool picking;
  final VoidCallback onTap;

  /// Whether the voice of this language is muted; null: no mute button.
  final bool? muted;
  final VoidCallback onMute;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final language = Catalog.language(code);
    final strings = AppStrings.of(context);
    // Inline choices instead of a popup menu: popups are not rotated with
    // the half and would be upside down for the other person.
    final muted = this.muted;
    final pill = Material(
      color: scheme.surfaceContainerHighest,
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 14, 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(language.nativeName, style: theme.textTheme.titleMedium),
              const SizedBox(width: 4),
              Icon(
                picking ? Icons.expand_less : Icons.expand_more,
                size: 20,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          pill,
          if (muted != null)
            IconButton(
              icon: Icon(muted ? Icons.volume_off : Icons.volume_up_outlined),
              color: muted ? scheme.error : scheme.onSurfaceVariant,
              tooltip: muted
                  ? strings.unmuteLanguage(language.nativeName)
                  : strings.muteLanguage(language.nativeName),
              isSelected: muted,
              onPressed: onMute,
            ),
        ],
      ),
    );
  }
}

class _LanguagePicker extends StatelessWidget {
  const _LanguagePicker({required this.selected, required this.onSelected});

  final String selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final language in Catalog.languages)
            ChoiceChip(
              label: Text(language.nativeName),
              selected: language.code == selected,
              showCheckmark: false,
              onSelected: (_) => onSelected(language.code),
            ),
        ],
      ),
    );
  }
}

/// Opens the language packs screen.
class _OpenPacksButton extends StatelessWidget {
  const _OpenPacksButton({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => FilledButton.icon(
    icon: const Icon(Icons.download),
    label: Text(label),
    onPressed: () =>
        Navigator.of(context)
            .push(MaterialPageRoute<void>(builder: (_) => const PacksScreen())),
  );
}

/// A message in place of the conversation: an icon, a sentence and the one
/// action that helps.
class _Notice extends StatelessWidget {
  const _Notice({
    required this.icon,
    required this.title,
    required this.actions,
    this.iconColor,
    this.detail,
  });

  final IconData icon;
  final Color? iconColor;
  final String title;
  final String? detail;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final detail = this.detail;
    // Compact, so it fits a half screen of a small phone.
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 28,
                  color: iconColor ?? theme.colorScheme.primary,
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: theme.textTheme.titleMedium),
                      if (detail != null)
                        Text(
                          detail,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: actions,
            ),
          ],
        ),
      ),
    );
  }
}

class _MicSection extends StatelessWidget {
  const _MicSection({
    required this.side,
    required this.controller,
    required this.strings,
  });

  final Side side;
  final ConversationController controller;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final mine = controller.activeSide == side;
    final listening = mine && controller.phase == ConversationPhase.listening;
    final MicState state;
    final String hint;
    var warn = false;
    var emphasize = false;
    if (mine && controller.phase == ConversationPhase.preparing) {
      (state, hint) = (MicState.preparing, strings.preparing);
    } else if (controller.speaking) {
      (state, hint) = (MicState.speaking, strings.speaking);
    } else if (listening && controller.hearing) {
      (state, hint) = (MicState.hearing, strings.listening);
    } else if (listening && controller.notHeard == side) {
      (state, hint) = (MicState.waiting, strings.notHeard);
      warn = true;
    } else if (listening) {
      final handedOver = controller.handedOver == side;
      (state, hint) = (
        MicState.waiting,
        handedOver ? strings.yourTurn : strings.speakNow,
      );
      emphasize = true;
    } else if (controller.busy.contains(side)) {
      (state, hint) = (MicState.idle, strings.translating);
    } else {
      (state, hint) = (MicState.idle, strings.tap);
    }
    final style = Theme.of(context).textTheme.bodyLarge?.copyWith(
      color: warn ? scheme.error : (emphasize ? scheme.primary : null),
      fontWeight: emphasize || warn ? FontWeight.w600 : null,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Room for the level ring, so it never covers the hint.
          SizedBox.square(
            dimension: MicButton.outerSize,
            child: Center(
              child: MicButton(
                state: state,
                level: controller.inputLevel,
                onPressed: () => controller.tap(side),
              ),
            ),
          ),
          const SizedBox(height: 4),
          // Read out to screen readers as it changes.
          Semantics(
            liveRegion: true,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: Text(
                hint,
                key: ValueKey(hint),
                style: style,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
