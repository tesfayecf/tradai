/// Languages, recognizer, speech speed and licences.
library;

import 'package:material_ui/material_ui.dart';

import '../app/services.dart';
import '../catalog/catalog.dart';
import '../conversation/turn.dart';
import '../core/storage/settings_store.dart';
import 'language_selection.dart';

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
            children: [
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
              const Divider(),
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
              const Divider(),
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
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: SegmentedButton<PauseLength>(
                  segments: [
                    for (final pause in PauseLength.values)
                      ButtonSegment(
                        value: pause,
                        label: Text(
                          '${_pauseNames[pause]} '
                          '(${pause.seconds.toStringAsFixed(1)} s)',
                        ),
                      ),
                  ],
                  selected: {settings.pause},
                  onSelectionChanged: (selected) =>
                      store.update(settings.copyWith(pause: selected.single)),
                ),
              ),
              const Divider(),
              ListTile(
                title: const Text('Speech speed'),
                subtitle: Slider(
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
                trailing: Text('${speed.toStringAsFixed(1)}×'),
              ),
              const Divider(),
              ListTile(
                title: const Text('Licences'),
                leading: const Icon(Icons.description_outlined),
                onTap: () => showLicensePage(
                  context: context,
                  applicationName: 'Tradai',
                  applicationLegalese:
                      'Tradai is free software, licensed under the GNU '
                      'General Public License, version 3 or later '
                      '(GPL-3.0-or-later).',
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

const Map<PauseLength, String> _pauseNames = {
  PauseLength.short: 'Short',
  PauseLength.normal: 'Normal',
  PauseLength.long: 'Long',
};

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
      trailing: DropdownMenu<String>(
        key: ValueKey('$title/$code'),
        initialSelection: code,
        requestFocusOnTap: false,
        dropdownMenuEntries: [
          for (final language in Catalog.languages)
            DropdownMenuEntry(value: language.code, label: language.nativeName),
        ],
        onSelected: (c) {
          if (c != null) onSelected(c);
        },
      ),
    );
  }
}
