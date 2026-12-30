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

  // What goes wrong in a conversation or a link.
  @override
  String get interruptedHint => 'Пауза. Розмова продовжиться сама.';
  @override
  String get soundTaken =>
      'Звук зайняв інший застосунок. Спробуйте ще раз, щоб продовжити.';
  @override
  String get micBlocked =>
      'Tradai потрібен мікрофон, а телефон більше не запитує. Дозвольте доступ у налаштуваннях телефону.';
  @override
  String get openSettings => 'Відкрити налаштування';
  @override
  String get micFailed =>
      'Мікрофон не працює. Можливо, його використовує інший застосунок.';
  @override
  String get listeningFailed =>
      'Під час прослуховування сталася помилка. Повторіть, будь ласка.';
  @override
  String get playbackFailed => 'Не вдалося відтворити переклад.';
  @override
  String get partnerLanguageUnknown =>
      'Ця версія Tradai не знає мови іншого телефону. Оновіть застосунок.';
  @override
  String get partnerCouldNotTranslate => 'Інший телефон не зміг це перекласти.';
  @override
  String get partnerLeftBefore =>
      'Інший телефон вийшов з розмови раніше, ніж переклав це.';
  @override
  String get somethingWentWrong => 'Щось пішло не так. Спробуйте ще раз.';
  @override
  String get linkBusy => "Цей телефон з'єднаний з іншим або саме з'єднується.";
  @override
  String get linkVersions =>
      'На телефонах різні версії Tradai. Оновіть обидві.';
  @override
  String get linkDeclined => 'Інший телефон відмовився.';
  @override
  String get linkNoAnswer => 'Інший телефон перестав відповідати.';
  @override
  String get linkBroke => "З'єднання перервалося. Спробуйте ще раз.";
  @override
  String get linkUnreachable =>
      'Цей телефон недоступний. Обидва мають бути в одній мережі Wi-Fi або точці доступу.';
  @override
  String get linkNotTradai => 'Це не телефон з Tradai.';
  @override
  String get linkCannotSearch =>
      'Не вдалося почати пошук телефонів. Перевірте, чи ввімкнено Wi-Fi.';
  @override
  String get linkLost => "Зв'язок з іншим телефоном втрачено.";
  @override
  String get linkRestarted => "Інший телефон почав заново. З'єднайтеся ще раз.";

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
  String get copyText => 'Копіювати';
  @override
  String get copied => 'Скопійовано';
  @override
  String get displaySection => 'Екран';
  @override
  String get textSizeTitle => 'Розмір тексту розмови';
  @override
  String get textSizeNormal => 'Звичайний';
  @override
  String get textSizeLarge => 'Великий';
  @override
  String get textSizeLargest => 'Дуже великий';
  @override
  String get textSizeExample => 'Переклад буде такого розміру.';
  @override
  String get themeTitle => 'Світле чи темне оформлення';
  @override
  String get themeHint => 'Світле легше читати на сонці.';
  @override
  String get themePhone => 'Як на телефоні';
  @override
  String get themeLight => 'Світле';
  @override
  String get themeDark => 'Темне';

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
  String get readyOffline => 'Готово до роботи без інтернету.';
  @override
  String get phonesWithSixGb => 'Телефони від 6 ГБ';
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

  // The download of the languages (packs screen).
  @override
  String get downloadOnce =>
      'Завантажте це один раз. Після цього Tradai працює без інтернету.';
  @override
  String downloadSize(String size) => 'Завантажити ($size)';
  @override
  String continueDownload(String size) => 'Продовжити (залишилося $size)';
  @override
  String get pauseDownload => 'Призупинити';
  @override
  String downloadedOf(String done, String total) => '$done із $total';
  @override
  String minutesLeft(int minutes) => 'Залишилося близько $minutes хв';
  @override
  String get underMinuteLeft => 'Залишилося менше хвилини';
  @override
  String get preparingFiles => 'Підготовка файлів…';
  @override
  String get waitingForNetwork =>
      'Немає з’єднання. Завантаження продовжиться саме, щойно воно '
      'з’явиться.';
  @override
  String get waitingForServer =>
      'Сервер не відповідає. Невдовзі буде нова спроба.';
  @override
  String get waitingDamaged =>
      'Файл надійшов пошкодженим і завантажується знову.';
  @override
  String get tryNow => 'Спробувати зараз';
  @override
  String get otherAppsMeanwhile =>
      'Тим часом можна користуватися іншими застосунками.';
  @override
  String get failedServer =>
      'Завантаження зупинено: сервер не відповідає. Перевірте з’єднання і '
      'спробуйте пізніше.';
  @override
  String get failedUnavailable =>
      'Завантаження зупинено: на сервері немає файлу. Оновіть застосунок '
      'або спробуйте пізніше.';
  @override
  String get failedDamaged =>
      'Завантаження зупинено: файл щоразу надходить пошкодженим. Спробуйте '
      'в іншій мережі.';
  @override
  String get failedNoSpace =>
      'Пам’ять телефону заповнена. Звільніть місце і продовжте.';
  @override
  String get failedStorage =>
      'Не вдалося зберегти файли на цьому телефоні. Перезавантажте його і '
      'спробуйте ще раз.';
  @override
  String get noSpaceTitle => 'Недостатньо місця';
  @override
  String noSpaceBody(String needed, String missing) =>
      'Потрібно $needed вільного місця. Звільніть ще $missing, наприклад '
      'видаливши відео або застосунки, і спробуйте ще раз.';
  @override
  String get startTalking => 'Почати розмову';
  @override
  String get packListening => 'Розпізнавання мовлення';
  @override
  String get packVoice => 'Голос';
  @override
  String get packTranslation => 'Переклад';
  @override
  String get packPunctuation => 'Пунктуація';
  @override
  String get packVoiceDetection => 'Виявлення голосу';
  @override
  String get packLanguageDetection => 'Визначення мови';
  @override
  String get packsForAll => 'Для всіх мов';
  @override
  String get details => 'Докладніше';
  @override
  String get detailsHint => 'Розміри, інші мови та видалення';
  @override
  String onThisPhone(String size) => '$size на цьому телефоні';
  @override
  String get notOnThisPhone => 'Немає на цьому телефоні';
  @override
  String get downloadingLanguages => 'Завантаження мов';
  @override
  String get importNoPacks => 'У цій теці немає мовних пакетів.';
  @override
  String get importNoPicker =>
      'На цьому телефоні немає застосунку для вибору теки.';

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
  String removeLanguage(String language) => 'Прибрати мову: $language';
  @override
  String hearingLanguage(String language) => 'Слухаю: $language…';
  @override
  String otherLanguage(String language) =>
      'Схоже на іншу мову ($language), якої немає у вашому списку.';
}
