/// What went wrong, in the person's language, and the way out of it.
library;

import 'package:material_ui/material_ui.dart';

import '../conversation/conversation_controller.dart';
import '../link/link_service.dart';
import 'strings/app_strings.dart';

/// Says a problem of the conversation in the language of [strings].
String problemText(AppStrings strings, ProblemKind kind) => switch (kind) {
  ProblemKind.packs => strings.packsProblem,
  ProblemKind.microphone => strings.micProblem,
  ProblemKind.microphoneBlocked => strings.micBlocked,
  ProblemKind.microphoneFailed => strings.micFailed,
  ProblemKind.listening => strings.listeningFailed,
  ProblemKind.translating => strings.translationFailed,
  ProblemKind.playback => strings.playbackFailed,
  ProblemKind.interrupted => strings.soundTaken,
  ProblemKind.partnerLanguage => strings.partnerLanguageUnknown,
  ProblemKind.partnerFailed => strings.partnerCouldNotTranslate,
  ProblemKind.partnerLeft => strings.partnerLeftBefore,
  ProblemKind.other => strings.somethingWentWrong,
};

/// The icon beside [problemText].
IconData problemIcon(ProblemKind kind) => switch (kind) {
  ProblemKind.microphone ||
  ProblemKind.microphoneBlocked ||
  ProblemKind.microphoneFailed => Icons.mic_off_outlined,
  ProblemKind.interrupted => Icons.volume_off_outlined,
  _ => Icons.error_outline,
};

/// Says a problem of the link to another phone in the language of [strings].
String linkProblemText(AppStrings strings, LinkProblem problem) =>
    switch (problem) {
      LinkProblem.busy => strings.linkBusy,
      LinkProblem.versions => strings.linkVersions,
      LinkProblem.declined => strings.linkDeclined,
      LinkProblem.noAnswer => strings.linkNoAnswer,
      LinkProblem.broke => strings.linkBroke,
      LinkProblem.unreachable => strings.linkUnreachable,
      LinkProblem.notTradai => strings.linkNotTradai,
      LinkProblem.cannotSearch => strings.linkCannotSearch,
      LinkProblem.lost => strings.linkLost,
      LinkProblem.restarted => strings.linkRestarted,
    };

/// Opens the phone's settings of the app, where a microphone that was refused
/// for good can be allowed ([ProblemKind.microphoneBlocked]).
class OpenSettingsButton extends StatelessWidget {
  /// Creates the button, in the language of [strings].
  const OpenSettingsButton({
    super.key,
    required this.controller,
    required this.strings,
  });

  /// Opens the settings.
  final ConversationController controller;

  /// The language of the label.
  final AppStrings strings;

  @override
  Widget build(BuildContext context) => FilledButton.icon(
    icon: const Icon(Icons.settings_outlined),
    label: Text(strings.openSettings),
    onPressed: controller.openPhoneSettings,
  );
}
