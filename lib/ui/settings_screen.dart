/// Languages, display, conversation, recognizer, speech speed, licences and
/// source code.
library;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/licences.dart';
import '../app/services.dart';
import '../catalog/catalog.dart';
import '../conversation/turn.dart';
import '../core/storage/settings_store.dart';
import 'conversation_view.dart' show newestTextSize;
import 'fitted_text.dart';
import 'language_selection.dart';
import 'strings/app_strings.dart';

/// Minimum and maximum of the speech speed slider.
const double _minSpeed = 0.7;
const double _maxSpeed = 1.5;

/// The settings screen.
class SettingsScreen extends StatefulWidget {
  /// Creates the screen.
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  double? _dragSpeed;

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final strings = AppStrings.of(context);
    final store = services.settings;
    final high = services.tier == DeviceTier.high;
    final ramGb = (services.totalRamBytes / (1024 * 1024 * 1024))
        .toStringAsFixed(1);
    return Scaffold(
      appBar: AppBar(title: Text(strings.settings)),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final settings = store.value;
          final speed = (_dragSpeed ?? settings.speechSpeed).clamp(
            _minSpeed,
            _maxSpeed,
          );
          return ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              _SectionHeader(strings.languagesSection),
              _LanguageTile(
                title: strings.interfaceLanguage,
                code: settings.interfaceLanguage,
                phoneChoice: strings.phoneLanguage,
                onSelected: (c) =>
                    store.update(settings.copyWith(interfaceLanguage: c)),
              ),
              _LanguageTile(
                title: strings.topLanguage,
                code: settings.topLanguage,
                onSelected: (c) => selectLanguage(store, Side.top, c),
              ),
              _LanguageTile(
                title: strings.bottomLanguage,
                code: settings.bottomLanguage,
                onSelected: (c) => selectLanguage(store, Side.bottom, c),
              ),
              _SectionHeader(strings.displaySection),
              _TextSizeSetting(
                size: settings.textSize,
                onSelected: (size) =>
                    store.update(settings.copyWith(textSize: size)),
              ),
              _ChoiceTile<ThemeChoice>(
                title: strings.themeTitle,
                hint: strings.themeHint,
                selected: settings.theme,
                choices: [
                  (ThemeChoice.phone, strings.themePhone),
                  (ThemeChoice.light, strings.themeLight),
                  (ThemeChoice.dark, strings.themeDark),
                ],
                onSelected: (theme) =>
                    store.update(settings.copyWith(theme: theme)),
              ),
              _SectionHeader(strings.conversationSection),
              SwitchListTile(
                title: Text(strings.handsFree),
                subtitle: Text(strings.handsFreeHint),
                value: settings.handsFree,
                onChanged: (on) =>
                    store.update(settings.copyWith(handsFree: on)),
              ),
              ListTile(
                title: Text(strings.pauseTitle),
                subtitle: Text(strings.pauseHint),
                trailing: Text(
                  strings.seconds(settings.pause.seconds),
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<PauseLength>(
                    showSelectedIcon: false,
                    segments: [
                      for (final pause in PauseLength.values)
                        ButtonSegment(
                          value: pause,
                          label: Text(switch (pause) {
                            PauseLength.short => strings.pauseShort,
                            PauseLength.normal => strings.pauseNormal,
                            PauseLength.long => strings.pauseLong,
                          }),
                        ),
                    ],
                    selected: {settings.pause},
                    onSelectionChanged: (selected) =>
                        store.update(settings.copyWith(pause: selected.single)),
                  ),
                ),
              ),
              ListTile(
                title: Text(strings.voiceTitle),
                subtitle: Text(strings.voiceHint),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<VoiceGender>(
                    showSelectedIcon: false,
                    segments: [
                      ButtonSegment(
                        value: VoiceGender.female,
                        label: Text(strings.voiceFemale),
                      ),
                      ButtonSegment(
                        value: VoiceGender.male,
                        label: Text(strings.voiceMale),
                      ),
                    ],
                    selected: {settings.voice},
                    onSelectionChanged: (selected) =>
                        store.update(settings.copyWith(voice: selected.single)),
                  ),
                ),
              ),
              ListTile(
                title: Text(strings.speechSpeed),
                trailing: Text(
                  strings.speed(speed),
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Slider(
                  min: _minSpeed,
                  max: _maxSpeed,
                  divisions: 8,
                  value: speed,
                  label: strings.speed(speed),
                  onChanged: (v) => setState(() => _dragSpeed = v),
                  onChangeEnd: (v) {
                    setState(() => _dragSpeed = null);
                    store.update(settings.copyWith(speechSpeed: v));
                  },
                ),
              ),
              _SectionHeader(strings.recognitionSection),
              SwitchListTile(
                title: Text(strings.nemotronTitle),
                subtitle: Text(
                  high
                      ? strings.nemotronHigh(ramGb)
                      : strings.nemotronStandard(ramGb),
                ),
                value: high && settings.useNemotron,
                onChanged: high
                    ? (on) => store.update(settings.copyWith(useNemotron: on))
                    : null,
              ),
              _SectionHeader(strings.aboutSection),
              ListTile(
                title: Text(strings.licences),
                leading: const Icon(Icons.description_outlined),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => showLicensePage(
                  context: context,
                  applicationName: 'Tradai',
                  applicationLegalese: appLegalese,
                ),
              ),
              ListTile(
                title: Text(strings.sourceCode),
                subtitle: const Text(sourceCodeUrl),
                leading: const Icon(Icons.code),
                trailing: const Icon(Icons.copy),
                onTap: () async {
                  await Clipboard.setData(
                    const ClipboardData(text: sourceCodeUrl),
                  );
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(
                      SnackBar(content: Text(strings.addressCopied)),
                    );
                },
              ),
            ],
          );
        },
      ),
    );
  }
}

/// The title of a group of settings.
class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 4),
      child: Text(
        text,
        style: theme.textTheme.labelLarge?.copyWith(
          color: theme.colorScheme.primary,
        ),
      ),
    );
  }
}

/// The size of the newest translation, with an example of it.
class _TextSizeSetting extends StatelessWidget {
  const _TextSizeSetting({required this.size, required this.onSelected});

  final TextSize size;
  final ValueChanged<TextSize> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final strings = AppStrings.of(context);
    String name(TextSize size) => switch (size) {
      TextSize.normal => strings.textSizeNormal,
      TextSize.large => strings.textSizeLarge,
      TextSize.largest => strings.textSizeLargest,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          title: Text(strings.textSizeTitle),
          subtitle: Text(name(size)),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: SegmentedButton<TextSize>(
            showSelectedIcon: false,
            segments: [
              for (final size in TextSize.values)
                ButtonSegment(
                  value: size,
                  // The same letter in three sizes needs no word.
                  label: Text(
                    'A',
                    semanticsLabel: name(size),
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(fontSize: 14 * size.factor, height: 1),
                  ),
                ),
            ],
            selected: {size},
            onSelectionChanged: (selected) => onSelected(selected.single),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
              child: FittedText(
                strings.textSizeExample,
                style: theme.textTheme.titleLarge!.copyWith(
                  fontSize: MediaQuery.textScalerOf(context)
                      .scale(newestTextSize * size.factor),
                  height: 1.2,
                  fontWeight: FontWeight.w500,
                  color: scheme.onPrimaryContainer,
                ),
                smallest: newestTextSize,
                height: double.infinity,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// A language setting: the current language, and a list to choose from.
class _LanguageTile extends StatelessWidget {
  const _LanguageTile({
    required this.title,
    required this.code,
    required this.onSelected,
    this.phoneChoice,
  });

  final String title;
  final String code;
  final ValueChanged<String> onSelected;

  /// The label of the choice that follows the phone, whose code is
  /// [phoneInterfaceLanguage]; null when there is no such choice.
  final String? phoneChoice;

  @override
  Widget build(BuildContext context) => _ChoiceTile<String>(
    title: title,
    selected: code,
    choices: [
      if (phoneChoice != null) (phoneInterfaceLanguage, phoneChoice!),
      for (final l in Catalog.languages) (l.code, l.nativeName),
    ],
    onSelected: onSelected,
  );
}

/// A setting with a few choices: the current one, and a list to choose from.
class _ChoiceTile<T> extends StatelessWidget {
  const _ChoiceTile({
    required this.title,
    required this.selected,
    required this.choices,
    required this.onSelected,
    this.hint,
  });

  final String title;
  final T selected;

  /// The choices and their names.
  final List<(T, String)> choices;

  final ValueChanged<T> onSelected;

  /// What helps to choose, shown with the list.
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final hint = this.hint;
    return ListTile(
      title: Text(title),
      subtitle: Text(choices.firstWhere((c) => c.$1 == selected).$2),
      trailing: const Icon(Icons.chevron_right),
      onTap: () async {
        final chosen = await showDialog<T>(
          context: context,
          builder: (context) => SimpleDialog(
            title: Text(title),
            children: [
              if (hint != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                  child: Text(hint),
                ),
              for (final (choice, label) in choices)
                SimpleDialogOption(
                  onPressed: () => Navigator.of(context).pop(choice),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      Expanded(child: Text(label)),
                      if (choice == selected)
                        Icon(
                          Icons.check,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                    ],
                  ),
                ),
            ],
          ),
        );
        if (chosen != null) onSelected(chosen);
      },
    );
  }
}
