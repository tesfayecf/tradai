import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tradai/catalog/catalog.dart';
import 'package:tradai/core/storage/settings_store.dart';
import 'package:tradai/ui/strings/strings_scope.dart';
import 'package:tradai/ui/strings/widget_texts.dart';

void main() {
  test('every language of the app but English has its own texts', () {
    for (final language in Catalog.languages) {
      final texts = WidgetTexts.of(language.code);
      expect(
        texts is WidgetTexts,
        language.code != 'en',
        reason: language.code,
      );
      expect(texts.licensesPackageDetailText(3), contains('3'));
    }
  });

  testWidgets('the back button follows the interface language', (tester) async {
    late Directory dir;
    late SettingsStore settings;
    await tester.runAsync(() async {
      dir = Directory.systemTemp.createTempSync('tradai_widget_texts');
      settings = SettingsStore(dir.path);
      await settings.load();
    });
    addTearDown(() {
      settings.dispose();
      dir.deleteSync(recursive: true);
    });
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) =>
            StringsScope(settings: settings, child: child!),
        home: const Scaffold(),
      ),
    );
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(
      MaterialPageRoute<void>(builder: (_) => Scaffold(appBar: AppBar())),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Back'), findsOneWidget);

    // On the screen that is already open too.
    await tester.runAsync(
      () => settings.update(settings.value.copyWith(interfaceLanguage: 'sk')),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Späť'), findsOneWidget);
    expect(find.byTooltip('Back'), findsNothing);
  });
}
