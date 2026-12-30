/// The interface in French.
library;

import 'app_strings.dart';

/// French.
class FrenchStrings extends AppStrings {
  /// Creates the texts.
  const FrenchStrings();

  @override
  String get decimalSeparator => ',';

  @override
  Map<String, String> get languageNames => const {
    'en': 'anglais',
    'es': 'espagnol',
    'fr': 'français',
    'de': 'allemand',
    'ca': 'catalan',
    'sk': 'slovaque',
    'it': 'italien',
    'nl': 'néerlandais',
    'ru': 'russe',
    'uk': 'ukrainien',
  };

  @override
  String get tap => 'Touchez pour parler';
  @override
  String get speakNow => 'Parlez maintenant';
  @override
  String get yourTurn => 'À vous : parlez maintenant';
  @override
  String get listening => "J'écoute…";
  @override
  String get preparing => 'Chargement…';
  @override
  String get speaking => 'Lecture… touchez pour arrêter';
  @override
  String get translating => 'Traduction…';
  @override
  String get notHeard => "Je n'ai pas compris. Répétez, s'il vous plaît.";
  @override
  String get packsNeeded => 'Packs de langue nécessaires';
  @override
  String get packsProblem => 'Un pack de langue manque ou est endommagé.';
  @override
  String get micProblem => 'Autorisez le micro pour parler.';
  @override
  String get retry => 'Réessayer';

  @override
  String get languagePacks => 'Packs de langue';
  @override
  String get cancel => 'Annuler';
  @override
  String get delete => 'Supprimer';
  @override
  String get download => 'Télécharger';
  @override
  String get settings => 'Réglages';
  @override
  String get connectToPhone => 'Connecter un téléphone';
  @override
  String get dismiss => 'Fermer';
  @override
  String get change => 'Changer';
  @override
  String get connect => 'Connecter';

  @override
  String get couldNotStart => "Tradai n'a pas pu démarrer";

  // What goes wrong in a conversation or a link.
  @override
  String get interruptedHint => 'En pause. Cela reprendra tout seul.';
  @override
  String get soundTaken =>
      'Une autre application a pris le son. Réessayez pour continuer.';
  @override
  String get micBlocked =>
      'Tradai a besoin du micro et le téléphone ne le demande plus. Autorisez-le dans les réglages du téléphone.';
  @override
  String get openSettings => 'Ouvrir les réglages';
  @override
  String get micFailed =>
      "Le micro ne fonctionne pas. Une autre application l'utilise peut-être.";
  @override
  String get listeningFailed => "L'écoute a échoué. Répétez, s'il vous plaît.";
  @override
  String get playbackFailed => "La traduction n'a pas pu être lue.";
  @override
  String get partnerLanguageUnknown =>
      "Cette version de Tradai ne connaît pas la langue de l'autre téléphone. Mettez l'application à jour.";
  @override
  String get partnerCouldNotTranslate =>
      "L'autre téléphone n'a pas pu traduire cela.";
  @override
  String get partnerLeftBefore =>
      "L'autre téléphone est parti avant de traduire cela.";
  @override
  String get somethingWentWrong => "Une erreur s'est produite. Réessayez.";
  @override
  String get linkBusy =>
      "Ce téléphone est connecté à un autre, ou sur le point de l'être.";
  @override
  String get linkVersions =>
      'Les deux téléphones ont des versions différentes de Tradai. Mettez les deux à jour.';
  @override
  String get linkDeclined => "L'autre téléphone a refusé.";
  @override
  String get linkNoAnswer => "L'autre téléphone ne répond plus.";
  @override
  String get linkBroke => 'La connexion a été coupée. Réessayez.';
  @override
  String get linkUnreachable =>
      "Ce téléphone est injoignable. Les deux doivent être sur le même réseau Wi-Fi ou point d'accès.";
  @override
  String get linkNotTradai => "Ce n'est pas un téléphone avec Tradai.";
  @override
  String get linkCannotSearch =>
      'Impossible de chercher des téléphones. Vérifiez que le Wi-Fi est activé.';
  @override
  String get linkLost => "La connexion avec l'autre téléphone est perdue.";
  @override
  String get linkRestarted =>
      "L'autre téléphone a redémarré l'application. Reconnectez-vous.";

  @override
  String get swapLanguages => 'Inverser les langues';
  @override
  String languagePacksMissing(int missing) =>
      'Packs de langue, manquants : $missing';
  @override
  String muteLanguage(String language) => 'Couper le son : $language';
  @override
  String unmuteLanguage(String language) => 'Rétablir le son : $language';
  @override
  String get playAgain => 'Réécouter';
  @override
  String get translationFailed => 'Échec de la traduction';

  @override
  String get micStart => "Commencer l'écoute";
  @override
  String get micLoading => 'Chargement';
  @override
  String get micStop => "Arrêter l'écoute";
  @override
  String get micFinish => 'Terminer de parler';
  @override
  String get micStopSpeaking => 'Arrêter la lecture';

  // The two halves, the menu between them and how the app looks.
  @override
  String get partnerHears => "L'autre personne entend vos paroles";
  @override
  String get menu => 'Menu';
  @override
  String get automaticSummary =>
      "Un seul micro : l'application reconnaît la langue parlée.";
  @override
  String get linkSummary => 'Chaque personne utilise son propre téléphone.';
  @override
  String get copyText => 'Copier';
  @override
  String get copied => 'Copié';
  @override
  String get displaySection => 'Affichage';
  @override
  String get textSizeTitle => 'Taille du texte de la conversation';
  @override
  String get textSizeNormal => 'Normale';
  @override
  String get textSizeLarge => 'Grande';
  @override
  String get textSizeLargest => 'Très grande';
  @override
  String get textSizeExample => 'La traduction a cette taille.';
  @override
  String get themeTitle => 'Clair ou sombre';
  @override
  String get themeHint => 'Les couleurs claires se lisent mieux au soleil.';
  @override
  String get themePhone => 'Comme le téléphone';
  @override
  String get themeLight => 'Clair';
  @override
  String get themeDark => 'Sombre';

  @override
  String get interfaceLanguage => "Langue de l'interface";
  @override
  String get phoneLanguage => 'Langue du téléphone';
  @override
  String get languagesSection => 'Langues';
  @override
  String get conversationSection => 'Conversation';
  @override
  String get recognitionSection => 'Reconnaissance';
  @override
  String get aboutSection => 'À propos';
  @override
  String get topLanguage => 'Langue du haut';
  @override
  String get bottomLanguage => 'Langue du bas';
  @override
  String get handsFree => 'Tours de parole mains libres';
  @override
  String get handsFreeHint =>
      "Après la lecture d'une traduction, l'autre personne est écoutée sans "
      'rien toucher.';
  @override
  String get pauseTitle => 'Pause avant de traduire';
  @override
  String get pauseHint =>
      "Une pause plus longue permet de réfléchir au milieu d'une phrase.";
  @override
  String get pauseShort => 'Courte';
  @override
  String get pauseNormal => 'Normale';
  @override
  String get pauseLong => 'Longue';
  @override
  String seconds(double value) => '${decimal(value)} s';
  @override
  String get voiceTitle => 'Voix';
  @override
  String get voiceHint =>
      "Une langue qui n'a qu'une voix parle avec elle, quel que soit votre choix.";
  @override
  String get voiceFemale => 'Féminine';
  @override
  String get voiceMale => 'Masculine';
  @override
  String get speechSpeed => 'Vitesse de la voix';
  @override
  String speed(double value) => '${decimal(value)}×';
  @override
  String get nemotronTitle => 'Reconnaissance haute précision (Nemotron)';
  @override
  String nemotronHigh(String ramGb) => '$ramGb Go de RAM, niveau élevé';
  @override
  String nemotronStandard(String ramGb) =>
      '$ramGb Go de RAM, niveau standard : demande un téléphone de 6 Go ou '
      'plus';
  @override
  String get licences => 'Licences';
  @override
  String get sourceCode => 'Code source';
  @override
  String get addressCopied => 'Adresse copiée';

  @override
  String get readyOffline => 'Prêt à fonctionner hors connexion.';
  @override
  String get phonesWithSixGb => 'Téléphones de 6 Go ou plus';
  @override
  String get installed => 'Installé';
  @override
  String deleteTitle(String title) => 'Supprimer $title ?';
  @override
  String deleteFrees(String size) => 'Cela libère $size.';
  @override
  String get largeDownloadTitle => 'Gros téléchargement';
  @override
  String largeDownloadMetered(String size) =>
      'Cela représente environ $size. Utilisez le Wi-Fi pour éviter les frais '
      'de données mobiles.';
  @override
  String largeDownloadUnknown(String size) =>
      'Cela représente environ $size. Le Wi-Fi est conseillé si vos données '
      'mobiles sont limitées.';
  @override
  String get downloadAnyway => 'Télécharger quand même';
  @override
  String get obsoleteTitle => 'Plus utilisés';
  @override
  String get obsoleteExplanation =>
      "Ces packs viennent d'une version précédente de l'application et plus "
      "rien ne les utilise. Les supprimer libère de l'espace.";
  @override
  String removeAllObsolete(String size) => 'Tout supprimer (libère $size)';
  @override
  String get removeAllObsoleteTitle => 'Supprimer tous les packs inutilisés ?';
  @override
  String get withoutInternet => 'Sans internet';
  @override
  String get withoutInternetBody =>
      'Sur un ordinateur, préparez un dossier de packs avec '
      'tool/fetch_packs.dart (voir le README) et copiez-le sur ce '
      'téléphone, par exemple dans Téléchargements. Importez-le ensuite ici.';
  @override
  String get importFromFolder => 'Importer depuis un dossier';
  @override
  String importedPacks(int count) => 'Packs importés : $count';
  @override
  String importFailed(String reason) => "Échec de l'importation : $reason";
  @override
  String copying(String size) => 'Copie… $size';

  // The download of the languages (packs screen).
  @override
  String get downloadOnce =>
      'Téléchargez ceci une seule fois. Ensuite, Tradai fonctionne sans '
      'internet.';
  @override
  String downloadSize(String size) => 'Télécharger ($size)';
  @override
  String continueDownload(String size) => 'Continuer (reste $size)';
  @override
  String get pauseDownload => 'Mettre en pause';
  @override
  String downloadedOf(String done, String total) => '$done sur $total';
  @override
  String minutesLeft(int minutes) => 'Encore $minutes min environ';
  @override
  String get underMinuteLeft => "Encore moins d'une minute";
  @override
  String get preparingFiles => 'Préparation des fichiers…';
  @override
  String get waitingForNetwork =>
      'Pas de connexion. Le téléchargement reprendra tout seul dès son '
      'retour.';
  @override
  String get waitingForServer =>
      'Le serveur ne répond pas. Nouvel essai dans un instant.';
  @override
  String get waitingDamaged =>
      'Un fichier est arrivé endommagé ; il est téléchargé à nouveau.';
  @override
  String get tryNow => 'Essayer maintenant';
  @override
  String get otherAppsMeanwhile =>
      "Vous pouvez utiliser d'autres applications en attendant.";
  @override
  String get failedServer =>
      'Téléchargement interrompu : le serveur ne répond pas. Vérifiez la '
      'connexion et réessayez plus tard.';
  @override
  String get failedUnavailable =>
      'Téléchargement interrompu : il manque un fichier sur le serveur. '
      "Mettez l'application à jour ou réessayez plus tard.";
  @override
  String get failedDamaged =>
      'Téléchargement interrompu : un fichier arrive toujours endommagé. '
      'Réessayez avec un autre réseau.';
  @override
  String get failedNoSpace =>
      "Le téléphone est plein. Libérez de l'espace, puis continuez.";
  @override
  String get failedStorage =>
      "Les fichiers n'ont pas pu être enregistrés sur ce téléphone. "
      'Redémarrez-le et réessayez.';
  @override
  String get noSpaceTitle => 'Espace insuffisant';
  @override
  String noSpaceBody(String needed, String missing) =>
      "Il faut $needed d'espace libre. Libérez encore $missing, par "
      'exemple en supprimant des vidéos ou des applications, puis '
      'réessayez.';
  @override
  String get startTalking => 'Commencer à parler';
  @override
  String get packListening => 'Écoute';
  @override
  String get packVoice => 'Voix';
  @override
  String get packTranslation => 'Traduction';
  @override
  String get packPunctuation => 'Ponctuation';
  @override
  String get packVoiceDetection => 'Détection de la voix';
  @override
  String get packLanguageDetection => 'Détection de la langue';
  @override
  String get packsForAll => 'Pour toutes les langues';
  @override
  String get details => 'Détails';
  @override
  String get detailsHint => 'Tailles, autres langues et suppression';
  @override
  String onThisPhone(String size) => '$size sur ce téléphone';
  @override
  String get notOnThisPhone => 'Pas sur ce téléphone';
  @override
  String get downloadingLanguages => 'Téléchargement des langues';
  @override
  String get importNoPacks => 'Ce dossier ne contient pas de packs de langue.';
  @override
  String get importNoPicker =>
      "Ce téléphone n'a pas d'application pour choisir un dossier.";

  @override
  String get checkNumber => 'Vérifiez le numéro';
  @override
  String get endConversation => 'Terminer la conversation';
  @override
  String get endConversationQuestion => 'Terminer la conversation ?';
  @override
  String partnerTold(String name) => 'Votre départ sera signalé à $name.';
  @override
  String get stay => 'Rester';
  @override
  String get end => 'Terminer';
  @override
  String get linkIntro =>
      'Chaque personne utilise son propre téléphone, avec un casque : vous '
      "entendez l'autre personne dans votre langue et pouvez parler pendant "
      "que vous écoutez. Les téléphones communiquent directement par Wi-Fi ; "
      "rien ne passe par internet.";
  @override
  String get yourLanguage => 'La langue que vous parlez';
  @override
  String get nameHint => "Comment l'autre téléphone voit celui-ci";
  @override
  String get phonesNearby => 'Téléphones à proximité';
  @override
  String get lookingForPhones =>
      "Recherche de téléphones… Sur l'autre téléphone, ouvrez Tradai, "
      'touchez le menu entre les deux moitiés et choisissez '
      '« $connectToPhone ».';
  @override
  String get calling => 'Appel…';
  @override
  String speaks(String language) => 'Langue : $language';
  @override
  String get sharesHotspot => "partage le point d'accès que vous utilisez";
  @override
  String get notFindingTitle => 'Les téléphones ne se trouvent pas ?';
  @override
  String get notFindingBody =>
      "Les deux téléphones doivent être sur le même réseau Wi-Fi. Ou l'un "
      "partage son point d'accès et l'autre le rejoint : cela marche partout, "
      'sans internet.\n\n'
      "Certains réseaux Wi-Fi, dans les hôtels ou les cafés, isolent les "
      "téléphones. Utilisez alors un point d'accès.\n\n"
      "Ou ouvrez cette aide sur les deux téléphones et saisissez, sur l'un "
      "d'eux, l'adresse affichée par l'autre.";
  @override
  String thisPhone(String addresses) => 'Ce téléphone : $addresses';
  @override
  String get otherAddress => "Adresse de l'autre téléphone";
  @override
  String get addressInvalid => 'Saisissez une adresse comme 192.168.1.23';
  @override
  String wantsToConnect(String name) => '$name veut se connecter';
  @override
  String connectingTo(String name) => 'Connexion à $name';
  @override
  String get compareNumbers =>
      'Vérifiez que les deux téléphones affichent le même numéro';
  @override
  String get decline => 'Refuser';
  @override
  String get sameNumber => 'Même numéro';
  @override
  String waitingFor(String name) => 'En attente de $name…';
  @override
  String differentNumbers(String button) =>
      "Des numéros différents signifient qu'un autre appareil pourrait se "
      'trouver entre les deux : touchez « $button ».';
  @override
  String linkPacksNeeded(String from, String to, String size) =>
      'Téléchargez $size de packs de langue pour traduire $from → $to.';
  @override
  String get connected => 'Connecté';
  @override
  String get reconnecting => 'Reconnexion…';
  @override
  String get disconnected => 'Déconnecté';
  @override
  String get headphones => 'Casque';
  @override
  String headphonesPlaying(String name) =>
      '$name : vous pouvez parler pendant la lecture de la traduction.';
  @override
  String get speakerPlaying =>
      'La traduction est lue à voix haute. Branchez un casque pour '
      "l'entendre en privé et parler en même temps.";
  @override
  String get stopTranslation => 'Arrêter la traduction';
  @override
  String partnerLeft(String name) => '$name a quitté la conversation.';
  @override
  String get findPhones => 'Chercher des téléphones';

  @override
  String get automaticMode => 'Traduction automatique';
  @override
  String get automaticHint =>
      'Touchez le micro et parlez dans l’une des langues ci-dessus, une personne à la fois. L’app reconnaît laquelle.';
  @override
  String get spokenLanguage => 'Langue parlée';
  @override
  String get translatedInto => 'Traduite en';
  @override
  String get addLanguage => 'Ajouter une langue';
  @override
  String removeLanguage(String language) => 'Retirer : $language';
  @override
  String hearingLanguage(String language) => 'Écoute : $language…';
  @override
  String otherLanguage(String language) =>
      'Cela ressemblait à une autre langue ($language), absente de votre liste.';
}
