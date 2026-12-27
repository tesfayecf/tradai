/// Makes the texts of the interface language available to the widgets.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/storage/settings_store.dart';
import 'app_strings.dart';
import 'widget_texts.dart';

/// Provides the [AppStrings] of the interface language to the widgets below.
///
/// The language is the one in the settings, or the phone's when the setting
/// follows the phone ([resolveInterfaceLanguage]). The scope rebuilds the
/// widgets that read it when the setting or the phone's language changes.
class StringsScope extends StatefulWidget {
  /// Creates the scope; [settings] is null until the settings are loaded,
  /// and the interface then follows the phone.
  const StringsScope({super.key, required this.settings, required this.child});

  /// The settings that hold the interface language.
  final SettingsStore? settings;

  /// The widgets that read the texts.
  final Widget child;

  /// The texts of the interface language. Without a scope above (in a test
  /// of a single screen) they are English.
  static AppStrings of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<_InheritedStrings>()
          ?.strings ??
      AppStrings.forLanguage('en');

  @override
  State<StringsScope> createState() => _StringsScopeState();
}

class _StringsScopeState extends State<StringsScope>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.settings?.addListener(_changed);
  }

  @override
  void didUpdateWidget(StringsScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.settings == widget.settings) return;
    oldWidget.settings?.removeListener(_changed);
    widget.settings?.addListener(_changed);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.settings?.removeListener(_changed);
    super.dispose();
  }

  @override
  void didChangeLocales(List<Locale>? locales) => _changed();

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final code = resolveInterfaceLanguage(
      widget.settings?.value.interfaceLanguage ?? phoneInterfaceLanguage,
      WidgetsBinding.instance.platformDispatcher.locale,
    );
    // Flutter's own widgets too: above the navigator, so in every screen.
    return Localizations.override(
      context: context,
      delegates: [WidgetTexts.delegate(code)],
      child: _InheritedStrings(
        language: code,
        strings: AppStrings.forLanguage(code),
        child: widget.child,
      ),
    );
  }
}

class _InheritedStrings extends InheritedWidget {
  const _InheritedStrings({
    required this.language,
    required this.strings,
    required super.child,
  });

  final String language;
  final AppStrings strings;

  @override
  bool updateShouldNotify(_InheritedStrings oldWidget) =>
      language != oldWidget.language;
}
