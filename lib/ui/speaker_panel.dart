/// One half of the conversation screen.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/services.dart';
import '../catalog/catalog.dart';
import '../conversation/conversation_controller.dart';
import 'language_selection.dart';
import 'packs_screen.dart';
import 'ui_strings.dart';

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
    final theme = Theme.of(context);
    return ColoredBox(
      color: _side == Side.top
          ? theme.colorScheme.surfaceContainerLow
          : theme.colorScheme.surface,
      child: ListenableBuilder(
        listenable: Listenable.merge([
          services.controller,
          services.settings,
          services.packs,
        ]),
        builder: (context, _) {
          final controller = services.controller;
          final code = controller.language(_side);
          final ready = controller.ready;
          final strings = UiStrings.of(code);
          final problem = controller.problem;
          final active =
              controller.activeSide == _side &&
              controller.phase != ConversationPhase.idle;
          // The side whose turn it is gets a frame: who should talk is
          // visible from across the table.
          return AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            decoration: BoxDecoration(
              border: Border.all(
                color: active ? theme.colorScheme.primary : Colors.transparent,
                width: 3,
              ),
            ),
            child: Column(
              children: [
                _Header(
                  code: code,
                  picking: _picking,
                  onTap: () => setState(() => _picking = !_picking),
                ),
                if (_picking)
                  _LanguagePicker(
                    selected: code,
                    onSelected: (c) {
                      setState(() => _picking = false);
                      selectLanguage(services.settings, _side, c);
                    },
                  ),
                Expanded(
                  child: !ready
                      ? _MissingPacksCard(
                          bytes: services.packs
                              .missing(controller.requiredPacks())
                              .fold(0, (sum, p) => sum + p.downloadBytes),
                        )
                      : problem != null
                      ? _ProblemCard(
                          problem: problem,
                          strings: strings,
                          onRetry: () => controller.toggle(_side),
                        )
                      : _Conversation(side: _side, controller: controller),
                ),
                _MicSection(
                  side: _side,
                  controller: controller,
                  enabled: ready,
                  strings: strings,
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.code,
    required this.picking,
    required this.onTap,
  });

  final String code;
  final bool picking;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final language = Catalog.language(code);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Align(
        alignment: Alignment.centerLeft,
        // A chip row instead of a popup menu: popups are not rotated with
        // the panel and would be upside down for the other person.
        child: ActionChip(
          avatar: const Icon(Icons.translate, size: 18),
          label: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(language.nativeName),
              Icon(picking ? Icons.expand_less : Icons.expand_more, size: 18),
            ],
          ),
          onPressed: onTap,
        ),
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
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final language in Catalog.languages)
              ChoiceChip(
                label: Text(language.nativeName),
                selected: language.code == selected,
                onSelected: (_) => onSelected(language.code),
              ),
          ],
        ),
      ),
    );
  }
}

class _MissingPacksCard extends StatelessWidget {
  const _MissingPacksCard({required this.bytes});

  final int bytes;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final megabytes = (bytes / 1000000).ceil();
    return Center(
      child: SingleChildScrollView(
        child: Card(
          margin: const EdgeInsets.all(16),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Language packs needed: $megabytes MB',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  icon: const Icon(Icons.download),
                  label: const Text('Get language packs'),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const PacksScreen(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Why listening could not start, in the panel's language, with the fix.
class _ProblemCard extends StatelessWidget {
  const _ProblemCard({
    required this.problem,
    required this.strings,
    required this.onRetry,
  });

  final ConversationProblem problem;
  final UiStrings strings;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = switch (problem.kind) {
      ProblemKind.packs => strings.packsProblem,
      ProblemKind.microphone => strings.micProblem,
      ProblemKind.other => problem.message,
    };
    return Center(
      child: SingleChildScrollView(
        child: Card(
          margin: const EdgeInsets.all(16),
          color: theme.colorScheme.errorContainer,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  problem.kind == ProblemKind.microphone
                      ? Icons.mic_off
                      : Icons.error_outline,
                  color: theme.colorScheme.onErrorContainer,
                ),
                const SizedBox(height: 8),
                Text(
                  text,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: theme.colorScheme.onErrorContainer,
                  ),
                ),
                const SizedBox(height: 12),
                if (problem.kind == ProblemKind.packs)
                  FilledButton.icon(
                    icon: const Icon(Icons.download),
                    label: Text(strings.openPacks),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const PacksScreen(),
                      ),
                    ),
                  )
                else
                  FilledButton.icon(
                    icon: const Icon(Icons.refresh),
                    label: Text(strings.retry),
                    onPressed: onRetry,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The turns and the live caption, newest at the bottom.
class _Conversation extends StatelessWidget {
  const _Conversation({required this.side, required this.controller});

  final Side side;
  final ConversationController controller;

  @override
  Widget build(BuildContext context) {
    final turns = controller.turns.reversed.toList();
    final mine = controller.activeSide == side;
    final caption = mine ? controller.partial : '';
    // Voice detected but no words yet: show that something is coming.
    final hasCaption = caption.isNotEmpty || (mine && controller.hearing);
    // A reversed list stays anchored to its bottom edge, so the newest entry
    // is always in view without scroll code.
    return ListView.builder(
      reverse: true,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      itemCount: turns.length + (hasCaption ? 1 : 0),
      itemBuilder: (context, index) {
        if (hasCaption && index == 0) {
          return _Caption(text: caption);
        }
        final turn = turns[index - (hasCaption ? 1 : 0)];
        return _TurnTile(
          turn: turn,
          side: side,
          onReplay: controller.canReplay(turn)
              ? () => controller.replay(turn)
              : null,
        );
      },
    );
  }
}

class _Caption extends StatelessWidget {
  const _Caption({required this.text});

  /// The words so far; empty while only the voice was detected.
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Text(
        text.isEmpty ? '…' : '$text …',
        style: theme.textTheme.titleMedium?.copyWith(
          fontStyle: FontStyle.italic,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _TurnTile extends StatelessWidget {
  const _TurnTile({required this.turn, required this.side, this.onReplay});

  final Turn turn;
  final Side side;

  /// Plays the spoken translation again; null when there is none.
  final VoidCallback? onReplay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final own = turn.speaker == side;
    final translation = turn.status == TurnStatus.failed
        ? (turn.error ?? 'Translation failed')
        : turn.translation.isEmpty
        ? '…'
        : turn.translation;
    final failed = turn.status == TurnStatus.failed;
    final Widget main;
    final Widget secondary;
    if (own) {
      main = Text(
        turn.source,
        style: theme.textTheme.bodyLarge?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      );
      secondary = Text(
        translation,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: failed ? scheme.error : scheme.outline,
        ),
      );
    } else {
      main = Text(
        translation,
        style: theme.textTheme.headlineSmall?.copyWith(
          color: failed ? scheme.error : scheme.primary,
        ),
      );
      secondary = Text(
        turn.source,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      );
    }
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [main, const SizedBox(height: 2), secondary],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      // The person the translation is for can hear it again.
      child: own || onReplay == null
          ? text
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: text),
                IconButton(
                  icon: const Icon(Icons.replay),
                  tooltip: 'Play again',
                  onPressed: onReplay,
                ),
              ],
            ),
    );
  }
}

enum _MicState { idle, preparing, waiting, hearing, speaking }

class _MicSection extends StatelessWidget {
  const _MicSection({
    required this.side,
    required this.controller,
    required this.enabled,
    required this.strings,
  });

  final Side side;
  final ConversationController controller;
  final bool enabled;
  final UiStrings strings;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final mine = controller.activeSide == side;
    final listening = mine && controller.phase == ConversationPhase.listening;
    final _MicState state;
    final String hint;
    var warn = false;
    var emphasize = false;
    if (mine && controller.phase == ConversationPhase.preparing) {
      (state, hint) = (_MicState.preparing, strings.preparing);
    } else if (controller.speaking) {
      (state, hint) = (_MicState.speaking, strings.speaking);
    } else if (listening && controller.hearing) {
      (state, hint) = (_MicState.hearing, strings.listening);
    } else if (listening && controller.notHeard == side) {
      (state, hint) = (_MicState.waiting, strings.notHeard);
      warn = true;
    } else if (listening) {
      final handedOver = controller.handedOver == side;
      (state, hint) = (
        _MicState.waiting,
        handedOver ? strings.yourTurn : strings.speakNow,
      );
      emphasize = true;
    } else if (controller.busy.contains(side)) {
      (state, hint) = (_MicState.idle, strings.translating);
    } else {
      (state, hint) = (_MicState.idle, strings.tap);
    }
    final style = Theme.of(context).textTheme.bodyLarge?.copyWith(
      color: warn ? scheme.error : (emphasize ? scheme.primary : null),
      fontWeight: emphasize || warn ? FontWeight.w600 : null,
    );
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _MicButton(
            state: state,
            enabled: enabled,
            level: controller.inputLevel,
            onPressed: () => controller.tap(side),
          ),
          const SizedBox(height: 6),
          // Read out to screen readers as it changes.
          Semantics(
            liveRegion: true,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: Text(
                hint,
                key: ValueKey(hint),
                style: style,
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The round microphone button, 88 dp wide.
///
/// Listening, a ring around it follows the microphone level, so people see
/// that they are heard; it breathes slowly while waiting for a voice.
class _MicButton extends StatefulWidget {
  const _MicButton({
    required this.state,
    required this.enabled,
    required this.level,
    required this.onPressed,
  });

  final _MicState state;
  final bool enabled;
  final ValueListenable<double> level;
  final VoidCallback onPressed;

  @override
  State<_MicButton> createState() => _MicButtonState();
}

class _MicButtonState extends State<_MicButton>
    with SingleTickerProviderStateMixin {
  static const double _size = 88;

  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  bool get _animated => switch (widget.state) {
    _MicState.waiting || _MicState.hearing || _MicState.speaking => true,
    _ => false,
  };

  @override
  void initState() {
    super.initState();
    _syncPulse();
  }

  @override
  void didUpdateWidget(_MicButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncPulse();
  }

  void _syncPulse() {
    if (_animated) {
      if (!_pulse.isAnimating) unawaited(_pulse.repeat(reverse: true));
    } else {
      _pulse.stop();
      _pulse.value = 0;
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final state = widget.state;
    final listening = state == _MicState.waiting || state == _MicState.hearing;
    final filled = listening || state == _MicState.speaking;
    final ringColor = state == _MicState.speaking
        ? scheme.tertiary
        : scheme.primary;
    final background = switch (state) {
      _MicState.waiting || _MicState.hearing => scheme.primary,
      _MicState.speaking => scheme.tertiary,
      _ => Colors.transparent,
    };
    final foreground = switch (state) {
      _MicState.waiting || _MicState.hearing => scheme.onPrimary,
      _MicState.speaking => scheme.onTertiary,
      _ => scheme.primary,
    };
    final icon = switch (state) {
      _MicState.speaking => Icons.stop_rounded,
      _MicState.hearing => Icons.graphic_eq,
      _ => Icons.mic,
    };
    return Semantics(
      button: true,
      enabled: widget.enabled,
      label: switch (state) {
        _MicState.idle => 'Start listening',
        _MicState.preparing => 'Loading',
        _MicState.waiting => 'Stop listening',
        _MicState.hearing => 'Finish speaking',
        _MicState.speaking => 'Stop speaking',
      },
      excludeSemantics: true,
      child: SizedBox(
        width: _size,
        height: _size,
        child: AnimatedBuilder(
          animation: Listenable.merge([_pulse, widget.level]),
          builder: (context, child) {
            final level = listening ? widget.level.value : 0.0;
            final breathe = _animated ? 0.1 * _pulse.value : 0.0;
            final scale = 1 + breathe + 0.45 * level;
            return Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                if (_animated)
                  Transform.scale(
                    scale: scale,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: ringColor.withValues(alpha: 0.18 + 0.3 * level),
                      ),
                      child: const SizedBox.square(dimension: _size),
                    ),
                  ),
                child!,
              ],
            );
          },
          child: Opacity(
            opacity: widget.enabled ? 1 : 0.38,
            child: Material(
              color: background,
              shape: CircleBorder(
                side: filled
                    ? BorderSide.none
                    : BorderSide(color: scheme.primary, width: 2),
              ),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: widget.enabled && state != _MicState.preparing
                    ? widget.onPressed
                    : null,
                child: SizedBox.square(
                  dimension: _size,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      if (state == _MicState.preparing)
                        const SizedBox.expand(
                          child: CircularProgressIndicator(strokeWidth: 3),
                        ),
                      Icon(icon, size: 40, color: foreground),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
