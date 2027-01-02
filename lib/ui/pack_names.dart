/// The packs in plain words: what each one does and which language it is
/// for, in the language of the interface. The titles in the catalog are
/// English and name models (decision 0048).
library;

import 'package:material_ui/material_ui.dart';

import '../catalog/catalog.dart';
import 'strings/app_strings.dart';

/// The size of [bytes] in megabytes, rounded up, for display.
String megabytes(int bytes) => '${(bytes / 1000000).ceil()} MB';

/// The name of the language [code] at the start of a line. Many languages
/// write the names of languages with a small letter.
String languageTitle(AppStrings strings, String code) {
  final name = strings.languageName(code);
  return name.isEmpty ? name : name[0].toUpperCase() + name.substring(1);
}

/// The language [pack] belongs to, or null for one that serves them all.
///
/// A translation belongs to the language that is not English; one between two
/// such languages to the one it translates from. So deleting everything of a
/// language never leaves another one without its way to and from English.
String? languageOfPack(ModelPack pack) {
  final id = pack.id;
  switch (pack.kind) {
    case PackKind.asr:
      final languages = Catalog.recognizers[id]!.languages;
      return languages.length == 1 ? languages.single : null;
    case PackKind.voice:
      return Catalog.voices[id]!.language;
    case PackKind.translation:
      final model = _translation(id);
      return model.from == pivotLanguage ? model.to : model.from;
    case PackKind.punctuation:
      return Catalog.languages
          .where((l) => l.punctuationPackId == id)
          .map((l) => l.code)
          .singleOrNull;
    case PackKind.vad || PackKind.languageId:
      return null;
  }
}

TranslationModel _translation(String packId) =>
    Catalog.translations.values.firstWhere((m) => m.packId == packId);

/// What [pack] does, such as "Listening" or "Spanish → English". A recognizer
/// shared by two or three languages (decision 0060) stands under none of them,
/// so its name says which.
String packName(AppStrings strings, ModelPack pack) {
  switch (pack.kind) {
    case PackKind.asr:
      final languages = Catalog.recognizers[pack.id]!.languages;
      return languages.length == 1 || languages.length > 3
          ? strings.packListening
          : '${strings.packListening}: '
                '${languages.map((l) => languageTitle(strings, l)).join(', ')}';
    case PackKind.voice:
      final language = Catalog.language(Catalog.voices[pack.id]!.language);
      final female = language.femaleVoicePackId == pack.id;
      final male = language.maleVoicePackId == pack.id;
      return female == male
          ? strings.packVoice
          : '${strings.packVoice}: '
                '${female ? strings.voiceFemale : strings.voiceMale}';
    case PackKind.translation:
      final model = _translation(pack.id);
      return '${languageTitle(strings, model.from)} → '
          '${languageTitle(strings, model.to)}';
    case PackKind.punctuation:
      return strings.packPunctuation;
    case PackKind.vad:
      return strings.packVoiceDetection;
    case PackKind.languageId:
      return strings.packLanguageDetection;
  }
}

/// The picture of what a pack of [kind] does.
IconData packIcon(PackKind kind) => switch (kind) {
  PackKind.vad => Icons.graphic_eq,
  PackKind.asr => Icons.mic_none,
  PackKind.translation => Icons.translate,
  PackKind.voice => Icons.record_voice_over_outlined,
  PackKind.punctuation => Icons.short_text,
  PackKind.languageId => Icons.hearing,
};

/// One line of what a download brings: a language and what the phone can do
/// in it, or the translation.
class PackPart {
  /// Creates the part.
  const PackPart(this.icon, this.title, this.detail, this.packs);

  /// The picture of the part.
  final IconData icon;

  /// The language, or "Translation".
  final String title;

  /// What it can do: listening, voice; null for the translation.
  final String? detail;

  /// The packs behind it.
  final List<ModelPack> packs;
}

/// Sums up [packs] as one part for each of the [languages] (in their order)
/// and one for the translation, which also stands for the small packs every
/// conversation needs. [heard] are the languages spoken to this phone: a
/// recognizer for many languages counts for those only.
List<PackPart> packParts(
  AppStrings strings,
  List<ModelPack> packs, {
  required Iterable<String> languages,
  required Set<String> heard,
}) {
  final parts = <PackPart>[];
  final rest = {...packs};
  for (final code in {...languages}) {
    final listening = [
      for (final p in packs)
        if (p.kind == PackKind.asr &&
            heard.contains(code) &&
            Catalog.recognizers[p.id]!.languages.contains(code))
          p,
    ];
    final voices = [
      for (final p in packs)
        if (p.kind == PackKind.voice && languageOfPack(p) == code) p,
    ];
    final punctuation = [
      for (final p in packs)
        if (p.kind == PackKind.punctuation && languageOfPack(p) == code) p,
    ];
    if (listening.isEmpty && voices.isEmpty) continue;
    final own = [...listening, ...punctuation, ...voices];
    rest.removeAll(own);
    parts.add(
      PackPart(
        packIcon(PackKind.voice),
        languageTitle(strings, code),
        [
          if (listening.isNotEmpty) strings.packListening,
          if (voices.isNotEmpty) strings.packVoice,
        ].join(' · '),
        own,
      ),
    );
  }
  if (rest.isNotEmpty) {
    parts.add(
      PackPart(packIcon(PackKind.translation), strings.packTranslation, null, [
        ...rest,
      ]),
    );
  }
  return parts;
}
