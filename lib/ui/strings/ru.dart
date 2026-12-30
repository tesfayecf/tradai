/// The interface in Russian.
library;

import 'app_strings.dart';

/// Russian.
class RussianStrings extends AppStrings {
  /// Creates the texts.
  const RussianStrings();

  @override
  String get decimalSeparator => ',';

  @override
  Map<String, String> get languageNames => const {
    'en': 'английский',
    'es': 'испанский',
    'fr': 'французский',
    'de': 'немецкий',
    'ca': 'каталанский',
    'sk': 'словацкий',
    'it': 'итальянский',
    'nl': 'нидерландский',
    'ru': 'русский',
    'uk': 'украинский',
  };

  @override
  String get tap => 'Нажмите, чтобы говорить';
  @override
  String get speakNow => 'Говорите';
  @override
  String get yourTurn => 'Ваша очередь: говорите';
  @override
  String get listening => 'Слушаю…';
  @override
  String get preparing => 'Загрузка…';
  @override
  String get speaking => 'Говорю… нажмите, чтобы остановить';
  @override
  String get translating => 'Перевожу…';
  @override
  String get notHeard => 'Не расслышал. Повторите, пожалуйста.';
  @override
  String get packsNeeded => 'Нужны языковые пакеты';
  @override
  String get packsProblem => 'Языковой пакет отсутствует или повреждён.';
  @override
  String get micProblem => 'Разрешите доступ к микрофону, чтобы говорить.';
  @override
  String get retry => 'Повторить';

  @override
  String get languagePacks => 'Языковые пакеты';
  @override
  String get cancel => 'Отмена';
  @override
  String get delete => 'Удалить';
  @override
  String get download => 'Скачать';
  @override
  String get settings => 'Настройки';
  @override
  String get connectToPhone => 'Подключиться к другому телефону';
  @override
  String get dismiss => 'Закрыть';
  @override
  String get change => 'Изменить';
  @override
  String get connect => 'Подключить';

  @override
  String get couldNotStart => 'Не удалось запустить Tradai';

  // What goes wrong in a conversation or a link.
  @override
  String get interruptedHint => 'Пауза. Разговор продолжится сам.';
  @override
  String get soundTaken =>
      'Звук заняло другое приложение. Повторите, чтобы продолжить.';
  @override
  String get micBlocked =>
      'Tradai нужен микрофон, а телефон больше не спрашивает. Разрешите доступ в настройках телефона.';
  @override
  String get openSettings => 'Открыть настройки';
  @override
  String get micFailed =>
      'Микрофон не работает. Возможно, его использует другое приложение.';
  @override
  String get listeningFailed =>
      'При прослушивании произошла ошибка. Повторите, пожалуйста.';
  @override
  String get playbackFailed => 'Не удалось воспроизвести перевод.';
  @override
  String get partnerLanguageUnknown =>
      'Эта версия Tradai не знает языка другого телефона. Обновите приложение.';
  @override
  String get partnerCouldNotTranslate =>
      'Другой телефон не смог это перевести.';
  @override
  String get partnerLeftBefore =>
      'Другой телефон вышел из разговора раньше, чем перевёл это.';
  @override
  String get somethingWentWrong => 'Что-то пошло не так. Попробуйте ещё раз.';
  @override
  String get linkBusy =>
      'Этот телефон соединён с другим или как раз соединяется.';
  @override
  String get linkVersions => 'На телефонах разные версии Tradai. Обновите обе.';
  @override
  String get linkDeclined => 'Другой телефон отказался.';
  @override
  String get linkNoAnswer => 'Другой телефон перестал отвечать.';
  @override
  String get linkBroke => 'Соединение прервалось. Попробуйте ещё раз.';
  @override
  String get linkUnreachable =>
      'Этот телефон недоступен. Оба должны быть в одной сети Wi-Fi или точке доступа.';
  @override
  String get linkNotTradai => 'Это не телефон с Tradai.';
  @override
  String get linkCannotSearch =>
      'Не удалось начать поиск телефонов. Проверьте, включён ли Wi-Fi.';
  @override
  String get linkLost => 'Связь с другим телефоном потеряна.';
  @override
  String get linkRestarted =>
      'Другой телефон начал заново. Соединитесь ещё раз.';

  @override
  String get swapLanguages => 'Поменять языки местами';
  @override
  String languagePacksMissing(int missing) =>
      'Языковые пакеты, не хватает: $missing';
  @override
  String muteLanguage(String language) => 'Выключить голос: $language';
  @override
  String unmuteLanguage(String language) => 'Включить голос: $language';
  @override
  String get playAgain => 'Воспроизвести снова';
  @override
  String get translationFailed => 'Не удалось перевести';

  @override
  String get micStart => 'Начать слушать';
  @override
  String get micLoading => 'Загрузка';
  @override
  String get micStop => 'Перестать слушать';
  @override
  String get micFinish => 'Закончить говорить';
  @override
  String get micStopSpeaking => 'Остановить голос';

  // The two halves, the menu between them and how the app looks.
  @override
  String get partnerHears => 'Собеседник слышит ваши слова';
  @override
  String get menu => 'Меню';
  @override
  String get automaticSummary =>
      'Один микрофон: приложение само определяет язык.';
  @override
  String get linkSummary => 'Каждый пользуется своим телефоном.';
  @override
  String get copyText => 'Копировать';
  @override
  String get copied => 'Скопировано';
  @override
  String get displaySection => 'Экран';
  @override
  String get textSizeTitle => 'Размер текста разговора';
  @override
  String get textSizeNormal => 'Обычный';
  @override
  String get textSizeLarge => 'Крупный';
  @override
  String get textSizeLargest => 'Очень крупный';
  @override
  String get textSizeExample => 'Перевод будет такого размера.';
  @override
  String get themeTitle => 'Светлое или тёмное оформление';
  @override
  String get themeHint => 'Светлое легче читать на солнце.';
  @override
  String get themePhone => 'Как на телефоне';
  @override
  String get themeLight => 'Светлое';
  @override
  String get themeDark => 'Тёмное';

  @override
  String get interfaceLanguage => 'Язык интерфейса';
  @override
  String get phoneLanguage => 'Язык телефона';
  @override
  String get languagesSection => 'Языки';
  @override
  String get conversationSection => 'Разговор';
  @override
  String get recognitionSection => 'Распознавание';
  @override
  String get aboutSection => 'О приложении';
  @override
  String get topLanguage => 'Верхний язык';
  @override
  String get bottomLanguage => 'Нижний язык';
  @override
  String get handsFree => 'Очередь без нажатий';
  @override
  String get handsFreeHint =>
      'После того как перевод прозвучал, слушать собеседника без нажатия.';
  @override
  String get pauseTitle => 'Пауза перед переводом';
  @override
  String get pauseHint =>
      'Более длинная пауза позволяет задуматься посреди фразы.';
  @override
  String get pauseShort => 'Короткая';
  @override
  String get pauseNormal => 'Обычная';
  @override
  String get pauseLong => 'Длинная';
  @override
  String seconds(double value) => '${decimal(value)} с';
  @override
  String get voiceTitle => 'Голос';
  @override
  String get voiceHint =>
      'Язык, у которого только один голос, говорит им, что бы вы ни выбрали.';
  @override
  String get voiceFemale => 'Женский';
  @override
  String get voiceMale => 'Мужской';
  @override
  String get speechSpeed => 'Скорость речи';
  @override
  String speed(double value) => '${decimal(value)}×';
  @override
  String get nemotronTitle => 'Высокоточное распознавание (Nemotron)';
  @override
  String nemotronHigh(String ramGb) => '$ramGb ГБ ОЗУ, высокий класс';
  @override
  String nemotronStandard(String ramGb) =>
      '$ramGb ГБ ОЗУ, стандартный класс: нужен телефон с 6 ГБ или больше';
  @override
  String get licences => 'Лицензии';
  @override
  String get sourceCode => 'Исходный код';
  @override
  String get addressCopied => 'Адрес скопирован';

  @override
  String get readyOffline => 'Готово к работе без интернета.';
  @override
  String get phonesWithSixGb => 'Телефоны от 6 ГБ';
  @override
  String get installed => 'Установлен';
  @override
  String deleteTitle(String title) => 'Удалить «$title»?';
  @override
  String deleteFrees(String size) => 'Освободится $size.';
  @override
  String get largeDownloadTitle => 'Большая загрузка';
  @override
  String largeDownloadMetered(String size) =>
      'Это примерно $size. Используйте Wi-Fi, чтобы не платить за мобильный '
      'интернет.';
  @override
  String largeDownloadUnknown(String size) =>
      'Это примерно $size. Если мобильный трафик ограничен, лучше '
      'использовать Wi-Fi.';
  @override
  String get downloadAnyway => 'Всё равно скачать';
  @override
  String get obsoleteTitle => 'Больше не используются';
  @override
  String get obsoleteExplanation =>
      'Эти пакеты остались от предыдущей версии приложения, и они больше '
      'нигде не используются. Их удаление освободит место.';
  @override
  String removeAllObsolete(String size) => 'Удалить все (освободится $size)';
  @override
  String get removeAllObsoleteTitle => 'Удалить все неиспользуемые пакеты?';
  @override
  String get withoutInternet => 'Без интернета';
  @override
  String get withoutInternetBody =>
      'На компьютере подготовьте папку с пакетами с помощью '
      'tool/fetch_packs.dart (см. README) и скопируйте её на этот телефон, '
      'например в «Загрузки». Затем импортируйте её здесь.';
  @override
  String get importFromFolder => 'Импортировать из папки';
  @override
  String importedPacks(int count) => 'Импортировано пакетов: $count';
  @override
  String importFailed(String reason) => 'Не удалось импортировать: $reason';
  @override
  String copying(String size) => 'Копирование… $size';

  // The download of the languages (packs screen).
  @override
  String get downloadOnce =>
      'Скачайте это один раз. После этого Tradai работает без интернета.';
  @override
  String downloadSize(String size) => 'Скачать ($size)';
  @override
  String continueDownload(String size) => 'Продолжить (осталось $size)';
  @override
  String get pauseDownload => 'Приостановить';
  @override
  String downloadedOf(String done, String total) => '$done из $total';
  @override
  String minutesLeft(int minutes) => 'Осталось около $minutes мин';
  @override
  String get underMinuteLeft => 'Осталось меньше минуты';
  @override
  String get preparingFiles => 'Подготовка файлов…';
  @override
  String get waitingForNetwork =>
      'Нет соединения. Загрузка продолжится сама, как только оно появится.';
  @override
  String get waitingForServer =>
      'Сервер не отвечает. Скоро будет новая попытка.';
  @override
  String get waitingDamaged => 'Файл пришёл повреждённым и скачивается заново.';
  @override
  String get tryNow => 'Повторить сейчас';
  @override
  String get otherAppsMeanwhile =>
      'Пока можно пользоваться другими приложениями.';
  @override
  String get failedServer =>
      'Загрузка остановлена: сервер не отвечает. Проверьте соединение и '
      'повторите позже.';
  @override
  String get failedUnavailable =>
      'Загрузка остановлена: на сервере нет файла. Обновите приложение или '
      'повторите позже.';
  @override
  String get failedDamaged =>
      'Загрузка остановлена: файл каждый раз приходит повреждённым. '
      'Попробуйте в другой сети.';
  @override
  String get failedNoSpace =>
      'Память телефона заполнена. Освободите место и продолжите.';
  @override
  String get failedStorage =>
      'Не удалось сохранить файлы на этом телефоне. Перезагрузите его и '
      'повторите.';
  @override
  String get noSpaceTitle => 'Недостаточно места';
  @override
  String noSpaceBody(String needed, String missing) =>
      'Нужно $needed свободного места. Освободите ещё $missing, например '
      'удалив видео или приложения, и повторите.';
  @override
  String get startTalking => 'Начать разговор';
  @override
  String get packListening => 'Распознавание речи';
  @override
  String get packVoice => 'Голос';
  @override
  String get packTranslation => 'Перевод';
  @override
  String get packPunctuation => 'Пунктуация';
  @override
  String get packVoiceDetection => 'Обнаружение голоса';
  @override
  String get packLanguageDetection => 'Определение языка';
  @override
  String get packsForAll => 'Для всех языков';
  @override
  String get details => 'Подробности';
  @override
  String get detailsHint => 'Размеры, другие языки и удаление';
  @override
  String onThisPhone(String size) => '$size на этом телефоне';
  @override
  String get notOnThisPhone => 'Нет на этом телефоне';
  @override
  String get downloadingLanguages => 'Загрузка языков';
  @override
  String get importNoPacks => 'В этой папке нет языковых пакетов.';
  @override
  String get importNoPicker =>
      'На этом телефоне нет приложения для выбора папки.';

  @override
  String get checkNumber => 'Проверьте число';
  @override
  String get endConversation => 'Завершить разговор';
  @override
  String get endConversationQuestion => 'Завершить разговор?';
  @override
  String partnerTold(String name) => '$name узнает, что вы ушли.';
  @override
  String get stay => 'Остаться';
  @override
  String get end => 'Завершить';
  @override
  String get linkIntro =>
      'Каждый пользуется своим телефоном и наушниками: вы слышите собеседника '
      'на своём языке и можете говорить, пока слушаете. Телефоны связываются '
      'напрямую по Wi-Fi; ничего не идёт через интернет.';
  @override
  String get yourLanguage => 'Язык, на котором вы говорите';
  @override
  String get nameHint => 'Как этот телефон видит другой телефон';
  @override
  String get phonesNearby => 'Телефоны рядом';
  @override
  String get lookingForPhones =>
      'Ищу телефоны… На другом телефоне откройте Tradai, нажмите меню '
      'между двумя половинами экрана и выберите «$connectToPhone».';
  @override
  String get calling => 'Вызов…';
  @override
  String speaks(String language) => 'Язык: $language';
  @override
  String get sharesHotspot => 'раздаёт точку доступа, к которой вы подключены';
  @override
  String get notFindingTitle => 'Телефоны не находят друг друга?';
  @override
  String get notFindingBody =>
      'Оба телефона должны быть в одной сети Wi-Fi. Или один телефон раздаёт '
      'точку доступа, а другой к ней подключается: это работает где угодно, '
      'без интернета.\n\n'
      'Некоторые сети Wi-Fi, в отелях или кафе, изолируют телефоны друг от '
      'друга. Там используйте точку доступа.\n\n'
      'Или откройте эту справку на обоих телефонах и введите на одном из них '
      'адрес, который показывает другой.';
  @override
  String thisPhone(String addresses) => 'Этот телефон: $addresses';
  @override
  String get otherAddress => 'Адрес другого телефона';
  @override
  String get addressInvalid => 'Введите адрес вида 192.168.1.23';
  @override
  String wantsToConnect(String name) => '$name хочет подключиться';
  @override
  String connectingTo(String name) => 'Подключение к $name';
  @override
  String get compareNumbers =>
      'Проверьте, что оба телефона показывают одно и то же число';
  @override
  String get decline => 'Отклонить';
  @override
  String get sameNumber => 'Число совпадает';
  @override
  String waitingFor(String name) => 'Ожидание: $name…';
  @override
  String differentNumbers(String button) =>
      'Разные числа означают, что между телефонами может быть другое '
      'устройство: нажмите «$button».';
  @override
  String linkPacksNeeded(String from, String to, String size) =>
      'Чтобы переводить $from → $to, скачайте $size языковых пакетов.';
  @override
  String get connected => 'Подключено';
  @override
  String get reconnecting => 'Повторное подключение…';
  @override
  String get disconnected => 'Отключено';
  @override
  String get headphones => 'Наушники';
  @override
  String headphonesPlaying(String name) =>
      '$name: можно говорить, пока звучит перевод.';
  @override
  String get speakerPlaying =>
      'Перевод звучит вслух. Подключите наушники, чтобы слушать его без '
      'посторонних и одновременно говорить.';
  @override
  String get stopTranslation => 'Остановить перевод';
  @override
  String partnerLeft(String name) => '$name покинул разговор.';
  @override
  String get findPhones => 'Найти телефоны';

  @override
  String get automaticMode => 'Автоматический перевод';
  @override
  String get automaticHint =>
      'Нажмите на микрофон и говорите на любом из языков выше, по одному. Приложение само определит язык.';
  @override
  String get spokenLanguage => 'Язык речи';
  @override
  String get translatedInto => 'Язык перевода';
  @override
  String get addLanguage => 'Добавить язык';
  @override
  String removeLanguage(String language) => 'Убрать язык: $language';
  @override
  String hearingLanguage(String language) => 'Слушаю: $language…';
  @override
  String otherLanguage(String language) =>
      'Похоже на другой язык ($language), которого нет в вашем списке.';
}
