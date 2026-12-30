/// A conversation: the newest turn large, the earlier ones quiet above it,
/// and the live captions.
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../conversation/conversation_controller.dart';
import 'conversation_list.dart';
import 'fitted_text.dart';
import 'problem_text.dart';
import 'strings/app_strings.dart';

/// The size of the newest translation, before the phone's text size.
const double newestTextSize = 26;

/// The size of what this person says, before the phone's text size.
const double ownTextSize = 18;

/// The size of the earlier turns and of the other language.
const double _quietTextSize = 14;

/// The height of a line of large text, in font sizes.
const double _lineHeight = 1.2;

/// The smallest size of the newest translation on a phone with the normal
/// text size.
const double _smallestNewest = 22;

/// The space around the main text of a turn: the padding, and a line of the
/// other language.
const double _aroundText = 44;

/// The turns and the live caption, newest at the bottom: what this person
/// said on the right, what the other said (translated) on the left. Linked
/// to the other phone, what the other person is saying shows on the left as
/// they talk, in their language.
class ConversationView extends StatefulWidget {
  /// Creates the list of [side], from [controller].
  const ConversationView({
    super.key,
    required this.side,
    required this.controller,
    this.padding = const EdgeInsets.fromLTRB(12, 16, 12, 4),
    this.bothLanguages = true,
    this.showOwnCaption = true,
  });

  /// Whose view this is.
  final Side side;

  /// The conversation.
  final ConversationController controller;

  /// Around the turns.
  final EdgeInsets padding;

  /// Whether the earlier turns show both languages. One half of a shared
  /// screen needs only its own: the other half shows the other one.
  final bool bothLanguages;

  /// Whether the words this person is saying show here.
  final bool showOwnCaption;

  @override
  State<ConversationView> createState() => _ConversationViewState();
}

class _ConversationViewState extends State<ConversationView> {
  /// The translation that is read aloud.
  final GlobalKey _translation = GlobalKey();

  /// What the voice reads now in [turn], when this view shows it large.
  ReadAloud? _reading(Turn turn, {required bool own}) {
    final spoken = widget.controller.spoken;
    if (own || spoken == null || spoken.turn != turn) return null;
    final sentences = turn.translations;
    if (spoken.sentence >= sentences.length) return null;
    final start = sentences
        .take(spoken.sentence)
        .fold(0, (sum, s) => sum + s.length + 1);
    return ReadAloud(
      clip: spoken,
      start: start,
      end: start + sentences[spoken.sentence].length,
      length: spoken.length,
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final turns = controller.turns.reversed.toList();
    final mine = controller.activeSide == widget.side;
    final caption = mine ? controller.partial : '';
    // Voice detected but no words yet: show that something is coming.
    final hasCaption =
        widget.showOwnCaption &&
        (caption.isNotEmpty || (mine && controller.hearing));
    final partnerCaption = controller.linked && controller.partnerTalking;
    final captions = [
      if (partnerCaption) (controller.partnerPartial, false),
      if (hasCaption) (caption, true),
    ];
    // The automatic mode has one screen for everybody: every turn shows its
    // translation large, and its languages.
    Side sideOf(Turn turn) =>
        controller.automatic ? turn.speaker.other : widget.side;
    final newest = turns.firstOrNull;
    return LayoutBuilder(
      builder: (context, constraints) {
        final scaler = MediaQuery.textScalerOf(context);
        // In half a screen the room is for the question while it is
        // answered: the last words are enough to see that the phone hears.
        final captionLines = widget.bothLanguages ? 4 : 2;
        return ConversationList(
          padding: widget.padding,
          itemCount: turns.length + captions.length,
          newest: (newest?.id, captions.length),
          keepTop: captions.isEmpty,
          textKey: _translation,
          reading: newest == null || captions.isNotEmpty
              ? null
              : _reading(newest, own: newest.speaker == sideOf(newest)),
          itemBuilder: (context, index) {
            if (index < captions.length) {
              final (text, own) = captions[index];
              return _Caption(
                text: text,
                own: own,
                // On a small phone most of the height is the question's.
                size: math.min(
                  scaler.scale(ownTextSize),
                  math.max(ownTextSize, constraints.maxHeight / 6),
                ),
                maxLines: captionLines,
              );
            }
            final turn = turns[index - captions.length];
            final own = turn.speaker == sideOf(turn);
            return TurnTile(
              key: ValueKey(turn.id),
              turn: turn,
              side: sideOf(turn),
              // What the other person said stays large while this person
              // answers it.
              newest: turn == newest,
              height: constraints.maxHeight,
              textKey: turn == newest && !own ? _translation : null,
              bothLanguages:
                  widget.bothLanguages || (turn == newest && captions.isEmpty),
              showLanguages: controller.automatic,
              // Not while someone answers.
              onReplay: captions.isEmpty && controller.canReplay(turn)
                  ? () => controller.replay(turn)
                  : null,
            );
          },
        );
      },
    );
  }
}

/// A block of text on the right ([own]) or on the left, filled while it is
/// the [newest].
class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.own,
    required this.child,
    this.newest = true,
    this.onTap,
  });

  /// Whether the words are this person's: on the right.
  final bool own;

  /// Whether it stands out.
  final bool newest;

  final VoidCallback? onTap;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const round = Radius.circular(18);
    const tail = Radius.circular(4);
    final shape = BorderRadius.only(
      topLeft: round,
      topRight: round,
      bottomLeft: own ? round : tail,
      bottomRight: own ? tail : round,
    );
    return Padding(
      // The free side tells who is speaking; what is read keeps its width.
      padding: EdgeInsets.only(top: 3, bottom: 3, left: own ? 40 : 0),
      child: Align(
        alignment: own ? Alignment.centerRight : Alignment.centerLeft,
        child: Material(
          color: !newest
              ? Colors.transparent
              : own
              ? scheme.surfaceContainerHighest
              : scheme.primaryContainer,
          borderRadius: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: newest
                  ? const EdgeInsets.fromLTRB(14, 8, 14, 10)
                  : const EdgeInsets.fromLTRB(14, 4, 14, 4),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// The words someone is saying, as they are recognized: the last lines.
class _Caption extends StatelessWidget {
  const _Caption({
    required this.text,
    required this.own,
    required this.size,
    required this.maxLines,
  });

  /// The words so far; empty while only the voice was detected.
  final String text;

  /// Whether they are this person's.
  final bool own;

  /// The size of the text.
  final double size;

  /// How many lines it may take from the turns above.
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodyLarge!.copyWith(
      fontSize: size,
      height: _lineHeight,
      fontStyle: FontStyle.italic,
      color: own
          ? theme.colorScheme.onSurfaceVariant
          : theme.colorScheme.onPrimaryContainer,
    );
    return _Bubble(
      own: own,
      child: LastWords(text, style: style, maxLines: maxLines),
    );
  }
}

/// One turn: what this person said with what the other person heard, or
/// what the other person said, translated, in large type. An earlier turn is
/// small and has no background.
class TurnTile extends StatelessWidget {
  /// Creates the tile of [turn], seen from [side].
  const TurnTile({
    super.key,
    required this.turn,
    required this.side,
    this.newest = true,
    this.height = double.infinity,
    this.textKey,
    this.bothLanguages = true,
    this.showLanguages = false,
    this.onReplay,
  });

  /// The turn.
  final Turn turn;

  /// Whose view this is.
  final Side side;

  /// Whether nobody said anything after it.
  final bool newest;

  /// The height of the list: the main text of the newest turn becomes
  /// smaller, within limits, to be whole in it.
  final double height;

  /// Finds the main text.
  final GlobalKey? textKey;

  /// Whether it shows what was said in the other language too.
  final bool bothLanguages;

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
        ? problemText(strings, turn.problem?.kind ?? ProblemKind.translating)
        : turn.translation.isEmpty
        ? '…'
        : turn.translation;
    // What this person reads first: their own words, or the translation of
    // the other person's.
    final (main, other) = own
        ? (turn.source, translation)
        : (translation, turn.source);
    final quiet = newest && !own
        ? scheme.onPrimaryContainer
        : scheme.onSurfaceVariant;
    // With the phone's text size, but never as large as what matters most.
    final scaler = MediaQuery.textScalerOf(context);
    final size = scaler.scale(own ? ownTextSize : newestTextSize);
    // A short sentence needs two or three lines.
    final threeLines = (height - _aroundText) / (3 * _lineHeight);
    final smallest = math.min(
      math.max(own ? ownTextSize : _smallestNewest, size * 0.65),
      math.max(ownTextSize, threeLines),
    );
    final quietSize = math.min(
      scaler.scale(_quietTextSize),
      math.max(_quietTextSize, math.min(size, threeLines) * 0.6),
    );
    final mainStyle = newest
        ? theme.textTheme.titleLarge!.copyWith(
            fontSize: size,
            height: _lineHeight,
            fontWeight: own ? FontWeight.w400 : FontWeight.w500,
            color: own ? scheme.onSurface : scheme.onPrimaryContainer,
          )
        : theme.textTheme.bodyMedium!.copyWith(
            fontSize: quietSize,
            color: quiet,
          );
    final otherStyle = theme.textTheme.bodyMedium!.copyWith(
      fontSize: newest ? quietSize : quietSize * 0.86,
      color: quiet,
    );
    TextStyle orError(TextStyle style, {required bool isTranslation}) =>
        failed && isTranslation ? style.copyWith(color: scheme.error) : style;
    final replay = onReplay;
    final showOther = bothLanguages || (own && failed);
    final text = FittedText(
      main,
      textKey: textKey,
      style: orError(mainStyle, isTranslation: !own),
      smallest: newest ? smallest : quietSize,
      height: height - _aroundText,
    );
    Widget withReplay(Widget child) => own || replay == null
        ? child
        : Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Flexible(child: child),
              const SizedBox(width: 8),
              Icon(Icons.replay, size: 20, color: quiet),
            ],
          );
    // One element with both texts, for screen readers and for the end-to-end
    // test (tool/e2e/run.sh), which finds it by its number.
    return MergeSemantics(
      child: Semantics(
        identifier: 'turn-${turn.id}',
        onTapHint: own || replay == null ? null : strings.playAgain,
        child: _Bubble(
          own: own,
          newest: newest,
          // The person the translation is for can hear it again.
          onTap: own ? null : replay,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (showLanguages)
                Text(
                  '${strings.languageName(turn.from)} → '
                  '${strings.languageName(turn.to)}',
                  style: theme.textTheme.labelMedium?.copyWith(color: quiet),
                ),
              // Beside the only text, or at the end of the second one.
              if (showOther) text else withReplay(text),
              if (showOther)
                withReplay(
                  Text(
                    other,
                    style: orError(otherStyle, isTranslation: own),
                    textScaler: TextScaler.noScaling,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
