/// The hints shown in a speaker panel, in the panel's own language.
library;

/// Hint strings of one language.
class UiStrings {
  const UiStrings({
    required this.tap,
    required this.listening,
    required this.preparing,
    required this.speaking,
    required this.translating,
  });

  /// The strings for the language [code]; English for unknown codes.
  static UiStrings of(String code) => _byLanguage[code] ?? _byLanguage['en']!;

  /// Invitation to tap the microphone button.
  final String tap;

  /// The app is listening.
  final String listening;

  /// Models are loading.
  final String preparing;

  /// The translation is being spoken.
  final String speaking;

  /// The speech is being translated.
  final String translating;

  static const Map<String, UiStrings> _byLanguage = {
    'en': UiStrings(
      tap: 'Tap to speak',
      listening: 'Listening…',
      preparing: 'Loading…',
      speaking: 'Speaking…',
      translating: 'Translating…',
    ),
    'es': UiStrings(
      tap: 'Toca para hablar',
      listening: 'Escuchando…',
      preparing: 'Cargando…',
      speaking: 'Hablando…',
      translating: 'Traduciendo…',
    ),
    'fr': UiStrings(
      tap: 'Touchez pour parler',
      listening: "J'écoute…",
      preparing: 'Chargement…',
      speaking: 'Lecture…',
      translating: 'Traduction…',
    ),
    'de': UiStrings(
      tap: 'Zum Sprechen tippen',
      listening: 'Ich höre zu…',
      preparing: 'Wird geladen…',
      speaking: 'Spreche…',
      translating: 'Übersetze…',
    ),
    'ru': UiStrings(
      tap: 'Нажмите, чтобы говорить',
      listening: 'Слушаю…',
      preparing: 'Загрузка…',
      speaking: 'Говорю…',
      translating: 'Перевожу…',
    ),
    'zh': UiStrings(
      tap: '点击说话',
      listening: '正在听…',
      preparing: '正在加载…',
      speaking: '正在播放…',
      translating: '正在翻译…',
    ),
    'ca': UiStrings(
      tap: 'Toca per parlar',
      listening: 'Escoltant…',
      preparing: 'Carregant…',
      speaking: 'Parlant…',
      translating: 'Traduint…',
    ),
    'sk': UiStrings(
      tap: 'Ťuknite a hovorte',
      listening: 'Počúvam…',
      preparing: 'Načítavam…',
      speaking: 'Hovorím…',
      translating: 'Prekladám…',
    ),
  };
}
