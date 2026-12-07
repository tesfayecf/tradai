/// The hints shown in a speaker panel, in the panel's own language.
library;

/// Hint strings of one language.
class UiStrings {
  const UiStrings({
    required this.tap,
    required this.speakNow,
    required this.yourTurn,
    required this.listening,
    required this.preparing,
    required this.speaking,
    required this.translating,
    required this.notHeard,
    required this.packsNeeded,
    required this.packsProblem,
    required this.micProblem,
    required this.openPacks,
    required this.retry,
  });

  /// The strings for the language [code]; English for unknown codes.
  static UiStrings of(String code) => _byLanguage[code] ?? _byLanguage['en']!;

  /// Invitation to tap the microphone button.
  final String tap;

  /// The app listens and waits for this person's voice.
  final String speakNow;

  /// Hands-free: the other person's translation was spoken, now it is this
  /// person's turn.
  final String yourTurn;

  /// The app hears this person.
  final String listening;

  /// Models are loading.
  final String preparing;

  /// The translation is being spoken; a tap stops it.
  final String speaking;

  /// The speech is being translated.
  final String translating;

  /// Speech was heard but nothing was recognized.
  final String notHeard;

  /// The language packs of the two languages are not installed yet.
  final String packsNeeded;

  /// A language pack is missing or cannot be loaded.
  final String packsProblem;

  /// The microphone permission is missing.
  final String micProblem;

  /// Button that opens the language packs.
  final String openPacks;

  /// Button that tries to listen again.
  final String retry;

  static const Map<String, UiStrings> _byLanguage = {
    'en': UiStrings(
      tap: 'Tap to speak',
      speakNow: 'Speak now',
      yourTurn: 'Your turn: speak now',
      listening: 'Listening…',
      preparing: 'Loading…',
      speaking: 'Speaking… tap to stop',
      translating: 'Translating…',
      notHeard: "Didn't catch that. Please say it again.",
      packsNeeded: 'Language packs needed',
      packsProblem: 'A language pack is missing or damaged.',
      micProblem: 'Allow the microphone to speak.',
      openPacks: 'Language packs',
      retry: 'Try again',
    ),
    'es': UiStrings(
      tap: 'Toca para hablar',
      speakNow: 'Habla ahora',
      yourTurn: 'Tu turno: habla ahora',
      listening: 'Escuchando…',
      preparing: 'Cargando…',
      speaking: 'Hablando… toca para parar',
      translating: 'Traduciendo…',
      notHeard: 'No te he entendido. Repítelo, por favor.',
      packsNeeded: 'Faltan paquetes de idioma',
      packsProblem: 'Falta un paquete de idioma o está dañado.',
      micProblem: 'Permite el micrófono para hablar.',
      openPacks: 'Paquetes de idioma',
      retry: 'Reintentar',
    ),
    'fr': UiStrings(
      tap: 'Touchez pour parler',
      speakNow: 'Parlez maintenant',
      yourTurn: 'À vous : parlez maintenant',
      listening: "J'écoute…",
      preparing: 'Chargement…',
      speaking: 'Lecture… touchez pour arrêter',
      translating: 'Traduction…',
      notHeard: "Je n'ai pas compris. Répétez, s'il vous plaît.",
      packsNeeded: 'Packs de langue nécessaires',
      packsProblem: 'Un pack de langue manque ou est endommagé.',
      micProblem: 'Autorisez le micro pour parler.',
      openPacks: 'Packs de langue',
      retry: 'Réessayer',
    ),
    'de': UiStrings(
      tap: 'Zum Sprechen tippen',
      speakNow: 'Jetzt sprechen',
      yourTurn: 'Sie sind dran: jetzt sprechen',
      listening: 'Ich höre zu…',
      preparing: 'Wird geladen…',
      speaking: 'Spreche… zum Stoppen tippen',
      translating: 'Übersetze…',
      notHeard: 'Nicht verstanden. Bitte noch einmal sagen.',
      packsNeeded: 'Sprachpakete erforderlich',
      packsProblem: 'Ein Sprachpaket fehlt oder ist beschädigt.',
      micProblem: 'Erlauben Sie das Mikrofon, um zu sprechen.',
      openPacks: 'Sprachpakete',
      retry: 'Erneut versuchen',
    ),
    'ru': UiStrings(
      tap: 'Нажмите, чтобы говорить',
      speakNow: 'Говорите',
      yourTurn: 'Ваша очередь: говорите',
      listening: 'Слушаю…',
      preparing: 'Загрузка…',
      speaking: 'Говорю… нажмите, чтобы остановить',
      translating: 'Перевожу…',
      notHeard: 'Не расслышал. Повторите, пожалуйста.',
      packsNeeded: 'Нужны языковые пакеты',
      packsProblem: 'Языковой пакет отсутствует или повреждён.',
      micProblem: 'Разрешите доступ к микрофону.',
      openPacks: 'Языковые пакеты',
      retry: 'Повторить',
    ),
    'zh': UiStrings(
      tap: '点击说话',
      speakNow: '请说话',
      yourTurn: '轮到你了：请说话',
      listening: '正在听…',
      preparing: '正在加载…',
      speaking: '正在播放… 点击停止',
      translating: '正在翻译…',
      notHeard: '没听清，请再说一遍。',
      packsNeeded: '需要语言包',
      packsProblem: '语言包缺失或已损坏。',
      micProblem: '请允许使用麦克风。',
      openPacks: '语言包',
      retry: '重试',
    ),
    'ca': UiStrings(
      tap: 'Toca per parlar',
      speakNow: 'Parla ara',
      yourTurn: 'Et toca: parla ara',
      listening: 'Escoltant…',
      preparing: 'Carregant…',
      speaking: 'Parlant… toca per aturar',
      translating: 'Traduint…',
      notHeard: "No t'he entès. Torna-ho a dir, si us plau.",
      packsNeeded: "Calen paquets d'idioma",
      packsProblem: "Falta un paquet d'idioma o està malmès.",
      micProblem: 'Permet el micròfon per parlar.',
      openPacks: "Paquets d'idioma",
      retry: 'Torna-ho a provar',
    ),
    'sk': UiStrings(
      tap: 'Ťuknite a hovorte',
      speakNow: 'Hovorte teraz',
      yourTurn: 'Ste na rade: hovorte',
      listening: 'Počúvam…',
      preparing: 'Načítavam…',
      speaking: 'Hovorím… ťuknutím zastavíte',
      translating: 'Prekladám…',
      notHeard: 'Nerozumel som. Zopakujte to, prosím.',
      packsNeeded: 'Potrebné jazykové balíky',
      packsProblem: 'Jazykový balík chýba alebo je poškodený.',
      micProblem: 'Povoľte mikrofón, aby ste mohli hovoriť.',
      openPacks: 'Jazykové balíky',
      retry: 'Skúsiť znova',
    ),
  };
}
