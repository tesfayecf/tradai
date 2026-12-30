/// The interface in English.
library;

import 'app_strings.dart';

/// English.
class EnglishStrings extends AppStrings {
  /// Creates the texts.
  const EnglishStrings();

  @override
  String get decimalSeparator => '.';

  @override
  Map<String, String> get languageNames => const {
    'en': 'English',
    'es': 'Spanish',
    'fr': 'French',
    'de': 'German',
    'ca': 'Catalan',
    'sk': 'Slovak',
    'it': 'Italian',
    'nl': 'Dutch',
    'ru': 'Russian',
    'uk': 'Ukrainian',
  };

  @override
  String get tap => 'Tap to speak';
  @override
  String get speakNow => 'Speak now';
  @override
  String get yourTurn => 'Your turn: speak now';
  @override
  String get listening => 'Listening…';
  @override
  String get preparing => 'Loading…';
  @override
  String get speaking => 'Speaking… tap to stop';
  @override
  String get translating => 'Translating…';
  @override
  String get notHeard => "Didn't catch that. Please say it again.";
  @override
  String get packsNeeded => 'Language packs needed';
  @override
  String get packsProblem => 'A language pack is missing or damaged.';
  @override
  String get micProblem => 'Allow the microphone to speak.';
  @override
  String get retry => 'Try again';

  @override
  String get languagePacks => 'Language packs';
  @override
  String get cancel => 'Cancel';
  @override
  String get delete => 'Delete';
  @override
  String get download => 'Download';
  @override
  String get settings => 'Settings';
  @override
  String get connectToPhone => 'Connect to another phone';
  @override
  String get dismiss => 'Dismiss';
  @override
  String get change => 'Change';
  @override
  String get connect => 'Connect';

  @override
  String get couldNotStart => 'Tradai could not start';

  // What goes wrong in a conversation or a link.
  @override
  String get interruptedHint => 'Paused. It goes on by itself.';
  @override
  String get soundTaken =>
      'Another app took over the sound. Try again to go on.';
  @override
  String get micBlocked =>
      "Tradai needs the microphone, and the phone no longer asks for it. Allow it in the phone's settings.";
  @override
  String get openSettings => 'Open settings';
  @override
  String get micFailed =>
      'The microphone does not work. Another app may be using it.';
  @override
  String get listeningFailed =>
      'Something went wrong while listening. Please say it again.';
  @override
  String get playbackFailed => 'The translation could not be played.';
  @override
  String get partnerLanguageUnknown =>
      "This version of Tradai does not know the other phone's language. Update the app.";
  @override
  String get partnerCouldNotTranslate =>
      'The other phone could not translate this.';
  @override
  String get partnerLeftBefore =>
      'The other phone left before translating this.';
  @override
  String get somethingWentWrong => 'Something went wrong. Please try again.';
  @override
  String get linkBusy =>
      'That phone is connected to another phone, or about to be.';
  @override
  String get linkVersions =>
      'The two phones have different versions of Tradai. Update both.';
  @override
  String get linkDeclined => 'The other phone declined.';
  @override
  String get linkNoAnswer => 'The other phone stopped answering.';
  @override
  String get linkBroke => 'The connection ended. Please try again.';
  @override
  String get linkUnreachable =>
      'Could not reach that phone. Both phones must be on the same Wi-Fi network or hotspot.';
  @override
  String get linkNotTradai => 'That is not a phone with Tradai.';
  @override
  String get linkCannotSearch =>
      'Could not look for phones. Check that Wi-Fi is on.';
  @override
  String get linkLost => 'The connection to the other phone was lost.';
  @override
  String get linkRestarted =>
      'The other phone started again. Connect once more.';

  @override
  String get swapLanguages => 'Swap languages';
  @override
  String languagePacksMissing(int missing) =>
      'Language packs, $missing missing';
  @override
  String muteLanguage(String language) => 'Mute $language';
  @override
  String unmuteLanguage(String language) => 'Unmute $language';
  @override
  String get playAgain => 'Play again';
  @override
  String get translationFailed => 'Translation failed';

  @override
  String get micStart => 'Start listening';
  @override
  String get micLoading => 'Loading';
  @override
  String get micStop => 'Stop listening';
  @override
  String get micFinish => 'Finish speaking';
  @override
  String get micStopSpeaking => 'Stop speaking';

  // The two halves, the menu between them and how the app looks.
  @override
  String get partnerHears => 'The other person hears your words';
  @override
  String get menu => 'Menu';
  @override
  String get automaticSummary =>
      'One microphone: the app finds out which language is spoken.';
  @override
  String get linkSummary => 'Each person uses their own phone.';
  @override
  String get copyText => 'Copy';
  @override
  String get copied => 'Copied';
  @override
  String get displaySection => 'Display';
  @override
  String get textSizeTitle => 'Text size of the conversation';
  @override
  String get textSizeNormal => 'Normal';
  @override
  String get textSizeLarge => 'Large';
  @override
  String get textSizeLargest => 'Very large';
  @override
  String get textSizeExample => 'The translation is this large.';
  @override
  String get themeTitle => 'Light or dark';
  @override
  String get themeHint => 'Light colours are easier to read in the sun.';
  @override
  String get themePhone => 'Same as the phone';
  @override
  String get themeLight => 'Light';
  @override
  String get themeDark => 'Dark';

  @override
  String get interfaceLanguage => 'Interface language';
  @override
  String get phoneLanguage => "Phone's language";
  @override
  String get languagesSection => 'Languages';
  @override
  String get conversationSection => 'Conversation';
  @override
  String get recognitionSection => 'Recognition';
  @override
  String get aboutSection => 'About';
  @override
  String get topLanguage => 'Top language';
  @override
  String get bottomLanguage => 'Bottom language';
  @override
  String get handsFree => 'Hands-free turn-taking';
  @override
  String get handsFreeHint =>
      'After a translation is spoken, listen to the other person without a '
      'tap.';
  @override
  String get pauseTitle => 'Pause before translating';
  @override
  String get pauseHint =>
      'A longer pause lets people stop to think in the middle of a sentence.';
  @override
  String get pauseShort => 'Short';
  @override
  String get pauseNormal => 'Normal';
  @override
  String get pauseLong => 'Long';
  @override
  String seconds(double value) => '${decimal(value)} s';
  @override
  String get voiceTitle => 'Voice';
  @override
  String get voiceHint =>
      'A language with only one voice speaks with it, whatever you choose.';
  @override
  String get voiceFemale => 'Female';
  @override
  String get voiceMale => 'Male';
  @override
  String get speechSpeed => 'Speech speed';
  @override
  String speed(double value) => '${decimal(value)}×';
  @override
  String get nemotronTitle => 'High-accuracy recognition (Nemotron)';
  @override
  String nemotronHigh(String ramGb) => '$ramGb GB RAM, high tier';
  @override
  String nemotronStandard(String ramGb) =>
      '$ramGb GB RAM, standard tier: needs a phone with 6 GB or more';
  @override
  String get licences => 'Licences';
  @override
  String get sourceCode => 'Source code';
  @override
  String get addressCopied => 'Address copied';

  @override
  String get readyOffline => 'Ready to use offline.';
  @override
  String get phonesWithSixGb => '6 GB+ phones';
  @override
  String get installed => 'Installed';
  @override
  String deleteTitle(String title) => 'Delete $title?';
  @override
  String deleteFrees(String size) => 'This frees $size.';
  @override
  String get largeDownloadTitle => 'Large download';
  @override
  String largeDownloadMetered(String size) =>
      'This is about $size. Use Wi-Fi to avoid mobile data charges.';
  @override
  String largeDownloadUnknown(String size) =>
      'This is about $size. Wi-Fi is recommended if your mobile data is '
      'limited.';
  @override
  String get downloadAnyway => 'Download anyway';
  @override
  String get obsoleteTitle => 'No longer used';
  @override
  String get obsoleteExplanation =>
      'These packs come from an earlier version of the app and nothing uses '
      'them any more. Deleting them frees space.';
  @override
  String removeAllObsolete(String size) => 'Remove all (frees $size)';
  @override
  String get removeAllObsoleteTitle => 'Remove all unused packs?';
  @override
  String get withoutInternet => 'Without internet';
  @override
  String get withoutInternetBody =>
      'On a computer, prepare a packs folder with tool/fetch_packs.dart (see '
      'the README) and copy it to this phone, for example into Download. Then '
      'import it here.';
  @override
  String get importFromFolder => 'Import from a folder';
  @override
  String importedPacks(int count) =>
      count == 1 ? 'Imported 1 pack' : 'Imported $count packs';
  @override
  String importFailed(String reason) => 'Import failed: $reason';
  @override
  String copying(String size) => 'Copying… $size';

  // The download of the languages (packs screen).
  @override
  String get downloadOnce =>
      'Download this once. After that Tradai works without internet.';
  @override
  String downloadSize(String size) => 'Download ($size)';
  @override
  String continueDownload(String size) => 'Continue ($size left)';
  @override
  String get pauseDownload => 'Pause';
  @override
  String downloadedOf(String done, String total) => '$done of $total';
  @override
  String minutesLeft(int minutes) => 'About $minutes min left';
  @override
  String get underMinuteLeft => 'Less than a minute left';
  @override
  String get preparingFiles => 'Preparing the files…';
  @override
  String get waitingForNetwork =>
      'No connection. The download goes on by itself as soon as there is '
      'one.';
  @override
  String get waitingForServer =>
      'The server is not answering. Trying again in a moment.';
  @override
  String get waitingDamaged =>
      'A file arrived damaged and is being fetched again.';
  @override
  String get tryNow => 'Try now';
  @override
  String get otherAppsMeanwhile => 'You can use other apps meanwhile.';
  @override
  String get failedServer =>
      'The download stopped: the server is not answering. Check the '
      'connection and try again later.';
  @override
  String get failedUnavailable =>
      'The download stopped: a file is missing on the server. Update the '
      'app or try again later.';
  @override
  String get failedDamaged =>
      'The download stopped: a file keeps arriving damaged. Try again on '
      'another network.';
  @override
  String get failedNoSpace =>
      'The phone is full. Free up some space, then continue.';
  @override
  String get failedStorage =>
      'The files could not be saved on this phone. Restart it and try '
      'again.';
  @override
  String get noSpaceTitle => 'Not enough space';
  @override
  String noSpaceBody(String needed, String missing) =>
      'This needs $needed of free space. Free up $missing more, for '
      'example by deleting videos or apps, and try again.';
  @override
  String get startTalking => 'Start talking';
  @override
  String get packListening => 'Listening';
  @override
  String get packVoice => 'Voice';
  @override
  String get packTranslation => 'Translation';
  @override
  String get packPunctuation => 'Punctuation';
  @override
  String get packVoiceDetection => 'Voice detection';
  @override
  String get packLanguageDetection => 'Language detection';
  @override
  String get packsForAll => 'For all languages';
  @override
  String get details => 'Details';
  @override
  String get detailsHint => 'Sizes, other languages and deleting';
  @override
  String onThisPhone(String size) => '$size on this phone';
  @override
  String get notOnThisPhone => 'Not on this phone';
  @override
  String get downloadingLanguages => 'Downloading languages';
  @override
  String get importNoPacks => 'There are no language packs in this folder.';
  @override
  String get importNoPicker => 'This phone has no app for choosing a folder.';

  @override
  String get checkNumber => 'Check the number';
  @override
  String get endConversation => 'End the conversation';
  @override
  String get endConversationQuestion => 'End the conversation?';
  @override
  String partnerTold(String name) => '$name will be told you left.';
  @override
  String get stay => 'Stay';
  @override
  String get end => 'End';
  @override
  String get linkIntro =>
      'Each person uses their own phone, with headphones: you hear the other '
      'person in your language and can talk while you listen. The phones talk '
      'directly over Wi-Fi; nothing goes through the internet.';
  @override
  String get yourLanguage => 'The language you speak';
  @override
  String get nameHint => 'How the other phone sees this one';
  @override
  String get phonesNearby => 'Phones nearby';
  @override
  String get lookingForPhones =>
      'Looking for phones… On the other phone, open Tradai, tap the menu '
      'between the two halves and choose "$connectToPhone".';
  @override
  String get calling => 'Calling…';
  @override
  String speaks(String language) => 'Speaks $language';
  @override
  String get sharesHotspot => 'shares the hotspot you are on';
  @override
  String get notFindingTitle => 'The phones do not find each other?';
  @override
  String get notFindingBody =>
      'Both phones must be on the same Wi-Fi network. Or one phone shares its '
      'hotspot and the other joins it: that works anywhere, without '
      'internet.\n\n'
      'Some Wi-Fi networks, in hotels or cafés, keep phones apart. Use a '
      'hotspot there.\n\n'
      'Or open this help on both phones and type, on one of them, the '
      'address the other one shows.';
  @override
  String thisPhone(String addresses) => 'This phone: $addresses';
  @override
  String get otherAddress => "Other phone's address";
  @override
  String get addressInvalid => 'Type an address like 192.168.1.23';
  @override
  String wantsToConnect(String name) => '$name wants to connect';
  @override
  String connectingTo(String name) => 'Connecting to $name';
  @override
  String get compareNumbers => 'Check that both phones show the same number';
  @override
  String get decline => 'Decline';
  @override
  String get sameNumber => 'Same number';
  @override
  String waitingFor(String name) => 'Waiting for $name…';
  @override
  String differentNumbers(String button) =>
      'Different numbers mean another device could be in between: tap '
      '$button.';
  @override
  String linkPacksNeeded(String from, String to, String size) =>
      'To hear $from in $to, download $size of language packs.';
  @override
  String get connected => 'Connected';
  @override
  String get reconnecting => 'Reconnecting…';
  @override
  String get disconnected => 'Disconnected';
  @override
  String get headphones => 'Headphones';
  @override
  String headphonesPlaying(String name) =>
      '$name: you can talk while the translation plays.';
  @override
  String get speakerPlaying =>
      'The translation plays aloud. Connect headphones to hear it privately '
      'and talk at the same time.';
  @override
  String get stopTranslation => 'Stop the translation';
  @override
  String partnerLeft(String name) => '$name left the conversation.';
  @override
  String get findPhones => 'Find phones';

  @override
  String get automaticMode => 'Automatic translation';
  @override
  String get automaticHint =>
      'Tap the microphone and speak any of the languages above, one person at a time. The app finds out which one it is.';
  @override
  String get spokenLanguage => 'Spoken language';
  @override
  String get translatedInto => 'Translated into';
  @override
  String get addLanguage => 'Add a language';
  @override
  String removeLanguage(String language) => 'Remove $language';
  @override
  String hearingLanguage(String language) => 'Listening: $language…';
  @override
  String otherLanguage(String language) =>
      'That sounded like $language, which is not in your list.';
}
