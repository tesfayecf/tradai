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

  // What goes wrong in a conversation or a link.
  @override
  String get interruptedHint => 'Pozastavené. Bude pokračovať samo.';
  @override
  String get soundTaken =>
      'Zvuk prevzala iná aplikácia. Ak chcete pokračovať, skúste to znova.';
  @override
  String get micBlocked =>
      'Tradai potrebuje mikrofón a telefón sa naň už nepýta. Povoľte ho v nastaveniach telefónu.';
  @override
  String get openSettings => 'Otvoriť nastavenia';
  @override
  String get micFailed => 'Mikrofón nefunguje. Možno ho používa iná aplikácia.';
  @override
  String get listeningFailed =>
      'Pri počúvaní sa niečo pokazilo. Zopakujte to, prosím.';
  @override
  String get playbackFailed => 'Preklad sa nepodarilo prehrať.';
  @override
  String get partnerLanguageUnknown =>
      'Táto verzia Tradai nepozná jazyk druhého telefónu. Aktualizujte aplikáciu.';
  @override
  String get partnerCouldNotTranslate => 'Druhý telefón to nedokázal preložiť.';
  @override
  String get partnerLeftBefore =>
      'Druhý telefón odišiel skôr, než to preložil.';
  @override
  String get somethingWentWrong => 'Niečo sa pokazilo. Skúste to znova.';
  @override
  String get linkBusy =>
      'Tento telefón je spojený s iným alebo sa práve spája.';
  @override
  String get linkVersions =>
      'Telefóny majú rôzne verzie Tradai. Aktualizujte obe.';
  @override
  String get linkDeclined => 'Druhý telefón spojenie odmietol.';
  @override
  String get linkNoAnswer => 'Druhý telefón prestal odpovedať.';
  @override
  String get linkBroke => 'Spojenie sa prerušilo. Skúste to znova.';
  @override
  String get linkUnreachable =>
      'Telefón je nedostupný. Oba musia byť v tej istej sieti Wi-Fi alebo na tom istom hotspote.';
  @override
  String get linkNotTradai => 'To nie je telefón s Tradai.';
  @override
  String get linkCannotSearch =>
      'Telefóny sa nepodarilo vyhľadať. Skontrolujte, či je zapnutá Wi-Fi.';
  @override
  String get linkLost => 'Spojenie s druhým telefónom sa stratilo.';
  @override
  String get linkRestarted =>
      'Druhý telefón začal odznova. Spojte sa ešte raz.';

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
  String get copyText => 'Kopírovať';
  @override
  String get copied => 'Skopírované';
  @override
  String get displaySection => 'Zobrazenie';
  @override
  String get textSizeTitle => 'Veľkosť textu rozhovoru';
  @override
  String get textSizeNormal => 'Normálna';
  @override
  String get textSizeLarge => 'Veľká';
  @override
  String get textSizeLargest => 'Veľmi veľká';
  @override
  String get textSizeExample => 'Preklad je takto veľký.';
  @override
  String get themeTitle => 'Svetlý alebo tmavý vzhľad';
  @override
  String get themeHint => 'Svetlé farby sa na slnku čítajú lepšie.';
  @override
  String get themePhone => 'Podľa telefónu';
  @override
  String get themeLight => 'Svetlý';
  @override
  String get themeDark => 'Tmavý';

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
  String get readyOffline => 'Pripravené na použitie bez internetu.';
  @override
  String get phonesWithSixGb => 'Telefóny od 6 GB';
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

  // The download of the languages (packs screen).
  @override
  String get downloadOnce =>
      'Stiahnite to raz. Potom Tradai funguje bez internetu.';
  @override
  String downloadSize(String size) => 'Stiahnuť ($size)';
  @override
  String continueDownload(String size) => 'Pokračovať (zostáva $size)';
  @override
  String get pauseDownload => 'Pozastaviť';
  @override
  String downloadedOf(String done, String total) => '$done z $total';
  @override
  String minutesLeft(int minutes) => 'Zostáva asi $minutes min';
  @override
  String get underMinuteLeft => 'Zostáva menej ako minúta';
  @override
  String get preparingFiles => 'Pripravujú sa súbory…';
  @override
  String get waitingForNetwork =>
      'Bez pripojenia. Sťahovanie bude pokračovať samo, keď sa obnoví.';
  @override
  String get waitingForServer =>
      'Server neodpovedá. O chvíľu sa to skúsi znova.';
  @override
  String get waitingDamaged =>
      'Jeden súbor prišiel poškodený a sťahuje sa znova.';
  @override
  String get tryNow => 'Skúsiť teraz';
  @override
  String get otherAppsMeanwhile => 'Zatiaľ môžete používať iné aplikácie.';
  @override
  String get failedServer =>
      'Sťahovanie sa zastavilo: server neodpovedá. Skontrolujte pripojenie '
      'a skúste to neskôr.';
  @override
  String get failedUnavailable =>
      'Sťahovanie sa zastavilo: na serveri chýba súbor. Aktualizujte '
      'aplikáciu alebo to skúste neskôr.';
  @override
  String get failedDamaged =>
      'Sťahovanie sa zastavilo: jeden súbor prichádza stále poškodený. '
      'Skúste to v inej sieti.';
  @override
  String get failedNoSpace => 'Telefón je plný. Uvoľnite miesto a pokračujte.';
  @override
  String get failedStorage =>
      'Súbory sa nepodarilo uložiť do tohto telefónu. Reštartujte ho a '
      'skúste to znova.';
  @override
  String get noSpaceTitle => 'Nedostatok miesta';
  @override
  String noSpaceBody(String needed, String missing) =>
      'Treba $needed voľného miesta. Uvoľnite ešte $missing, napríklad '
      'odstránením videí alebo aplikácií, a skúste to znova.';
  @override
  String get startTalking => 'Začať rozhovor';
  @override
  String get packListening => 'Počúvanie';
  @override
  String get packVoice => 'Hlas';
  @override
  String get packTranslation => 'Preklad';
  @override
  String get packPunctuation => 'Interpunkcia';
  @override
  String get packVoiceDetection => 'Rozpoznanie hlasu';
  @override
  String get packLanguageDetection => 'Rozpoznanie jazyka';
  @override
  String get packsForAll => 'Pre všetky jazyky';
  @override
  String get details => 'Podrobnosti';
  @override
  String get detailsHint => 'Veľkosti, ďalšie jazyky a odstránenie';
  @override
  String onThisPhone(String size) => '$size v tomto telefóne';
  @override
  String get notOnThisPhone => 'Nie je v tomto telefóne';
  @override
  String get downloadingLanguages => 'Sťahujú sa jazyky';
  @override
  String get importNoPacks => 'V tomto priečinku nie sú jazykové balíky.';
  @override
  String get importNoPicker =>
      'Tento telefón nemá aplikáciu na výber priečinka.';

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
  String removeLanguage(String language) => 'Odstrániť jazyk: $language';
  @override
  String hearingLanguage(String language) => 'Počúvam: $language…';
  @override
  String otherLanguage(String language) =>
      'Znelo to ako iný jazyk ($language), ktorý nie je vo vašom zozname.';
}
