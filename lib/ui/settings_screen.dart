/// Languages, conversation, recognizer, speech speed, licences and source code.
library;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/licences.dart';
import '../app/services.dart';
import '../catalog/catalog.dart';
import '../conversation/turn.dart';
import '../core/storage/settings_store.dart';
import 'language_selection.dart';

/// Minimum and maximum of the speech speed slider.
const double _minSpeed = 0.7;
const double _maxSpeed = 1.5;

const Map<PauseLength, String> _pauseNames = {
  PauseLength.short: 'Short',
  PauseLength.normal: 'Normal',
  PauseLength.long: 'Long',
};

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
    final store = services.settings;
    final high = services.tier == DeviceTier.high;
    final ramGb = (services.totalRamBytes / (1024 * 1024 * 1024))
        .toStringAsFixed(1);
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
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
              const _SectionHeader('Languages'),
              _LanguageTile(
                title: 'Top language',
                code: settings.topLanguage,
                onSelected: (c) => selectLanguage(store, Side.top, c),
              ),
              _LanguageTile(
                title: 'Bottom language',
                code: settings.bottomLanguage,
                onSelected: (c) => selectLanguage(store, Side.bottom, c),
              ),
              const _SectionHeader('Conversation'),
              SwitchListTile(
                title: const Text('Hands-free turn-taking'),
                subtitle: const Text(
                  'After a translation is spoken, listen to the other '
                  'person without a tap.',
                ),
                value: settings.handsFree,
                onChanged: (on) =>
                    store.update(settings.copyWith(handsFree: on)),
              ),
              ListTile(
                title: const Text('Pause before translating'),
                subtitle: const Text(
                  'A longer pause lets people stop to think in the middle '
                  'of a sentence.',
                ),
                trailing: Text(
                  '${settings.pause.seconds.toStringAsFixed(1)} s',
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
                          label: Text(_pauseNames[pause]!),
                        ),
                    ],
                    selected: {settings.pause},
                    onSelectionChanged: (selected) =>
                        store.update(settings.copyWith(pause: selected.single)),
                  ),
                ),
              ),
              ListTile(
                title: const Text('Voice'),
                subtitle: Text(
                  'Slovak has a female voice only, and speaks with it '
                  'whatever you choose.',
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<VoiceGender>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(
                        value: VoiceGender.female,
                        label: Text('Female'),
                      ),
                      ButtonSegment(
                        value: VoiceGender.male,
                        label: Text('Male'),
                      ),
                    ],
                    selected: {settings.voice},
                    onSelectionChanged: (selected) =>
                        store.update(settings.copyWith(voice: selected.single)),
                  ),
                ),
              ),
              ListTile(
                title: const Text('Speech speed'),
                trailing: Text(
                  '${speed.toStringAsFixed(1)}×',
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
                  label: '${speed.toStringAsFixed(1)}×',
                  onChanged: (v) => setState(() => _dragSpeed = v),
                  onChangeEnd: (v) {
                    setState(() => _dragSpeed = null);
                    store.update(settings.copyWith(speechSpeed: v));
                  },
                ),
              ),
              const _SectionHeader('Recognition'),
              SwitchListTile(
                title: const Text('High-accuracy recognition (Nemotron)'),
                subtitle: Text(
                  '$ramGb GB RAM, ${services.tier.name} tier'
                  '${high ? '' : ': needs a phone with 6 GB or more'}',
                ),
                value: high && settings.useNemotron,
                onChanged: high
                    ? (on) => store.update(settings.copyWith(useNemotron: on))
                    : null,
              ),
              const _SectionHeader('About'),
              ListTile(
                title: const Text('Licences'),
                leading: const Icon(Icons.description_outlined),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => showLicensePage(
                  context: context,
                  applicationName: 'Tradai',
                  applicationLegalese: appLegalese,
                ),
              ),
              ListTile(
                title: const Text('Source code'),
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
                      const SnackBar(content: Text('Address copied')),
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

/// A language setting: the current language, and a list to choose from.
class _LanguageTile extends StatelessWidget {
  const _LanguageTile({
    required this.title,
    required this.code,
    required this.onSelected,
  });

  final String title;
  final String code;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      title: Text(title),
      subtitle: Text(Catalog.language(code).nativeName),
      trailing: const Icon(Icons.chevron_right),
      onTap: () async {
        final chosen = await showDialog<String>(
          context: context,
          builder: (context) => SimpleDialog(
            title: Text(title),
            children: [
              for (final language in Catalog.languages)
                SimpleDialogOption(
                  onPressed: () => Navigator.of(context).pop(language.code),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      Expanded(child: Text(language.nativeName)),
                      if (language.code == code)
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
