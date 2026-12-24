/// A conversation as chat bubbles: the turns, newest at the bottom, and the
/// live captions.
library;

import 'package:material_ui/material_ui.dart';

import '../conversation/conversation_controller.dart';
import 'strings/app_strings.dart';

/// The turns and the live caption as chat bubbles, newest at the bottom:
/// what this person said on the right, what the other said (translated) on
/// the left. Linked to the other phone, what the other person is saying
/// shows on the left as they talk, in their language.
class ConversationView extends StatelessWidget {
  /// Creates the list of [side], from [controller].
  const ConversationView({
    super.key,
    required this.side,
    required this.controller,
    this.padding = const EdgeInsets.fromLTRB(12, 16, 12, 4),
  });

  /// Whose view this is.
  final Side side;

  /// The conversation.
  final ConversationController controller;

  /// Around the bubbles.
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final turns = controller.turns.reversed.toList();
    final mine = controller.activeSide == side;
    final caption = mine ? controller.partial : '';
    // Voice detected but no words yet: show that something is coming.
    final hasCaption = caption.isNotEmpty || (mine && controller.hearing);
    final partnerCaption = controller.linked && controller.partnerTalking;
    final captions = [
      if (hasCaption) _Caption(text: caption),
      if (partnerCaption) _Caption(text: controller.partnerPartial, own: false),
    ];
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
        padding: padding,
        itemCount: turns.length + captions.length,
        itemBuilder: (context, index) {
          if (index < captions.length) return captions[index];
          final turn = turns[index - captions.length];
          return TurnTile(
            turn: turn,
            // The automatic mode has one screen for everybody: every turn
            // shows its translation large, and its languages.
            side: controller.automatic ? turn.speaker.other : side,
            showLanguages: controller.automatic,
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
class ChatBubble extends StatelessWidget {
  /// Creates a bubble holding [child].
  const ChatBubble({super.key, required this.own, required this.child});

  /// Whether the words are this person's: on the right.
  final bool own;

  /// The content.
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
  const _Caption({required this.text, this.own = true});

  /// The words so far; empty while only the voice was detected.
  final String text;

  /// Whether they are this person's.
  final bool own;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ChatBubble(
      own: own,
      child: Text(
        text.isEmpty ? '…' : '$text …',
        style: theme.textTheme.bodyLarge?.copyWith(
          fontStyle: FontStyle.italic,
          color: own
              ? theme.colorScheme.onSurfaceVariant
              : theme.colorScheme.onPrimaryContainer.withValues(alpha: 0.8),
        ),
      ),
    );
  }
}

/// One turn: what this person said with what the other person heard, or
/// what the other person said, translated, in large type.
class TurnTile extends StatelessWidget {
  /// Creates the tile of [turn], seen from [side].
  const TurnTile({
    super.key,
    required this.turn,
    required this.side,
    this.showLanguages = false,
    this.onReplay,
  });

  /// The turn.
  final Turn turn;

  /// Whose view this is.
  final Side side;

  /// Whether the tile names the languages of the turn.
  final bool showLanguages;

  /// Plays the spoken translation again; null when there is none.
  final VoidCallback? onReplay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final strings = AppStrings.of(context);
    final own = turn.speaker == side;
    final failed = turn.status == TurnStatus.failed;
    final translation = failed
        ? (turn.error ?? strings.translationFailed)
        : turn.translation.isEmpty
        ? '…'
        : turn.translation;
    if (own) {
      // What this person said, and below it what the other person heard.
      return ChatBubble(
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
    return ChatBubble(
      own: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (showLanguages)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Text(
                '${strings.languageName(turn.from)} → '
                '${strings.languageName(turn.to)}',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: onBubble.withValues(alpha: 0.8),
                ),
              ),
            ),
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
                  tooltip: strings.playAgain,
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
