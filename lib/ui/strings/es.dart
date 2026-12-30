/// The interface in Spanish.
library;

import 'app_strings.dart';

/// Spanish.
class SpanishStrings extends AppStrings {
  /// Creates the texts.
  const SpanishStrings();

  @override
  String get decimalSeparator => ',';

  @override
  Map<String, String> get languageNames => const {
    'en': 'inglés',
    'es': 'español',
    'fr': 'francés',
    'de': 'alemán',
    'ca': 'catalán',
    'sk': 'eslovaco',
    'it': 'italiano',
    'nl': 'neerlandés',
    'ru': 'ruso',
    'uk': 'ucraniano',
  };

  @override
  String get tap => 'Toca para hablar';
  @override
  String get speakNow => 'Habla ahora';
  @override
  String get yourTurn => 'Tu turno: habla ahora';
  @override
  String get listening => 'Escuchando…';
  @override
  String get preparing => 'Cargando…';
  @override
  String get speaking => 'Hablando… toca para parar';
  @override
  String get translating => 'Traduciendo…';
  @override
  String get notHeard => 'No te he entendido. Repítelo, por favor.';
  @override
  String get packsNeeded => 'Faltan paquetes de idioma';
  @override
  String get packsProblem => 'Falta un paquete de idioma o está dañado.';
  @override
  String get micProblem => 'Permite el micrófono para hablar.';
  @override
  String get retry => 'Reintentar';

  @override
  String get languagePacks => 'Paquetes de idioma';
  @override
  String get cancel => 'Cancelar';
  @override
  String get delete => 'Eliminar';
  @override
  String get download => 'Descargar';
  @override
  String get settings => 'Ajustes';
  @override
  String get connectToPhone => 'Conectar con otro móvil';
  @override
  String get dismiss => 'Cerrar';
  @override
  String get change => 'Cambiar';
  @override
  String get connect => 'Conectar';

  @override
  String get couldNotStart => 'Tradai no ha podido iniciarse';

  // What goes wrong in a conversation or a link.
  @override
  String get interruptedHint => 'En pausa. Seguirá sola.';
  @override
  String get soundTaken =>
      'Otra aplicación ha tomado el sonido. Reinténtalo para seguir.';
  @override
  String get micBlocked =>
      'Tradai necesita el micrófono y el móvil ya no lo pregunta. Permítelo en los ajustes del móvil.';
  @override
  String get openSettings => 'Abrir ajustes';
  @override
  String get micFailed =>
      'El micrófono no funciona. Quizá lo use otra aplicación.';
  @override
  String get listeningFailed =>
      'Algo ha fallado al escuchar. Repítelo, por favor.';
  @override
  String get playbackFailed => 'No se ha podido reproducir la traducción.';
  @override
  String get partnerLanguageUnknown =>
      'Esta versión de Tradai no conoce el idioma del otro móvil. Actualiza la aplicación.';
  @override
  String get partnerCouldNotTranslate =>
      'El otro móvil no ha podido traducir esto.';
  @override
  String get partnerLeftBefore =>
      'El otro móvil se fue antes de traducir esto.';
  @override
  String get somethingWentWrong => 'Algo ha fallado. Inténtalo otra vez.';
  @override
  String get linkBusy =>
      'Ese móvil está conectado a otro, o a punto de estarlo.';
  @override
  String get linkVersions =>
      'Los dos móviles tienen versiones distintas de Tradai. Actualiza las dos.';
  @override
  String get linkDeclined => 'El otro móvil lo ha rechazado.';
  @override
  String get linkNoAnswer => 'El otro móvil ha dejado de responder.';
  @override
  String get linkBroke => 'La conexión se ha cortado. Inténtalo otra vez.';
  @override
  String get linkUnreachable =>
      'No se llega a ese móvil. Los dos deben estar en la misma red Wi-Fi o zona Wi-Fi.';
  @override
  String get linkNotTradai => 'Eso no es un móvil con Tradai.';
  @override
  String get linkCannotSearch =>
      'No se han podido buscar móviles. Comprueba que el Wi-Fi está activado.';
  @override
  String get linkLost => 'Se ha perdido la conexión con el otro móvil.';
  @override
  String get linkRestarted =>
      'El otro móvil ha vuelto a empezar. Conéctalos otra vez.';

  @override
  String get swapLanguages => 'Intercambiar idiomas';
  @override
  String languagePacksMissing(int missing) =>
      'Paquetes de idioma, pendientes: $missing';
  @override
  String muteLanguage(String language) => 'Silenciar $language';
  @override
  String unmuteLanguage(String language) => 'Activar el sonido de $language';
  @override
  String get playAgain => 'Reproducir de nuevo';
  @override
  String get translationFailed => 'Error al traducir';

  @override
  String get micStart => 'Empezar a escuchar';
  @override
  String get micLoading => 'Cargando';
  @override
  String get micStop => 'Dejar de escuchar';
  @override
  String get micFinish => 'Terminar de hablar';
  @override
  String get micStopSpeaking => 'Parar la voz';

  // The two halves, the menu between them and how the app looks.
  @override
  String get partnerHears => 'La otra persona oye tus palabras';
  @override
  String get menu => 'Menú';
  @override
  String get automaticSummary =>
      'Un solo micrófono: la app reconoce qué idioma se habla.';
  @override
  String get linkSummary => 'Cada persona usa su propio móvil.';
  @override
  String get copyText => 'Copiar';
  @override
  String get copied => 'Copiado';
  @override
  String get displaySection => 'Pantalla';
  @override
  String get textSizeTitle => 'Tamaño del texto de la conversación';
  @override
  String get textSizeNormal => 'Normal';
  @override
  String get textSizeLarge => 'Grande';
  @override
  String get textSizeLargest => 'Muy grande';
  @override
  String get textSizeExample => 'La traducción se ve así.';
  @override
  String get themeTitle => 'Claro u oscuro';
  @override
  String get themeHint => 'Los colores claros se leen mejor al sol.';
  @override
  String get themePhone => 'Como el móvil';
  @override
  String get themeLight => 'Claro';
  @override
  String get themeDark => 'Oscuro';

  @override
  String get interfaceLanguage => 'Idioma de la interfaz';
  @override
  String get phoneLanguage => 'Idioma del móvil';
  @override
  String get languagesSection => 'Idiomas';
  @override
  String get conversationSection => 'Conversación';
  @override
  String get recognitionSection => 'Reconocimiento';
  @override
  String get aboutSection => 'Acerca de';
  @override
  String get topLanguage => 'Idioma de arriba';
  @override
  String get bottomLanguage => 'Idioma de abajo';
  @override
  String get handsFree => 'Turnos sin tocar la pantalla';
  @override
  String get handsFreeHint =>
      'Tras decir la traducción, se escucha a la otra persona sin tocar nada.';
  @override
  String get pauseTitle => 'Pausa antes de traducir';
  @override
  String get pauseHint =>
      'Con una pausa más larga se puede pensar a mitad de una frase.';
  @override
  String get pauseShort => 'Corta';
  @override
  String get pauseNormal => 'Normal';
  @override
  String get pauseLong => 'Larga';
  @override
  String seconds(double value) => '${decimal(value)} s';
  @override
  String get voiceTitle => 'Voz';
  @override
  String get voiceHint =>
      'Un idioma con una sola voz habla con ella, elijas lo que elijas.';
  @override
  String get voiceFemale => 'Femenina';
  @override
  String get voiceMale => 'Masculina';
  @override
  String get speechSpeed => 'Velocidad de la voz';
  @override
  String speed(double value) => '${decimal(value)}×';
  @override
  String get nemotronTitle => 'Reconocimiento de alta precisión (Nemotron)';
  @override
  String nemotronHigh(String ramGb) => '$ramGb GB de RAM, gama alta';
  @override
  String nemotronStandard(String ramGb) =>
      '$ramGb GB de RAM, gama estándar: requiere un móvil con 6 GB o más';
  @override
  String get licences => 'Licencias';
  @override
  String get sourceCode => 'Código fuente';
  @override
  String get addressCopied => 'Dirección copiada';

  @override
  String get readyOffline => 'Listo para usar sin conexión.';
  @override
  String get phonesWithSixGb => 'Móviles de 6 GB o más';
  @override
  String get installed => 'Instalado';
  @override
  String deleteTitle(String title) => '¿Eliminar $title?';
  @override
  String deleteFrees(String size) => 'Se liberan $size.';
  @override
  String get largeDownloadTitle => 'Descarga grande';
  @override
  String largeDownloadMetered(String size) =>
      'Son unos $size. Usa Wi-Fi para evitar cargos por datos móviles.';
  @override
  String largeDownloadUnknown(String size) =>
      'Son unos $size. Se recomienda Wi-Fi si tus datos móviles son '
      'limitados.';
  @override
  String get downloadAnyway => 'Descargar igualmente';
  @override
  String get obsoleteTitle => 'Ya no se usan';
  @override
  String get obsoleteExplanation =>
      'Estos paquetes son de una versión anterior de la app y ya nada los '
      'usa. Eliminarlos libera espacio.';
  @override
  String removeAllObsolete(String size) => 'Eliminar todo (libera $size)';
  @override
  String get removeAllObsoleteTitle => '¿Eliminar todos los paquetes sin uso?';
  @override
  String get withoutInternet => 'Sin internet';
  @override
  String get withoutInternetBody =>
      'En un ordenador, prepara una carpeta de paquetes con '
      'tool/fetch_packs.dart (mira el README) y cópiala a este móvil, por '
      'ejemplo en Descargas. Después impórtala aquí.';
  @override
  String get importFromFolder => 'Importar desde una carpeta';
  @override
  String importedPacks(int count) => 'Paquetes importados: $count';
  @override
  String importFailed(String reason) => 'Error al importar: $reason';
  @override
  String copying(String size) => 'Copiando… $size';

  // The download of the languages (packs screen).
  @override
  String get downloadOnce =>
      'Descárgalo una vez. Después Tradai funciona sin internet.';
  @override
  String downloadSize(String size) => 'Descargar ($size)';
  @override
  String continueDownload(String size) => 'Continuar (faltan $size)';
  @override
  String get pauseDownload => 'Pausar';
  @override
  String downloadedOf(String done, String total) => '$done de $total';
  @override
  String minutesLeft(int minutes) => 'Tiempo restante: unos $minutes min';
  @override
  String get underMinuteLeft => 'Queda menos de un minuto';
  @override
  String get preparingFiles => 'Preparando los archivos…';
  @override
  String get waitingForNetwork =>
      'Sin conexión. La descarga sigue sola en cuanto vuelva.';
  @override
  String get waitingForServer =>
      'El servidor no responde. Se volverá a intentar en un momento.';
  @override
  String get waitingDamaged =>
      'Un archivo llegó dañado y se está descargando de nuevo.';
  @override
  String get tryNow => 'Probar ahora';
  @override
  String get otherAppsMeanwhile => 'Mientras tanto puedes usar otras apps.';
  @override
  String get failedServer =>
      'La descarga se detuvo: el servidor no responde. Comprueba la '
      'conexión e inténtalo más tarde.';
  @override
  String get failedUnavailable =>
      'La descarga se detuvo: falta un archivo en el servidor. Actualiza '
      'la app o inténtalo más tarde.';
  @override
  String get failedDamaged =>
      'La descarga se detuvo: un archivo llega siempre dañado. Inténtalo '
      'con otra red.';
  @override
  String get failedNoSpace => 'El móvil está lleno. Libera espacio y continúa.';
  @override
  String get failedStorage =>
      'No se pudieron guardar los archivos en este móvil. Reinícialo e '
      'inténtalo de nuevo.';
  @override
  String get noSpaceTitle => 'No hay espacio suficiente';
  @override
  String noSpaceBody(String needed, String missing) =>
      'Hacen falta $needed libres. Libera $missing más, por ejemplo '
      'eliminando vídeos o apps, e inténtalo de nuevo.';
  @override
  String get startTalking => 'Empezar a hablar';
  @override
  String get packListening => 'Escucha';
  @override
  String get packVoice => 'Voz';
  @override
  String get packTranslation => 'Traducción';
  @override
  String get packPunctuation => 'Puntuación';
  @override
  String get packVoiceDetection => 'Detección de voz';
  @override
  String get packLanguageDetection => 'Detección de idioma';
  @override
  String get packsForAll => 'Para todos los idiomas';
  @override
  String get details => 'Detalles';
  @override
  String get detailsHint => 'Tamaños, otros idiomas y eliminar';
  @override
  String onThisPhone(String size) => '$size en este móvil';
  @override
  String get notOnThisPhone => 'No está en este móvil';
  @override
  String get downloadingLanguages => 'Descargando idiomas';
  @override
  String get importNoPacks => 'En esta carpeta no hay paquetes de idioma.';
  @override
  String get importNoPicker =>
      'Este móvil no tiene ninguna app para elegir carpetas.';

  @override
  String get checkNumber => 'Comprueba el número';
  @override
  String get endConversation => 'Terminar la conversación';
  @override
  String get endConversationQuestion => '¿Terminar la conversación?';
  @override
  String partnerTold(String name) => 'Se avisará a $name de que te has ido.';
  @override
  String get stay => 'Quedarme';
  @override
  String get end => 'Terminar';
  @override
  String get linkIntro =>
      'Cada persona usa su propio móvil, con auriculares: oyes a la otra '
      'persona en tu idioma y puedes hablar mientras escuchas. Los móviles se '
      'comunican directamente por Wi-Fi; nada pasa por internet.';
  @override
  String get yourLanguage => 'El idioma que hablas';
  @override
  String get nameHint => 'Cómo ve el otro móvil a este';
  @override
  String get phonesNearby => 'Móviles cercanos';
  @override
  String get lookingForPhones =>
      'Buscando móviles… En el otro móvil, abre Tradai, toca el menú entre '
      'las dos mitades y elige «$connectToPhone».';
  @override
  String get calling => 'Llamando…';
  @override
  String speaks(String language) => 'Idioma: $language';
  @override
  String get sharesHotspot => 'comparte el punto de acceso que usas';
  @override
  String get notFindingTitle => '¿Los móviles no se encuentran?';
  @override
  String get notFindingBody =>
      'Los dos móviles deben estar en la misma red Wi-Fi. O uno comparte su '
      'punto de acceso y el otro se une a él: así funciona en cualquier '
      'sitio, sin internet.\n\n'
      'Algunas redes Wi-Fi, en hoteles o cafeterías, aíslan los móviles. '
      'Usa un punto de acceso.\n\n'
      'O abre esta ayuda en los dos móviles y escribe, en uno de ellos, la '
      'dirección que muestra el otro.';
  @override
  String thisPhone(String addresses) => 'Este móvil: $addresses';
  @override
  String get otherAddress => 'Dirección del otro móvil';
  @override
  String get addressInvalid => 'Escribe una dirección como 192.168.1.23';
  @override
  String wantsToConnect(String name) => '$name quiere conectarse';
  @override
  String connectingTo(String name) => 'Conectando con $name';
  @override
  String get compareNumbers =>
      'Comprueba que los dos móviles muestran el '
      'mismo número';
  @override
  String get decline => 'Rechazar';
  @override
  String get sameNumber => 'Mismo número';
  @override
  String waitingFor(String name) => 'Esperando a $name…';
  @override
  String differentNumbers(String button) =>
      'Si los números son distintos, puede haber otro dispositivo de por '
      'medio: toca $button.';
  @override
  String linkPacksNeeded(String from, String to, String size) =>
      'Descarga $size de paquetes de idioma para traducir $from → $to.';
  @override
  String get connected => 'Conectado';
  @override
  String get reconnecting => 'Reconectando…';
  @override
  String get disconnected => 'Desconectado';
  @override
  String get headphones => 'Auriculares';
  @override
  String headphonesPlaying(String name) =>
      '$name: puedes hablar mientras suena la traducción.';
  @override
  String get speakerPlaying =>
      'La traducción suena en voz alta. Conecta unos auriculares para oírla '
      'en privado y hablar a la vez.';
  @override
  String get stopTranslation => 'Parar la traducción';
  @override
  String partnerLeft(String name) => '$name ha salido de la conversación.';
  @override
  String get findPhones => 'Buscar móviles';

  @override
  String get automaticMode => 'Traducción automática';
  @override
  String get automaticHint =>
      'Toca el micrófono y habla en cualquiera de los idiomas de arriba, de uno en uno. La app reconoce cuál es.';
  @override
  String get spokenLanguage => 'Idioma hablado';
  @override
  String get translatedInto => 'Traducido a';
  @override
  String get addLanguage => 'Añadir un idioma';
  @override
  String removeLanguage(String language) => 'Quitar $language';
  @override
  String hearingLanguage(String language) => 'Escuchando: $language…';
  @override
  String otherLanguage(String language) =>
      'Eso ha sonado a otro idioma ($language), que no está en tu lista.';
}
