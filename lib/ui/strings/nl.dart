/// The interface in Dutch.
library;

import 'app_strings.dart';

/// Dutch.
class DutchStrings extends AppStrings {
  /// Creates the texts.
  const DutchStrings();

  @override
  String get decimalSeparator => ',';

  @override
  Map<String, String> get languageNames => const {
    'en': 'Engels',
    'es': 'Spaans',
    'fr': 'Frans',
    'de': 'Duits',
    'ca': 'Catalaans',
    'sk': 'Slowaaks',
    'it': 'Italiaans',
    'nl': 'Nederlands',
    'ru': 'Russisch',
    'uk': 'Oekraïens',
  };

  @override
  String get tap => 'Tik om te spreken';
  @override
  String get speakNow => 'Spreek nu';
  @override
  String get yourTurn => 'Jouw beurt: spreek nu';
  @override
  String get listening => 'Luisteren…';
  @override
  String get preparing => 'Laden…';
  @override
  String get speaking => 'Spreken… tik om te stoppen';
  @override
  String get translating => 'Vertalen…';
  @override
  String get notHeard => 'Dat verstond ik niet. Zeg het nog eens, alsjeblieft.';
  @override
  String get packsNeeded => 'Taalpakketten nodig';
  @override
  String get packsProblem =>
      'Er ontbreekt een taalpakket of het is beschadigd.';
  @override
  String get micProblem => 'Sta de microfoon toe om te spreken.';
  @override
  String get retry => 'Opnieuw proberen';

  @override
  String get languagePacks => 'Taalpakketten';
  @override
  String get cancel => 'Annuleren';
  @override
  String get delete => 'Verwijderen';
  @override
  String get download => 'Downloaden';
  @override
  String get settings => 'Instellingen';
  @override
  String get connectToPhone => 'Verbinden met een andere telefoon';
  @override
  String get dismiss => 'Sluiten';
  @override
  String get change => 'Wijzigen';
  @override
  String get connect => 'Verbinden';

  @override
  String get couldNotStart => 'Tradai kon niet starten';

  @override
  String get swapLanguages => 'Talen omwisselen';
  @override
  String languagePacksMissing(int missing) =>
      'Taalpakketten, $missing ontbreken';
  @override
  String muteLanguage(String language) => 'Stem uitzetten: $language';
  @override
  String unmuteLanguage(String language) => 'Stem aanzetten: $language';
  @override
  String get playAgain => 'Opnieuw afspelen';
  @override
  String get translationFailed => 'Vertaling mislukt';

  @override
  String get micStart => 'Begin met luisteren';
  @override
  String get micLoading => 'Laden';
  @override
  String get micStop => 'Stop met luisteren';
  @override
  String get micFinish => 'Klaar met spreken';
  @override
  String get micStopSpeaking => 'Stem stoppen';

  // The two halves, the menu between them and how the app looks.
  @override
  String get partnerHears => 'De ander hoort je woorden';
  @override
  String get menu => 'Menu';
  @override
  String get automaticSummary =>
      'Eén microfoon: de app herkent welke taal er gesproken wordt.';
  @override
  String get linkSummary => 'Ieder gebruikt een eigen telefoon.';

  @override
  String get interfaceLanguage => 'Taal van de app';
  @override
  String get phoneLanguage => 'Taal van de telefoon';
  @override
  String get languagesSection => 'Talen';
  @override
  String get conversationSection => 'Gesprek';
  @override
  String get recognitionSection => 'Herkenning';
  @override
  String get aboutSection => 'Over';
  @override
  String get topLanguage => 'Bovenste taal';
  @override
  String get bottomLanguage => 'Onderste taal';
  @override
  String get handsFree => 'Om de beurt zonder tikken';
  @override
  String get handsFreeHint =>
      'Nadat een vertaling is uitgesproken, luister naar de ander zonder te '
      'tikken.';
  @override
  String get pauseTitle => 'Pauze voor het vertalen';
  @override
  String get pauseHint =>
      'Met een langere pauze kun je midden in een zin even nadenken.';
  @override
  String get pauseShort => 'Kort';
  @override
  String get pauseNormal => 'Normaal';
  @override
  String get pauseLong => 'Lang';
  @override
  String seconds(double value) => '${decimal(value)} s';
  @override
  String get voiceTitle => 'Stem';
  @override
  String get voiceHint =>
      'Een taal met maar één stem spreekt daarmee, wat je ook kiest.';
  @override
  String get voiceFemale => 'Vrouw';
  @override
  String get voiceMale => 'Man';
  @override
  String get speechSpeed => 'Spreeksnelheid';
  @override
  String speed(double value) => '${decimal(value)}×';
  @override
  String get nemotronTitle => 'Zeer nauwkeurige herkenning (Nemotron)';
  @override
  String nemotronHigh(String ramGb) => '$ramGb GB RAM, hoge klasse';
  @override
  String nemotronStandard(String ramGb) =>
      '$ramGb GB RAM, standaardklasse: vereist een telefoon met 6 GB of meer';
  @override
  String get licences => 'Licenties';
  @override
  String get sourceCode => 'Broncode';
  @override
  String get addressCopied => 'Adres gekopieerd';

  @override
  String neededFor(String top, String bottom) => 'Nodig voor $top ↔ $bottom';
  @override
  String get readyOffline => 'Klaar voor gebruik zonder internet.';
  @override
  String packsToDownload(int missing, int total, String size) =>
      '$missing van $total pakketten te downloaden ($size in totaal).';
  @override
  String get allInstalled => 'Alles geïnstalleerd';
  @override
  String downloadAll(String size) => 'Alles downloaden ($size)';
  @override
  String get allPacks => 'Alle pakketten';
  @override
  String get phonesWithSixGb => 'Telefoons vanaf 6 GB';
  @override
  String get extracting => 'Uitpakken…';
  @override
  String downloading(int percent) => 'Downloaden… $percent %';
  @override
  String get installed => 'Geïnstalleerd';
  @override
  String deleteTitle(String title) => '$title verwijderen?';
  @override
  String deleteFrees(String size) => 'Dit maakt $size vrij.';
  @override
  String get largeDownloadTitle => 'Grote download';
  @override
  String largeDownloadMetered(String size) =>
      'Dit is ongeveer $size. Gebruik wifi om kosten voor mobiele data te '
      'vermijden.';
  @override
  String largeDownloadUnknown(String size) =>
      'Dit is ongeveer $size. Wifi wordt aangeraden als je mobiele data '
      'beperkt zijn.';
  @override
  String get downloadAnyway => 'Toch downloaden';
  @override
  String get obsoleteTitle => 'Niet meer gebruikt';
  @override
  String get obsoleteExplanation =>
      'Deze pakketten komen uit een eerdere versie van de app en niets '
      'gebruikt ze nog. Verwijderen maakt ruimte vrij.';
  @override
  String removeAllObsolete(String size) =>
      'Alles verwijderen (maakt $size vrij)';
  @override
  String get removeAllObsoleteTitle =>
      'Alle ongebruikte pakketten verwijderen?';
  @override
  String get withoutInternet => 'Zonder internet';
  @override
  String get withoutInternetBody =>
      'Maak op een computer een map met pakketten met tool/fetch_packs.dart '
      '(zie de README) en kopieer die naar deze telefoon, bijvoorbeeld naar '
      'Download. Importeer hem dan hier.';
  @override
  String get importFromFolder => 'Importeren uit een map';
  @override
  String importedPacks(int count) =>
      count == 1 ? '1 pakket geïmporteerd' : '$count pakketten geïmporteerd';
  @override
  String importFailed(String reason) => 'Importeren mislukt: $reason';
  @override
  String copying(String size) => 'Kopiëren… $size';

  @override
  String get checkNumber => 'Controleer het nummer';
  @override
  String get endConversation => 'Het gesprek beëindigen';
  @override
  String get endConversationQuestion => 'Het gesprek beëindigen?';
  @override
  String partnerTold(String name) => '$name krijgt te horen dat je weg bent.';
  @override
  String get stay => 'Blijven';
  @override
  String get end => 'Beëindigen';
  @override
  String get linkIntro =>
      'Ieder gebruikt een eigen telefoon, met een koptelefoon: je hoort de '
      'ander in jouw taal en kunt praten terwijl je luistert. De telefoons '
      'praten rechtstreeks via wifi; niets gaat via internet.';
  @override
  String get yourLanguage => 'De taal die je spreekt';
  @override
  String get nameHint => 'Hoe de andere telefoon deze ziet';
  @override
  String get phonesNearby => 'Telefoons in de buurt';
  @override
  String get lookingForPhones =>
      'Telefoons zoeken… Open op de andere telefoon Tradai, tik op het menu '
      'tussen de twee helften en kies "$connectToPhone".';
  @override
  String get calling => 'Bellen…';
  @override
  String speaks(String language) => 'Spreekt $language';
  @override
  String get sharesHotspot => 'deelt de hotspot waarmee je verbonden bent';
  @override
  String get notFindingTitle => 'Vinden de telefoons elkaar niet?';
  @override
  String get notFindingBody =>
      'Beide telefoons moeten op hetzelfde wifinetwerk zitten. Of één '
      'telefoon deelt zijn hotspot en de andere maakt er verbinding mee: dat '
      'werkt overal, zonder internet.\n\n'
      "Sommige wifinetwerken, in hotels of cafés, houden telefoons van "
      'elkaar gescheiden. Gebruik daar een hotspot.\n\n'
      'Of open deze hulp op beide telefoons en typ op een van de twee het '
      'adres dat de andere toont.';
  @override
  String thisPhone(String addresses) => 'Deze telefoon: $addresses';
  @override
  String get otherAddress => 'Adres van de andere telefoon';
  @override
  String get addressInvalid => 'Typ een adres zoals 192.168.1.23';
  @override
  String wantsToConnect(String name) => '$name wil verbinden';
  @override
  String connectingTo(String name) => 'Verbinden met $name';
  @override
  String get compareNumbers =>
      'Controleer of beide telefoons hetzelfde nummer tonen';
  @override
  String get decline => 'Weigeren';
  @override
  String get sameNumber => 'Hetzelfde nummer';
  @override
  String waitingFor(String name) => 'Wachten op $name…';
  @override
  String differentNumbers(String button) =>
      'Verschillende nummers betekenen dat er een ander apparaat tussen kan '
      'zitten: tik op ‘$button’.';
  @override
  String linkPacksNeeded(String from, String to, String size) =>
      'Om $from in het $to te horen, download $size aan taalpakketten.';
  @override
  String get connected => 'Verbonden';
  @override
  String get reconnecting => 'Opnieuw verbinden…';
  @override
  String get disconnected => 'Verbinding verbroken';
  @override
  String get headphones => 'Koptelefoon';
  @override
  String headphonesPlaying(String name) =>
      '$name: je kunt praten terwijl de vertaling speelt.';
  @override
  String get speakerPlaying =>
      'De vertaling speelt hardop. Sluit een koptelefoon aan om hem privé te '
      'horen en tegelijk te praten.';
  @override
  String get stopTranslation => 'De vertaling stoppen';
  @override
  String partnerLeft(String name) => '$name heeft het gesprek verlaten.';
  @override
  String get findPhones => 'Telefoons zoeken';

  @override
  String get automaticMode => 'Automatisch vertalen';
  @override
  String get automaticHint =>
      'Tik op de microfoon en spreek een van de talen hierboven, één persoon tegelijk. De app herkent welke het is.';
  @override
  String get spokenLanguage => 'Gesproken taal';
  @override
  String get translatedInto => 'Vertaald naar';
  @override
  String get addLanguage => 'Taal toevoegen';
  @override
  String get neededForAutomatic => 'Nodig voor automatisch vertalen';
  @override
  String removeLanguage(String language) => '$language verwijderen';
  @override
  String hearingLanguage(String language) => 'Luistert: $language…';
  @override
  String otherLanguage(String language) =>
      'Dat klonk als $language. Die taal staat niet in je lijst.';
}
