import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/catalog/catalog.dart';
import 'package:tradai/core/storage/settings_store.dart';

void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('settings_test'));
  tearDown(() => dir.deleteSync(recursive: true));

  File file() => File('${dir.path}/settings.json');

  group('AppSettings', () {
    test('has the documented defaults', () {
      const s = AppSettings();
      expect(s.topLanguage, 'es');
      expect(s.bottomLanguage, 'en');
      expect(s.useNemotron, isFalse);
      expect(s.speechSpeed, 1.0);
    });

    test('round-trips through JSON', () {
      const s = AppSettings(
        topLanguage: 'fr',
        bottomLanguage: 'ca',
        useNemotron: true,
        speechSpeed: 1.25,
      );
      expect(AppSettings.fromJson(s.toJson()), s);
      expect(
        AppSettings.fromJson(
          jsonDecode(jsonEncode(s.toJson())) as Map<String, Object?>,
        ),
        s,
      );
    });

    test('the voice is female by default and survives a round trip', () {
      expect(const AppSettings().voice, VoiceGender.female);
      const s = AppSettings(voice: VoiceGender.male);
      expect(AppSettings.fromJson(s.toJson()).voice, VoiceGender.male);
      expect(
        AppSettings.fromJson({'voice': 'robot'}).voice,
        VoiceGender.female,
      );
    });

    test('the interface follows the phone by default', () {
      expect(const AppSettings().interfaceLanguage, phoneInterfaceLanguage);
      // A file written before the setting existed.
      expect(
        AppSettings.fromJson({'topLanguage': 'de'}).interfaceLanguage,
        phoneInterfaceLanguage,
      );
    });

    test('the interface language survives a round trip', () {
      for (final value in [phoneInterfaceLanguage, 'sk', 'en']) {
        final s = AppSettings(interfaceLanguage: value);
        expect(AppSettings.fromJson(s.toJson()).interfaceLanguage, value);
      }
      expect(
        const AppSettings().copyWith(interfaceLanguage: 'ca').interfaceLanguage,
        'ca',
      );
    });

    test('an interface language the app lacks follows the phone', () {
      for (final value in ['pl', '', 7, null, true]) {
        expect(
          AppSettings.fromJson({'interfaceLanguage': value}).interfaceLanguage,
          phoneInterfaceLanguage,
          reason: '$value',
        );
      }
    });

    test('text size and colours survive a round trip', () {
      for (final size in TextSize.values) {
        for (final theme in ThemeChoice.values) {
          final s = const AppSettings().copyWith(textSize: size, theme: theme);
          expect((s.textSize, s.theme), (size, theme));
          expect(AppSettings.fromJson(s.toJson()), s);
        }
      }
      expect(
        const AppSettings(textSize: TextSize.large),
        isNot(const AppSettings()),
      );
      expect(
        const AppSettings(theme: ThemeChoice.light),
        isNot(const AppSettings()),
      );
    });

    test('a file from before the display settings still loads', () {
      // As app 0.6 wrote it.
      final s = AppSettings.fromJson(
        jsonDecode(
          '{"topLanguage":"fr","bottomLanguage":"de","useNemotron":true,'
          '"speechSpeed":1.2,"handsFree":false,"pause":"long","voice":"male",'
          '"interfaceLanguage":"de","mappings":[["fr","de"],["de","fr"]]}',
        ) as Map<String, Object?>,
      );
      expect(s.topLanguage, 'fr');
      expect(s.pause, PauseLength.long);
      expect(s.interfaceLanguage, 'de');
      expect(s.mappings, hasLength(2));
      expect(s.textSize, TextSize.normal);
      expect(s.theme, ThemeChoice.phone);
      // Values of a later version, or damaged ones.
      final odd = AppSettings.fromJson({'textSize': 'huge', 'theme': 7});
      expect(odd, const AppSettings());
    });

    test('copyWith replaces only the given fields', () {
      final s = const AppSettings().copyWith(
        topLanguage: 'de',
        speechSpeed: 1.5,
      );
      expect(s.topLanguage, 'de');
      expect(s.bottomLanguage, 'en');
      expect(s.speechSpeed, 1.5);
    });

    test('fromJson tolerates missing and unknown keys', () {
      expect(AppSettings.fromJson({}), const AppSettings());
      final s = AppSettings.fromJson({'topLanguage': 'de', 'future': 42});
      expect(s.topLanguage, 'de');
      expect(s.bottomLanguage, 'en');
    });

    test('unknown language codes and wrong types fall back to defaults', () {
      final s = AppSettings.fromJson({
        'topLanguage': 'xx',
        'bottomLanguage': 7,
        'useNemotron': 'yes',
        'speechSpeed': 'fast',
      });
      expect(s, const AppSettings());
    });

    test('speech speed is clamped to the allowed range', () {
      expect(
        AppSettings.fromJson({'speechSpeed': 99}).speechSpeed,
        AppSettings.maxSpeechSpeed,
      );
      expect(
        AppSettings.fromJson({'speechSpeed': 0}).speechSpeed,
        AppSettings.minSpeechSpeed,
      );
      expect(AppSettings.fromJson({'speechSpeed': 2}).speechSpeed, 2.0);
    });
  });

  group('SettingsStore', () {
    test('load without a file gives the defaults', () async {
      final store = SettingsStore(dir.path);
      await store.load();
      expect(store.value, const AppSettings());
    });

    test('update persists and a new store loads it', () async {
      final store = SettingsStore('${dir.path}/nested');
      var notified = 0;
      store.addListener(() => notified++);
      const s = AppSettings(
        topLanguage: 'sk',
        useNemotron: true,
        speechSpeed: 0.8,
      );
      await store.update(s);
      expect(store.value, s);
      expect(notified, 1);
      expect(File('${dir.path}/nested/settings.json').existsSync(), isTrue);
      expect(
        File('${dir.path}/nested/settings.json.tmp').existsSync(),
        isFalse,
      );

      final reloaded = SettingsStore('${dir.path}/nested');
      await reloaded.load();
      expect(reloaded.value, s);
    });

    test('the last of several quick updates wins on disk', () async {
      final store = SettingsStore(dir.path);
      await Future.wait([
        for (var i = 1; i <= 5; i++)
          store.update(AppSettings(speechSpeed: 1 + i / 10)),
      ]);
      final reloaded = SettingsStore(dir.path);
      await reloaded.load();
      expect(reloaded.value.speechSpeed, closeTo(1.5, 1e-9));
    });

    test('a corrupt file falls back to the defaults', () async {
      file().writeAsStringSync('{not json');
      final store = SettingsStore(dir.path);
      await store.load();
      expect(store.value, const AppSettings());
    });

    test('a file with the wrong shape falls back to the defaults', () async {
      file().writeAsStringSync('[1, 2, 3]');
      final store = SettingsStore(dir.path);
      await store.load();
      expect(store.value, const AppSettings());
    });

    test('a file with unknown languages keeps the valid fields', () async {
      file().writeAsStringSync(
        jsonEncode({'topLanguage': 'klingon', 'bottomLanguage': 'de'}),
      );
      final store = SettingsStore(dir.path);
      await store.load();
      expect(store.value.topLanguage, 'es');
      expect(store.value.bottomLanguage, 'de');
    });

    test('mappings survive a restart and invalid ones are dropped', () async {
      const mappings = [
        LanguageMapping('ca', 'en'),
        LanguageMapping('en', 'ca'),
      ];
      await SettingsStore(dir.path)
          .update(const AppSettings(mappings: mappings));
      final store = SettingsStore(dir.path);
      await store.load();
      expect(store.value.mappings, mappings);
      expect(store.value, const AppSettings(mappings: mappings));

      List<LanguageMapping> read(Object? json) =>
          AppSettings.fromJson({'mappings': json}).mappings;
      expect(
        read([
          ['es', 'es'],
          ['fr', 'xx'],
          ['fr', 'de'],
          ['fr', 'en'],
          'nonsense',
          ['en', 'fr'],
          ['es', 'en'],
          ['it', 'en'],
        ]),
        const [
          LanguageMapping('fr', 'de'),
          LanguageMapping('en', 'fr'),
          LanguageMapping('es', 'en'),
        ],
      );
      expect(read(null), AppSettings.defaultMappings);
      expect(read(const <Object?>[]), AppSettings.defaultMappings);
    });
  });
}
