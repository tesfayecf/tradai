/// The main screen: two speaker panels and a slim bar between them.
library;

import 'package:material_ui/material_ui.dart';

import '../app/services.dart';
import '../conversation/conversation_controller.dart';
import 'automatic_screen.dart';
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

class _MiddleBar extends StatelessWidget {
  const _MiddleBar();

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final theme = Theme.of(context);
    final strings = AppStrings.of(context);
    // A small pill between the two halves, out of the way of both people.
    return SizedBox(
      height: 48,
      child: Center(
        child: Material(
          color: theme.colorScheme.surfaceContainerHigh,
          shape: const StadiumBorder(),
          child: ListenableBuilder(
            listenable: Listenable.merge([
              services.settings,
              services.controller,
            ]),
            builder: (context, _) {
              final missing = services.packs
                  .missing(services.controller.requiredPacks())
                  .length;
              final settings = services.settings;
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
                  IconButton(
                    tooltip: strings.languagePacks,
                    icon: Semantics(
                      label: missing > 0
                          ? strings.languagePacksMissing(missing)
                          : strings.languagePacks,
                      excludeSemantics: true,
                      child: Badge(
                        isLabelVisible: missing > 0,
                        label: Text('$missing'),
                        child: const Icon(Icons.download_for_offline_outlined),
                      ),
                    ),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const PacksScreen(),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: strings.automaticMode,
                    icon: const Icon(Icons.hearing),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const AutomaticScreen(),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: strings.connectToPhone,
                    icon: const Icon(Icons.connect_without_contact),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const LinkScreen(),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: strings.settings,
                    icon: const Icon(Icons.settings_outlined),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const SettingsScreen(),
                      ),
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
