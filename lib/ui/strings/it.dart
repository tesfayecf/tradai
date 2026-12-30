/// The interface in Italian.
library;

import 'app_strings.dart';

/// Italian.
class ItalianStrings extends AppStrings {
  /// Creates the texts.
  const ItalianStrings();

  @override
  String get decimalSeparator => ',';

  @override
  Map<String, String> get languageNames => const {
    'en': 'inglese',
    'es': 'spagnolo',
    'fr': 'francese',
    'de': 'tedesco',
    'ca': 'catalano',
    'sk': 'slovacco',
    'it': 'italiano',
    'nl': 'olandese',
    'ru': 'russo',
    'uk': 'ucraino',
  };

  @override
  String get tap => 'Tocca per parlare';
  @override
  String get speakNow => 'Parla ora';
  @override
  String get yourTurn => 'Tocca a te: parla ora';
  @override
  String get listening => 'Ascolto…';
  @override
  String get preparing => 'Caricamento…';
  @override
  String get speaking => 'Parlo… tocca per fermare';
  @override
  String get translating => 'Traduco…';
  @override
  String get notHeard => 'Non ho capito. Ripeti, per favore.';
  @override
  String get packsNeeded => 'Servono pacchetti di lingua';
  @override
  String get packsProblem => 'Un pacchetto di lingua manca o è danneggiato.';
  @override
  String get micProblem => 'Consenti il microfono per parlare.';
  @override
  String get retry => 'Riprova';

  @override
  String get languagePacks => 'Pacchetti di lingua';
  @override
  String get cancel => 'Annulla';
  @override
  String get delete => 'Elimina';
  @override
  String get download => 'Scarica';
  @override
  String get settings => 'Impostazioni';
  @override
  String get connectToPhone => 'Collegati a un altro telefono';
  @override
  String get dismiss => 'Chiudi';
  @override
  String get change => 'Cambia';
  @override
  String get connect => 'Collega';

  @override
  String get couldNotStart => 'Impossibile avviare Tradai';

  // What goes wrong in a conversation or a link.
  @override
  String get interruptedHint => 'In pausa. Riprenderà da sola.';
  @override
  String get soundTaken =>
      "Un'altra app ha preso l'audio. Riprova per continuare.";
  @override
  String get micBlocked =>
      'Tradai ha bisogno del microfono e il telefono non lo chiede più. Consentilo nelle impostazioni del telefono.';
  @override
  String get openSettings => 'Apri impostazioni';
  @override
  String get micFailed =>
      "Il microfono non funziona. Forse lo usa un'altra app.";
  @override
  String get listeningFailed =>
      "Qualcosa è andato storto durante l'ascolto. Ripeti, per favore.";
  @override
  String get playbackFailed => 'Impossibile riprodurre la traduzione.';
  @override
  String get partnerLanguageUnknown =>
      "Questa versione di Tradai non conosce la lingua dell'altro telefono. Aggiorna l'app.";
  @override
  String get partnerCouldNotTranslate =>
      "L'altro telefono non è riuscito a tradurlo.";
  @override
  String get partnerLeftBefore =>
      "L'altro telefono è uscito prima di tradurlo.";
  @override
  String get somethingWentWrong => 'Qualcosa è andato storto. Riprova.';
  @override
  String get linkBusy =>
      'Quel telefono è collegato a un altro, o sta per esserlo.';
  @override
  String get linkVersions =>
      'I due telefoni hanno versioni diverse di Tradai. Aggiornale entrambe.';
  @override
  String get linkDeclined => "L'altro telefono ha rifiutato.";
  @override
  String get linkNoAnswer => "L'altro telefono non risponde più.";
  @override
  String get linkBroke => 'La connessione si è interrotta. Riprova.';
  @override
  String get linkUnreachable =>
      'Quel telefono non è raggiungibile. Entrambi devono essere sulla stessa rete Wi-Fi o hotspot.';
  @override
  String get linkNotTradai => 'Quello non è un telefono con Tradai.';
  @override
  String get linkCannotSearch =>
      'Impossibile cercare telefoni. Controlla che il Wi-Fi sia attivo.';
  @override
  String get linkLost => "La connessione con l'altro telefono è andata persa.";
  @override
  String get linkRestarted =>
      "L'altro telefono ha ricominciato. Collegatevi di nuovo.";

  @override
  String get swapLanguages => 'Scambia le lingue';
  @override
  String languagePacksMissing(int missing) =>
      'Pacchetti di lingua, ne mancano $missing';
  @override
  String muteLanguage(String language) => 'Disattiva la voce: $language';
  @override
  String unmuteLanguage(String language) => 'Attiva la voce: $language';
  @override
  String get playAgain => 'Riproduci di nuovo';
  @override
  String get translationFailed => 'Traduzione non riuscita';

  @override
  String get micStart => 'Inizia ad ascoltare';
  @override
  String get micLoading => 'Caricamento';
  @override
  String get micStop => 'Smetti di ascoltare';
  @override
  String get micFinish => 'Ho finito di parlare';
  @override
  String get micStopSpeaking => 'Ferma la voce';

  // The two halves, the menu between them and how the app looks.
  @override
  String get partnerHears => "L'altra persona sente le tue parole";
  @override
  String get menu => 'Menu';
  @override
  String get automaticSummary =>
      "Un solo microfono: l'app riconosce la lingua parlata.";
  @override
  String get linkSummary => 'Ognuno usa il proprio telefono.';
  @override
  String get copyText => 'Copia';
  @override
  String get copied => 'Copiato';
  @override
  String get displaySection => 'Schermo';
  @override
  String get textSizeTitle => 'Dimensione del testo della conversazione';
  @override
  String get textSizeNormal => 'Normale';
  @override
  String get textSizeLarge => 'Grande';
  @override
  String get textSizeLargest => 'Molto grande';
  @override
  String get textSizeExample => 'La traduzione è grande così.';
  @override
  String get themeTitle => 'Chiaro o scuro';
  @override
  String get themeHint => 'I colori chiari si leggono meglio al sole.';
  @override
  String get themePhone => 'Come il telefono';
  @override
  String get themeLight => 'Chiaro';
  @override
  String get themeDark => 'Scuro';

  @override
  String get interfaceLanguage => "Lingua dell'interfaccia";
  @override
  String get phoneLanguage => 'Lingua del telefono';
  @override
  String get languagesSection => 'Lingue';
  @override
  String get conversationSection => 'Conversazione';
  @override
  String get recognitionSection => 'Riconoscimento';
  @override
  String get aboutSection => 'Informazioni';
  @override
  String get topLanguage => 'Lingua in alto';
  @override
  String get bottomLanguage => 'Lingua in basso';
  @override
  String get handsFree => 'Turni senza toccare';
  @override
  String get handsFreeHint =>
      "Dopo aver letto una traduzione, ascolta l'altra persona senza toccare.";
  @override
  String get pauseTitle => 'Pausa prima di tradurre';
  @override
  String get pauseHint =>
      'Una pausa più lunga permette di fermarsi a pensare a metà frase.';
  @override
  String get pauseShort => 'Breve';
  @override
  String get pauseNormal => 'Normale';
  @override
  String get pauseLong => 'Lunga';
  @override
  String seconds(double value) => '${decimal(value)} s';
  @override
  String get voiceTitle => 'Voce';
  @override
  String get voiceHint =>
      'Una lingua che ha una sola voce parla con quella, qualunque sia la tua '
      'scelta.';
  @override
  String get voiceFemale => 'Femminile';
  @override
  String get voiceMale => 'Maschile';
  @override
  String get speechSpeed => 'Velocità della voce';
  @override
  String speed(double value) => '${decimal(value)}×';
  @override
  String get nemotronTitle => 'Riconoscimento ad alta precisione (Nemotron)';
  @override
  String nemotronHigh(String ramGb) => '$ramGb GB di RAM, fascia alta';
  @override
  String nemotronStandard(String ramGb) =>
      '$ramGb GB di RAM, fascia standard: serve un telefono con almeno 6 GB';
  @override
  String get licences => 'Licenze';
  @override
  String get sourceCode => 'Codice sorgente';
  @override
  String get addressCopied => 'Indirizzo copiato';

  @override
  String get readyOffline => "Pronto per l'uso senza internet.";
  @override
  String get phonesWithSixGb => 'Telefoni da 6 GB';
  @override
  String get installed => 'Installato';
  @override
  String deleteTitle(String title) => 'Eliminare $title?';
  @override
  String deleteFrees(String size) => 'Si liberano $size.';
  @override
  String get largeDownloadTitle => 'Download di grandi dimensioni';
  @override
  String largeDownloadMetered(String size) =>
      'Sono circa $size. Usa il Wi-Fi per evitare costi di dati mobili.';
  @override
  String largeDownloadUnknown(String size) =>
      'Sono circa $size. Se i tuoi dati mobili sono limitati, è consigliato '
      'il Wi-Fi.';
  @override
  String get downloadAnyway => 'Scarica comunque';
  @override
  String get obsoleteTitle => 'Non più usati';
  @override
  String get obsoleteExplanation =>
      "Questi pacchetti vengono da una versione precedente dell'app e niente "
      'li usa più. Eliminarli libera spazio.';
  @override
  String removeAllObsolete(String size) => 'Rimuovi tutto (libera $size)';
  @override
  String get removeAllObsoleteTitle =>
      'Rimuovere tutti i pacchetti inutilizzati?';
  @override
  String get withoutInternet => 'Senza internet';
  @override
  String get withoutInternetBody =>
      'Su un computer, prepara una cartella di pacchetti con '
      'tool/fetch_packs.dart (vedi il README) e copiala su questo telefono, '
      'per esempio in Download. Poi importala qui.';
  @override
  String get importFromFolder => 'Importa da una cartella';
  @override
  String importedPacks(int count) =>
      count == 1 ? 'Importato 1 pacchetto' : 'Importati $count pacchetti';
  @override
  String importFailed(String reason) => 'Importazione non riuscita: $reason';
  @override
  String copying(String size) => 'Copia… $size';

  // The download of the languages (packs screen).
  @override
  String get downloadOnce =>
      'Scaricalo una volta sola. Poi Tradai funziona senza internet.';
  @override
  String downloadSize(String size) => 'Scarica ($size)';
  @override
  String continueDownload(String size) => 'Continua (mancano $size)';
  @override
  String get pauseDownload => 'Metti in pausa';
  @override
  String downloadedOf(String done, String total) => '$done di $total';
  @override
  String minutesLeft(int minutes) => 'Ancora circa $minutes min';
  @override
  String get underMinuteLeft => 'Ancora meno di un minuto';
  @override
  String get preparingFiles => 'Preparazione dei file…';
  @override
  String get waitingForNetwork =>
      'Nessuna connessione. Il download riprende da solo appena torna.';
  @override
  String get waitingForServer =>
      'Il server non risponde. Nuovo tentativo tra un momento.';
  @override
  String get waitingDamaged =>
      'Un file è arrivato danneggiato e viene scaricato di nuovo.';
  @override
  String get tryNow => 'Prova ora';
  @override
  String get otherAppsMeanwhile => 'Nel frattempo puoi usare altre app.';
  @override
  String get failedServer =>
      'Download interrotto: il server non risponde. Controlla la '
      'connessione e riprova più tardi.';
  @override
  String get failedUnavailable =>
      "Download interrotto: sul server manca un file. Aggiorna l'app o "
      'riprova più tardi.';
  @override
  String get failedDamaged =>
      'Download interrotto: un file arriva sempre danneggiato. Riprova con '
      "un'altra rete.";
  @override
  String get failedNoSpace =>
      'Il telefono è pieno. Libera spazio, poi continua.';
  @override
  String get failedStorage =>
      'Non è stato possibile salvare i file su questo telefono. Riavvialo '
      'e riprova.';
  @override
  String get noSpaceTitle => 'Spazio insufficiente';
  @override
  String noSpaceBody(String needed, String missing) =>
      'Servono $needed di spazio libero. Libera altri $missing, per '
      'esempio eliminando video o app, e riprova.';
  @override
  String get startTalking => 'Inizia a parlare';
  @override
  String get packListening => 'Ascolto';
  @override
  String get packVoice => 'Voce';
  @override
  String get packTranslation => 'Traduzione';
  @override
  String get packPunctuation => 'Punteggiatura';
  @override
  String get packVoiceDetection => 'Rilevamento della voce';
  @override
  String get packLanguageDetection => 'Rilevamento della lingua';
  @override
  String get packsForAll => 'Per tutte le lingue';
  @override
  String get details => 'Dettagli';
  @override
  String get detailsHint => 'Dimensioni, altre lingue ed eliminazione';
  @override
  String onThisPhone(String size) => '$size su questo telefono';
  @override
  String get notOnThisPhone => 'Non su questo telefono';
  @override
  String get downloadingLanguages => 'Download delle lingue';
  @override
  String get importNoPacks =>
      'In questa cartella non ci sono pacchetti di lingua.';
  @override
  String get importNoPicker =>
      'Questo telefono non ha app per scegliere una cartella.';

  @override
  String get checkNumber => 'Controlla il numero';
  @override
  String get endConversation => 'Termina la conversazione';
  @override
  String get endConversationQuestion => 'Terminare la conversazione?';
  @override
  String partnerTold(String name) => '$name saprà che te ne sei andato.';
  @override
  String get stay => 'Resta';
  @override
  String get end => 'Termina';
  @override
  String get linkIntro =>
      "Ognuno usa il proprio telefono, con le cuffie: senti l'altra persona "
      'nella tua lingua e puoi parlare mentre ascolti. I telefoni comunicano '
      'direttamente via Wi-Fi; niente passa da internet.';
  @override
  String get yourLanguage => 'La lingua che parli';
  @override
  String get nameHint => "Come l'altro telefono vede questo";
  @override
  String get phonesNearby => 'Telefoni vicini';
  @override
  String get lookingForPhones =>
      "Cerco telefoni… Sull'altro telefono, apri Tradai, tocca il menu tra "
      'le due metà e scegli «$connectToPhone».';
  @override
  String get calling => 'Chiamata…';
  @override
  String speaks(String language) => 'Parla $language';
  @override
  String get sharesHotspot => "condivide l'hotspot a cui sei collegato";
  @override
  String get notFindingTitle => 'I telefoni non si trovano?';
  @override
  String get notFindingBody =>
      'Entrambi i telefoni devono essere sulla stessa rete Wi-Fi. Oppure un '
      "telefono condivide il suo hotspot e l'altro si collega: funziona "
      'ovunque, senza internet.\n\n'
      'Alcune reti Wi-Fi, in hotel o bar, tengono separati i telefoni. Lì usa '
      'un hotspot.\n\n'
      "Oppure apri questo aiuto su entrambi i telefoni e scrivi, su uno dei "
      "due, l'indirizzo che mostra l'altro.";
  @override
  String thisPhone(String addresses) => 'Questo telefono: $addresses';
  @override
  String get otherAddress => "Indirizzo dell'altro telefono";
  @override
  String get addressInvalid => 'Scrivi un indirizzo come 192.168.1.23';
  @override
  String wantsToConnect(String name) => '$name vuole collegarsi';
  @override
  String connectingTo(String name) => 'Collegamento a $name';
  @override
  String get compareNumbers =>
      'Controlla che entrambi i telefoni mostrino lo stesso numero';
  @override
  String get decline => 'Rifiuta';
  @override
  String get sameNumber => 'Stesso numero';
  @override
  String waitingFor(String name) => 'In attesa di $name…';
  @override
  String differentNumbers(String button) =>
      'Numeri diversi significano che un altro dispositivo potrebbe essere in '
      'mezzo: tocca «$button».';
  @override
  String linkPacksNeeded(String from, String to, String size) =>
      'Per sentire $from in $to, scarica $size di pacchetti di lingua.';
  @override
  String get connected => 'Collegato';
  @override
  String get reconnecting => 'Ricollegamento…';
  @override
  String get disconnected => 'Scollegato';
  @override
  String get headphones => 'Cuffie';
  @override
  String headphonesPlaying(String name) =>
      '$name: puoi parlare mentre la traduzione viene riprodotta.';
  @override
  String get speakerPlaying =>
      'La traduzione viene riprodotta ad alta voce. Collega le cuffie per '
      'sentirla in privato e parlare allo stesso tempo.';
  @override
  String get stopTranslation => 'Ferma la traduzione';
  @override
  String partnerLeft(String name) => '$name ha lasciato la conversazione.';
  @override
  String get findPhones => 'Cerca telefoni';

  @override
  String get automaticMode => 'Traduzione automatica';
  @override
  String get automaticHint =>
      'Tocca il microfono e parla in una delle lingue qui sopra, una persona alla volta. L’app riconosce quale.';
  @override
  String get spokenLanguage => 'Lingua parlata';
  @override
  String get translatedInto => 'Tradotta in';
  @override
  String get addLanguage => 'Aggiungi una lingua';
  @override
  String removeLanguage(String language) => 'Rimuovi $language';
  @override
  String hearingLanguage(String language) => 'In ascolto: $language…';
  @override
  String otherLanguage(String language) =>
      'Sembrava un’altra lingua ($language), che non è nel tuo elenco.';
}
