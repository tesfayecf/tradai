import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../catalog/catalog.dart';

/// The interface language setting that follows the language of the phone.
const String phoneInterfaceLanguage = 'phone';

/// User settings, persisted as JSON.
@immutable
class AppSettings {
  /// Creates settings; the defaults are Spanish on top, English at the
  /// bottom, the standard recognizers, normal speech speed, hands-free
  /// turn-taking, the normal pause, the normal text size and the colours of
  /// the phone.
  const AppSettings({
    this.topLanguage = 'es',
    this.bottomLanguage = 'en',
    this.useNemotron = false,
    this.speechSpeed = 1.0,
    this.handsFree = true,
    this.pause = PauseLength.normal,
    this.voice = VoiceGender.female,
    this.interfaceLanguage = phoneInterfaceLanguage,
    this.mappings = defaultMappings,
    this.textSize = TextSize.normal,
    this.theme = ThemeChoice.phone,
  });

  /// The settings of a new installation on a phone whose language is
  /// [phoneLanguage]: that language at the bottom, where its owner sits, when
  /// the app has it, and English on top (Spanish on a phone in English). The
  /// defaults for a language the app lacks.
  factory AppSettings.forPhone(String phoneLanguage) {
    const defaults = AppSettings();
    if (!Catalog.languages.any((l) => l.code == phoneLanguage)) return defaults;
    final other = phoneLanguage == 'en' ? 'es' : 'en';
    return defaults.copyWith(
      topLanguage: other,
      bottomLanguage: phoneLanguage,
      mappings: [
        LanguageMapping(other, phoneLanguage),
        LanguageMapping(phoneLanguage, other),
      ],
    );
  }

  /// Reads settings from decoded JSON. Missing or unknown keys, values of the
  /// wrong type and language codes that are not in [Catalog.languages] fall
  /// back to the defaults (a file from before the interface language existed
  /// follows the phone); the speed is clamped to [minSpeechSpeed] to
  /// [maxSpeechSpeed].
  factory AppSettings.fromJson(Map<String, Object?> json) {
    const defaults = AppSettings();
    String language(Object? value, String fallback) =>
        value is String && Catalog.languages.any((l) => l.code == value)
        ? value
        : fallback;
    final speed = json['speechSpeed'];
    return AppSettings(
      topLanguage: language(json['topLanguage'], defaults.topLanguage),
      bottomLanguage: language(json['bottomLanguage'], defaults.bottomLanguage),
      useNemotron: json['useNemotron'] is bool
          ? json['useNemotron']! as bool
          : defaults.useNemotron,
      speechSpeed: speed is num && speed.isFinite
          ? speed.toDouble().clamp(minSpeechSpeed, maxSpeechSpeed)
          : defaults.speechSpeed,
      handsFree: json['handsFree'] is bool
          ? json['handsFree']! as bool
          : defaults.handsFree,
      pause: PauseLength.values.firstWhere(
        (p) => p.name == json['pause'],
        orElse: () => defaults.pause,
      ),
      voice: VoiceGender.values.firstWhere(
        (v) => v.name == json['voice'],
        orElse: () => defaults.voice,
      ),
      interfaceLanguage: json['interfaceLanguage'] == phoneInterfaceLanguage
          ? phoneInterfaceLanguage
          : language(json['interfaceLanguage'], defaults.interfaceLanguage),
      mappings: _mappings(json['mappings']),
      textSize: TextSize.values.firstWhere(
        (t) => t.name == json['textSize'],
        orElse: () => defaults.textSize,
      ),
      theme: ThemeChoice.values.firstWhere(
        (t) => t.name == json['theme'],
        orElse: () => defaults.theme,
      ),
    );
  }

  /// The valid mappings in [value], a list of `[from, to]`: known, different
  /// languages, each spoken once, at most [LanguageMapping.max]; the defaults
  /// when none is.
  static List<LanguageMapping> _mappings(Object? value) {
    bool known(Object? code) => Catalog.languages.any((l) => l.code == code);
    final mappings = <String, LanguageMapping>{};
    for (final item in value is List ? value : const <Object?>[]) {
      if (item case [final String from, final String to]
          when from != to &&
              known(from) &&
              known(to) &&
              mappings.length < LanguageMapping.max) {
        mappings.putIfAbsent(from, () => LanguageMapping(from, to));
      }
    }
    return mappings.isEmpty
        ? defaultMappings
        : List.unmodifiable(mappings.values);
  }

  /// The mappings of the automatic mode before the user changes them: the
  /// default languages, each into the other.
  static const List<LanguageMapping> defaultMappings = [
    LanguageMapping('es', 'en'),
    LanguageMapping('en', 'es'),
  ];

  /// Slowest allowed speech speed.
  static const double minSpeechSpeed = 0.5;

  /// Fastest allowed speech speed.
  static const double maxSpeechSpeed = 2.0;

  /// Language code of the top (rotated) half.
  final String topLanguage;

  /// Language code of the bottom half.
  final String bottomLanguage;

  /// Use the multilingual Nemotron recognizer (high-tier devices).
  final bool useNemotron;

  /// Speech speed factor, 1.0 being normal.
  final double speechSpeed;

  /// After a translation was spoken, listen to the other person without a
  /// tap.
  final bool handsFree;

  /// How long a silence ends what someone says.
  final PauseLength pause;

  /// The gender of the voice that speaks the translations; a language
  /// without a voice of that gender uses its other one.
  final VoiceGender voice;

  /// The language of the interface: a code of [Catalog.languages], or
  /// [phoneInterfaceLanguage] to follow the language of the phone.
  final String interfaceLanguage;

  /// What the automatic mode translates into what: one to
  /// [LanguageMapping.max] mappings, each from a different language.
  final List<LanguageMapping> mappings;

  /// The size of the newest text of a conversation.
  final TextSize textSize;

  /// Light or dark colours.
  final ThemeChoice theme;

  /// A copy with the given fields replaced.
  AppSettings copyWith({
    String? topLanguage,
    String? bottomLanguage,
    bool? useNemotron,
    double? speechSpeed,
    bool? handsFree,
    PauseLength? pause,
    VoiceGender? voice,
    String? interfaceLanguage,
    List<LanguageMapping>? mappings,
    TextSize? textSize,
    ThemeChoice? theme,
  }) => AppSettings(
    topLanguage: topLanguage ?? this.topLanguage,
    bottomLanguage: bottomLanguage ?? this.bottomLanguage,
    useNemotron: useNemotron ?? this.useNemotron,
    speechSpeed: speechSpeed ?? this.speechSpeed,
    handsFree: handsFree ?? this.handsFree,
    pause: pause ?? this.pause,
    voice: voice ?? this.voice,
    interfaceLanguage: interfaceLanguage ?? this.interfaceLanguage,
    mappings: mappings ?? this.mappings,
    textSize: textSize ?? this.textSize,
    theme: theme ?? this.theme,
  );

  /// JSON representation.
  Map<String, Object?> toJson() => {
    'topLanguage': topLanguage,
    'bottomLanguage': bottomLanguage,
    'useNemotron': useNemotron,
    'speechSpeed': speechSpeed,
    'handsFree': handsFree,
    'pause': pause.name,
    'voice': voice.name,
    'interfaceLanguage': interfaceLanguage,
    'mappings': [
      for (final m in mappings) [m.from, m.to],
    ],
    'textSize': textSize.name,
    'theme': theme.name,
  };

  @override
  bool operator ==(Object other) =>
      other is AppSettings &&
      other.topLanguage == topLanguage &&
      other.bottomLanguage == bottomLanguage &&
      other.useNemotron == useNemotron &&
      other.speechSpeed == speechSpeed &&
      other.handsFree == handsFree &&
      other.pause == pause &&
      other.voice == voice &&
      other.interfaceLanguage == interfaceLanguage &&
      listEquals(other.mappings, mappings) &&
      other.textSize == textSize &&
      other.theme == theme;

  @override
  int get hashCode => Object.hash(
    topLanguage,
    bottomLanguage,
    useNemotron,
    speechSpeed,
    handsFree,
    pause,
    voice,
    interfaceLanguage,
    Object.hashAll(mappings),
    textSize,
    theme,
  );

  @override
  String toString() => 'AppSettings(${toJson()})';
}

/// How long a silence must last before what was said is translated.
///
/// Short pauses translate sooner; long ones let people stop to think in
/// the middle of a sentence without it being cut in two.
enum PauseLength {
  /// 0.5 s.
  short(0.5),

  /// 0.8 s.
  normal(0.8),

  /// 1.3 s.
  long(1.3);

  const PauseLength(this.seconds);

  /// The silence, in seconds, that ends an utterance.
  final double seconds;
}

/// The size of the newest text of a conversation, on top of the text size of
/// the phone.
enum TextSize {
  /// For a phone in the hand.
  normal(1),

  /// Between the two.
  large(1.35),

  /// To read across a table.
  largest(1.8);

  const TextSize(this.factor);

  /// How many times larger than the normal size.
  final double factor;
}

/// Which colours the app has.
enum ThemeChoice {
  /// Those of the phone's setting.
  phone,

  /// Light, which is easier to read in the sun.
  light,

  /// Dark.
  dark,
}

/// Holds the [AppSettings] and saves them to `<supportDir>/settings.json`.
class SettingsStore extends ChangeNotifier {
  /// Creates a store that keeps its file in [supportDir].
  SettingsStore(String supportDir) : _file = File('$supportDir/settings.json');

  final File _file;
  AppSettings _value = const AppSettings();
  Future<void> _writing = Future<void>.value();

  /// The current settings.
  AppSettings get value => _value;

  /// Whether there is a settings file: the app was used before, and something
  /// in its settings was changed.
  bool get saved => _file.existsSync();

  /// Reads the file. A missing or corrupt file gives the defaults.
  Future<void> load() async {
    var loaded = const AppSettings();
    try {
      final decoded = jsonDecode(await _file.readAsString());
      if (decoded is Map<String, Object?>) {
        loaded = AppSettings.fromJson(decoded);
      } else if (decoded is Map) {
        loaded = AppSettings.fromJson(decoded.cast<String, Object?>());
      }
    } on Object {
      // Missing, unreadable or corrupt: keep the defaults.
    }
    _value = loaded;
    notifyListeners();
  }

  /// Makes [settings] current, tells the listeners and saves them.
  Future<void> update(AppSettings settings) async {
    if (settings == _value) return;
    _value = settings;
    notifyListeners();
    final snapshot = jsonEncode(settings.toJson());
    // Writes run one after the other so the last update wins.
    final previous = _writing;
    _writing = () async {
      try {
        await previous;
      } on Object {
        // That update reported its own failure.
      }
      await _write(snapshot);
    }();
    await _writing;
  }

  Future<void> _write(String contents) async {
    await _file.parent.create(recursive: true);
    final temp = File('${_file.path}.tmp');
    await temp.writeAsString(contents, flush: true);
    await temp.rename(_file.path);
  }
}
