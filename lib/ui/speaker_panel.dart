/// One half of the conversation screen.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/services.dart';
import '../app/theme.dart';
import '../catalog/catalog.dart';
import '../conversation/conversation_controller.dart';
import '../core/storage/settings_store.dart' show TextSize;
import 'conversation_view.dart';
import 'fitted_text.dart';
import 'language_selection.dart';
import 'large_text.dart';
import 'mic_button.dart';
import 'packs_screen.dart' show PacksScreen, megabytes;
import 'problem_text.dart';
import 'strings/app_strings.dart';

/// A half this high or lower shows less at a time.
const double _smallHalf = 290;

/// The panel of one person: conversation, language, microphone.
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
    return LayoutBuilder(
      builder: (context, constraints) => ListenableBuilder(
        listenable: Listenable.merge([
          services.controller,
          services.settings,
          services.packs,
        ]),
        builder: (context, _) {
          final controller = services.controller;
          // On a small phone or with large text there is no room for the
          // words being said beside the question they answer: they take
          // the place of the hint, and nothing moves.
          final small =
              constraints.maxHeight < _smallHalf ||
              hasLargeText(context) ||
              services.settings.value.textSize != TextSize.normal;
          final code = controller.language(_side);
          final ready = controller.ready;
          final strings = AppStrings.forLanguage(code);
          final problem = controller.problem;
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
              icon: problemIcon(problem.kind),
              iconColor: scheme.error,
              title: problemText(strings, problem.kind),
              actions: [
                if (problem.kind == ProblemKind.packs)
                  _OpenPacksButton(label: strings.openPacks),
                if (problem.kind == ProblemKind.microphoneBlocked)
                  OpenSettingsButton(controller: controller, strings: strings),
                // After the fix (packs reinstalled, permission granted).
                if (problem.kind == ProblemKind.packs ||
                    problem.kind == ProblemKind.microphoneBlocked)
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
            body = ConversationView(
              side: _side,
              controller: controller,
              bothLanguages: false,
              showOwnCaption: !small,
              strings: strings,
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
            );
          }
          // A notice brings its own action; the microphone would only repeat
          // it (or be disabled), and the half is short on small phones.
          final notice = !ready || problem != null;
          final moment = _Moment.of(controller, _side);
          // Each half is a rounded card. The half that is listened to and the
          // half that is spoken to are tinted and outlined, each in its own
          // colour, so whose moment it is shows from across a table.
          final accent = notice ? null : moment.accent(scheme);
          final talking = controller.turns.isNotEmpty;
          final conversation = talking || (moment.hearing && !small);
          // Linked, the top half is the other phone, which speaks for itself.
          final muted = controller.linked && _side == Side.top
              ? null
              : controller.isMuted(_side);
          final language = _LanguagePill(
            code: code,
            picking: _picking,
            onTap: () => setState(() => _picking = !_picking),
          );
          final mute = muted == null
              ? null
              : _MuteButton(
                  code: code,
                  strings: strings,
                  muted: muted,
                  onPressed: () => controller.setMuted(_side, !muted),
                );
          // A screen reader reads a half with the voice of its language.
          return Semantics(
            container: true,
            explicitChildNodes: true,
            localeForSubtree: Locale(code),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOut,
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              decoration: BoxDecoration(
                color: halfColor(scheme, accent),
                borderRadius: BorderRadius.circular(28),
                border: Border.all(
                  color: accent ?? Colors.transparent,
                  width: 3,
                ),
              ),
              child: _picking || notice
                  // The choice takes the place of the conversation while open.
                  ? Column(
                      children: [
                        const SizedBox(height: 8),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // As wide as the mute button, so the language
                            // stays in the middle of the half.
                            if (mute != null)
                              const SizedBox(width: kMinInteractiveDimension),
                            Flexible(child: language),
                            ?mute,
                          ],
                        ),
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
                      ],
                    )
                  : Column(
                      children: [
                        Expanded(
                          // Nothing was said yet: the language is what tells
                          // people which half is theirs.
                          child: conversation ? body : Center(child: language),
                        ),
                        _Controls(
                          moment: moment,
                          level: controller.inputLevel,
                          onTap: () => controller.tap(_side),
                          strings: strings,
                          words: small && moment.hearing
                              ? controller.partial
                              : '',
                          large: !talking,
                          start: conversation ? language : null,
                          end: mute,
                        ),
                      ],
                    ),
            ),
          );
        },
      ),
    );
  }
}

/// What is going on for the person of one half.
enum _Moment {
  /// Nobody waits for this person; a tap lets them speak.
  idle,

  /// The models load.
  preparing,

  /// The app waits for this person's voice.
  waiting,

  /// The same, after the other person's words were spoken to them.
  yourTurn,

  /// The app hears this person.
  hearsYou,

  /// This person spoke but nothing was understood.
  notHeard,

  /// What this person said is being translated.
  translating,

  /// The app speaks to this person.
  spokenTo,

  /// The app speaks this person's words to the other one.
  spokenFor,

  /// A call, an alarm or another app has the phone's sound.
  paused;

  factory _Moment.of(ConversationController controller, Side side) {
    final mine = controller.activeSide == side;
    if (mine && controller.phase == ConversationPhase.preparing) {
      return preparing;
    }
    if (controller.interrupted) return paused;
    if (controller.speaking) {
      // A tap interrupts on either half; the one that is spoken to shows it.
      return controller.spokenTo == side.other ? spokenFor : spokenTo;
    }
    if (mine && controller.phase == ConversationPhase.listening) {
      if (controller.hearing) return hearsYou;
      if (controller.notHeard == side) return notHeard;
      return controller.handedOver == side ? yourTurn : waiting;
    }
    return controller.busy.contains(side) ? translating : idle;
  }

  /// Whether the app hears this person now.
  bool get hearing => this == hearsYou;

  /// Whether the app listens to this person.
  bool get listening => switch (this) {
    waiting || yourTurn || hearsYou || notHeard => true,
    _ => false,
  };

  /// The colour of the half; null for a half that only looks on.
  Color? accent(ColorScheme scheme) => listening || this == preparing
      ? scheme.primary
      : this == spokenTo
      ? scheme.tertiary
      : null;

  /// What the button shows.
  MicState get button => switch (this) {
    preparing => MicState.preparing,
    waiting || yourTurn || notHeard => MicState.waiting,
    hearsYou => MicState.hearing,
    spokenTo => MicState.speaking,
    idle || translating || spokenFor || paused => MicState.idle,
  };

  /// The line above the button.
  String hint(AppStrings strings) => switch (this) {
    idle => strings.tap,
    preparing => strings.preparing,
    waiting => strings.speakNow,
    yourTurn => strings.yourTurn,
    hearsYou => strings.listening,
    notHeard => strings.notHeard,
    translating => strings.translating,
    spokenTo => strings.speaking,
    spokenFor => strings.partnerHears,
    paused => strings.interruptedHint,
  };
}

/// The language of the half; a tap opens the language choice.
class _LanguagePill extends StatelessWidget {
  const _LanguagePill({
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
    // Inline choices instead of a popup menu: popups are not rotated with
    // the half and would be upside down for the other person.
    return Material(
      color: raisedColor(scheme),
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.only(left: 12, right: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  // Smaller rather than cut, on a small phone.
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      Catalog.language(code).nativeName,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                ),
                const SizedBox(width: 2),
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

/// Mutes the voice of the half's language.
class _MuteButton extends StatelessWidget {
  const _MuteButton({
    required this.code,
    required this.strings,
    required this.muted,
    required this.onPressed,
  });

  final String code;
  final AppStrings strings;
  final bool muted;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final name = Catalog.language(code).nativeName;
    return IconButton(
      icon: Icon(muted ? Icons.volume_off : Icons.volume_up_outlined),
      color: muted ? scheme.error : scheme.onSurfaceVariant,
      tooltip: muted
          ? strings.unmuteLanguage(name)
          : strings.muteLanguage(name),
      isSelected: muted,
      onPressed: onPressed,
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
    // The icon makes room for the words when those are large.
    final large = hasLargeText(context);
    // Compact, so it fits a half screen of a small phone: the text grows less
    // than elsewhere, and scrolls above the actions, which stay in sight.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.5,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: SingleChildScrollView(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!large) ...[
                        Icon(
                          icon,
                          size: 28,
                          color: iconColor ?? theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 12),
                      ],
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
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: actions,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The line that says what to do now and, under it, the microphone between
/// the language and the mute button.
class _Controls extends StatelessWidget {
  const _Controls({
    required this.moment,
    required this.level,
    required this.onTap,
    required this.strings,
    required this.words,
    required this.large,
    required this.start,
    required this.end,
  });

  final _Moment moment;
  final ValueListenable<double> level;
  final VoidCallback onTap;
  final AppStrings strings;

  /// What this person is saying, to show in place of the hint; empty to
  /// show the hint.
  final String words;

  /// Whether the button invites to start: large, as there is no text yet.
  final bool large;

  /// Beside the button.
  final Widget? start;
  final Widget? end;

  @override
  Widget build(BuildContext context) {
    final size = large ? MicButton.largeSize : MicButton.smallSize;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
      // The translation needs the room more than the hint does.
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.5,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Above the button, where no hand covers it.
            _Hint(moment: moment, strings: strings, words: words),
            // Room for the level ring, so it never covers the hint.
            SizedBox(height: large ? 12 : 8),
            Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: start ?? const SizedBox.shrink(),
                  ),
                ),
                const SizedBox(width: 8),
                MicButton(
                  state: moment.button,
                  strings: strings,
                  level: level,
                  size: size,
                  onPressed: onTap,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: end ?? const SizedBox.shrink(),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// What to do now, in the language of the half, or what is being said.
class _Hint extends StatelessWidget {
  const _Hint({
    required this.moment,
    required this.strings,
    required this.words,
  });

  final _Moment moment;
  final AppStrings strings;
  final String words;

  /// The height of a line, in font sizes.
  static const double _lineHeight = 1.25;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final accent = moment.accent(scheme);
    final size = MediaQuery.textScalerOf(context).scale(16);
    final style = theme.textTheme.bodyLarge!.copyWith(
      fontSize: size,
      height: _lineHeight,
      color: moment == _Moment.notHeard
          ? scheme.error
          : accent ?? scheme.onSurfaceVariant,
      fontWeight: accent != null ? FontWeight.w600 : null,
    );
    if (words.isNotEmpty) {
      return LastWords(
        words,
        style: style.copyWith(
          fontStyle: FontStyle.italic,
          fontWeight: FontWeight.w400,
          color: scheme.onSurface,
        ),
        maxLines: 1,
        textAlign: TextAlign.center,
      );
    }
    final hint = moment.hint(strings);
    // Read out to screen readers as it changes.
    return Semantics(
      liveRegion: true,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 200),
        // One line if a little smaller is enough for that, as each line is
        // taken from the conversation.
        child: FittedText(
          hint,
          key: ValueKey(hint),
          style: style,
          smallest: size * 0.7,
          height: size * _lineHeight + 1,
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}
