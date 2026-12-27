/// The interface in Slovak.
library;

import 'app_strings.dart';

/// Slovak.
class SlovakStrings extends AppStrings {
  /// Creates the texts.
  const SlovakStrings();

  @override
  String get decimalSeparator => ',';

  @override
  Map<String, String> get languageNames => const {
    'en': 'angličtina',
    'es': 'španielčina',
    'fr': 'francúzština',
    'de': 'nemčina',
    'ca': 'katalánčina',
    'sk': 'slovenčina',
    'it': 'taliančina',
    'nl': 'holandčina',
    'ru': 'ruština',
    'uk': 'ukrajinčina',
  };

  @override
  String get tap => 'Ťuknite a hovorte';
  @override
  String get speakNow => 'Hovorte teraz';
  @override
  String get yourTurn => 'Ste na rade: hovorte';
  @override
  String get listening => 'Počúvam…';
  @override
  String get preparing => 'Načítavam…';
  @override
  String get speaking => 'Hovorím… ťuknutím zastavíte';
  @override
  String get translating => 'Prekladám…';
  @override
  String get notHeard => 'Nerozumel som. Zopakujte to, prosím.';
  @override
  String get packsNeeded => 'Potrebné jazykové balíky';
  @override
  String get packsProblem => 'Jazykový balík chýba alebo je poškodený.';
  @override
  String get micProblem => 'Povoľte mikrofón, aby ste mohli hovoriť.';
  @override
  String get retry => 'Skúsiť znova';

  @override
  String get languagePacks => 'Jazykové balíky';
  @override
  String get cancel => 'Zrušiť';
  @override
  String get delete => 'Odstrániť';
  @override
  String get download => 'Stiahnuť';
  @override
  String get settings => 'Nastavenia';
  @override
  String get connectToPhone => 'Pripojiť k inému telefónu';
  @override
  String get dismiss => 'Zavrieť';
  @override
  String get change => 'Zmeniť';
  @override
  String get connect => 'Pripojiť';

  @override
  String get couldNotStart => 'Tradai sa nepodarilo spustiť';

  @override
  String get swapLanguages => 'Vymeniť jazyky';
  @override
  String languagePacksMissing(int missing) =>
      'Jazykové balíky, chýbajúce: $missing';
  @override
  String muteLanguage(String language) => 'Stlmiť hlas: $language';
  @override
  String unmuteLanguage(String language) => 'Zapnúť hlas: $language';
  @override
  String get playAgain => 'Prehrať znova';
  @override
  String get translationFailed => 'Preklad zlyhal';

  @override
  String get micStart => 'Začať počúvať';
  @override
  String get micLoading => 'Načítavam';
  @override
  String get micStop => 'Prestať počúvať';
  @override
  String get micFinish => 'Dokončiť hovorenie';
  @override
  String get micStopSpeaking => 'Zastaviť hlas';

  // The two halves, the menu between them and how the app looks.
  @override
  String get partnerHears => 'Druhá osoba počuje vaše slová';
  @override
  String get menu => 'Ponuka';
  @override
  String get automaticSummary =>
      'Jeden mikrofón: aplikácia rozpozná, akým jazykom sa hovorí.';
  @override
  String get linkSummary => 'Každý používa vlastný telefón.';

  @override
  String get interfaceLanguage => 'Jazyk rozhrania';
  @override
  String get phoneLanguage => 'Jazyk telefónu';
  @override
  String get languagesSection => 'Jazyky';
  @override
  String get conversationSection => 'Rozhovor';
  @override
  String get recognitionSection => 'Rozpoznávanie';
  @override
  String get aboutSection => 'O aplikácii';
  @override
  String get topLanguage => 'Horný jazyk';
  @override
  String get bottomLanguage => 'Dolný jazyk';
  @override
  String get handsFree => 'Striedanie bez ťukania';
  @override
  String get handsFreeHint =>
      'Po prečítaní prekladu sa počúva druhá osoba bez ťuknutia.';
  @override
  String get pauseTitle => 'Pauza pred prekladom';
  @override
  String get pauseHint => 'Dlhšia pauza dovolí zamyslieť sa uprostred vety.';
  @override
  String get pauseShort => 'Krátka';
  @override
  String get pauseNormal => 'Normálna';
  @override
  String get pauseLong => 'Dlhá';
  @override
  String seconds(double value) => '${decimal(value)} s';
  @override
  String get voiceTitle => 'Hlas';
  @override
  String get voiceHint =>
      'Jazyk, ktorý má iba jeden hlas, hovorí ním bez ohľadu na váš výber.';
  @override
  String get voiceFemale => 'Ženský';
  @override
  String get voiceMale => 'Mužský';
  @override
  String get speechSpeed => 'Rýchlosť reči';
  @override
  String speed(double value) => '${decimal(value)}×';
  @override
  String get nemotronTitle => 'Vysoko presné rozpoznávanie (Nemotron)';
  @override
  String nemotronHigh(String ramGb) => '$ramGb GB RAM, vyššia trieda';
  @override
  String nemotronStandard(String ramGb) =>
      '$ramGb GB RAM, štandardná trieda: vyžaduje telefón s 6 GB alebo '
      'viac';
  @override
  String get licences => 'Licencie';
  @override
  String get sourceCode => 'Zdrojový kód';
  @override
  String get addressCopied => 'Adresa skopírovaná';

  @override
  String neededFor(String top, String bottom) => 'Potrebné: $top ↔ $bottom';
  @override
  String get readyOffline => 'Pripravené na použitie bez internetu.';
  @override
  String packsToDownload(int missing, int total, String size) =>
      'Na stiahnutie: $missing z $total balíkov ($size spolu).';
  @override
  String get allInstalled => 'Všetko nainštalované';
  @override
  String downloadAll(String size) => 'Stiahnuť všetko ($size)';
  @override
  String get allPacks => 'Všetky balíky';
  @override
  String get phonesWithSixGb => 'Telefóny od 6 GB';
  @override
  String get extracting => 'Rozbaľuje sa…';
  @override
  String downloading(int percent) => 'Sťahuje sa… $percent %';
  @override
  String get installed => 'Nainštalované';
  @override
  String deleteTitle(String title) => 'Odstrániť $title?';
  @override
  String deleteFrees(String size) => 'Uvoľní sa $size.';
  @override
  String get largeDownloadTitle => 'Veľké sťahovanie';
  @override
  String largeDownloadMetered(String size) =>
      'Ide o približne $size. Použite Wi-Fi, aby ste sa vyhli poplatkom za '
      'mobilné dáta.';
  @override
  String largeDownloadUnknown(String size) =>
      'Ide o približne $size. Ak máte obmedzené mobilné dáta, odporúča sa '
      'Wi-Fi.';
  @override
  String get downloadAnyway => 'Stiahnuť aj tak';
  @override
  String get obsoleteTitle => 'Už sa nepoužívajú';
  @override
  String get obsoleteExplanation =>
      'Tieto balíky pochádzajú zo staršej verzie aplikácie a už ich nič '
      'nepoužíva. Odstránením sa uvoľní miesto.';
  @override
  String removeAllObsolete(String size) => 'Odstrániť všetko (uvoľní $size)';
  @override
  String get removeAllObsoleteTitle => 'Odstrániť všetky nepoužívané balíky?';
  @override
  String get withoutInternet => 'Bez internetu';
  @override
  String get withoutInternetBody =>
      'V počítači pripravte priečinok s balíkmi pomocou '
      'tool/fetch_packs.dart (pozrite README) a skopírujte ho do tohto '
      'telefónu, napríklad do Stiahnutých súborov. Potom ho tu importujte.';
  @override
  String get importFromFolder => 'Importovať z priečinka';
  @override
  String importedPacks(int count) => 'Importované balíky: $count';
  @override
  String importFailed(String reason) => 'Import zlyhal: $reason';
  @override
  String copying(String size) => 'Kopíruje sa… $size';

  @override
  String get checkNumber => 'Skontrolujte číslo';
  @override
  String get endConversation => 'Ukončiť rozhovor';
  @override
  String get endConversationQuestion => 'Ukončiť rozhovor?';
  @override
  String partnerTold(String name) => 'Telefón $name sa dozvie, že ste odišli.';
  @override
  String get stay => 'Zostať';
  @override
  String get end => 'Ukončiť';
  @override
  String get linkIntro =>
      'Každý používa svoj telefón so slúchadlami: druhú osobu počujete vo '
      'svojom jazyku a môžete hovoriť, kým počúvate. Telefóny komunikujú '
      'priamo cez Wi-Fi; nič nejde cez internet.';
  @override
  String get yourLanguage => 'Jazyk, ktorým hovoríte';
  @override
  String get nameHint => 'Ako tento telefón vidí druhý telefón';
  @override
  String get phonesNearby => 'Telefóny v okolí';
  @override
  String get lookingForPhones =>
      'Hľadám telefóny… Na druhom telefóne otvorte Tradai, ťuknite na '
      'ponuku medzi oboma polovicami a vyberte „$connectToPhone“.';
  @override
  String get calling => 'Volá sa…';
  @override
  String speaks(String language) => 'Jazyk: $language';
  @override
  String get sharesHotspot => 'zdieľa hotspot, na ktorom ste';
  @override
  String get notFindingTitle => 'Telefóny sa nenájdu?';
  @override
  String get notFindingBody =>
      'Oba telefóny musia byť v tej istej sieti Wi-Fi. Alebo jeden zdieľa '
      'svoj hotspot a druhý sa naň pripojí: funguje to všade, aj bez '
      'internetu.\n\n'
      'Niektoré siete Wi-Fi, napríklad v hoteloch alebo kaviarňach, telefóny '
      'navzájom oddeľujú. Tam použite hotspot.\n\n'
      'Alebo otvorte túto pomoc na oboch telefónoch a na jednom z nich '
      'zadajte adresu, ktorú zobrazuje druhý.';
  @override
  String thisPhone(String addresses) => 'Tento telefón: $addresses';
  @override
  String get otherAddress => 'Adresa druhého telefónu';
  @override
  String get addressInvalid => 'Zadajte adresu ako 192.168.1.23';
  @override
  String wantsToConnect(String name) => '$name sa chce pripojiť';
  @override
  String connectingTo(String name) => 'Pripájam sa k $name';
  @override
  String get compareNumbers =>
      'Skontrolujte, či oba telefóny zobrazujú rovnaké číslo';
  @override
  String get decline => 'Odmietnuť';
  @override
  String get sameNumber => 'Rovnaké číslo';
  @override
  String waitingFor(String name) => 'Čaká sa na $name…';
  @override
  String differentNumbers(String button) =>
      'Rôzne čísla znamenajú, že medzi telefónmi môže byť iné zariadenie: '
      'ťuknite na „$button“.';
  @override
  String linkPacksNeeded(String from, String to, String size) =>
      'Na preklad $from → $to stiahnite $size jazykových balíkov.';
  @override
  String get connected => 'Pripojené';
  @override
  String get reconnecting => 'Pripája sa znova…';
  @override
  String get disconnected => 'Odpojené';
  @override
  String get headphones => 'Slúchadlá';
  @override
  String headphonesPlaying(String name) =>
      '$name: môžete hovoriť, kým sa prehráva preklad.';
  @override
  String get speakerPlaying =>
      'Preklad sa prehráva nahlas. Pripojte slúchadlá, aby ste ho počuli '
      'súkromne a mohli súčasne hovoriť.';
  @override
  String get stopTranslation => 'Zastaviť preklad';
  @override
  String partnerLeft(String name) => 'Telefón $name opustil rozhovor.';
  @override
  String get findPhones => 'Hľadať telefóny';

  @override
  String get automaticMode => 'Automatický preklad';
  @override
  String get automaticHint =>
      'Ťuknite na mikrofón a hovorte ktorýmkoľvek z jazykov vyššie, vždy len jedna osoba. Aplikácia rozpozná, ktorý to je.';
  @override
  String get spokenLanguage => 'Hovorený jazyk';
  @override
  String get translatedInto => 'Preložiť do jazyka';
  @override
  String get addLanguage => 'Pridať jazyk';
  @override
  String get neededForAutomatic => 'Potrebné na automatický preklad';
  @override
  String removeLanguage(String language) => 'Odstrániť jazyk: $language';
  @override
  String hearingLanguage(String language) => 'Počúvam: $language…';
  @override
  String otherLanguage(String language) =>
      'Znelo to ako iný jazyk ($language), ktorý nie je vo vašom zozname.';
}
