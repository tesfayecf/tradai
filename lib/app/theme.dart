/// The colours and shapes of the app, light and dark.
library;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// The app's theme: teal, flat surfaces with rounded corners, and 48 dp
/// touch targets.
ThemeData tradaiTheme([Brightness brightness = Brightness.dark]) {
  final scheme = _colors(brightness);
  const buttonSize = Size(64, 48);
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      systemOverlayStyle: systemBars(scheme),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: scheme.surfaceContainerHigh,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: buttonSize),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(minimumSize: buttonSize),
    ),
    dividerTheme: DividerThemeData(
      color: scheme.outlineVariant,
      space: 1,
      thickness: 1,
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}

ColorScheme _colors(Brightness brightness) => ColorScheme.fromSeed(
  seedColor: Colors.teal,
  brightness: brightness,
  // The newest translation is read from across a table and in the sun: more
  // contrast than the 7 to 1 of the generated colours.
  primaryContainer: brightness == Brightness.dark
      ? const Color(0xFF004B43)
      : null,
  onPrimaryContainer: brightness == Brightness.dark
      ? const Color(0xFFE6FFFA)
      : const Color(0xFF00201C),
);

/// The background of one half of the conversation screen; tinted in [accent]
/// while the half stands out.
Color halfColor(ColorScheme scheme, [Color? accent]) {
  final color = scheme.brightness == Brightness.dark
      ? scheme.surfaceContainerLow
      : scheme.surfaceContainer;
  return accent == null
      ? color
      : Color.alphaBlend(accent.withValues(alpha: 0.1), color);
}

/// The background of what lies on a half: the language, and the words of its
/// person. Lighter than the half in both themes.
Color raisedColor(ColorScheme scheme) => scheme.brightness == Brightness.dark
    ? scheme.surfaceContainerHighest
    : scheme.surfaceContainerLowest;

/// The icons of the phone's own bars, so that they contrast with [scheme].
SystemUiOverlayStyle systemBars(ColorScheme scheme) {
  final icons = scheme.brightness == Brightness.dark
      ? Brightness.light
      : Brightness.dark;
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: icons,
    // iOS names the brightness of the bar, not of its icons.
    statusBarBrightness: scheme.brightness,
    systemNavigationBarColor: scheme.surface,
    systemNavigationBarIconBrightness: icons,
  );
}
