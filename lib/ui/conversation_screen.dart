/// The main screen: two speaker panels and a slim bar between them.
library;

import 'package:material_ui/material_ui.dart';

import '../app/services.dart';
import '../conversation/conversation_controller.dart';
import 'automatic_screen.dart';
import 'large_text.dart';
import 'link_screen.dart';
import 'packs_screen.dart';
import 'problem_text.dart';
import 'settings_screen.dart';
import 'speaker_panel.dart';
import 'strings/app_strings.dart';

/// Split screen with one [SpeakerPanel] per person.
///
/// The top panel is rotated by 180 degrees so the person on the other side
/// of the phone can read it.
class ConversationScreen extends StatefulWidget {
  /// Creates the screen.
  const ConversationScreen({super.key});

  @override
  State<ConversationScreen> createState() => _ConversationScreenState();
}

class _ConversationScreenState extends State<ConversationScreen> {
  ConversationController? _controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = AppScope.of(context).controller;
    if (controller != _controller) {
      _controller?.removeListener(_showError);
      _controller = controller..addListener(_showError);
    }
  }

  @override
  void dispose() {
    _controller?.removeListener(_showError);
    super.dispose();
  }

  void _showError() {
    final controller = _controller;
    final problem = controller?.lastProblem;
    if (controller == null || problem == null || !mounted) return;
    final text = problemText(AppStrings.of(context), problem.kind);
    controller.clearError();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: RotatedBox(
                quarterTurns: 2,
                child: SpeakerPanel(side: Side.top),
              ),
            ),
            _MiddleBar(),
            Expanded(child: SpeakerPanel(side: Side.bottom)),
          ],
        ),
      ),
    );
  }
}

/// The bar between the halves. It belongs to neither person, so its two
/// symbols look the same from both sides; what the menu opens is upright for
/// the person at the bottom, as all other screens are. What the person
/// opposite needs is in their half.
class _MiddleBar extends StatelessWidget {
  const _MiddleBar();

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final strings = AppStrings.of(context);
    final settings = services.settings;
    return SizedBox(
      height: 48,
      child: Center(
        child: Material(
          color: Theme.of(context).colorScheme.surfaceContainerHigh,
          shape: const StadiumBorder(),
          child: ListenableBuilder(
            listenable: Listenable.merge([settings, services.controller]),
            builder: (context, _) {
              final missing = _missingPacks(services);
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: strings.swapLanguages,
                    icon: const Icon(Icons.swap_vert),
                    onPressed: () => settings.update(
                      settings.value.copyWith(
                        topLanguage: settings.value.bottomLanguage,
                        bottomLanguage: settings.value.topLanguage,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: strings.menu,
                    icon: Semantics(
                      label: missing > 0
                          ? '${strings.menu}. '
                                '${strings.languagePacksMissing(missing)}'
                          : strings.menu,
                      excludeSemantics: true,
                      child: Badge(
                        isLabelVisible: missing > 0,
                        label: Text('$missing'),
                        child: const Icon(Icons.menu),
                      ),
                    ),
                    onPressed: () => showModalBottomSheet<void>(
                      context: context,
                      showDragHandle: true,
                      // As high as it needs with large text.
                      isScrollControlled: true,
                      useSafeArea: true,
                      builder: (_) => const _Menu(),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// How many packs the conversation lacks.
int _missingPacks(AppServices services) =>
    services.packs.missing(services.controller.requiredPacks()).length;

/// The other screens, by name.
class _Menu extends StatelessWidget {
  const _Menu();

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final missing = _missingPacks(AppScope.of(context));
    // With large text the names alone fill the screen.
    final explain = !hasLargeText(context);
    Widget entry(
      IconData icon,
      String title,
      WidgetBuilder screen, {
      String? summary,
      Widget? trailing,
    }) => ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: summary != null && explain ? Text(summary) : null,
      trailing: trailing,
      contentPadding: const EdgeInsets.symmetric(horizontal: 24),
      onTap: () => Navigator.of(context)
        ..pop()
        ..push(MaterialPageRoute<void>(builder: screen)),
    );
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            entry(
              Icons.hearing,
              strings.automaticMode,
              (_) => const AutomaticScreen(),
              summary: strings.automaticSummary,
            ),
            entry(
              Icons.connect_without_contact,
              strings.connectToPhone,
              (_) => const LinkScreen(),
              summary: strings.linkSummary,
            ),
            entry(
              Icons.download_for_offline_outlined,
              strings.languagePacks,
              (_) => const PacksScreen(),
              trailing: missing == 0
                  ? null
                  : Badge(
                      largeSize: 24,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      label: Semantics(
                        label: strings.languagePacksMissing(missing),
                        excludeSemantics: true,
                        child: Text('$missing'),
                      ),
                    ),
            ),
            entry(
              Icons.settings_outlined,
              strings.settings,
              (_) => const SettingsScreen(),
            ),
          ],
        ),
      ),
    );
  }
}
