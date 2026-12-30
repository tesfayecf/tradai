/// A conversation: the newest turn large, the earlier ones quiet above it,
/// and the live captions.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/services.dart';
import '../app/theme.dart';
import '../conversation/conversation_controller.dart';
import '../core/storage/settings_store.dart' show TextSize;
import 'conversation_list.dart';
import 'fitted_text.dart';
import 'problem_text.dart';
import 'strings/app_strings.dart';

/// The size of the newest translation, before the phone's text size and
/// the setting.
const double newestTextSize = 26;

/// The size of what this person says, before the phone's text size and
/// the setting.
const double ownTextSize = 18;

/// The size of the earlier turns and of the other language.
const double _quietTextSize = 14;

/// The height of a line of large text, in font sizes.
const double _lineHeight = 1.2;

/// The smallest size of the newest translation on a phone with the normal
/// text size.
const double _smallestNewest = 22;

/// The size that every text may be reduced to, however large the size asked
/// for: whole is better than larger.
const double _largeEnough = 34;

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
    this.strings,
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

  /// The texts of this person's language; those of the interface when null.
  final AppStrings? strings;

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
        final factor = AppScope.of(context).settings.value.textSize.factor;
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
                  scaler.scale(ownTextSize * factor),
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
              textFactor: factor,
              height: constraints.maxHeight,
              textKey: turn == newest && !own ? _translation : null,
              bothLanguages:
                  widget.bothLanguages || (turn == newest && captions.isEmpty),
              showLanguages: controller.automatic,
              strings: widget.strings,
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
    this.onHold,
  });

  /// Whether the words are this person's: on the right.
  final bool own;

  /// Whether it stands out.
  final bool newest;

  final VoidCallback? onTap;

  /// Called with the place that is held; null when a screen reader asks.
  final ValueChanged<Offset?>? onHold;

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
    final hold = onHold;
    Offset? held;
    return Padding(
      // The free side tells who is speaking; what is read keeps its width.
      padding: EdgeInsets.only(
        top: newest ? 3 : 0,
        bottom: newest ? 3 : 0,
        left: own ? 40 : 0,
      ),
      child: Align(
        alignment: own ? Alignment.centerRight : Alignment.centerLeft,
        child: Material(
          color: !newest
              ? Colors.transparent
              : own
              ? raisedColor(scheme)
              : scheme.primaryContainer,
          borderRadius: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            onTapDown: (details) => held = details.globalPosition,
            onLongPress: hold == null
                ? null
                : () {
                    hold(held);
                    held = null;
                  },
            child: ConstrainedBox(
              // High enough to hit.
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: newest
                    ? const EdgeInsets.fromLTRB(14, 8, 14, 10)
                    : const EdgeInsets.fromLTRB(14, 4, 14, 4),
                child: child,
              ),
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
/// small and has no background. Holding one of its texts copies it.
class TurnTile extends StatefulWidget {
  /// Creates the tile of [turn], seen from [side].
  const TurnTile({
    super.key,
    required this.turn,
    required this.side,
    this.newest = true,
    this.textFactor = 1,
    this.height = double.infinity,
    this.textKey,
    this.bothLanguages = true,
    this.showLanguages = false,
    this.onReplay,
    this.strings,
  });

  /// The turn.
  final Turn turn;

  /// Whose view this is.
  final Side side;

  /// Whether nobody said anything after it.
  final bool newest;

  /// How many times larger than normal its main text is ([TextSize]).
  final double textFactor;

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

  /// The texts of the reader's language; those of the interface when null.
  final AppStrings? strings;

  @override
  State<TurnTile> createState() => _TurnTileState();
}

class _TurnTileState extends State<TurnTile> {
  /// How long "Copied" shows.
  static const Duration _copiedShows = Duration(milliseconds: 1600);

  /// Finds the text in the other language.
  final GlobalKey _other = GlobalKey();
  Timer? _copied;

  @override
  void dispose() {
    _copied?.cancel();
    super.dispose();
  }

  /// Copies the text that was held at [place]: [other] if it was there,
  /// otherwise [main].
  void _copy(String main, String other, Offset? place, AppStrings strings) {
    final box = _other.currentContext?.findRenderObject() as RenderBox?;
    final onOther =
        place != null &&
        box != null &&
        (Offset.zero & box.size).inflate(4).contains(box.globalToLocal(place));
    unawaited(Clipboard.setData(ClipboardData(text: onOther ? other : main)));
    unawaited(
      SemanticsService.sendAnnouncement(
        View.of(context),
        strings.copied,
        TextDirection.ltr,
      ),
    );
    _copied?.cancel();
    setState(() {
      _copied = Timer(_copiedShows, () => setState(() => _copied = null));
    });
  }

  @override
  Widget build(BuildContext context) {
    final TurnTile(
      :turn,
      :side,
      :newest,
      :textFactor,
      :height,
      :textKey,
      :bothLanguages,
      :showLanguages,
      :onReplay,
    ) = widget;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final strings = widget.strings ?? AppStrings.of(context);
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
    final size = scaler.scale(
      (own ? ownTextSize : newestTextSize) * textFactor,
    );
    // A short sentence needs two or three lines.
    final threeLines = (height - _aroundText) / (3 * _lineHeight);
    final smallest = math.min(
      (size * 0.65).clamp(own ? ownTextSize : _smallestNewest, _largeEnough),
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
        onLongPressHint: strings.copyText,
        child: _Bubble(
          own: own,
          newest: newest,
          // The person the translation is for can hear it again.
          onTap: own ? null : replay,
          onHold: (place) => _copy(main, other, place, strings),
          child: _Copied(
            text: _copied == null ? null : strings.copied,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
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
                      key: _other,
                      style: orError(otherStyle, isTranslation: own),
                      textScaler: TextScaler.noScaling,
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

/// Says over a turn that it was copied: where the person looks, and turned
/// with their half, which a snack bar is not.
class _Copied extends StatelessWidget {
  const _Copied({required this.text, required this.child});

  /// What to say; null to say nothing.
  final String? text;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final text = this.text;
    return Stack(
      children: [
        child,
        Positioned.fill(
          // Screen readers are told by an announcement.
          child: ExcludeSemantics(
            child: IgnorePointer(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 150),
                child: text == null
                    ? null
                    : Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Material(
                            color: scheme.inverseSurface,
                            shape: const StadiumBorder(),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(10, 6, 14, 6),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.check,
                                    size: 20,
                                    color: scheme.onInverseSurface,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    text,
                                    style: theme.textTheme.labelLarge?.copyWith(
                                      color: scheme.onInverseSurface,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
