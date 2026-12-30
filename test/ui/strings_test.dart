import 'dart:io';
import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/catalog/catalog.dart';
import 'package:tradai/core/storage/settings_store.dart';
import 'package:tradai/ui/strings/app_strings.dart';

/// A message and how to read it: [tokens] are the parts of the text that the
/// arguments of the call must show ('decimal' is 0.8 in the language's own
/// notation).
class _Message {
  const _Message(this.name, this.read, [this.tokens = const []]);

  final String name;
  final String Function(AppStrings) read;
  final List<String> tokens;
}

/// Every message of [AppStrings]. The test below fails when this list and
/// the class differ, so a new message cannot be left out.
final _messages = <_Message>[
  _Message('tap', (s) => s.tap),
  _Message('speakNow', (s) => s.speakNow),
  _Message('yourTurn', (s) => s.yourTurn),
  _Message('listening', (s) => s.listening),
  _Message('preparing', (s) => s.preparing),
  _Message('speaking', (s) => s.speaking),
  _Message('translating', (s) => s.translating),
  _Message('notHeard', (s) => s.notHeard),
  _Message('packsNeeded', (s) => s.packsNeeded),
  _Message('packsProblem', (s) => s.packsProblem),
  _Message('micProblem', (s) => s.micProblem),
  _Message('openPacks', (s) => s.openPacks),
  _Message('retry', (s) => s.retry),
  _Message('automaticMode', (s) => s.automaticMode),
  _Message('automaticHint', (s) => s.automaticHint),
  _Message('spokenLanguage', (s) => s.spokenLanguage),
  _Message('translatedInto', (s) => s.translatedInto),
  _Message('addLanguage', (s) => s.addLanguage),
  _Message('removeLanguage', (s) => s.removeLanguage('«0»'), ['«0»']),
  _Message('hearingLanguage', (s) => s.hearingLanguage('«0»'), ['«0»']),
  _Message('otherLanguage', (s) => s.otherLanguage('«0»'), ['«0»']),
  _Message('languagePacks', (s) => s.languagePacks),
  _Message('cancel', (s) => s.cancel),
  _Message('delete', (s) => s.delete),
  _Message('download', (s) => s.download),
  _Message('settings', (s) => s.settings),
  _Message('connectToPhone', (s) => s.connectToPhone),
  _Message('dismiss', (s) => s.dismiss),
  _Message('change', (s) => s.change),
  _Message('connect', (s) => s.connect),
  _Message('couldNotStart', (s) => s.couldNotStart),
  // What goes wrong in a conversation or a link.
  _Message('interruptedHint', (s) => s.interruptedHint),
  _Message('soundTaken', (s) => s.soundTaken),
  _Message('micBlocked', (s) => s.micBlocked),
  _Message('openSettings', (s) => s.openSettings),
  _Message('micFailed', (s) => s.micFailed),
  _Message('listeningFailed', (s) => s.listeningFailed),
  _Message('playbackFailed', (s) => s.playbackFailed),
  _Message('partnerLanguageUnknown', (s) => s.partnerLanguageUnknown),
  _Message('partnerCouldNotTranslate', (s) => s.partnerCouldNotTranslate),
  _Message('partnerLeftBefore', (s) => s.partnerLeftBefore),
  _Message('somethingWentWrong', (s) => s.somethingWentWrong),
  _Message('linkBusy', (s) => s.linkBusy),
  _Message('linkVersions', (s) => s.linkVersions),
  _Message('linkDeclined', (s) => s.linkDeclined),
  _Message('linkNoAnswer', (s) => s.linkNoAnswer),
  _Message('linkBroke', (s) => s.linkBroke),
  _Message('linkUnreachable', (s) => s.linkUnreachable),
  _Message('linkNotTradai', (s) => s.linkNotTradai),
  _Message('linkCannotSearch', (s) => s.linkCannotSearch),
  _Message('linkLost', (s) => s.linkLost),
  _Message('linkRestarted', (s) => s.linkRestarted),
  _Message('swapLanguages', (s) => s.swapLanguages),
  _Message('languagePacksMissing', (s) => s.languagePacksMissing(7), ['7']),
  _Message('muteLanguage', (s) => s.muteLanguage('«0»'), ['«0»']),
  _Message('unmuteLanguage', (s) => s.unmuteLanguage('«0»'), ['«0»']),
  _Message('playAgain', (s) => s.playAgain),
  _Message('translationFailed', (s) => s.translationFailed),
  _Message('micStart', (s) => s.micStart),
  _Message('micLoading', (s) => s.micLoading),
  _Message('micStop', (s) => s.micStop),
  _Message('micFinish', (s) => s.micFinish),
  _Message('micStopSpeaking', (s) => s.micStopSpeaking),
  _Message('partnerHears', (s) => s.partnerHears),
  _Message('menu', (s) => s.menu),
  _Message('automaticSummary', (s) => s.automaticSummary),
  _Message('linkSummary', (s) => s.linkSummary),
  _Message('copyText', (s) => s.copyText),
  _Message('copied', (s) => s.copied),
  _Message('displaySection', (s) => s.displaySection),
  _Message('textSizeTitle', (s) => s.textSizeTitle),
  _Message('textSizeNormal', (s) => s.textSizeNormal),
  _Message('textSizeLarge', (s) => s.textSizeLarge),
  _Message('textSizeLargest', (s) => s.textSizeLargest),
  _Message('textSizeExample', (s) => s.textSizeExample),
  _Message('themeTitle', (s) => s.themeTitle),
  _Message('themeHint', (s) => s.themeHint),
  _Message('themePhone', (s) => s.themePhone),
  _Message('themeLight', (s) => s.themeLight),
  _Message('themeDark', (s) => s.themeDark),
  _Message('interfaceLanguage', (s) => s.interfaceLanguage),
  _Message('phoneLanguage', (s) => s.phoneLanguage),
  _Message('languagesSection', (s) => s.languagesSection),
  _Message('conversationSection', (s) => s.conversationSection),
  _Message('recognitionSection', (s) => s.recognitionSection),
  _Message('aboutSection', (s) => s.aboutSection),
  _Message('topLanguage', (s) => s.topLanguage),
  _Message('bottomLanguage', (s) => s.bottomLanguage),
  _Message('handsFree', (s) => s.handsFree),
  _Message('handsFreeHint', (s) => s.handsFreeHint),
  _Message('pauseTitle', (s) => s.pauseTitle),
  _Message('pauseHint', (s) => s.pauseHint),
  _Message('pauseShort', (s) => s.pauseShort),
  _Message('pauseNormal', (s) => s.pauseNormal),
  _Message('pauseLong', (s) => s.pauseLong),
  _Message('seconds', (s) => s.seconds(0.8), ['decimal']),
  _Message('voiceTitle', (s) => s.voiceTitle),
  _Message('voiceHint', (s) => s.voiceHint),
  _Message('voiceFemale', (s) => s.voiceFemale),
  _Message('voiceMale', (s) => s.voiceMale),
  _Message('speechSpeed', (s) => s.speechSpeed),
  _Message('speed', (s) => s.speed(0.8), ['decimal']),
  _Message('nemotronTitle', (s) => s.nemotronTitle),
  _Message('nemotronHigh', (s) => s.nemotronHigh('«0»'), ['«0»']),
  _Message('nemotronStandard', (s) => s.nemotronStandard('«0»'), ['«0»']),
  _Message('licences', (s) => s.licences),
  _Message('sourceCode', (s) => s.sourceCode),
  _Message('addressCopied', (s) => s.addressCopied),
  _Message('readyOffline', (s) => s.readyOffline),
  _Message('phonesWithSixGb', (s) => s.phonesWithSixGb),
  _Message('installed', (s) => s.installed),
  _Message('deleteTitle', (s) => s.deleteTitle('«0»'), ['«0»']),
  _Message('deleteFrees', (s) => s.deleteFrees('«0»'), ['«0»']),
  _Message('largeDownloadTitle', (s) => s.largeDownloadTitle),
  _Message('largeDownloadMetered', (s) => s.largeDownloadMetered('«0»'), [
    '«0»',
  ]),
  _Message('largeDownloadUnknown', (s) => s.largeDownloadUnknown('«0»'), [
    '«0»',
  ]),
  _Message('downloadAnyway', (s) => s.downloadAnyway),
  _Message('obsoleteTitle', (s) => s.obsoleteTitle),
  _Message('obsoleteExplanation', (s) => s.obsoleteExplanation),
  _Message('removeAllObsolete', (s) => s.removeAllObsolete('«0»'), ['«0»']),
  _Message('removeAllObsoleteTitle', (s) => s.removeAllObsoleteTitle),
  _Message('withoutInternet', (s) => s.withoutInternet),
  _Message('withoutInternetBody', (s) => s.withoutInternetBody),
  _Message('importFromFolder', (s) => s.importFromFolder),
  _Message('importedPacks', (s) => s.importedPacks(7), ['7']),
  _Message('importFailed', (s) => s.importFailed('«0»'), ['«0»']),
  _Message('copying', (s) => s.copying('«0»'), ['«0»']),
  // The download of the languages (packs screen).
  _Message('downloadOnce', (s) => s.downloadOnce),
  _Message('downloadSize', (s) => s.downloadSize('«0»'), ['«0»']),
  _Message('continueDownload', (s) => s.continueDownload('«0»'), ['«0»']),
  _Message('pauseDownload', (s) => s.pauseDownload),
  _Message('downloadedOf', (s) => s.downloadedOf('«0»', '«1»'), ['«0»', '«1»']),
  _Message('minutesLeft', (s) => s.minutesLeft(7), ['7']),
  _Message('underMinuteLeft', (s) => s.underMinuteLeft),
  _Message('preparingFiles', (s) => s.preparingFiles),
  _Message('waitingForNetwork', (s) => s.waitingForNetwork),
  _Message('waitingForServer', (s) => s.waitingForServer),
  _Message('waitingDamaged', (s) => s.waitingDamaged),
  _Message('tryNow', (s) => s.tryNow),
  _Message('otherAppsMeanwhile', (s) => s.otherAppsMeanwhile),
  _Message('failedServer', (s) => s.failedServer),
  _Message('failedUnavailable', (s) => s.failedUnavailable),
  _Message('failedDamaged', (s) => s.failedDamaged),
  _Message('failedNoSpace', (s) => s.failedNoSpace),
  _Message('failedStorage', (s) => s.failedStorage),
  _Message('noSpaceTitle', (s) => s.noSpaceTitle),
  _Message('noSpaceBody', (s) => s.noSpaceBody('«0»', '«1»'), ['«0»', '«1»']),
  _Message('startTalking', (s) => s.startTalking),
  _Message('packListening', (s) => s.packListening),
  _Message('packVoice', (s) => s.packVoice),
  _Message('packTranslation', (s) => s.packTranslation),
  _Message('packPunctuation', (s) => s.packPunctuation),
  _Message('packVoiceDetection', (s) => s.packVoiceDetection),
  _Message('packLanguageDetection', (s) => s.packLanguageDetection),
  _Message('packsForAll', (s) => s.packsForAll),
  _Message('details', (s) => s.details),
  _Message('detailsHint', (s) => s.detailsHint),
  _Message('onThisPhone', (s) => s.onThisPhone('«0»'), ['«0»']),
  _Message('notOnThisPhone', (s) => s.notOnThisPhone),
  _Message('downloadingLanguages', (s) => s.downloadingLanguages),
  _Message('importNoPacks', (s) => s.importNoPacks),
  _Message('importNoPicker', (s) => s.importNoPicker),
  _Message('checkNumber', (s) => s.checkNumber),
  _Message('endConversation', (s) => s.endConversation),
  _Message('endConversationQuestion', (s) => s.endConversationQuestion),
  _Message('partnerTold', (s) => s.partnerTold('«0»'), ['«0»']),
  _Message('stay', (s) => s.stay),
  _Message('end', (s) => s.end),
  _Message('linkIntro', (s) => s.linkIntro),
  _Message('yourLanguage', (s) => s.yourLanguage),
  _Message('nameHint', (s) => s.nameHint),
  _Message('phonesNearby', (s) => s.phonesNearby),
  _Message('lookingForPhones', (s) => s.lookingForPhones),
  _Message('calling', (s) => s.calling),
  _Message('speaks', (s) => s.speaks('«0»'), ['«0»']),
  _Message('sharesHotspot', (s) => s.sharesHotspot),
  _Message('notFindingTitle', (s) => s.notFindingTitle),
  _Message('notFindingBody', (s) => s.notFindingBody),
  _Message('thisPhone', (s) => s.thisPhone('«0»'), ['«0»']),
  _Message('otherAddress', (s) => s.otherAddress),
  _Message('addressInvalid', (s) => s.addressInvalid),
  _Message('wantsToConnect', (s) => s.wantsToConnect('«0»'), ['«0»']),
  _Message('connectingTo', (s) => s.connectingTo('«0»'), ['«0»']),
  _Message('compareNumbers', (s) => s.compareNumbers),
  _Message('decline', (s) => s.decline),
  _Message('sameNumber', (s) => s.sameNumber),
  _Message('waitingFor', (s) => s.waitingFor('«0»'), ['«0»']),
  _Message('differentNumbers', (s) => s.differentNumbers('«0»'), ['«0»']),
  _Message('linkPacksNeeded', (s) => s.linkPacksNeeded('«0»', '«1»', '«2»'), [
    '«0»',
    '«1»',
    '«2»',
  ]),
  _Message('connected', (s) => s.connected),
  _Message('reconnecting', (s) => s.reconnecting),
  _Message('disconnected', (s) => s.disconnected),
  _Message('headphones', (s) => s.headphones),
  _Message('headphonesPlaying', (s) => s.headphonesPlaying('«0»'), ['«0»']),
  _Message('speakerPlaying', (s) => s.speakerPlaying),
  _Message('stopTranslation', (s) => s.stopTranslation),
  _Message('partnerLeft', (s) => s.partnerLeft('«0»'), ['«0»']),
  _Message('findPhones', (s) => s.findPhones),
];

void main() {
  final codes = [for (final l in Catalog.languages) l.code];

  test('the list of messages is the list of the abstract class', () {
    final source = File('lib/ui/strings/app_strings.dart').readAsStringSync();
    final declared =
        RegExp(
            r'^  String (?:get )?(\w+)',
            multiLine: true,
          ).allMatches(source).map((m) => m.group(1)!).toSet()
          ..removeAll({'languageName', 'decimal', 'decimalSeparator'});
    expect({for (final m in _messages) m.name}, declared);
  });

  test('every language of the catalog has its texts', () {
    final english = AppStrings.forLanguage('en');
    for (final code in codes) {
      final strings = AppStrings.forLanguage(code);
      if (code != 'en') expect(strings, isNot(same(english)), reason: code);
      expect(strings.languageNames.keys.toSet(), codes.toSet(), reason: code);
    }
  });

  for (final code in codes) {
    test('$code defines every message, with the same parts as English', () {
      final strings = AppStrings.forLanguage(code);
      for (final message in _messages) {
        final text = message.read(strings);
        expect(text.trim(), isNotEmpty, reason: '$code ${message.name}');
        expect(text, isNot(contains(r'$')), reason: '$code ${message.name}');
        for (final token in message.tokens) {
          final shown = token == 'decimal' ? strings.decimal(0.8) : token;
          expect(text, contains(shown), reason: '$code ${message.name}');
        }
      }
    });
  }

  test('the language names are not empty and differ within a language', () {
    for (final code in codes) {
      final names = AppStrings.forLanguage(code).languageNames.values;
      expect(names.every((n) => n.isNotEmpty), isTrue, reason: code);
      expect(names.toSet().length, names.length, reason: code);
    }
  });

  test('a language the app lacks has no name and keeps its code', () {
    expect(AppStrings.forLanguage('es').languageName('xx'), 'xx');
    expect(AppStrings.forLanguage('es').languageName('en'), 'inglés');
  });

  test('the panel hints are the ones the panels always showed', () {
    expect(AppStrings.forLanguage('de').tap, 'Zum Sprechen tippen');
    expect(AppStrings.forLanguage('fr').notHeard, startsWith("Je n'ai pas"));
    expect(AppStrings.forLanguage('sk').yourTurn, 'Ste na rade: hovorte');
    expect(AppStrings.forLanguage('ca').openPacks, "Paquets d'idioma");
  });

  test('unknown language codes use English', () {
    expect(AppStrings.forLanguage('xx').tap, 'Tap to speak');
    expect(AppStrings.forLanguage('').tap, 'Tap to speak');
  });

  test('numbers use the decimal separator of the language', () {
    expect(AppStrings.forLanguage('en').speed(1.5), '1.5×');
    expect(AppStrings.forLanguage('es').speed(1.5), '1,5×');
    expect(AppStrings.forLanguage('sk').seconds(0.8), '0,8 s');
  });

  group('resolveInterfaceLanguage', () {
    test('follows the phone when it speaks a language of the app', () {
      for (final code in codes) {
        expect(
          resolveInterfaceLanguage(phoneInterfaceLanguage, Locale(code)),
          code,
        );
      }
      expect(
        resolveInterfaceLanguage(
          phoneInterfaceLanguage,
          const Locale('de', 'AT'),
        ),
        'de',
      );
      expect(
        resolveInterfaceLanguage(
          phoneInterfaceLanguage,
          const Locale.fromSubtags(
            languageCode: 'ca',
            countryCode: 'ES',
            scriptCode: 'Latn',
          ),
        ),
        'ca',
      );
    });

    test('falls back to English for any other language', () {
      for (final tag in ['ja', 'pt', 'pl', 'zh', 'und']) {
        expect(
          resolveInterfaceLanguage(phoneInterfaceLanguage, Locale(tag)),
          'en',
          reason: tag,
        );
      }
    });

    test('a language chosen in the settings wins over the phone', () {
      expect(resolveInterfaceLanguage('sk', const Locale('fr')), 'sk');
      expect(resolveInterfaceLanguage('en', const Locale('es')), 'en');
    });

    test('a setting that names no language follows the phone', () {
      expect(resolveInterfaceLanguage('xx', const Locale('fr')), 'fr');
      expect(resolveInterfaceLanguage('xx', const Locale('ja')), 'en');
    });
  });
}
