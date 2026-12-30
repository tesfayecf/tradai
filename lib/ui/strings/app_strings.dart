/// Every text the interface shows, in each language the app offers.
///
/// One abstract class names each message; one subclass per language gives
/// the text, so a language that lacks a message does not compile. Messages
/// with a variable part are methods. The panel hints are here too: a speaker
/// panel shows them in its own language, the other screens in the interface
/// language ([decision 0030](../../../_agents/decisions/0030-the-interface-in-the-languages-of-the-app.md)).
library;

import 'dart:ui' show Locale;

import 'package:flutter/widgets.dart' show BuildContext;

import '../../catalog/catalog.dart';
import '../../core/storage/settings_store.dart' show phoneInterfaceLanguage;
import 'ca.dart';
import 'de.dart';
import 'en.dart';
import 'es.dart';
import 'fr.dart';
import 'it.dart';
import 'nl.dart';
import 'ru.dart';
import 'sk.dart';
import 'uk.dart';
import 'strings_scope.dart';

/// The code of the language the interface is shown in, given the [setting]
/// (a language code, or [phoneInterfaceLanguage]) and the phone's [locale].
///
/// A setting that names a language of the app wins. Otherwise the phone's
/// language is used when the app has it, and English when it does not.
String resolveInterfaceLanguage(String setting, Locale locale) {
  bool offered(String code) => Catalog.languages.any((l) => l.code == code);
  if (offered(setting)) return setting;
  return offered(locale.languageCode) ? locale.languageCode : 'en';
}

/// The texts of one language.
abstract class AppStrings {
  /// Creates the texts of a language.
  const AppStrings();

  /// The texts of the interface language, as [StringsScope] provides them.
  static AppStrings of(BuildContext context) => StringsScope.of(context);

  /// The texts of the language [code]; English for a code the app lacks.
  static AppStrings forLanguage(String code) =>
      _byLanguage[code] ?? _byLanguage['en']!;

  static const Map<String, AppStrings> _byLanguage = {
    'en': EnglishStrings(),
    'es': SpanishStrings(),
    'fr': FrenchStrings(),
    'de': GermanStrings(),
    'ca': CatalanStrings(),
    'sk': SlovakStrings(),
    'it': ItalianStrings(),
    'nl': DutchStrings(),
    'ru': RussianStrings(),
    'uk': UkrainianStrings(),
  };

  /// The decimal separator of the language.
  String get decimalSeparator;

  /// [value] with [digits] decimals and the language's separator.
  String decimal(double value, [int digits = 1]) =>
      value.toStringAsFixed(digits).replaceAll('.', decimalSeparator);

  /// The names of the languages of the app, by code, in this language.
  Map<String, String> get languageNames;

  /// The name of the language [code] in this language; the code itself for
  /// a language the app lacks.
  String languageName(String code) => languageNames[code] ?? code;

  // The hints of a speaker panel.

  /// Invitation to tap the microphone button.
  String get tap;

  /// The app listens and waits for this person's voice.
  String get speakNow;

  /// Hands-free: the other person's translation was spoken, now it is this
  /// person's turn.
  String get yourTurn;

  /// The app hears this person.
  String get listening;

  /// Models are loading.
  String get preparing;

  /// The translation is being spoken; a tap stops it.
  String get speaking;

  /// The speech is being translated.
  String get translating;

  /// Speech was heard but nothing was recognized.
  String get notHeard;

  /// The language packs of the two languages are not installed yet.
  String get packsNeeded;

  /// A language pack is missing or cannot be loaded.
  String get packsProblem;

  /// The microphone permission is missing.
  String get micProblem;

  /// Button that opens the language packs.
  String get openPacks => languagePacks;

  /// Button that tries to listen again, or to start the app again.
  String get retry;

  // Words used in several places.

  /// Language packs: the title of the screen, a tooltip and a button.
  String get languagePacks;

  /// Button that gives up what is under way.
  String get cancel;

  /// Button that deletes a pack.
  String get delete;

  /// Button that downloads a pack.
  String get download;

  /// The settings screen and its button.
  String get settings;

  /// The link screen and its button.
  String get connectToPhone;

  /// Button that closes a message.
  String get dismiss;

  /// Button that changes a choice.
  String get change;

  /// Button that connects to another phone.
  String get connect;

  // The start-up screen.

  /// The app could not start; the error follows.
  String get couldNotStart;

  // What goes wrong in a conversation or a link (problem_text.dart).

  /// Below the microphone while a call, an alarm or another app has the
  /// sound.
  String get interruptedHint;

  /// Another app took the sound for good, and the conversation stopped.
  String get soundTaken;

  /// The microphone was refused for good: only the phone's settings can allow
  /// it.
  String get micBlocked;

  /// Opens the phone's settings of the app.
  String get openSettings;

  /// The microphone does not start, or stopped working.
  String get micFailed;

  /// The recognizer failed.
  String get listeningFailed;

  /// A translation could not be played.
  String get playbackFailed;

  /// Linked: this version does not know the other phone's language.
  String get partnerLanguageUnknown;

  /// Linked: under a sentence the other phone failed to translate.
  String get partnerCouldNotTranslate;

  /// Linked: under a sentence the other phone did not get to translate.
  String get partnerLeftBefore;

  /// Anything else that failed.
  String get somethingWentWrong;

  /// The phone that was called is already in a conversation.
  String get linkBusy;

  /// The two phones speak different versions of the protocol.
  String get linkVersions;

  /// The other person did not confirm the number.
  String get linkDeclined;

  /// The other phone went silent while pairing.
  String get linkNoAnswer;

  /// The connection ended while pairing.
  String get linkBroke;

  /// The phone that was called cannot be reached.
  String get linkUnreachable;

  /// What answered at an address is not this app.
  String get linkNotTradai;

  /// This phone could not start looking for others.
  String get linkCannotSearch;

  /// The link broke and did not come back.
  String get linkLost;

  /// The other phone no longer knows the conversation.
  String get linkRestarted;

  // The conversation screen.

  /// Tooltip of the button that swaps the two languages.
  String get swapLanguages;

  /// What a screen reader says of the packs button when [missing] packs
  /// are not installed.
  String languagePacksMissing(int missing);

  /// Tooltip that mutes the voice of [language] (its own name).
  String muteLanguage(String language);

  /// Tooltip that unmutes the voice of [language] (its own name).
  String unmuteLanguage(String language);

  /// Tooltip of the button that plays a translation again.
  String get playAgain;

  /// A turn whose translation failed, without a reason.
  String get translationFailed;

  // The microphone button, for screen readers.

  /// The button starts listening.
  String get micStart;

  /// The button waits for the models.
  String get micLoading;

  /// The button stops listening.
  String get micStop;

  /// The button ends what the person is saying.
  String get micFinish;

  /// The button stops the spoken translation.
  String get micStopSpeaking;

  // The two halves, the menu between them and how the app looks.

  /// What this person said is being spoken to the other one.
  String get partnerHears;

  /// The button between the two halves that opens the other screens.
  String get menu;

  /// In the menu, what the automatic mode is for.
  String get automaticSummary;

  /// In the menu, what linking two phones is for.
  String get linkSummary;

  /// What holding a text does, for screen readers.
  String get copyText;

  /// The text that was held is on the clipboard.
  String get copied;

  /// Heading of the settings of how the app looks.
  String get displaySection;

  /// The setting for the size of the conversation's text.
  String get textSizeTitle;

  /// The normal size, for a phone in the hand.
  String get textSizeNormal;

  /// The size between the normal and the largest one.
  String get textSizeLarge;

  /// The largest size, to read across a table.
  String get textSizeLargest;

  /// Shown in the size that is chosen: that of the newest translation.
  String get textSizeExample;

  /// The setting for light or dark colours.
  String get themeTitle;

  /// When light colours help.
  String get themeHint;

  /// The choice that follows the phone.
  String get themePhone;

  /// Always light colours.
  String get themeLight;

  /// Always dark colours.
  String get themeDark;

  // Settings.

  /// The setting for the language of the interface.
  String get interfaceLanguage;

  /// The choice that follows the language of the phone.
  String get phoneLanguage;

  /// Heading of the languages.
  String get languagesSection;

  /// Heading of the conversation settings.
  String get conversationSection;

  /// Heading of the recognition settings.
  String get recognitionSection;

  /// Heading of the information about the app.
  String get aboutSection;

  /// The language of the top half.
  String get topLanguage;

  /// The language of the bottom half.
  String get bottomLanguage;

  /// The setting for hands-free turn-taking.
  String get handsFree;

  /// What hands-free turn-taking does.
  String get handsFreeHint;

  /// The setting for the pause that ends an utterance.
  String get pauseTitle;

  /// What a longer pause is for.
  String get pauseHint;

  /// The shortest pause.
  String get pauseShort;

  /// The normal pause.
  String get pauseNormal;

  /// The longest pause.
  String get pauseLong;

  /// A length of time in seconds, such as 0.8 s.
  String seconds(double value);

  /// The setting for the gender of the voice.
  String get voiceTitle;

  /// Slovak has one voice only.
  String get voiceHint;

  /// The female voice.
  String get voiceFemale;

  /// The male voice.
  String get voiceMale;

  /// The setting for the speed of the speech.
  String get speechSpeed;

  /// A speed such as 1.0×.
  String speed(double value);

  /// The setting for the high-accuracy recognizer.
  String get nemotronTitle;

  /// Detail of the recognizer setting on a phone with [ramGb] of RAM that
  /// is in the high tier.
  String nemotronHigh(String ramGb);

  /// Detail of the recognizer setting on a phone with [ramGb] of RAM that
  /// is not in the high tier.
  String nemotronStandard(String ramGb);

  /// The licences page.
  String get licences;

  /// The address of the source code.
  String get sourceCode;

  /// The address was copied.
  String get addressCopied;

  // Language packs.

  /// Every pack the conversation needs is installed.
  String get readyOffline;

  /// A pack that only phones with 6 GB of RAM or more use.
  String get phonesWithSixGb;

  /// A pack is installed.
  String get installed;

  /// Title of the question that deletes the pack [title].
  String deleteTitle(String title);

  /// What deleting a pack gives back, [size].
  String deleteFrees(String size);

  /// Title of the warning before a large download on mobile data.
  String get largeDownloadTitle;

  /// Body of that warning; [size] is like "412 MB".
  String largeDownloadMetered(String size);

  /// Advice shown without asking when the phone cannot say what the network
  /// costs; [size] is like "412 MB".
  String largeDownloadUnknown(String size);

  /// Button that starts the large download despite the warning.
  String get downloadAnyway;

  /// Heading of the packs an earlier version of the app left on the phone.
  String get obsoleteTitle;

  /// What those packs are and why to delete them.
  String get obsoleteExplanation;

  /// Button that deletes every pack no longer used, which frees [size].
  String removeAllObsolete(String size);

  /// Title of the question that deletes every pack no longer used.
  String get removeAllObsoleteTitle;

  /// Heading of the help for a phone without internet.
  String get withoutInternet;

  /// The help for a phone without internet.
  String get withoutInternetBody;

  /// Button that imports packs from a folder.
  String get importFromFolder;

  /// [count] packs were imported.
  String importedPacks(int count);

  /// The import failed for [reason].
  String importFailed(String reason);

  /// The import has copied [size] so far.
  String copying(String size);

  // The download of the languages (packs screen).

  /// What a download is, before the first one.
  String get downloadOnce;

  /// Button that downloads what is missing, [size] in all.
  String downloadSize(String size);

  /// Button that goes on with an unfinished download; [size] is missing.
  String continueDownload(String size);

  /// Button that stops the download for now; what arrived is kept.
  String get pauseDownload;

  /// How much of the download arrived, such as "212 MB of 485 MB".
  String downloadedOf(String done, String total);

  /// The download takes about [minutes] more.
  String minutesLeft(int minutes);

  /// The download is nearly done.
  String get underMinuteLeft;

  /// The files that arrived are being checked or unpacked.
  String get preparingFiles;

  /// The connection dropped; the download goes on by itself.
  String get waitingForNetwork;

  /// The server is in trouble; the download tries again by itself.
  String get waitingForServer;

  /// A file arrived damaged and is fetched again.
  String get waitingDamaged;

  /// Button that tries again at once instead of waiting.
  String get tryNow;

  /// The download goes on when the person leaves the app.
  String get otherAppsMeanwhile;

  /// The download gave up: no usable answer from the server.
  String get failedServer;

  /// The download gave up: the server does not have a file.
  String get failedUnavailable;

  /// The download gave up: a file arrived damaged each time.
  String get failedDamaged;

  /// The storage of the phone filled up.
  String get failedNoSpace;

  /// The files could not be written on the phone.
  String get failedStorage;

  /// Title of the message that the phone lacks room for a download.
  String get noSpaceTitle;

  /// Body of that message: the download needs [needed] of free space and
  /// [missing] of it is not free.
  String noSpaceBody(String needed, String missing);

  /// Button that leaves the packs for the conversation, once all is there.
  String get startTalking;

  /// What a speech recognizer does, as the name of a pack.
  String get packListening;

  /// The name of a pack that speaks.
  String get packVoice;

  /// The packs that translate.
  String get packTranslation;

  /// The name of a pack that writes punctuation.
  String get packPunctuation;

  /// The name of the pack that notices that somebody speaks.
  String get packVoiceDetection;

  /// The name of the pack that finds out which language is spoken.
  String get packLanguageDetection;

  /// Heading of the packs that serve every language.
  String get packsForAll;

  /// Heading of the parts of the download, their sizes and names.
  String get details;

  /// What is under [details].
  String get detailsHint;

  /// [size] of a language are on this phone.
  String onThisPhone(String size);

  /// Nothing of a language is on this phone.
  String get notOnThisPhone;

  /// Title of the notification while a download runs.
  String get downloadingLanguages;

  /// Why an import failed: the folder has no packs.
  String get importNoPacks;

  /// Why an import failed: the phone cannot choose a folder.
  String get importNoPicker;

  // Linking two phones.

  /// Title of the screen where both people compare a number.
  String get checkNumber;

  /// Tooltip of the button that leaves the conversation.
  String get endConversation;

  /// Question before leaving the conversation.
  String get endConversationQuestion;

  /// The other phone [name] will be told this phone left.
  String partnerTold(String name);

  /// Button that stays in the conversation.
  String get stay;

  /// Button that ends the conversation.
  String get end;

  /// What the link is and how it works.
  String get linkIntro;

  /// The language of this phone's person.
  String get yourLanguage;

  /// Explains the name of this phone.
  String get nameHint;

  /// Heading of the list of the phones found.
  String get phonesNearby;

  /// Nothing was found yet.
  String get lookingForPhones;

  /// This phone is calling the other one.
  String get calling;

  /// The person of the other phone speaks [language] (its own name for it).
  String speaks(String language);

  /// The other phone shares the hotspot this phone is on.
  String get sharesHotspot;

  /// Title of the help for phones that do not find each other.
  String get notFindingTitle;

  /// The help for phones that do not find each other.
  String get notFindingBody;

  /// The addresses of this phone, [addresses] separated by commas.
  String thisPhone(String addresses);

  /// Label of the field for the address of the other phone.
  String get otherAddress;

  /// The address typed is not valid.
  String get addressInvalid;

  /// The phone [name] asks to connect.
  String wantsToConnect(String name);

  /// This phone asks the phone [name] to connect.
  String connectingTo(String name);

  /// Asks both people to compare the number.
  String get compareNumbers;

  /// Button that refuses an incoming connection.
  String get decline;

  /// Button that confirms the number is the same.
  String get sameNumber;

  /// This phone waits for the person of [name] to confirm.
  String waitingFor(String name);

  /// Why to refuse when the numbers differ; [button] is the label of the
  /// button to tap.
  String differentNumbers(String button);

  /// Download [size] of language packs to hear [from] in [to] (their own names).
  String linkPacksNeeded(String from, String to, String size);

  /// The link works.
  String get connected;

  /// The link is being restored.
  String get reconnecting;

  /// The link is gone.
  String get disconnected;

  /// The name of the output when the phone gives none.
  String get headphones;

  /// The translation plays in the headphones called [name].
  String headphonesPlaying(String name);

  /// The translation plays aloud.
  String get speakerPlaying;

  /// Tooltip of the button that stops the spoken translation.
  String get stopTranslation;

  /// The phone [name] left the conversation.
  String partnerLeft(String name);

  /// Button that looks for phones again.
  String get findPhones;

  // The automatic mode.

  /// The mode that finds out by itself which language is spoken.
  String get automaticMode;

  /// How the automatic mode works, before anybody spoke.
  String get automaticHint;

  /// Automatic mode: chooses the language that is spoken.
  String get spokenLanguage;

  /// Automatic mode: chooses the language it is translated into.
  String get translatedInto;

  /// Automatic mode: adds a language that is spoken.
  String get addLanguage;

  /// Automatic mode: stops translating what is said in [language].
  String removeLanguage(String language);

  /// Automatic mode: someone speaks [language].
  String hearingLanguage(String language);

  /// Automatic mode: someone spoke [language], which is not in the list.
  String otherLanguage(String language);
}
