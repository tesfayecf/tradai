/// The interface in German.
library;

import 'app_strings.dart';

/// German.
class GermanStrings extends AppStrings {
  /// Creates the texts.
  const GermanStrings();

  @override
  String get decimalSeparator => ',';

  @override
  Map<String, String> get languageNames => const {
    'en': 'Englisch',
    'es': 'Spanisch',
    'fr': 'Französisch',
    'de': 'Deutsch',
    'ca': 'Katalanisch',
    'sk': 'Slowakisch',
    'it': 'Italienisch',
    'nl': 'Niederländisch',
    'ru': 'Russisch',
    'uk': 'Ukrainisch',
  };

  @override
  String get tap => 'Zum Sprechen tippen';
  @override
  String get speakNow => 'Jetzt sprechen';
  @override
  String get yourTurn => 'Sie sind dran: jetzt sprechen';
  @override
  String get listening => 'Ich höre zu…';
  @override
  String get preparing => 'Wird geladen…';
  @override
  String get speaking => 'Spreche… zum Stoppen tippen';
  @override
  String get translating => 'Übersetze…';
  @override
  String get notHeard => 'Nicht verstanden. Bitte noch einmal sagen.';
  @override
  String get packsNeeded => 'Sprachpakete erforderlich';
  @override
  String get packsProblem => 'Ein Sprachpaket fehlt oder ist beschädigt.';
  @override
  String get micProblem => 'Erlauben Sie das Mikrofon, um zu sprechen.';
  @override
  String get retry => 'Erneut versuchen';

  @override
  String get languagePacks => 'Sprachpakete';
  @override
  String get cancel => 'Abbrechen';
  @override
  String get delete => 'Löschen';
  @override
  String get download => 'Herunterladen';
  @override
  String get settings => 'Einstellungen';
  @override
  String get connectToPhone => 'Mit anderem Handy verbinden';
  @override
  String get dismiss => 'Schließen';
  @override
  String get change => 'Ändern';
  @override
  String get connect => 'Verbinden';

  @override
  String get couldNotStart => 'Tradai konnte nicht starten';

  // What goes wrong in a conversation or a link.
  @override
  String get interruptedHint => 'Pausiert. Es geht von selbst weiter.';
  @override
  String get soundTaken =>
      'Eine andere App hat den Ton übernommen. Versuchen Sie es erneut, um weiterzumachen.';
  @override
  String get micBlocked =>
      'Tradai braucht das Mikrofon, und das Handy fragt nicht mehr danach. Erlauben Sie es in den Einstellungen des Handys.';
  @override
  String get openSettings => 'Einstellungen öffnen';
  @override
  String get micFailed =>
      'Das Mikrofon funktioniert nicht. Vielleicht verwendet es eine andere App.';
  @override
  String get listeningFailed =>
      'Beim Zuhören ist etwas schiefgegangen. Bitte noch einmal sagen.';
  @override
  String get playbackFailed =>
      'Die Übersetzung konnte nicht abgespielt werden.';
  @override
  String get partnerLanguageUnknown =>
      'Diese Version von Tradai kennt die Sprache des anderen Handys nicht. Aktualisieren Sie die App.';
  @override
  String get partnerCouldNotTranslate =>
      'Das andere Handy konnte das nicht übersetzen.';
  @override
  String get partnerLeftBefore =>
      'Das andere Handy hat das Gespräch verlassen, bevor es das übersetzt hat.';
  @override
  String get somethingWentWrong =>
      'Etwas ist schiefgegangen. Bitte versuchen Sie es erneut.';
  @override
  String get linkBusy =>
      'Dieses Handy ist mit einem anderen verbunden oder verbindet sich gerade.';
  @override
  String get linkVersions =>
      'Die beiden Handys haben verschiedene Versionen von Tradai. Aktualisieren Sie beide.';
  @override
  String get linkDeclined => 'Das andere Handy hat abgelehnt.';
  @override
  String get linkNoAnswer => 'Das andere Handy antwortet nicht mehr.';
  @override
  String get linkBroke =>
      'Die Verbindung wurde getrennt. Bitte versuchen Sie es erneut.';
  @override
  String get linkUnreachable =>
      'Dieses Handy ist nicht erreichbar. Beide müssen im selben WLAN oder Hotspot sein.';
  @override
  String get linkNotTradai => 'Das ist kein Handy mit Tradai.';
  @override
  String get linkCannotSearch =>
      'Die Suche nach Handys ist fehlgeschlagen. Prüfen Sie, ob das WLAN eingeschaltet ist.';
  @override
  String get linkLost =>
      'Die Verbindung zum anderen Handy ist verloren gegangen.';
  @override
  String get linkRestarted =>
      'Das andere Handy hat neu begonnen. Verbinden Sie sich noch einmal.';

  @override
  String get swapLanguages => 'Sprachen tauschen';
  @override
  String languagePacksMissing(int missing) => 'Sprachpakete, fehlend: $missing';
  @override
  String muteLanguage(String language) => '$language stummschalten';
  @override
  String unmuteLanguage(String language) => '$language einschalten';
  @override
  String get playAgain => 'Erneut abspielen';
  @override
  String get translationFailed => 'Übersetzung fehlgeschlagen';

  @override
  String get micStart => 'Zuhören starten';
  @override
  String get micLoading => 'Wird geladen';
  @override
  String get micStop => 'Zuhören beenden';
  @override
  String get micFinish => 'Sprechen beenden';
  @override
  String get micStopSpeaking => 'Wiedergabe stoppen';

  // The two halves, the menu between them and how the app looks.
  @override
  String get partnerHears => 'Die andere Person hört Ihre Worte';
  @override
  String get menu => 'Menü';
  @override
  String get automaticSummary =>
      'Ein Mikrofon: Die App erkennt, welche Sprache gesprochen wird.';
  @override
  String get linkSummary => 'Jede Person nutzt ihr eigenes Handy.';
  @override
  String get copyText => 'Kopieren';
  @override
  String get copied => 'Kopiert';
  @override
  String get displaySection => 'Anzeige';
  @override
  String get textSizeTitle => 'Textgröße des Gesprächs';
  @override
  String get textSizeNormal => 'Normal';
  @override
  String get textSizeLarge => 'Groß';
  @override
  String get textSizeLargest => 'Sehr groß';
  @override
  String get textSizeExample => 'So groß ist die Übersetzung.';
  @override
  String get themeTitle => 'Hell oder dunkel';
  @override
  String get themeHint => 'Helle Farben sind in der Sonne besser lesbar.';
  @override
  String get themePhone => 'Wie das Handy';
  @override
  String get themeLight => 'Hell';
  @override
  String get themeDark => 'Dunkel';

  @override
  String get interfaceLanguage => 'Sprache der Oberfläche';
  @override
  String get phoneLanguage => 'Sprache des Handys';
  @override
  String get languagesSection => 'Sprachen';
  @override
  String get conversationSection => 'Gespräch';
  @override
  String get recognitionSection => 'Erkennung';
  @override
  String get aboutSection => 'Info';
  @override
  String get topLanguage => 'Obere Sprache';
  @override
  String get bottomLanguage => 'Untere Sprache';
  @override
  String get handsFree => 'Freihändiger Sprecherwechsel';
  @override
  String get handsFreeHint =>
      'Nach der Wiedergabe einer Übersetzung wird die andere Person ohne '
      'Antippen angehört.';
  @override
  String get pauseTitle => 'Pause vor dem Übersetzen';
  @override
  String get pauseHint =>
      'Mit einer längeren Pause kann man mitten im Satz nachdenken.';
  @override
  String get pauseShort => 'Kurz';
  @override
  String get pauseNormal => 'Normal';
  @override
  String get pauseLong => 'Lang';
  @override
  String seconds(double value) => '${decimal(value)} s';
  @override
  String get voiceTitle => 'Stimme';
  @override
  String get voiceHint =>
      'Eine Sprache mit nur einer Stimme spricht immer mit ihr, egal was Sie '
      'wählen.';
  @override
  String get voiceFemale => 'Weiblich';
  @override
  String get voiceMale => 'Männlich';
  @override
  String get speechSpeed => 'Sprechgeschwindigkeit';
  @override
  String speed(double value) => '${decimal(value)}×';
  @override
  String get nemotronTitle => 'Hochgenaue Erkennung (Nemotron)';
  @override
  String nemotronHigh(String ramGb) => '$ramGb GB RAM, hohe Leistungsstufe';
  @override
  String nemotronStandard(String ramGb) =>
      '$ramGb GB RAM, Standardstufe: erfordert ein Handy mit 6 GB oder mehr';
  @override
  String get licences => 'Lizenzen';
  @override
  String get sourceCode => 'Quellcode';
  @override
  String get addressCopied => 'Adresse kopiert';

  @override
  String get readyOffline => 'Bereit für die Nutzung ohne Internet.';
  @override
  String get phonesWithSixGb => 'Handys ab 6 GB';
  @override
  String get installed => 'Installiert';
  @override
  String deleteTitle(String title) => '$title löschen?';
  @override
  String deleteFrees(String size) => 'Das gibt $size frei.';
  @override
  String get largeDownloadTitle => 'Großer Download';
  @override
  String largeDownloadMetered(String size) =>
      'Das sind etwa $size. Nutzen Sie WLAN, um Kosten für mobile Daten zu '
      'vermeiden.';
  @override
  String largeDownloadUnknown(String size) =>
      'Das sind etwa $size. WLAN wird empfohlen, wenn Ihr mobiles '
      'Datenvolumen begrenzt ist.';
  @override
  String get downloadAnyway => 'Trotzdem herunterladen';
  @override
  String get obsoleteTitle => 'Nicht mehr verwendet';
  @override
  String get obsoleteExplanation =>
      'Diese Pakete stammen aus einer früheren Version der App und werden '
      'nicht mehr verwendet. Durch das Löschen wird Speicherplatz frei.';
  @override
  String removeAllObsolete(String size) => 'Alle entfernen (gibt $size frei)';
  @override
  String get removeAllObsoleteTitle =>
      'Alle nicht verwendeten Pakete entfernen?';
  @override
  String get withoutInternet => 'Ohne Internet';
  @override
  String get withoutInternetBody =>
      'Bereiten Sie auf einem Computer mit tool/fetch_packs.dart (siehe '
      'README) einen Ordner mit Paketen vor und kopieren Sie ihn auf dieses '
      'Handy, zum Beispiel in Downloads. Importieren Sie ihn dann hier.';
  @override
  String get importFromFolder => 'Aus einem Ordner importieren';
  @override
  String importedPacks(int count) => 'Importierte Pakete: $count';
  @override
  String importFailed(String reason) => 'Import fehlgeschlagen: $reason';
  @override
  String copying(String size) => 'Wird kopiert… $size';

  // The download of the languages (packs screen).
  @override
  String get downloadOnce =>
      'Laden Sie das einmal herunter. Danach funktioniert Tradai ohne '
      'Internet.';
  @override
  String downloadSize(String size) => 'Herunterladen ($size)';
  @override
  String continueDownload(String size) => 'Fortsetzen (noch $size)';
  @override
  String get pauseDownload => 'Anhalten';
  @override
  String downloadedOf(String done, String total) => '$done von $total';
  @override
  String minutesLeft(int minutes) => 'Noch etwa $minutes Min.';
  @override
  String get underMinuteLeft => 'Noch weniger als eine Minute';
  @override
  String get preparingFiles => 'Dateien werden vorbereitet…';
  @override
  String get waitingForNetwork =>
      'Keine Verbindung. Der Download geht von selbst weiter, sobald es '
      'wieder eine gibt.';
  @override
  String get waitingForServer =>
      'Der Server antwortet nicht. Gleich folgt ein neuer Versuch.';
  @override
  String get waitingDamaged =>
      'Eine Datei kam beschädigt an und wird noch einmal geladen.';
  @override
  String get tryNow => 'Jetzt versuchen';
  @override
  String get otherAppsMeanwhile =>
      'Sie können inzwischen andere Apps verwenden.';
  @override
  String get failedServer =>
      'Download angehalten: Der Server antwortet nicht. Prüfen Sie die '
      'Verbindung und versuchen Sie es später noch einmal.';
  @override
  String get failedUnavailable =>
      'Download angehalten: Auf dem Server fehlt eine Datei. Aktualisieren '
      'Sie die App oder versuchen Sie es später noch einmal.';
  @override
  String get failedDamaged =>
      'Download angehalten: Eine Datei kommt immer wieder beschädigt an. '
      'Versuchen Sie es in einem anderen Netz.';
  @override
  String get failedNoSpace =>
      'Das Handy ist voll. Geben Sie Speicherplatz frei und setzen Sie den '
      'Download fort.';
  @override
  String get failedStorage =>
      'Die Dateien konnten auf diesem Handy nicht gespeichert werden. '
      'Starten Sie es neu und versuchen Sie es noch einmal.';
  @override
  String get noSpaceTitle => 'Zu wenig Speicher';
  @override
  String noSpaceBody(String needed, String missing) =>
      'Dafür werden $needed freier Speicher benötigt. Geben Sie noch '
      '$missing frei, indem Sie zum Beispiel Videos oder Apps löschen, und '
      'versuchen Sie es noch einmal.';
  @override
  String get startTalking => 'Gespräch beginnen';
  @override
  String get packListening => 'Zuhören';
  @override
  String get packVoice => 'Stimme';
  @override
  String get packTranslation => 'Übersetzung';
  @override
  String get packPunctuation => 'Satzzeichen';
  @override
  String get packVoiceDetection => 'Stimmerkennung';
  @override
  String get packLanguageDetection => 'Erkennung der Sprache';
  @override
  String get packsForAll => 'Für alle Sprachen';
  @override
  String get details => 'Details';
  @override
  String get detailsHint => 'Größen, weitere Sprachen und Löschen';
  @override
  String onThisPhone(String size) => '$size auf diesem Handy';
  @override
  String get notOnThisPhone => 'Nicht auf diesem Handy';
  @override
  String get downloadingLanguages => 'Sprachen werden heruntergeladen';
  @override
  String get importNoPacks => 'In diesem Ordner sind keine Sprachpakete.';
  @override
  String get importNoPicker =>
      'Dieses Handy hat keine App zum Auswählen eines Ordners.';

  @override
  String get checkNumber => 'Nummer prüfen';
  @override
  String get endConversation => 'Gespräch beenden';
  @override
  String get endConversationQuestion => 'Gespräch beenden?';
  @override
  String partnerTold(String name) =>
      '$name wird mitgeteilt, dass Sie gegangen sind.';
  @override
  String get stay => 'Bleiben';
  @override
  String get end => 'Beenden';
  @override
  String get linkIntro =>
      'Jede Person nutzt ein eigenes Handy mit Kopfhörern: Sie hören die '
      'andere Person in Ihrer Sprache und können sprechen, während Sie '
      'zuhören. Die Handys sprechen direkt über WLAN miteinander; nichts '
      'läuft über das Internet.';
  @override
  String get yourLanguage => 'Die Sprache, die Sie sprechen';
  @override
  String get nameHint => 'So sieht das andere Handy dieses hier';
  @override
  String get phonesNearby => 'Handys in der Nähe';
  @override
  String get lookingForPhones =>
      'Suche nach Handys… Öffnen Sie auf dem anderen Handy Tradai, tippen '
      'Sie auf das Menü zwischen den beiden Hälften und wählen Sie '
      '„$connectToPhone“.';
  @override
  String get calling => 'Verbindungsaufbau…';
  @override
  String speaks(String language) => 'Sprache: $language';
  @override
  String get sharesHotspot => 'teilt den Hotspot, in dem Sie sind';
  @override
  String get notFindingTitle => 'Die Handys finden sich nicht?';
  @override
  String get notFindingBody =>
      'Beide Handys müssen im selben WLAN sein. Oder ein Handy teilt seinen '
      'Hotspot und das andere tritt ihm bei: Das funktioniert überall, ohne '
      'Internet.\n\n'
      'Manche WLANs, etwa in Hotels oder Cafés, trennen die Handys '
      'voneinander. Nutzen Sie dort einen Hotspot.\n\n'
      'Oder öffnen Sie diese Hilfe auf beiden Handys und geben Sie auf '
      'einem die Adresse ein, die das andere anzeigt.';
  @override
  String thisPhone(String addresses) => 'Dieses Handy: $addresses';
  @override
  String get otherAddress => 'Adresse des anderen Handys';
  @override
  String get addressInvalid => 'Geben Sie eine Adresse wie 192.168.1.23 ein';
  @override
  String wantsToConnect(String name) => '$name möchte sich verbinden';
  @override
  String connectingTo(String name) => 'Verbindung mit $name';
  @override
  String get compareNumbers =>
      'Prüfen Sie, ob beide Handys dieselbe Nummer anzeigen';
  @override
  String get decline => 'Ablehnen';
  @override
  String get sameNumber => 'Gleiche Nummer';
  @override
  String waitingFor(String name) => 'Warten auf $name…';
  @override
  String differentNumbers(String button) =>
      'Unterschiedliche Nummern bedeuten, dass sich ein anderes Gerät '
      'dazwischen befinden könnte: Tippen Sie auf „$button“.';
  @override
  String linkPacksNeeded(String from, String to, String size) =>
      'Laden Sie $size an Sprachpaketen herunter, um $from → $to zu übersetzen.';
  @override
  String get connected => 'Verbunden';
  @override
  String get reconnecting => 'Verbindung wird wiederhergestellt…';
  @override
  String get disconnected => 'Getrennt';
  @override
  String get headphones => 'Kopfhörer';
  @override
  String headphonesPlaying(String name) =>
      '$name: Sie können sprechen, während die Übersetzung läuft.';
  @override
  String get speakerPlaying =>
      'Die Übersetzung wird laut abgespielt. Schließen Sie Kopfhörer an, um '
      'sie privat zu hören und gleichzeitig zu sprechen.';
  @override
  String get stopTranslation => 'Übersetzung stoppen';
  @override
  String partnerLeft(String name) => '$name hat das Gespräch verlassen.';
  @override
  String get findPhones => 'Handys suchen';

  @override
  String get automaticMode => 'Automatische Übersetzung';
  @override
  String get automaticHint =>
      'Tippen Sie auf das Mikrofon und sprechen Sie eine der Sprachen oben, immer nur eine Person. Die App erkennt, welche es ist.';
  @override
  String get spokenLanguage => 'Gesprochene Sprache';
  @override
  String get translatedInto => 'Übersetzt in';
  @override
  String get addLanguage => 'Sprache hinzufügen';
  @override
  String removeLanguage(String language) => '$language entfernen';
  @override
  String hearingLanguage(String language) => 'Ich höre zu: $language…';
  @override
  String otherLanguage(String language) =>
      'Das klang nach $language. Diese Sprache ist nicht in Ihrer Liste.';
}
