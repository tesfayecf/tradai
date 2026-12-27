/// The interface in Ukrainian.
library;

import 'app_strings.dart';

/// Ukrainian.
class UkrainianStrings extends AppStrings {
  /// Creates the texts.
  const UkrainianStrings();

  @override
  String get decimalSeparator => ',';

  @override
  Map<String, String> get languageNames => const {
    'en': 'англійська',
    'es': 'іспанська',
    'fr': 'французька',
    'de': 'німецька',
    'ca': 'каталонська',
    'sk': 'словацька',
    'it': 'італійська',
    'nl': 'нідерландська',
    'ru': 'російська',
    'uk': 'українська',
  };

  @override
  String get tap => 'Торкніться, щоб говорити';
  @override
  String get speakNow => 'Говоріть';
  @override
  String get yourTurn => 'Ваша черга: говоріть';
  @override
  String get listening => 'Слухаю…';
  @override
  String get preparing => 'Завантаження…';
  @override
  String get speaking => 'Говорю… торкніться, щоб зупинити';
  @override
  String get translating => 'Перекладаю…';
  @override
  String get notHeard => 'Не розчув. Повторіть, будь ласка.';
  @override
  String get packsNeeded => 'Потрібні мовні пакети';
  @override
  String get packsProblem => 'Мовний пакет відсутній або пошкоджений.';
  @override
  String get micProblem => 'Дозвольте доступ до мікрофона, щоб говорити.';
  @override
  String get retry => 'Спробувати ще раз';

  @override
  String get languagePacks => 'Мовні пакети';
  @override
  String get cancel => 'Скасувати';
  @override
  String get delete => 'Видалити';
  @override
  String get download => 'Завантажити';
  @override
  String get settings => 'Налаштування';
  @override
  String get connectToPhone => 'Під’єднатися до іншого телефона';
  @override
  String get dismiss => 'Закрити';
  @override
  String get change => 'Змінити';
  @override
  String get connect => 'Під’єднати';

  @override
  String get couldNotStart => 'Не вдалося запустити Tradai';

  @override
  String get swapLanguages => 'Поміняти мови місцями';
  @override
  String languagePacksMissing(int missing) => 'Мовні пакети, бракує: $missing';
  @override
  String muteLanguage(String language) => 'Вимкнути голос: $language';
  @override
  String unmuteLanguage(String language) => 'Увімкнути голос: $language';
  @override
  String get playAgain => 'Відтворити знову';
  @override
  String get translationFailed => 'Не вдалося перекласти';

  @override
  String get micStart => 'Почати слухати';
  @override
  String get micLoading => 'Завантаження';
  @override
  String get micStop => 'Припинити слухати';
  @override
  String get micFinish => 'Закінчити говорити';
  @override
  String get micStopSpeaking => 'Зупинити голос';

  // The two halves, the menu between them and how the app looks.
  @override
  String get partnerHears => 'Співрозмовник чує ваші слова';
  @override
  String get menu => 'Меню';
  @override
  String get automaticSummary => 'Один мікрофон: застосунок сам визначає мову.';
  @override
  String get linkSummary => 'Кожен користується своїм телефоном.';

  @override
  String get interfaceLanguage => 'Мова інтерфейсу';
  @override
  String get phoneLanguage => 'Мова телефона';
  @override
  String get languagesSection => 'Мови';
  @override
  String get conversationSection => 'Розмова';
  @override
  String get recognitionSection => 'Розпізнавання';
  @override
  String get aboutSection => 'Про застосунок';
  @override
  String get topLanguage => 'Верхня мова';
  @override
  String get bottomLanguage => 'Нижня мова';
  @override
  String get handsFree => 'Черга без торкань';
  @override
  String get handsFreeHint =>
      'Після того як переклад прозвучав, слухати співрозмовника без '
      'торкання.';
  @override
  String get pauseTitle => 'Пауза перед перекладом';
  @override
  String get pauseHint => 'Довша пауза дає змогу замислитися посеред речення.';
  @override
  String get pauseShort => 'Коротка';
  @override
  String get pauseNormal => 'Звичайна';
  @override
  String get pauseLong => 'Довга';
  @override
  String seconds(double value) => '${decimal(value)} с';
  @override
  String get voiceTitle => 'Голос';
  @override
  String get voiceHint =>
      'Мова, що має лише один голос, говорить ним, хоч би що ви обрали.';
  @override
  String get voiceFemale => 'Жіночий';
  @override
  String get voiceMale => 'Чоловічий';
  @override
  String get speechSpeed => 'Швидкість мовлення';
  @override
  String speed(double value) => '${decimal(value)}×';
  @override
  String get nemotronTitle => 'Високоточне розпізнавання (Nemotron)';
  @override
  String nemotronHigh(String ramGb) => '$ramGb ГБ ОЗП, високий клас';
  @override
  String nemotronStandard(String ramGb) =>
      '$ramGb ГБ ОЗП, стандартний клас: потрібен телефон із 6 ГБ або більше';
  @override
  String get licences => 'Ліцензії';
  @override
  String get sourceCode => 'Вихідний код';
  @override
  String get addressCopied => 'Адресу скопійовано';

  @override
  String neededFor(String top, String bottom) => 'Потрібні для: $top ↔ $bottom';
  @override
  String get readyOffline => 'Готово до роботи без інтернету.';
  @override
  String packsToDownload(int missing, int total, String size) =>
      'Залишилося завантажити пакетів: $missing із $total ($size разом).';
  @override
  String get allInstalled => 'Усе встановлено';
  @override
  String downloadAll(String size) => 'Завантажити все ($size)';
  @override
  String get allPacks => 'Усі пакети';
  @override
  String get phonesWithSixGb => 'Телефони від 6 ГБ';
  @override
  String get extracting => 'Розпакування…';
  @override
  String downloading(int percent) => 'Завантаження… $percent %';
  @override
  String get installed => 'Встановлено';
  @override
  String deleteTitle(String title) => 'Видалити «$title»?';
  @override
  String deleteFrees(String size) => 'Звільниться $size.';
  @override
  String get largeDownloadTitle => 'Велике завантаження';
  @override
  String largeDownloadMetered(String size) =>
      'Це приблизно $size. Використовуйте Wi-Fi, щоб не платити за мобільний '
      'інтернет.';
  @override
  String largeDownloadUnknown(String size) =>
      'Це приблизно $size. Якщо мобільний трафік обмежений, краще '
      'використовувати Wi-Fi.';
  @override
  String get downloadAnyway => 'Усе одно завантажити';
  @override
  String get obsoleteTitle => 'Більше не використовуються';
  @override
  String get obsoleteExplanation =>
      'Ці пакети залишилися від попередньої версії застосунку, і вони більше '
      'ніде не використовуються. Їх видалення звільнить місце.';
  @override
  String removeAllObsolete(String size) => 'Видалити всі (звільниться $size)';
  @override
  String get removeAllObsoleteTitle => 'Видалити всі невикористовувані пакети?';
  @override
  String get withoutInternet => 'Без інтернету';
  @override
  String get withoutInternetBody =>
      'На комп’ютері підготуйте теку з пакетами за допомогою '
      'tool/fetch_packs.dart (див. README) і скопіюйте її на цей телефон, '
      'наприклад у «Завантаження». Потім імпортуйте її тут.';
  @override
  String get importFromFolder => 'Імпортувати з теки';
  @override
  String importedPacks(int count) => 'Імпортовано пакетів: $count';
  @override
  String importFailed(String reason) => 'Не вдалося імпортувати: $reason';
  @override
  String copying(String size) => 'Копіювання… $size';

  @override
  String get checkNumber => 'Перевірте число';
  @override
  String get endConversation => 'Завершити розмову';
  @override
  String get endConversationQuestion => 'Завершити розмову?';
  @override
  String partnerTold(String name) => '$name дізнається, що ви пішли.';
  @override
  String get stay => 'Залишитися';
  @override
  String get end => 'Завершити';
  @override
  String get linkIntro =>
      'Кожен користується своїм телефоном і навушниками: ви чуєте '
      'співрозмовника своєю мовою і можете говорити, поки слухаєте. Телефони '
      'зв’язуються напряму через Wi-Fi; ніщо не йде через інтернет.';
  @override
  String get yourLanguage => 'Мова, якою ви говорите';
  @override
  String get nameHint => 'Як цей телефон бачить інший телефон';
  @override
  String get phonesNearby => 'Телефони поруч';
  @override
  String get lookingForPhones =>
      'Шукаю телефони… На іншому телефоні відкрийте Tradai, торкніться меню '
      'між двома половинами екрана і виберіть «$connectToPhone».';
  @override
  String get calling => 'Виклик…';
  @override
  String speaks(String language) => 'Мова: $language';
  @override
  String get sharesHotspot => 'роздає точку доступу, до якої ви під’єднані';
  @override
  String get notFindingTitle => 'Телефони не знаходять один одного?';
  @override
  String get notFindingBody =>
      'Обидва телефони мають бути в одній мережі Wi-Fi. Або один телефон '
      'роздає точку доступу, а інший до неї під’єднується: це працює будь-де, '
      'без інтернету.\n\n'
      'Деякі мережі Wi-Fi, у готелях чи кафе, ізолюють телефони один від '
      'одного. Там використовуйте точку доступу.\n\n'
      'Або відкрийте цю довідку на обох телефонах і введіть на одному з них '
      'адресу, яку показує інший.';
  @override
  String thisPhone(String addresses) => 'Цей телефон: $addresses';
  @override
  String get otherAddress => 'Адреса іншого телефона';
  @override
  String get addressInvalid => 'Введіть адресу на зразок 192.168.1.23';
  @override
  String wantsToConnect(String name) => '$name хоче під’єднатися';
  @override
  String connectingTo(String name) => 'Під’єднання до $name';
  @override
  String get compareNumbers =>
      'Перевірте, що обидва телефони показують однакове число';
  @override
  String get decline => 'Відхилити';
  @override
  String get sameNumber => 'Число однакове';
  @override
  String waitingFor(String name) => 'Очікування: $name…';
  @override
  String differentNumbers(String button) =>
      'Різні числа означають, що між телефонами може бути інший пристрій: '
      'торкніться «$button».';
  @override
  String linkPacksNeeded(String from, String to, String size) =>
      'Щоб перекладати $from → $to, завантажте $size мовних пакетів.';
  @override
  String get connected => 'Під’єднано';
  @override
  String get reconnecting => 'Повторне під’єднання…';
  @override
  String get disconnected => 'Від’єднано';
  @override
  String get headphones => 'Навушники';
  @override
  String headphonesPlaying(String name) =>
      '$name: можна говорити, поки звучить переклад.';
  @override
  String get speakerPlaying =>
      'Переклад звучить уголос. Під’єднайте навушники, щоб слухати його '
      'приватно й водночас говорити.';
  @override
  String get stopTranslation => 'Зупинити переклад';
  @override
  String partnerLeft(String name) => '$name залишив розмову.';
  @override
  String get findPhones => 'Знайти телефони';

  @override
  String get automaticMode => 'Автоматичний переклад';
  @override
  String get automaticHint =>
      'Торкніться мікрофона й говоріть будь-якою з мов вище, по одному. Застосунок сам визначить мову.';
  @override
  String get spokenLanguage => 'Мова мовлення';
  @override
  String get translatedInto => 'Мова перекладу';
  @override
  String get addLanguage => 'Додати мову';
  @override
  String get neededForAutomatic => 'Потрібні для автоматичного перекладу';
  @override
  String removeLanguage(String language) => 'Прибрати мову: $language';
  @override
  String hearingLanguage(String language) => 'Слухаю: $language…';
  @override
  String otherLanguage(String language) =>
      'Схоже на іншу мову ($language), якої немає у вашому списку.';
}
