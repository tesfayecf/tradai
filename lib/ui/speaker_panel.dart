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
import 'packs_screen.dart' show PacksScreen, megabytes;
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
        final strings = UiStrings.of(code);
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
          body = _Conversation(side: _side, controller: controller);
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
  });

  final String code;
  final bool picking;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final language = Catalog.language(code);
    // Inline choices instead of a popup menu: popups are not rotated with
    // the half and would be upside down for the other person.
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Material(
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

/// The turns and the live caption as chat bubbles, newest at the bottom:
/// what this person said on the right, what the other said (translated) on
/// the left.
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
    // Older turns fade out under the language pill instead of being cut.
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) => const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Colors.transparent, Colors.black],
        stops: [0, 0.08],
      ).createShader(bounds),
      // A reversed list stays anchored to its bottom edge, so the newest
      // entry is always in view without scroll code.
      child: ListView.builder(
        reverse: true,
        padding: const EdgeInsets.fromLTRB(12, 16, 12, 4),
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
      ),
    );
  }
}

/// A chat bubble on the right ([own]) or on the left.
class _Bubble extends StatelessWidget {
  const _Bubble({required this.own, required this.child});

  final bool own;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const round = Radius.circular(20);
    const tail = Radius.circular(6);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Align(
        alignment: own ? Alignment.centerRight : Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * 0.8,
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: own
                  ? scheme.surfaceContainerHighest
                  : scheme.primaryContainer,
              borderRadius: BorderRadius.only(
                topLeft: round,
                topRight: round,
                bottomLeft: own ? round : tail,
                bottomRight: own ? tail : round,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: child,
            ),
          ),
        ),
      ),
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
    return _Bubble(
      own: true,
      child: Text(
        text.isEmpty ? '…' : '$text …',
        style: theme.textTheme.bodyLarge?.copyWith(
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
    final failed = turn.status == TurnStatus.failed;
    final translation = failed
        ? (turn.error ?? 'Translation failed')
        : turn.translation.isEmpty
        ? '…'
        : turn.translation;
    if (own) {
      // What this person said, and below it what the other person heard.
      return _Bubble(
        own: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(turn.source, style: theme.textTheme.bodyLarge),
            const SizedBox(height: 4),
            Text(
              translation,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: failed ? scheme.error : scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
    }
    // What the other person said, translated: the largest text on screen.
    final onBubble = scheme.onPrimaryContainer;
    final replay = onReplay;
    return _Bubble(
      own: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            translation,
            style: theme.textTheme.titleLarge?.copyWith(
              color: failed ? scheme.error : onBubble,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Text(
                  turn.source,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: onBubble.withValues(alpha: 0.7),
                  ),
                ),
              ),
              // The person the translation is for can hear it again.
              if (replay != null)
                IconButton(
                  icon: const Icon(Icons.replay, size: 20),
                  color: onBubble,
                  tooltip: 'Play again',
                  visualDensity: VisualDensity.compact,
                  onPressed: replay,
                ),
            ],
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
    required this.strings,
  });

  final Side side;
  final ConversationController controller;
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
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Room for the level ring, so it never covers the hint.
          SizedBox.square(
            dimension: _MicButtonState.outerSize,
            child: Center(
              child: _MicButton(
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

/// The round microphone button, 80 dp wide.
///
/// Listening, a ring around it follows the microphone level, so people see
/// that they are heard; it breathes slowly while waiting for a voice.
class _MicButton extends StatefulWidget {
  const _MicButton({
    required this.state,
    required this.level,
    required this.onPressed,
  });

  final _MicState state;
  final ValueListenable<double> level;
  final VoidCallback onPressed;

  @override
  State<_MicButton> createState() => _MicButtonState();
}

class _MicButtonState extends State<_MicButton>
    with SingleTickerProviderStateMixin {
  static const double _size = 80;

  /// The button with its largest ring.
  static const double outerSize = 102;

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
    final ringColor = state == _MicState.speaking
        ? scheme.tertiary
        : scheme.primary;
    // Idle is a tonal button, listening the strong primary colour, speaking
    // the tertiary one: three states that differ at a glance.
    final background = switch (state) {
      _MicState.waiting || _MicState.hearing => scheme.primary,
      _MicState.speaking => scheme.tertiary,
      _ => scheme.primaryContainer,
    };
    final foreground = switch (state) {
      _MicState.waiting || _MicState.hearing => scheme.onPrimary,
      _MicState.speaking => scheme.onTertiary,
      _ => scheme.onPrimaryContainer,
    };
    final icon = switch (state) {
      _MicState.speaking => Icons.stop_rounded,
      _MicState.hearing => Icons.graphic_eq,
      _ => Icons.mic,
    };
    return Semantics(
      button: true,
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
            final breathe = _animated ? 0.06 * _pulse.value : 0.0;
            // At most outerSize / _size.
            final scale = 1 + breathe + 0.2 * level;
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
                        color: ringColor.withValues(alpha: 0.16 + 0.24 * level),
                      ),
                      child: const SizedBox.square(dimension: _size),
                    ),
                  ),
                child!,
              ],
            );
          },
          child: Material(
            color: background,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: state != _MicState.preparing ? widget.onPressed : null,
              child: SizedBox.square(
                dimension: _size,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    if (state == _MicState.preparing)
                      SizedBox.expand(
                        child: CircularProgressIndicator(
                          strokeWidth: 3,
                          color: scheme.primary,
                        ),
                      ),
                    Icon(icon, size: 36, color: foreground),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
