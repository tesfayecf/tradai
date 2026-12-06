/// One half of the conversation screen.
library;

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

  Side get _side => widget.side;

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
          return Column(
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
                child: ready
                    ? _Conversation(side: _side, controller: controller)
                    : _MissingPacksCard(
                        bytes: services.packs
                            .missing(controller.requiredPacks())
                            .fold(0, (sum, p) => sum + p.downloadBytes),
                      ),
              ),
              _MicSection(
                side: _side,
                controller: controller,
                enabled: ready,
                strings: UiStrings.of(code),
              ),
            ],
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

/// The turns and the live caption, newest at the bottom.
class _Conversation extends StatelessWidget {
  const _Conversation({required this.side, required this.controller});

  final Side side;
  final ConversationController controller;

  @override
  Widget build(BuildContext context) {
    final turns = controller.turns.reversed.toList();
    final caption = controller.activeSide == side ? controller.partial : '';
    final hasCaption = caption.isNotEmpty;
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
        return _TurnTile(turn: turns[index - (hasCaption ? 1 : 0)], side: side);
      },
    );
  }
}

class _Caption extends StatelessWidget {
  const _Caption({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Text(
        text,
        style: theme.textTheme.titleMedium?.copyWith(
          fontStyle: FontStyle.italic,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _TurnTile extends StatelessWidget {
  const _TurnTile({required this.turn, required this.side});

  final Turn turn;
  final Side side;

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
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [main, const SizedBox(height: 2), secondary],
      ),
    );
  }
}

enum _MicState { idle, preparing, listening, speaking }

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
    final mine = controller.activeSide == side;
    final _MicState state;
    final String hint;
    if (mine && controller.phase == ConversationPhase.preparing) {
      (state, hint) = (_MicState.preparing, strings.preparing);
    } else if (controller.speaking) {
      (state, hint) = (_MicState.speaking, strings.speaking);
    } else if (mine && controller.phase == ConversationPhase.listening) {
      (state, hint) = (_MicState.listening, strings.listening);
    } else if (controller.busy.contains(side)) {
      (state, hint) = (_MicState.idle, strings.translating);
    } else {
      (state, hint) = (_MicState.idle, strings.tap);
    }
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _MicButton(
            state: state,
            enabled: enabled,
            onPressed: () => state == _MicState.speaking
                ? controller.stopSpeaking()
                : controller.toggle(side),
          ),
          const SizedBox(height: 6),
          Text(hint, style: Theme.of(context).textTheme.bodyMedium),
        ],
      ),
    );
  }
}

/// The round microphone button, 88 dp wide.
class _MicButton extends StatefulWidget {
  const _MicButton({
    required this.state,
    required this.enabled,
    required this.onPressed,
  });

  final _MicState state;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  State<_MicButton> createState() => _MicButtonState();
}

class _MicButtonState extends State<_MicButton>
    with SingleTickerProviderStateMixin {
  static const double _size = 88;

  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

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
    if (widget.state == _MicState.listening) {
      if (!_pulse.isAnimating) _pulse.repeat(reverse: true);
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
    final filled = state == _MicState.listening || state == _MicState.speaking;
    final background = switch (state) {
      _MicState.listening => scheme.primary,
      _MicState.speaking => scheme.tertiary,
      _ => Colors.transparent,
    };
    final foreground = switch (state) {
      _MicState.listening => scheme.onPrimary,
      _MicState.speaking => scheme.onTertiary,
      _ => scheme.primary,
    };
    final icon = state == _MicState.speaking ? Icons.volume_up : Icons.mic;
    return Semantics(
      button: true,
      enabled: widget.enabled,
      label: switch (state) {
        _MicState.idle => 'Start listening',
        _MicState.preparing => 'Loading',
        _MicState.listening => 'Stop listening',
        _MicState.speaking => 'Stop speaking',
      },
      excludeSemantics: true,
      child: SizedBox(
        width: _size,
        height: _size,
        child: AnimatedBuilder(
          animation: _pulse,
          builder: (context, child) => Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              if (state == _MicState.listening)
                Transform.scale(
                  scale: 1 + 0.3 * _pulse.value,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: scheme.primary.withValues(
                        alpha: 0.35 * (1 - _pulse.value),
                      ),
                    ),
                    child: const SizedBox.square(dimension: _size),
                  ),
                ),
              child!,
            ],
          ),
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
                      Icon(icon, size: 36, color: foreground),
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
