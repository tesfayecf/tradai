/// The interface in Catalan.
library;

import 'app_strings.dart';

/// Catalan.
class CatalanStrings extends AppStrings {
  /// Creates the texts.
  const CatalanStrings();

  @override
  String get decimalSeparator => ',';

  @override
  Map<String, String> get languageNames => const {
    'en': 'anglès',
    'es': 'espanyol',
    'fr': 'francès',
    'de': 'alemany',
    'ca': 'català',
    'sk': 'eslovac',
    'it': 'italià',
    'nl': 'neerlandès',
    'ru': 'rus',
    'uk': 'ucraïnès',
  };

  @override
  String get tap => 'Toca per parlar';
  @override
  String get speakNow => 'Parla ara';
  @override
  String get yourTurn => 'Et toca: parla ara';
  @override
  String get listening => 'Escoltant…';
  @override
  String get preparing => 'Carregant…';
  @override
  String get speaking => 'Parlant… toca per aturar';
  @override
  String get translating => 'Traduint…';
  @override
  String get notHeard => "No t'he entès. Torna-ho a dir, si us plau.";
  @override
  String get packsNeeded => "Calen paquets d'idioma";
  @override
  String get packsProblem => "Falta un paquet d'idioma o està malmès.";
  @override
  String get micProblem => 'Permet el micròfon per parlar.';
  @override
  String get retry => 'Torna-ho a provar';

  @override
  String get languagePacks => "Paquets d'idioma";
  @override
  String get cancel => 'Cancel·la';
  @override
  String get delete => 'Suprimeix';
  @override
  String get download => 'Baixa';
  @override
  String get settings => 'Configuració';
  @override
  String get connectToPhone => 'Connecta amb un altre mòbil';
  @override
  String get dismiss => 'Tanca';
  @override
  String get change => 'Canvia';
  @override
  String get connect => 'Connecta';

  @override
  String get couldNotStart => "Tradai no s'ha pogut iniciar";

  // What goes wrong in a conversation or a link.
  @override
  String get interruptedHint => 'En pausa. Continuarà sola.';
  @override
  String get soundTaken =>
      'Una altra aplicació ha agafat el so. Torna-ho a provar per continuar.';
  @override
  String get micBlocked =>
      'Tradai necessita el micròfon i el mòbil ja no ho pregunta. Permet-lo a la configuració del mòbil.';
  @override
  String get openSettings => 'Obre la configuració';
  @override
  String get micFailed =>
      'El micròfon no funciona. Potser el fa servir una altra aplicació.';
  @override
  String get listeningFailed =>
      'Alguna cosa ha fallat en escoltar. Torna-ho a dir, si us plau.';
  @override
  String get playbackFailed => "No s'ha pogut reproduir la traducció.";
  @override
  String get partnerLanguageUnknown =>
      "Aquesta versió de Tradai no coneix l'idioma de l'altre mòbil. Actualitza l'aplicació.";
  @override
  String get partnerCouldNotTranslate =>
      "L'altre mòbil no ha pogut traduir això.";
  @override
  String get partnerLeftBefore =>
      "L'altre mòbil ha marxat abans de traduir això.";
  @override
  String get somethingWentWrong => 'Alguna cosa ha fallat. Torna-ho a provar.';
  @override
  String get linkBusy =>
      "Aquell mòbil està connectat a un altre, o a punt d'estar-ho.";
  @override
  String get linkVersions =>
      'Els dos mòbils tenen versions diferents de Tradai. Actualitza-les totes dues.';
  @override
  String get linkDeclined => "L'altre mòbil ho ha rebutjat.";
  @override
  String get linkNoAnswer => "L'altre mòbil ha deixat de respondre.";
  @override
  String get linkBroke => "La connexió s'ha tallat. Torna-ho a provar.";
  @override
  String get linkUnreachable =>
      "No s'arriba a aquell mòbil. Tots dos han de ser a la mateixa xarxa Wi-Fi o punt d'accés.";
  @override
  String get linkNotTradai => 'Això no és un mòbil amb Tradai.';
  @override
  String get linkCannotSearch =>
      "No s'han pogut cercar mòbils. Comprova que el Wi-Fi està activat.";
  @override
  String get linkLost => "S'ha perdut la connexió amb l'altre mòbil.";
  @override
  String get linkRestarted =>
      "L'altre mòbil ha tornat a començar. Connecteu-los un altre cop.";

  @override
  String get swapLanguages => 'Intercanvia els idiomes';
  @override
  String languagePacksMissing(int missing) =>
      "Paquets d'idioma, pendents: $missing";
  @override
  String muteLanguage(String language) => 'Silencia $language';
  @override
  String unmuteLanguage(String language) => 'Activa el so de $language';
  @override
  String get playAgain => 'Reprodueix de nou';
  @override
  String get translationFailed => 'Error en traduir';

  @override
  String get micStart => 'Comença a escoltar';
  @override
  String get micLoading => 'Carregant';
  @override
  String get micStop => "Deixa d'escoltar";
  @override
  String get micFinish => 'Acaba de parlar';
  @override
  String get micStopSpeaking => 'Para la veu';

  // The two halves, the menu between them and how the app looks.
  @override
  String get partnerHears => "L'altra persona sent les teves paraules";
  @override
  String get menu => 'Menú';
  @override
  String get automaticSummary =>
      "Un sol micròfon: l'app reconeix quin idioma es parla.";
  @override
  String get linkSummary => 'Cada persona fa servir el seu mòbil.';
  @override
  String get copyText => 'Copia';
  @override
  String get copied => 'Copiat';
  @override
  String get displaySection => 'Pantalla';
  @override
  String get textSizeTitle => 'Mida del text de la conversa';
  @override
  String get textSizeNormal => 'Normal';
  @override
  String get textSizeLarge => 'Gran';
  @override
  String get textSizeLargest => 'Molt gran';
  @override
  String get textSizeExample => 'La traducció es veu així.';
  @override
  String get themeTitle => 'Clar o fosc';
  @override
  String get themeHint => 'Els colors clars es llegeixen millor al sol.';
  @override
  String get themePhone => 'Com el mòbil';
  @override
  String get themeLight => 'Clar';
  @override
  String get themeDark => 'Fosc';

  @override
  String get interfaceLanguage => 'Idioma de la interfície';
  @override
  String get phoneLanguage => 'Idioma del mòbil';
  @override
  String get languagesSection => 'Idiomes';
  @override
  String get conversationSection => 'Conversa';
  @override
  String get recognitionSection => 'Reconeixement';
  @override
  String get aboutSection => 'Quant a';
  @override
  String get topLanguage => 'Idioma de dalt';
  @override
  String get bottomLanguage => 'Idioma de baix';
  @override
  String get handsFree => 'Torns sense tocar la pantalla';
  @override
  String get handsFreeHint =>
      "Després de dir la traducció, s'escolta l'altra persona sense tocar "
      'res.';
  @override
  String get pauseTitle => 'Pausa abans de traduir';
  @override
  String get pauseHint =>
      "Amb una pausa més llarga es pot pensar enmig d'una frase.";
  @override
  String get pauseShort => 'Curta';
  @override
  String get pauseNormal => 'Normal';
  @override
  String get pauseLong => 'Llarga';
  @override
  String seconds(double value) => '${decimal(value)} s';
  @override
  String get voiceTitle => 'Veu';
  @override
  String get voiceHint =>
      'Un idioma amb una sola veu parla amb aquesta, triïs el que triïs.';
  @override
  String get voiceFemale => 'Femenina';
  @override
  String get voiceMale => 'Masculina';
  @override
  String get speechSpeed => 'Velocitat de la veu';
  @override
  String speed(double value) => '${decimal(value)}×';
  @override
  String get nemotronTitle => "Reconeixement d'alta precisió (Nemotron)";
  @override
  String nemotronHigh(String ramGb) => '$ramGb GB de RAM, gamma alta';
  @override
  String nemotronStandard(String ramGb) =>
      '$ramGb GB de RAM, gamma estàndard: cal un mòbil de 6 GB o més';
  @override
  String get licences => 'Llicències';
  @override
  String get sourceCode => 'Codi font';
  @override
  String get addressCopied => 'Adreça copiada';

  @override
  String get readyOffline => 'A punt per fer servir sense connexió.';
  @override
  String get phonesWithSixGb => 'Mòbils de 6 GB o més';
  @override
  String get installed => 'Instal·lat';
  @override
  String deleteTitle(String title) => 'Vols suprimir $title?';
  @override
  String deleteFrees(String size) => "S'alliberen $size.";
  @override
  String get largeDownloadTitle => 'Baixada gran';
  @override
  String largeDownloadMetered(String size) =>
      'Són uns $size. Fes servir la Wi-Fi per evitar càrrecs de dades mòbils.';
  @override
  String largeDownloadUnknown(String size) =>
      'Són uns $size. Es recomana la Wi-Fi si les dades mòbils són '
      'limitades.';
  @override
  String get downloadAnyway => 'Baixa-ho igualment';
  @override
  String get obsoleteTitle => "Ja no s'utilitzen";
  @override
  String get obsoleteExplanation =>
      "Aquests paquets són d'una versió anterior de l'app i ja no els fa "
      "servir res. Si els suprimeixes, s'allibera espai.";
  @override
  String removeAllObsolete(String size) => 'Suprimeix-ho tot (allibera $size)';
  @override
  String get removeAllObsoleteTitle =>
      "Vols suprimir tots els paquets que no s'utilitzen?";
  @override
  String get withoutInternet => 'Sense internet';
  @override
  String get withoutInternetBody =>
      'En un ordinador, prepara una carpeta de paquets amb '
      'tool/fetch_packs.dart (mira el README) i copia-la en aquest mòbil, per '
      'exemple a Baixades. Després importa-la aquí.';
  @override
  String get importFromFolder => "Importa des d'una carpeta";
  @override
  String importedPacks(int count) => 'Paquets importats: $count';
  @override
  String importFailed(String reason) => 'Error en importar: $reason';
  @override
  String copying(String size) => 'Copiant… $size';

  // The download of the languages (packs screen).
  @override
  String get downloadOnce =>
      'Baixa-ho una vegada. Després Tradai funciona sense internet.';
  @override
  String downloadSize(String size) => 'Baixa ($size)';
  @override
  String continueDownload(String size) => 'Continua (en falten $size)';
  @override
  String get pauseDownload => 'Posa en pausa';
  @override
  String downloadedOf(String done, String total) => '$done de $total';
  @override
  String minutesLeft(int minutes) => 'Temps restant: uns $minutes min';
  @override
  String get underMinuteLeft => "Queda menys d'un minut";
  @override
  String get preparingFiles => 'Preparant els fitxers…';
  @override
  String get waitingForNetwork =>
      'Sense connexió. La baixada continuarà sola quan torni.';
  @override
  String get waitingForServer =>
      "El servidor no respon. Es tornarà a provar d'aquí a un moment.";
  @override
  String get waitingDamaged =>
      "Un fitxer ha arribat malmès i s'està baixant de nou.";
  @override
  String get tryNow => 'Prova-ho ara';
  @override
  String get otherAppsMeanwhile => 'Mentrestant pots fer servir altres apps.';
  @override
  String get failedServer =>
      "La baixada s'ha aturat: el servidor no respon. Comprova la connexió "
      'i torna-ho a provar més tard.';
  @override
  String get failedUnavailable =>
      "La baixada s'ha aturat: falta un fitxer al servidor. Actualitza "
      "l'app o torna-ho a provar més tard.";
  @override
  String get failedDamaged =>
      "La baixada s'ha aturat: un fitxer arriba sempre malmès. Prova-ho "
      'amb una altra xarxa.';
  @override
  String get failedNoSpace => 'El mòbil és ple. Allibera espai i continua.';
  @override
  String get failedStorage =>
      "No s'han pogut desar els fitxers en aquest mòbil. Reinicia'l i "
      'torna-ho a provar.';
  @override
  String get noSpaceTitle => 'No hi ha prou espai';
  @override
  String noSpaceBody(String needed, String missing) =>
      'Calen $needed lliures. Allibera $missing més, per exemple suprimint '
      'vídeos o apps, i torna-ho a provar.';
  @override
  String get startTalking => 'Comença a parlar';
  @override
  String get packListening => 'Escolta';
  @override
  String get packVoice => 'Veu';
  @override
  String get packTranslation => 'Traducció';
  @override
  String get packPunctuation => 'Puntuació';
  @override
  String get packVoiceDetection => 'Detecció de veu';
  @override
  String get packLanguageDetection => "Detecció de l'idioma";
  @override
  String get packsForAll => 'Per a tots els idiomes';
  @override
  String get details => 'Detalls';
  @override
  String get detailsHint => 'Mides, altres idiomes i suprimir';
  @override
  String onThisPhone(String size) => '$size en aquest mòbil';
  @override
  String get notOnThisPhone => 'No és en aquest mòbil';
  @override
  String get downloadingLanguages => 'Baixant idiomes';
  @override
  String get importNoPacks => "En aquesta carpeta no hi ha paquets d'idioma.";
  @override
  String get importNoPicker => 'Aquest mòbil no té cap app per triar carpetes.';

  @override
  String get checkNumber => 'Comprova el número';
  @override
  String get endConversation => 'Acaba la conversa';
  @override
  String get endConversationQuestion => 'Vols acabar la conversa?';
  @override
  String partnerTold(String name) => "S'avisarà $name que te n'has anat.";
  @override
  String get stay => "Queda't";
  @override
  String get end => 'Acaba';
  @override
  String get linkIntro =>
      "Cada persona fa servir el seu mòbil, amb auriculars: sents l'altra "
      'persona en el teu idioma i pots parlar mentre escoltes. Els mòbils es '
      'comuniquen directament per Wi-Fi; res no passa per internet.';
  @override
  String get yourLanguage => "L'idioma que parles";
  @override
  String get nameHint => "Com veu l'altre mòbil aquest";
  @override
  String get phonesNearby => 'Mòbils a prop';
  @override
  String get lookingForPhones =>
      "Cercant mòbils… A l'altre mòbil, obre Tradai, toca el menú entre les "
      'dues meitats i tria «$connectToPhone».';
  @override
  String get calling => 'Trucant…';
  @override
  String speaks(String language) => 'Idioma: $language';
  @override
  String get sharesHotspot => "comparteix el punt d'accés que fas servir";
  @override
  String get notFindingTitle => 'Els mòbils no es troben?';
  @override
  String get notFindingBody =>
      "Els dos mòbils han d'estar a la mateixa xarxa Wi-Fi. O un comparteix "
      "el seu punt d'accés i l'altre s'hi connecta: així funciona a "
      'qualsevol lloc, sense internet.\n\n'
      'Algunes xarxes Wi-Fi, en hotels o cafeteries, aïllen els mòbils. '
      "Fes servir un punt d'accés.\n\n"
      "O obre aquesta ajuda als dos mòbils i escriu, en un d'ells, "
      "l'adreça que mostra l'altre.";
  @override
  String thisPhone(String addresses) => 'Aquest mòbil: $addresses';
  @override
  String get otherAddress => "Adreça de l'altre mòbil";
  @override
  String get addressInvalid => 'Escriu una adreça com 192.168.1.23';
  @override
  String wantsToConnect(String name) => '$name vol connectar-se';
  @override
  String connectingTo(String name) => 'Connectant amb $name';
  @override
  String get compareNumbers =>
      'Comprova que els dos mòbils mostren el mateix número';
  @override
  String get decline => 'Rebutja';
  @override
  String get sameNumber => 'Mateix número';
  @override
  String waitingFor(String name) => 'Esperant $name…';
  @override
  String differentNumbers(String button) =>
      'Si els números són diferents, pot haver-hi un altre dispositiu pel '
      'mig: toca «$button».';
  @override
  String linkPacksNeeded(String from, String to, String size) =>
      "Baixa $size de paquets d'idioma per traduir $from → $to.";
  @override
  String get connected => 'Connectat';
  @override
  String get reconnecting => 'Reconnectant…';
  @override
  String get disconnected => 'Desconnectat';
  @override
  String get headphones => 'Auriculars';
  @override
  String headphonesPlaying(String name) =>
      '$name: pots parlar mentre sona la traducció.';
  @override
  String get speakerPlaying =>
      'La traducció sona en veu alta. Connecta uns auriculars per sentir-la '
      'en privat i parlar alhora.';
  @override
  String get stopTranslation => 'Para la traducció';
  @override
  String partnerLeft(String name) => '$name ha sortit de la conversa.';
  @override
  String get findPhones => 'Cerca mòbils';

  @override
  String get automaticMode => 'Traducció automàtica';
  @override
  String get automaticHint =>
      'Toca el micròfon i parla en qualsevol dels idiomes de dalt, d’un en un. L’app reconeix quin és.';
  @override
  String get spokenLanguage => 'Idioma parlat';
  @override
  String get translatedInto => 'Traduït a';
  @override
  String get addLanguage => 'Afegeix un idioma';
  @override
  String removeLanguage(String language) => 'Treu $language';
  @override
  String hearingLanguage(String language) => 'Escoltant: $language…';
  @override
  String otherLanguage(String language) =>
      'Això ha sonat a un altre idioma ($language), que no és a la teva llista.';
}
