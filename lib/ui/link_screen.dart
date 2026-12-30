/// Linking this phone to another one on the local network: finding it,
/// comparing a code, then talking, one person per phone.
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/services.dart';
import '../catalog/catalog.dart';
import '../conversation/conversation_controller.dart';
import '../link/addresses.dart';
import '../link/discovery.dart';
import '../link/link_service.dart';
import 'conversation_view.dart';
import 'language_selection.dart';
import 'large_text.dart';
import 'mic_button.dart';
import 'packs_screen.dart' show PacksScreen, megabytes;
import 'problem_text.dart';
import 'strings/app_strings.dart';

/// The name of the language [code] in that language; the code itself for a
/// language this version does not know.
String languageName(String code) =>
    Catalog.languages.where((l) => l.code == code).firstOrNull?.nativeName ??
    code;

/// Connects to another phone and holds the conversation with it.
///
/// Opening the screen announces this phone and lists the others; both
/// people compare a six-digit code, as when pairing Bluetooth devices, and
/// the conversation starts. Leaving the screen ends the link.
class LinkScreen extends StatefulWidget {
  /// Creates the screen; [addresses] reads this phone's addresses.
  const LinkScreen({super.key, this.addresses = localAddresses});

  /// This phone's addresses on the local network, shown for the other
  /// person to type when the phones do not find each other.
  final Future<List<String>> Function() addresses;

  @override
  State<LinkScreen> createState() => _LinkScreenState();
}

class _LinkScreenState extends State<LinkScreen> {
  AppServices? _services;
  LinkPhase? _phase;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_services != null) return;
    final services = _services = AppScope.of(context);
    services.link.addListener(_onLink);
    services.settings.addListener(_onSettings);
    unawaited(_search());
  }

  @override
  void dispose() {
    final services = _services;
    if (services != null) {
      services.link.removeListener(_onLink);
      services.settings.removeListener(_onSettings);
      unawaited(_leave(services));
    }
    super.dispose();
  }

  /// Announces this phone and looks for the others; the conversation of
  /// the shared phone pauses meanwhile.
  Future<void> _search() async {
    final services = _services!;
    await services.controller.endLinked();
    await services.controller.stop();
    // Left again before the conversation had stopped.
    if (!mounted) return;
    await services.link.start(
      name: services.deviceName,
      language: services.settings.value.bottomLanguage,
    );
  }

  static Future<void> _leave(AppServices services) async {
    await services.controller.endLinked();
    await services.link.stop();
  }

  void _onLink() {
    final services = _services!;
    final link = services.link;
    final phase = link.phase;
    if (phase == _phase) return;
    final was = _phase;
    _phase = phase;
    if (phase == LinkPhase.connected && services.controller.partner != link) {
      unawaited(HapticFeedback.mediumImpact());
      unawaited(services.controller.startLinked(link));
    } else if (phase == LinkPhase.ended && was != null) {
      unawaited(HapticFeedback.heavyImpact());
      unawaited(services.controller.stop());
    }
  }

  void _onSettings() {
    final services = _services!;
    services.link.setLanguage(services.settings.value.bottomLanguage);
  }

  /// Asks before leaving a conversation that is still on.
  Future<void> _confirmLeave(LinkService link) async {
    final strings = AppStrings.of(context);
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(strings.endConversationQuestion),
        content: Text(strings.partnerTold(link.partnerName)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(strings.stay),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(strings.end),
          ),
        ],
      ),
    );
    if (leave == true && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final strings = AppStrings.of(context);
    final link = services.link;
    return ListenableBuilder(
      listenable: link,
      builder: (context, _) {
        final phase = link.phase;
        final talking =
            phase == LinkPhase.connected || phase == LinkPhase.reconnecting;
        final Widget body;
        final String title;
        switch (phase) {
          case LinkPhase.off || LinkPhase.searching:
            title = strings.connectToPhone;
            body = _SearchView(link: link, addresses: widget.addresses);
          case LinkPhase.pairing:
            title = strings.checkNumber;
            body = _PairingView(link: link);
          case LinkPhase.connected || LinkPhase.reconnecting || LinkPhase.ended:
            title = link.partnerName;
            body = _LinkedConversation(onSearchAgain: _search);
        }
        return PopScope(
          canPop: !talking,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) unawaited(_confirmLeave(link));
          },
          child: Scaffold(
            appBar: AppBar(
              title: BarTitle(title),
              actions: [
                if (talking)
                  IconButton(
                    tooltip: strings.endConversation,
                    icon: const Icon(Icons.call_end),
                    onPressed: () => _confirmLeave(link),
                  ),
              ],
            ),
            body: SafeArea(child: body),
          ),
        );
      },
    );
  }
}

/// This phone's language, the phones nearby and the help for when they do
/// not show.
class _SearchView extends StatefulWidget {
  const _SearchView({required this.link, required this.addresses});

  final LinkService link;
  final Future<List<String>> Function() addresses;

  @override
  State<_SearchView> createState() => _SearchViewState();
}

class _SearchViewState extends State<_SearchView> {
  final TextEditingController _address = TextEditingController();
  List<String> _myAddresses = const [];
  String? _calling;
  String? _addressError;

  @override
  void initState() {
    super.initState();
    unawaited(_readAddresses());
  }

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  /// Reads this phone's addresses again: the network may have changed
  /// since the screen opened.
  Future<void> _readAddresses() async {
    final addresses = await widget.addresses();
    if (mounted) setState(() => _myAddresses = addresses);
  }

  Future<void> _call(NearbyPhone phone) async {
    setState(() => _calling = phone.identity.id);
    await widget.link.connect(phone);
    if (mounted) setState(() => _calling = null);
  }

  Future<void> _callAddress() async {
    final strings = AppStrings.of(context);
    final target = parseLinkAddress(_address.text);
    if (target == null) {
      setState(() => _addressError = strings.addressInvalid);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _addressError = null;
      _calling = target.$1;
    });
    await widget.link.connectTo(target.$1, target.$2);
    if (mounted) setState(() => _calling = null);
  }

  Future<void> _pickLanguage(AppServices services) async {
    final code = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) =>
          _LanguageSheet(selected: services.settings.value.bottomLanguage),
    );
    if (code == null) return;
    await selectLanguage(services.settings, Side.bottom, code);
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final strings = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final link = widget.link;
    final nearby = link.nearby;
    final problem = link.problem;
    final port = link.port;
    final shownAddresses = [
      for (final address in _myAddresses)
        port == null || port == defaultLinkPort ? address : '$address:$port',
    ].join(', ');
    final callingAddress =
        link.dialing &&
        _calling != null &&
        !nearby.any((phone) => phone.identity.id == _calling);
    return ListenableBuilder(
      listenable: services.settings,
      builder: (context, _) => ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.headphones, color: scheme.primary),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(
                      strings.linkIntro,
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.translate),
            title: Text(languageName(services.settings.value.bottomLanguage)),
            subtitle: Text(strings.yourLanguage),
            trailing: TextButton(
              onPressed: () => _pickLanguage(services),
              child: Text(strings.change),
            ),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.smartphone),
            title: Text(services.deviceName),
            subtitle: Text(strings.nameHint),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  strings.phonesNearby,
                  style: theme.textTheme.titleMedium,
                ),
              ),
              if (link.phase == LinkPhase.searching)
                const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (problem != null)
            _ProblemCard(
              message: linkProblemText(strings, problem),
              onClose: link.clearProblem,
            ),
          if (nearby.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                strings.lookingForPhones,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          for (final phone in nearby)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: const Icon(Icons.smartphone),
                title: Text(phone.identity.name),
                subtitle: Text(
                  link.dialing && _calling == phone.identity.id
                      ? strings.calling
                      : [
                          strings.speaks(languageName(phone.identity.language)),
                          if (phone.viaGateway) strings.sharesHotspot,
                        ].join(' · '),
                ),
                trailing: link.dialing && _calling == phone.identity.id
                    ? TextButton(
                        onPressed: link.cancelCall,
                        child: Text(strings.cancel),
                      )
                    : const Icon(Icons.chevron_right),
                onTap: link.dialing ? null : () => _call(phone),
              ),
            ),
          const SizedBox(height: 8),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.only(bottom: 8),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            title: Text(strings.notFindingTitle),
            onExpansionChanged: (open) {
              if (open) unawaited(_readAddresses());
            },
            children: [
              Text(strings.notFindingBody),
              const SizedBox(height: 12),
              if (shownAddresses.isNotEmpty)
                SelectableText(
                  strings.thisPhone(shownAddresses),
                  style: theme.textTheme.titleSmall,
                ),
              const SizedBox(height: 12),
              TextField(
                controller: _address,
                // A port follows a colon, which number pads lack.
                keyboardType: TextInputType.url,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  labelText: strings.otherAddress,
                  hintText: '192.168.1.23',
                  errorText: _addressError,
                  border: const OutlineInputBorder(),
                ),
                onSubmitted: (_) => _callAddress(),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: callingAddress
                    ? OutlinedButton(
                        onPressed: link.cancelCall,
                        child: Text(strings.cancel),
                      )
                    : FilledButton(
                        onPressed: link.dialing ? null : _callAddress,
                        child: Text(strings.connect),
                      ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The languages to choose from.
class _LanguageSheet extends StatelessWidget {
  const _LanguageSheet({required this.selected});

  final String selected;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final language in Catalog.languages)
            ChoiceChip(
              label: Text(language.nativeName),
              selected: language.code == selected,
              showCheckmark: false,
              onSelected: (_) => Navigator.of(context).pop(language.code),
            ),
        ],
      ),
    ),
  );
}

class _ProblemCard extends StatelessWidget {
  const _ProblemCard({required this.message, required this.onClose});

  final String message;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final strings = AppStrings.of(context);
    return Card(
      color: scheme.errorContainer,
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Icon(Icons.error_outline, color: scheme.onErrorContainer),
        title: Text(message, style: TextStyle(color: scheme.onErrorContainer)),
        trailing: IconButton(
          tooltip: strings.dismiss,
          icon: Icon(Icons.close, color: scheme.onErrorContainer),
          onPressed: onClose,
        ),
      ),
    );
  }
}

/// Both people compare the six digits; when they match on both phones,
/// nobody is in between.
class _PairingView extends StatelessWidget {
  const _PairingView({required this.link});

  final LinkService link;

  @override
  Widget build(BuildContext context) {
    final pairing = link.pairing;
    if (pairing == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final strings = AppStrings.of(context);
    final name = pairing.peer.name;
    final code = pairing.code;
    final shown = '${code.substring(0, 3)} ${code.substring(3)}';
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // With large text the number needs the room.
            if (!hasLargeText(context)) ...[
              Icon(
                Icons.verified_user_outlined,
                size: 40,
                color: scheme.primary,
              ),
              const SizedBox(height: 16),
            ],
            Text(
              pairing.incoming
                  ? strings.wantsToConnect(name)
                  : strings.connectingTo(name),
              style: theme.textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            Text(
              strings.speaks(languageName(pairing.peer.language)),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 24),
            Text(strings.compareNumbers, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            Semantics(
              label: code.split('').join(' '),
              excludeSemantics: true,
              // Always in one line, to compare it at a glance.
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  shown,
                  style: theme.textTheme.displayMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    letterSpacing: 4,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 32),
            if (!pairing.confirmed)
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 12,
                runSpacing: 12,
                children: [
                  OutlinedButton(
                    onPressed: link.declineCode,
                    child: Text(
                      pairing.incoming ? strings.decline : strings.cancel,
                    ),
                  ),
                  FilledButton.icon(
                    icon: const Icon(Icons.check),
                    label: Text(strings.sameNumber),
                    onPressed: link.confirmCode,
                  ),
                ],
              )
            else ...[
              const SizedBox.square(
                dimension: 24,
                child: CircularProgressIndicator(strokeWidth: 3),
              ),
              const SizedBox(height: 12),
              Text(strings.waitingFor(name), textAlign: TextAlign.center),
              TextButton(
                onPressed: link.declineCode,
                child: Text(strings.cancel),
              ),
            ],
            const SizedBox(height: 16),
            Text(
              strings.differentNumbers(
                pairing.incoming && !pairing.confirmed
                    ? strings.decline
                    : strings.cancel,
              ),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The conversation with the other phone: its state, where the translation
/// is heard, the turns and the microphone.
class _LinkedConversation extends StatelessWidget {
  const _LinkedConversation({required this.onSearchAgain});

  final Future<void> Function() onSearchAgain;

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final ui = AppStrings.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([
        services.controller,
        services.link,
        services.packs,
        services.settings,
      ]),
      builder: (context, _) {
        final controller = services.controller;
        final link = services.link;
        final ended = link.phase == LinkPhase.ended;
        final strings = AppStrings.forLanguage(
          controller.language(Side.bottom),
        );
        final problem = controller.problem;
        final ready = controller.ready;
        final Widget? notice;
        if (!controller.linked && !ended) {
          notice = const Center(child: CircularProgressIndicator());
        } else if (!ready && !ended) {
          final missing = services.packs.missing(controller.requiredPacks());
          notice = _LinkNotice(
            icon: Icons.download_for_offline_outlined,
            title: ui.linkPacksNeeded(
              languageName(controller.language(Side.top)),
              languageName(controller.language(Side.bottom)),
              megabytes(missing.fold(0, (sum, p) => sum + p.downloadBytes)),
            ),
            actions: [
              FilledButton.icon(
                icon: const Icon(Icons.download),
                label: Text(strings.openPacks),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const PacksScreen()),
                ),
              ),
              TextButton(
                onPressed: () => controller.toggle(Side.bottom),
                child: Text(strings.retry),
              ),
            ],
          );
        } else if (problem != null && !ended) {
          notice = _LinkNotice(
            icon: problemIcon(problem.kind),
            title: problemText(strings, problem.kind),
            actions: [
              if (problem.kind == ProblemKind.microphoneBlocked)
                OpenSettingsButton(controller: controller, strings: strings),
              FilledButton.tonalIcon(
                icon: const Icon(Icons.refresh),
                label: Text(strings.retry),
                onPressed: () => controller.toggle(Side.bottom),
              ),
            ],
          );
        } else {
          notice = null;
        }
        return Column(
          children: [
            // With large text on a small phone these two would leave no room
            // for the conversation: they scroll within a third of the screen.
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height / 3,
              ),
              child: SingleChildScrollView(
                // Both only inform: they stop growing before the conversation
                // does, so that they are whole above it.
                child: MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1.3,
                  child: Column(
                    children: [
                      _StatusRow(link: link, controller: controller),
                      if (!ended) _RouteRow(controller: controller),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child:
                  notice ??
                  ConversationView(
                    side: Side.bottom,
                    controller: controller,
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  ),
            ),
            if (ended)
              _EndedBar(link: link, onSearchAgain: onSearchAgain)
            else if (notice == null)
              _LinkedMic(controller: controller, strings: strings),
          ],
        );
      },
    );
  }
}

/// Who the other phone is and whether it is reachable.
class _StatusRow extends StatelessWidget {
  const _StatusRow({required this.link, required this.controller});

  final LinkService link;
  final ConversationController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final strings = AppStrings.of(context);
    final (color, status) = switch (link.phase) {
      LinkPhase.connected => (scheme.primary, strings.connected),
      LinkPhase.reconnecting => (scheme.tertiary, strings.reconnecting),
      _ => (scheme.outline, strings.disconnected),
    };
    // Side by side when there is room, else one below the other.
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          children: [
            // Said when the phones were linked; large text needs the room.
            if (!hasLargeText(context))
              Text(
                strings.speaks(languageName(controller.language(Side.top))),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            Semantics(
              liveRegion: true,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                    ),
                    child: const SizedBox.square(dimension: 8),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(status, style: theme.textTheme.labelLarge),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Where the translation is heard.
class _RouteRow extends StatelessWidget {
  const _RouteRow({required this.controller});

  final ConversationController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final strings = AppStrings.of(context);
    final route = controller.audioRoute;
    final name = route.name.isEmpty ? strings.headphones : route.name;
    return Material(
      color: route.headphones
          ? scheme.surfaceContainerHigh
          : scheme.tertiaryContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            Icon(
              route.headphones ? Icons.headphones : Icons.volume_up_outlined,
              color: route.headphones
                  ? scheme.primary
                  : scheme.onTertiaryContainer,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                route.headphones
                    ? strings.headphonesPlaying(name)
                    : strings.speakerPlaying,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: route.headphones ? null : scheme.onTertiaryContainer,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LinkNotice extends StatelessWidget {
  const _LinkNotice({
    required this.icon,
    required this.title,
    required this.actions,
  });

  final IconData icon;
  final String title;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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

/// The microphone of this phone's person, and a stop button for the
/// translation that plays while they can still talk.
class _LinkedMic extends StatelessWidget {
  const _LinkedMic({required this.controller, required this.strings});

  final ConversationController controller;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final listening =
        controller.activeSide == Side.bottom &&
        controller.phase == ConversationPhase.listening;
    // In headphones the microphone stays on while the translation plays.
    final blocking = controller.speaking && !controller.fullDuplex;
    final MicState state;
    final String hint;
    var warn = false;
    if (controller.phase == ConversationPhase.preparing) {
      (state, hint) = (MicState.preparing, strings.preparing);
    } else if (controller.interrupted) {
      (state, hint) = (MicState.idle, strings.interruptedHint);
    } else if (blocking) {
      (state, hint) = (MicState.speaking, strings.speaking);
    } else if (listening && controller.hearing) {
      (state, hint) = (MicState.hearing, strings.listening);
    } else if (listening && controller.notHeard == Side.bottom) {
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
            child: Text(
              hint,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: warn ? scheme.error : null,
              ),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 12),
          if (controller.speaking && controller.fullDuplex)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: IconButton.filledTonal(
                tooltip: AppStrings.of(context).stopTranslation,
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

/// The other phone left, or could not be reached again.
class _EndedBar extends StatelessWidget {
  const _EndedBar({required this.link, required this.onSearchAgain});

  final LinkService link;
  final Future<void> Function() onSearchAgain;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final strings = AppStrings.of(context);
    final problem = link.problem;
    final message = Semantics(
      liveRegion: true,
      child: Text(
        problem == null
            ? strings.partnerLeft(link.partnerName)
            : linkProblemText(strings, problem),
        style: theme.textTheme.bodyLarge,
      ),
    );
    final button = FilledButton(
      onPressed: onSearchAgain,
      child: Text(strings.findPhones),
    );
    // Large text leaves no room for both beside each other.
    final stacked = hasLargeText(context);
    return Material(
      color: theme.colorScheme.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: stacked
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [message, const SizedBox(height: 12), button],
              )
            : Row(
                children: [
                  Expanded(child: message),
                  const SizedBox(width: 12),
                  button,
                ],
              ),
      ),
    );
  }
}
