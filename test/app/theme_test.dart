// The contrast of the colours the screens use, in both themes: WCAG 2.2, AA
// asks for 4.5 to 1 for text and 3 to 1 for large text and for what is needed
// to recognize a control. And what Android shows before the first frame.
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tradai/app/theme.dart';

double contrast(Color a, Color b) {
  final (x, y) = (a.computeLuminance(), b.computeLuminance());
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

void main() {
  for (final brightness in Brightness.values) {
    final theme = tradaiTheme(brightness);
    final s = theme.colorScheme;

    final raised = raisedColor(s);
    final halves = {
      'a half': halfColor(s),
      'the half that is listened to': halfColor(s, s.primary),
      'the half that is spoken to': halfColor(s, s.tertiary),
    };

    void atLeast(double ratio, String what, Color front, Color back) => expect(
      contrast(front, back),
      greaterThanOrEqualTo(ratio),
      reason: '$what, ${brightness.name}',
    );

    test('${brightness.name}: text', () {
      atLeast(
        9,
        'newest translation',
        s.onPrimaryContainer,
        s.primaryContainer,
      );
      atLeast(7, 'own words, the language', s.onSurface, raised);
      atLeast(4.5, 'own words, translated', s.onSurfaceVariant, raised);
      atLeast(4.5, 'failed translation', s.error, s.primaryContainer);
      atLeast(4.5, 'failed translation of own words', s.error, raised);
      atLeast(4.5, 'copied', s.onInverseSurface, s.inverseSurface);
      for (final MapEntry(key: name, value: half) in halves.entries) {
        atLeast(4.5, 'earlier turns on $name', s.onSurfaceVariant, half);
        atLeast(4.5, 'words in place of the hint on $name', s.onSurface, half);
        atLeast(4.5, 'not understood on $name', s.error, half);
      }
      atLeast(4.5, 'speak now', s.primary, halfColor(s, s.primary));
      atLeast(4.5, 'speaking', s.tertiary, halfColor(s, s.tertiary));
      // The other screens.
      for (final back in [
        s.surface,
        s.surfaceContainerLow,
        s.surfaceContainerHigh,
      ]) {
        atLeast(4.5, 'text', s.onSurface, back);
        atLeast(4.5, 'secondary text', s.onSurfaceVariant, back);
        atLeast(4.5, 'headings and text buttons', s.primary, back);
        atLeast(4.5, 'errors', s.error, back);
      }
      atLeast(4.5, 'link error', s.onErrorContainer, s.errorContainer);
      atLeast(4.5, 'loudspeaker', s.onTertiaryContainer, s.tertiaryContainer);
      atLeast(4.5, 'badge', s.onError, s.error);
      atLeast(4.5, 'chosen', s.onSecondaryContainer, s.secondaryContainer);
    });

    test('${brightness.name}: controls', () {
      atLeast(3, 'listening button', s.onPrimary, s.primary);
      atLeast(3, 'stop button', s.onTertiary, s.tertiary);
      atLeast(3, 'idle button', s.onPrimaryContainer, s.primaryContainer);
      for (final MapEntry(key: name, value: half) in halves.entries) {
        // The filled buttons, the edge of the pale one and the frames.
        atLeast(3, 'button on $name', s.primary, half);
        atLeast(3, 'stop button on $name', s.tertiary, half);
        atLeast(3, 'muted on $name', s.error, half);
        atLeast(3, 'mute on $name', s.onSurfaceVariant, half);
      }
      atLeast(3, 'frame, listened to', s.primary, s.surface);
      atLeast(3, 'frame, spoken to', s.tertiary, s.surface);
      atLeast(3, 'the bar', s.onSurfaceVariant, s.surfaceContainerHigh);
      atLeast(3, 'link status', s.outline, s.surface);
      atLeast(3, 'reconnecting', s.tertiary, s.surface);
    });

    test('${brightness.name}: Android shows the same background first', () {
      final folder = brightness == Brightness.dark ? 'values-night' : 'values';
      final xml = File('android/app/src/main/res/$folder/colors.xml')
          .readAsStringSync();
      final color = RegExp('<color name="background">#([0-9A-F]{6})</color>')
          .firstMatch(xml)!
          .group(1)!;
      expect(
        Color(0xFF000000 | int.parse(color, radix: 16)),
        theme.scaffoldBackgroundColor,
      );
    });

    test('${brightness.name}: the icons of the phone contrast', () {
      final bars = systemBars(s);
      final icons = brightness == Brightness.dark
          ? Brightness.light
          : Brightness.dark;
      expect(bars.statusBarIconBrightness, icons);
      expect(bars.systemNavigationBarIconBrightness, icons);
      expect(theme.appBarTheme.systemOverlayStyle, bars);
    });
  }
}
