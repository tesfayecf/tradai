/// The fixed catalog of languages and downloadable model packs.
///
/// Every URL, file name and size here was checked against the published
/// archives (see `_agents/workflows/add-a-language.md` before changing it).
/// Paths inside a pack are relative to the pack's install folder.
library;

import 'language_mapping.dart';

export 'language_mapping.dart';

/// What a pack provides to the pipeline.
enum PackKind {
  /// Voice activity detection.
  vad,

  /// Streaming speech recognition.
  asr,

  /// One translation direction.
  translation,

  /// Speech synthesis voice.
  voice,

  /// Punctuation and capitals for the text of a recognizer that writes
  /// neither.
  punctuation,

  /// Spoken language identification, for the automatic mode.
  languageId,
}

/// Where the bytes of a pack come from.
sealed class PackSource {
  const PackSource({required this.url, required this.bytes});

  /// Download URL (HTTPS, may redirect).
  final String url;

  /// Exact download size in bytes, used for progress and verification.
  final int bytes;
}

/// A `.tar.bz2` archive whose single top-level folder is stripped on
/// extraction, so its files land directly in the pack folder.
final class ArchiveSource extends PackSource {
  const ArchiveSource({
    required super.url,
    required super.bytes,
    required this.topDir,
    this.skipPrefixes = const [],
  });

  /// Top-level folder inside the archive (without trailing slash).
  final String topDir;

  /// Paths (relative to [topDir]) that are not extracted, such as the
  /// espeak-ng data the phonemizer package already ships.
  final List<String> skipPrefixes;
}

/// A single file saved at [path] inside the pack folder.
final class FileSource extends PackSource {
  const FileSource({
    required super.url,
    required super.bytes,
    required this.path,
  });

  /// Destination path relative to the pack folder.
  final String path;
}

/// A downloadable unit, installed into its own folder named [id].
class ModelPack {
  const ModelPack({
    required this.id,
    required this.kind,
    required this.title,
    required this.sources,
    required this.memoryBytes,
    required this.licence,
    required this.source,
    this.highTierOnly = false,
  });

  /// Stable identifier, also the folder name.
  final String id;

  /// What the pack provides.
  final PackKind kind;

  /// Human-readable title for the packs screen.
  final String title;

  /// Files to download.
  final List<PackSource> sources;

  /// Approximate memory once loaded (sum of its model files), used by the
  /// model cache budget.
  final int memoryBytes;

  /// Licence and attribution shown in the licences screen.
  final String licence;

  /// The page the model and its licence come from (its model card or
  /// repository), shown with [licence] in the licences screen (decision 0027).
  final String source;

  /// Offered only on devices of the high tier.
  final bool highTierOnly;

  /// Total download size in bytes.
  int get downloadBytes => sources.fold(0, (sum, s) => sum + s.bytes);
}

/// Silero VAD model files inside its pack.
class VadModel {
  const VadModel({required this.packId, required this.model});

  /// Pack holding the model.
  final String packId;

  /// Model file.
  final String model;
}

/// How a recognizer is run.
enum AsrKind {
  /// A sherpa-onnx streaming transducer (encoder, decoder and joiner): it
  /// decodes while the audio arrives.
  streamingTransducer,

  /// A NeMo transducer (encoder, decoder and joiner) run by the sherpa-onnx
  /// offline recognizer: it decodes the whole utterance buffered so far each
  /// time.
  offlineNemoTransducer,

  /// TinyASR, by its own library (`lib/core/tinyasr/`): it decodes the whole
  /// utterance buffered so far each time, in the language it is told.
  tinyAsr,
}

/// A speech recognizer inside its pack.
class AsrModel {
  /// A streaming transducer.
  const AsrModel({
    required this.packId,
    required this.encoder,
    required this.decoder,
    required this.joiner,
    required this.tokens,
    required this.languages,
    this.languageOptions = const {},
    this.beamSearch = true,
  }) : kind = AsrKind.streamingTransducer,
       detector = null,
       captionShare = null,
       windowed = false;

  /// An offline NeMo transducer, which takes no language option.
  const AsrModel.nemoTransducer({
    required this.packId,
    required this.encoder,
    required this.decoder,
    required this.joiner,
    required this.tokens,
    required this.languages,
    this.captionShare = 1 / 6,
    this.windowed = false,
  }) : kind = AsrKind.offlineNemoTransducer,
       detector = null,
       languageOptions = const {},
       beamSearch = false;

  /// A TinyASR model: one file, [model], and the voice detector it finds the
  /// speech with. It is told which of [languages] is spoken (decision 0060).
  const AsrModel.tinyAsr({
    required this.packId,
    required String model,
    required String this.detector,
    required this.languages,
    this.captionShare = 1 / 6,
    this.windowed = false,
  }) : kind = AsrKind.tinyAsr,
       encoder = model,
       decoder = '',
       joiner = '',
       tokens = '',
       languageOptions = const {},
       beamSearch = false;

  /// Pack holding the model.
  final String packId;

  /// How the model is run.
  final AsrKind kind;

  /// Encoder file; for TinyASR the file that holds the whole model.
  final String encoder;

  /// Decoder file; empty for TinyASR.
  final String decoder;

  /// Joiner file; empty for TinyASR.
  final String joiner;

  /// Token table; empty for TinyASR.
  final String tokens;

  /// TinyASR's voice detector file; null for the other models.
  final String? detector;

  /// Languages this recognizer understands.
  final Set<String> languages;

  /// For multilingual streaming models: value of the per-stream `language`
  /// option for each language code. Empty for the other models.
  final Map<String, String> languageOptions;

  /// For a streaming model: whether it decodes with a beam of 8 hypotheses
  /// instead of greedy search (decision 0017). Nemotron does not: the beam made
  /// its final texts lose their last words about four times as often (28 of 160
  /// synthesized sentences against 7).
  final bool beamSearch;

  /// For an offline model: the most time its live captions may take, as a
  /// fraction of the audio heard so far in the utterance. Each caption decodes
  /// the buffer again, so this trades how often captions come (and how soon
  /// the first does) against the work done while someone speaks. Null for a
  /// streaming model.
  final double? captionShare;

  /// Whether an offline model decodes long utterances in windows, committing
  /// the text that has had enough audio after it, so that the work after the
  /// speech ends stays bounded (decision 0021). Only for a model whose word
  /// errors with windows were measured: English loses none, Spanish, French
  /// and German 0.1 to 0.3 points (decision 0032), Catalan too many.
  final bool windowed;

  /// Whether one streaming model serves several languages and so needs the
  /// `language` option. The offline NeMo transducer takes none.
  bool get isMultilingual =>
      kind == AsrKind.streamingTransducer && languages.length > 1;

  /// Every file of the model, relative to the pack folder.
  List<String> get files => switch (detector) {
    final detector? => [encoder, detector],
    null => [encoder, decoder, joiner, tokens],
  };
}

/// Whether a voice sounds female or male.
///
/// Piper's model cards do not say; the assignment of every voice was checked
/// by measuring the median pitch of its speech (see decision 0023).
enum VoiceGender {
  /// A female voice.
  female,

  /// A male voice.
  male,
}

/// A Piper VITS voice inside its pack.
class VoiceModel {
  const VoiceModel({
    required this.packId,
    required this.model,
    required this.modelConfig,
    required this.tokens,
    required this.language,
    required this.espeakVoice,
  });

  /// Pack holding the voice.
  final String packId;

  /// VITS model file.
  final String model;

  /// Piper's `.onnx.json` (sample rate and espeak-ng voice).
  final String modelConfig;

  /// Token table.
  final String tokens;

  /// Language the voice speaks.
  final String language;

  /// espeak-ng voice used to phonemize text; the value in [modelConfig]
  /// takes precedence when present.
  final String espeakVoice;
}

/// One Opus-MT translation direction inside its pack.
class TranslationModel {
  const TranslationModel({
    required this.packId,
    required this.from,
    required this.to,
  });

  /// Pack holding the model.
  final String packId;

  /// Source language.
  final String from;

  /// Target language.
  final String to;
}

/// A language offered in the app.
class Language {
  const Language({
    required this.code,
    required this.englishName,
    required this.nativeName,
    required this.asrPackId,
    this.femaleVoicePackId,
    this.maleVoicePackId,
    this.femaleSpeaker = 0,
    this.maleSpeaker = 0,
    this.punctuationPackId,
  }) : assert(
         femaleVoicePackId != null || maleVoicePackId != null,
         'a language needs a voice',
       );

  /// ISO 639-1 code.
  final String code;

  /// Name in English.
  final String englishName;

  /// Name in the language itself.
  final String nativeName;

  /// Recognizer pack used on the standard tier.
  final String asrPackId;

  /// Pack of the female voice; null when the language has none (Russian).
  final String? femaleVoicePackId;

  /// Pack of the male voice; null when the language has none (Slovak,
  /// Italian, Ukrainian).
  final String? maleVoicePackId;

  /// Speaker of the female voice inside its pack (0 unless the pack holds
  /// several speakers).
  final int femaleSpeaker;

  /// Speaker of the male voice inside its pack.
  final int maleSpeaker;

  /// Whether the language has a voice of [gender].
  bool hasVoice(VoiceGender gender) =>
      (gender == VoiceGender.female ? femaleVoicePackId : maleVoicePackId) !=
      null;

  /// The voice pack for [gender]; the other one when the language has no
  /// voice of [gender].
  String voicePackIdFor(VoiceGender gender) => gender == VoiceGender.male
      ? (maleVoicePackId ?? femaleVoicePackId!)
      : (femaleVoicePackId ?? maleVoicePackId!);

  /// The speaker inside [voicePackIdFor] for [gender].
  int speakerFor(VoiceGender gender) {
    final male = gender == VoiceGender.male
        ? maleVoicePackId != null
        : femaleVoicePackId == null;
    return male ? maleSpeaker : femaleSpeaker;
  }

  /// Pack of the punctuation model run on the recognized text, for a language
  /// whose recognizer writes lower-case text without punctuation; null for
  /// the others.
  final String? punctuationPackId;
}

const _sherpaAsr =
    'https://github.com/k2-fsa/sherpa-onnx/releases/download/asr-models';
const _sherpaTts =
    'https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models';

/// GitHub release holding our own Opus-MT ONNX exports, one asset per file
/// named `opus-mt-<from>-<to>.<file>` (see DEVELOP.md, "Exporting translation
/// models").
const _ownModels =
    'https://github.com/tesfayecf/tradai/releases/download/models-2';

/// The release of the exports added with Italian, Dutch, Russian and
/// Ukrainian, in the same layout: the tiny models of French, German, Italian,
/// Dutch and Russian, Ukrainian's base models and the direct pairs
/// (decision 0033).
const _ownModels3 =
    'https://github.com/tesfayecf/tradai/releases/download/models-3';

/// The release of the base models without the rows of their word tables that
/// their two languages never use, which made them a third smaller without
/// changing a translation (decision 0040). They have a word list for each
/// language: `vocab.json` and `target_vocab.json`.
const _ownModels5 =
    'https://github.com/tesfayecf/tradai/releases/download/models-5';

/// The release of the translation models trained further since `models-5`, in
/// the same layout (decision 0043).
const _ownModels6 =
    'https://github.com/tesfayecf/tradai/releases/download/models-6';

/// GitHub release holding our export of the punctuation model, one asset per
/// file named `punct-romance.<file>` (see DEVELOP.md, "Exporting the
/// punctuation model").
const _ownPunctuation =
    'https://github.com/tesfayecf/tradai/releases/download/punct-1';

/// GitHub releases holding our own speech recognizer exports, one asset per
/// file named `asr-<language>.<file>` (see DEVELOP.md, "Exporting the
/// recognizers"): Catalan in `asr-1`, French in `asr-2`, and in `asr-4` the
/// encoders quantized again with their depthwise convolutions in float
/// (English, French and Catalan, decision 0035) with the rest of the English
/// model. `asr-3` and `asr-5` hold recognizers no longer in the catalog.
const _ownAsr = 'https://github.com/tesfayecf/tradai/releases/download/asr-1';
const _ownAsr2 = 'https://github.com/tesfayecf/tradai/releases/download/asr-2';
const _ownAsr4 = 'https://github.com/tesfayecf/tradai/releases/download/asr-4';

/// The release of the recognizers this project trained further, in the same
/// layout, with people talking behind the speaker (decision 0044): Italian
/// and Dutch are in use.
const _ownAsr6 = 'https://github.com/tesfayecf/tradai/releases/download/asr-6';

/// The release of the German recognizer trained in the same way (decision
/// 0055).
const _ownAsr7 = 'https://github.com/tesfayecf/tradai/releases/download/asr-7';

/// The models of TinyASR, in its repository at the commit whose source
/// `tool/tinyasr/build.sh` builds (decision 0060).
const _tinyAsrModels =
    'https://raw.githubusercontent.com/dkaraush/tinyasr/'
    'c2e03f26442ab2e4b9e14c3919a85eede2f86d84/models';

/// GitHub release holding our language identifier, trained further by this
/// project (decision 0038), one asset per file named `lang-id.<file>` (see
/// DEVELOP.md, "Exporting the language identifier").
const _ownLanguageId =
    'https://github.com/tesfayecf/tradai/releases/download/lang-2';

/// GitHub release holding our exports of the Piper voices retrained by the
/// Piper project (decision 0026), one asset per file named
/// `voice-<voice>.<file>` (see DEVELOP.md, "Exporting the voices").
const _ownVoices =
    'https://github.com/tesfayecf/tradai/releases/download/voices-1';

/// The release of the voices of Italian, Dutch, Russian and Ukrainian, in
/// the same layout (decision 0033).
const _ownVoices2 =
    'https://github.com/tesfayecf/tradai/releases/download/voices-2';

/// Where the Opus-MT models come from: the Helsinki-NLP model cards.
const _helsinki = 'https://huggingface.co/Helsinki-NLP';

/// Where the Piper voices come from, one folder per voice; the retrained ones
/// at the commit `tool/piper/export_voice.py` reads.
const _piperVoices = 'https://huggingface.co/rhasspy/piper-voices/tree';
const _piperVoicesRevision = 'a71e68ee0ba811eb9dccd018bcc7c824aaf3ac3e';

/// The folder of a Piper voice in `rhasspy/piper-voices`, from its file stem
/// such as `ca_ES-upc_ona-x_low`.
String _piperVoicePage(String stem, {String revision = 'main'}) {
  final [locale, name, quality] = stem.split('-');
  return '$_piperVoices/$revision/${locale.split('_').first}/$locale/$name/'
      '$quality';
}

/// The licences the model packs name, each with the address of its text, for
/// the licences screen (decision 0027). A pack's licence string names them
/// as written here.
const licenceLinks = {
  'CC BY 4.0': 'https://creativecommons.org/licenses/by/4.0/',
  'CC BY 3.0': 'https://creativecommons.org/licenses/by/3.0/',
  'CC BY-SA 4.0': 'https://creativecommons.org/licenses/by-sa/4.0/',
  'CC BY-SA 3.0 ES': 'https://creativecommons.org/licenses/by-sa/3.0/es/',
  'CC0': 'https://creativecommons.org/publicdomain/zero/1.0/',
  'Apache-2.0': 'https://www.apache.org/licenses/LICENSE-2.0',
  'MIT': 'https://opensource.org/license/mit',
  'OpenMDW-1.1': 'https://openmdw.ai/license/1-1/',
};

/// Language code of the pivot language for translation.
const pivotLanguage = 'en';

/// Pack id of the voice activity detector.
const vadPackId = 'vad-silero-v5';

/// Pack id of the multilingual high-tier recognizer.
const nemotronPackId = 'asr-nemotron-3.5-streaming';

/// Pack id of the offline Catalan recognizer.
const catalanAsrPackId = 'asr-ca';

/// Pack id of the spoken language identifier of the automatic mode. The files
/// of `lang-id`, before it was trained further, have the same sizes, so only
/// a new id makes a phone download the new ones (decision 0038).
const languageIdPackId = 'lang-id-2';

/// Pack id of the Romance punctuation model.
const punctuationPackId = 'punct-romance';

/// Pack id of the offline English recognizer.
const englishAsrPackId = 'asr-en-2';

/// Pack ids of the recognizers run by TinyASR (decision 0060). Russian and
/// Ukrainian share one model.
const slovakAsrPackId = 'asr-tiny-sk';
const russianUkrainianAsrPackId = 'asr-tiny-ru-uk';

/// Pack id of the offline Spanish recognizer (decision 0032).
const spanishAsrPackId = 'asr-es-3';

/// Pack id of the offline French recognizer, our own export (decision 0032).
const frenchAsrPackId = 'asr-fr-2';

/// Pack id of the offline German recognizer (decision 0032).
const germanAsrPackId = 'asr-de-3';

/// The languages whose recognizer is NVIDIA's FastConformer exported by this
/// project (decision 0033); the pack of each is [fastConformerPackId].
const fastConformerLanguages = ['de', 'es', 'it', 'nl'];

/// Those of [fastConformerLanguages] whose recognizer this project trained
/// further, with the number their pack id ends in: 3 for the second round
/// (decision 0044), which replaced the first (decision 0041). Their files have
/// the sizes of the ones they replace, and an update keeps a file whose size
/// did not change, so each round has ids of its own.
const retrainedAsrLanguages = {'de': 3, 'es': 3, 'it': 3, 'nl': 3};

/// Those trained with clips of VoxPopuli too, which the original model wrote
/// down, so that it does not forget them (decision 0055); in the release
/// `asr-7`.
const _rehearsedAsrLanguages = {'de', 'es'};

/// Pack id of the recognizer of one of [fastConformerLanguages].
String fastConformerPackId(String code) =>
    switch (retrainedAsrLanguages[code]) {
      final round? => 'asr-$code-$round',
      null => 'asr-$code',
    };

/// Pack id of the translation direction [from] → [to].
String translationPackId(String from, String to) =>
    'mt-$from-$to${_retrainedTranslations.contains('$from-$to') ? '-2' : ''}';

/// The directions whose model was trained further after its release and kept
/// the size of a large file. An update keeps the files whose size did not
/// change, so under the old id a phone would keep old weights: all of them, or
/// for German the old encoder beside a new decoder (decisions 0043 and 0045).
const _retrainedTranslations = {'en-es', 'es-en', 'en-de', 'de-en'};

/// The catalog of languages and packs.
class Catalog {
  Catalog._();

  /// Languages, in display order.
  static const List<Language> languages = [
    Language(
      code: 'en',
      englishName: 'English',
      nativeName: 'English',
      asrPackId: englishAsrPackId,
      femaleVoicePackId: 'voice-en-3',
      maleVoicePackId: 'voice-en-male-2',
    ),
    Language(
      code: 'es',
      englishName: 'Spanish',
      nativeName: 'Español',
      asrPackId: spanishAsrPackId,
      femaleVoicePackId: 'voice-es-3',
      maleVoicePackId: 'voice-es-3',
      femaleSpeaker: 1,
      maleSpeaker: 0,
    ),
    Language(
      code: 'fr',
      englishName: 'French',
      nativeName: 'Français',
      asrPackId: frenchAsrPackId,
      femaleVoicePackId: 'voice-fr-2',
      maleVoicePackId: 'voice-fr-male-2',
      maleSpeaker: 1,
    ),
    Language(
      code: 'de',
      englishName: 'German',
      nativeName: 'Deutsch',
      asrPackId: germanAsrPackId,
      femaleVoicePackId: 'voice-de-female-2',
      maleVoicePackId: 'voice-de-2',
    ),
    Language(
      code: 'ca',
      englishName: 'Catalan',
      nativeName: 'Català',
      asrPackId: catalanAsrPackId,
      femaleVoicePackId: 'voice-ca-3',
      maleVoicePackId: 'voice-ca-male',
      punctuationPackId: punctuationPackId,
    ),
    Language(
      code: 'sk',
      englishName: 'Slovak',
      nativeName: 'Slovenčina',
      asrPackId: slovakAsrPackId,
      femaleVoicePackId: 'voice-sk-2',
    ),
    Language(
      code: 'it',
      englishName: 'Italian',
      nativeName: 'Italiano',
      asrPackId: 'asr-it-3',
      femaleVoicePackId: 'voice-it',
    ),
    Language(
      code: 'nl',
      englishName: 'Dutch',
      nativeName: 'Nederlands',
      asrPackId: 'asr-nl-3',
      femaleVoicePackId: 'voice-nl',
      maleVoicePackId: 'voice-nl-male',
    ),
    Language(
      code: 'ru',
      englishName: 'Russian',
      nativeName: 'Русский',
      asrPackId: russianUkrainianAsrPackId,
      maleVoicePackId: 'voice-ru-male',
    ),
    Language(
      code: 'uk',
      englishName: 'Ukrainian',
      nativeName: 'Українська',
      asrPackId: russianUkrainianAsrPackId,
      femaleVoicePackId: 'voice-uk',
    ),
  ];

  /// The voice activity detector.
  static const VadModel vad = VadModel(
    packId: vadPackId,
    model: 'silero_vad_v5.onnx',
  );

  /// Recognizers by pack id.
  static final Map<String, AsrModel> recognizers = {
    englishAsrPackId: AsrModel.nemoTransducer(
      packId: englishAsrPackId,
      encoder: 'encoder.int8.onnx',
      decoder: 'decoder.int8.onnx',
      joiner: 'joiner.int8.onnx',
      tokens: 'tokens.txt',
      languages: {'en'},
      windowed: true,
    ),
    frenchAsrPackId: AsrModel.nemoTransducer(
      packId: frenchAsrPackId,
      encoder: 'encoder.int8.onnx',
      decoder: 'decoder.int8.onnx',
      joiner: 'joiner.int8.onnx',
      tokens: 'tokens.txt',
      languages: {'fr'},
      windowed: true,
    ),
    for (final code in fastConformerLanguages)
      fastConformerPackId(code): AsrModel.nemoTransducer(
        packId: fastConformerPackId(code),
        encoder: 'encoder.int8.onnx',
        decoder: 'decoder.int8.onnx',
        joiner: 'joiner.int8.onnx',
        tokens: 'tokens.txt',
        languages: {code},
        windowed: true,
      ),
    for (final (id, model, languages) in [
      (russianUkrainianAsrPackId, 'en-ru-uk', {'ru', 'uk'}),
      (slovakAsrPackId, 'pl-cs-sk', {'sk'}),
    ])
      id: AsrModel.tinyAsr(
        packId: id,
        model: '$model.tzf.gz',
        detector: _tinyAsrDetector,
        languages: languages,
        windowed: true,
      ),
    nemotronPackId: AsrModel(
      packId: nemotronPackId,
      encoder: 'encoder.int8.onnx',
      decoder: 'decoder.int8.onnx',
      joiner: 'joiner.int8.onnx',
      tokens: 'tokens.txt',
      // Nemotron also knows Slovak, Russian and Ukrainian, but makes more
      // errors on them than their own recognizers (decisions 0014, 0033 and
      // 0060), so it is not offered for them.
      languages: {'en', 'es', 'fr', 'de', 'it', 'nl'},
      languageOptions: {
        for (final code in ['en', 'es', 'fr', 'de', 'it', 'nl']) code: code,
      },
      beamSearch: false,
    ),
    catalanAsrPackId: AsrModel.nemoTransducer(
      packId: catalanAsrPackId,
      encoder: 'encoder.int8.onnx',
      decoder: 'decoder.int8.onnx',
      joiner: 'joiner.int8.onnx',
      tokens: 'tokens.txt',
      languages: {'ca'},
      captionShare: 1 / 10,
    ),
  };

  /// Voices by pack id.
  static const Map<String, VoiceModel> voices = {
    'voice-en-3': VoiceModel(
      packId: 'voice-en-3',
      model: 'en_US-ljspeech-medium.onnx',
      modelConfig: 'en_US-ljspeech-medium.onnx.json',
      tokens: 'tokens.txt',
      language: 'en',
      espeakVoice: 'en-us',
    ),
    'voice-en-male-2': VoiceModel(
      packId: 'voice-en-male-2',
      model: 'en_US-john-medium.onnx',
      modelConfig: 'en_US-john-medium.onnx.json',
      tokens: 'tokens.txt',
      language: 'en',
      espeakVoice: 'en-us',
    ),
    'voice-es-3': VoiceModel(
      packId: 'voice-es-3',
      model: 'es_ES-sharvard-medium.onnx',
      modelConfig: 'es_ES-sharvard-medium.onnx.json',
      tokens: 'tokens.txt',
      language: 'es',
      espeakVoice: 'es',
    ),
    'voice-fr-2': VoiceModel(
      packId: 'voice-fr-2',
      model: 'fr_FR-siwis-medium.onnx',
      modelConfig: 'fr_FR-siwis-medium.onnx.json',
      tokens: 'tokens.txt',
      language: 'fr',
      espeakVoice: 'fr',
    ),
    'voice-fr-male-2': VoiceModel(
      packId: 'voice-fr-male-2',
      model: 'fr_FR-upmc-medium.onnx',
      modelConfig: 'fr_FR-upmc-medium.onnx.json',
      tokens: 'tokens.txt',
      language: 'fr',
      espeakVoice: 'fr',
    ),
    'voice-de-2': VoiceModel(
      packId: 'voice-de-2',
      model: 'de_DE-thorsten-medium.onnx',
      modelConfig: 'de_DE-thorsten-medium.onnx.json',
      tokens: 'tokens.txt',
      language: 'de',
      espeakVoice: 'de',
    ),
    'voice-de-female-2': VoiceModel(
      packId: 'voice-de-female-2',
      model: 'de_DE-kerstin-medium.onnx',
      modelConfig: 'de_DE-kerstin-medium.onnx.json',
      tokens: 'tokens.txt',
      language: 'de',
      espeakVoice: 'de',
    ),
    'voice-ca-3': VoiceModel(
      packId: 'voice-ca-3',
      model: 'ca_ES-upc_ona-x_low.onnx',
      modelConfig: 'ca_ES-upc_ona-x_low.onnx.json',
      tokens: 'tokens.txt',
      language: 'ca',
      espeakVoice: 'ca',
    ),
    'voice-ca-male': VoiceModel(
      packId: 'voice-ca-male',
      model: 'ca_ES-upc_pau-x_low.onnx',
      modelConfig: 'ca_ES-upc_pau-x_low.onnx.json',
      tokens: 'tokens.txt',
      language: 'ca',
      espeakVoice: 'ca',
    ),
    'voice-sk-2': VoiceModel(
      packId: 'voice-sk-2',
      model: 'sk_SK-lili-medium.onnx',
      modelConfig: 'sk_SK-lili-medium.onnx.json',
      tokens: 'tokens.txt',
      language: 'sk',
      espeakVoice: 'sk',
    ),
    'voice-it': VoiceModel(
      packId: 'voice-it',
      model: 'it_IT-paola-medium.onnx',
      modelConfig: 'it_IT-paola-medium.onnx.json',
      tokens: 'tokens.txt',
      language: 'it',
      espeakVoice: 'it',
    ),
    'voice-nl': VoiceModel(
      packId: 'voice-nl',
      model: 'nl_BE-nathalie-medium.onnx',
      modelConfig: 'nl_BE-nathalie-medium.onnx.json',
      tokens: 'tokens.txt',
      language: 'nl',
      espeakVoice: 'nl',
    ),
    'voice-nl-male': VoiceModel(
      packId: 'voice-nl-male',
      model: 'nl_NL-pim-medium.onnx',
      modelConfig: 'nl_NL-pim-medium.onnx.json',
      tokens: 'tokens.txt',
      language: 'nl',
      espeakVoice: 'nl',
    ),
    'voice-ru-male': VoiceModel(
      packId: 'voice-ru-male',
      model: 'ru_RU-denis-medium.onnx',
      modelConfig: 'ru_RU-denis-medium.onnx.json',
      tokens: 'tokens.txt',
      language: 'ru',
      espeakVoice: 'ru',
    ),
    'voice-uk': VoiceModel(
      packId: 'voice-uk',
      model: 'uk_UA-lada-medium.onnx',
      modelConfig: 'uk_UA-lada-medium.onnx.json',
      tokens: 'tokens.txt',
      language: 'uk',
      espeakVoice: 'uk',
    ),
  };

  /// Translation directions by pack id: to and from English for every
  /// language, plus the direct directions between other languages
  /// ([directPairs]).
  static final Map<String, TranslationModel> translations = {
    for (final (from, to) in [
      for (final code in [
        'es',
        'fr',
        'de',
        'ca',
        'sk',
        'it',
        'nl',
        'ru',
        'uk',
      ]) ...[('en', code), (code, 'en')],
      ...directPairs,
    ])
      translationPackId(from, to): TranslationModel(
        packId: translationPackId(from, to),
        from: from,
        to: to,
      ),
  };

  /// The directions translated by one model instead of through English: a
  /// direct model is used where it is faster and smaller than the route
  /// through English, even if it translates slightly worse (decisions 0015
  /// and 0033).
  ///
  /// Only Catalan ↔ Spanish has tiny models; the others are base models
  /// between a language without tiny models (Slovak, Ukrainian) and another,
  /// kept where they lose at most 2.5 chrF points against the route through
  /// English on FLORES and do not fail on everyday phrases (decision 0033).
  /// Ukrainian ↔ French and Catalan lose more, and Italian → Ukrainian
  /// repeats itself on a request as common as a coffee: they go through
  /// English.
  static final List<(String, String)> directPairs = [
    ('ca', 'es'),
    ('es', 'ca'),
    ('sk', 'es'),
    ('sk', 'fr'),
    ('fr', 'sk'),
    for (final code in ['es', 'ru', 'de', 'it', 'nl']) ('uk', code),
    for (final code in ['es', 'ru', 'de', 'nl']) (code, 'uk'),
  ];

  /// All packs by id.
  static final Map<String, ModelPack> packs = {for (final p in _packs) p.id: p};

  /// The language with [code]; throws for unknown codes.
  static Language language(String code) =>
      languages.firstWhere((l) => l.code == code);

  /// The pack with [id]; throws for unknown ids.
  static ModelPack pack(String id) =>
      packs[id] ?? (throw ArgumentError.value(id, 'id', 'unknown pack'));

  /// The recognizer for [language]: Nemotron when [useNemotron] is set and it
  /// understands the language, otherwise the language's own model (for
  /// Catalan, which Nemotron lacks, the offline NeMo transducer).
  static AsrModel recognizerFor(String language, {required bool useNemotron}) {
    final nemotron = recognizers[nemotronPackId]!;
    return useNemotron && nemotron.languages.contains(language)
        ? nemotron
        : recognizers[Catalog.language(language).asrPackId]!;
  }

  /// The voice for [language] and [gender]; a language without a voice of
  /// that gender (Slovak, male) speaks with its other one.
  static VoiceModel voiceFor(
    String language, [
    VoiceGender gender = VoiceGender.female,
  ]) => voices[Catalog.language(language).voicePackIdFor(gender)]!;

  /// The speaker inside [voiceFor]'s pack that has [gender].
  static int speakerFor(String language, VoiceGender gender) =>
      Catalog.language(language).speakerFor(gender);

  /// Whether a direct translation model exists for [from] → [to].
  static bool hasDirectTranslation(String from, String to) =>
      translations.containsKey(translationPackId(from, to));

  /// The translation directions needed for [from] → [to]: none when the
  /// languages are equal, one when a direct model exists, otherwise two
  /// through [pivotLanguage].
  static List<TranslationModel> translationRoute(String from, String to) {
    if (from == to) return const [];
    if (hasDirectTranslation(from, to)) {
      return [translations[translationPackId(from, to)]!];
    }
    return [
      translations[translationPackId(from, pivotLanguage)]!,
      translations[translationPackId(pivotLanguage, to)]!,
    ];
  }

  /// The memory the models of a conversation between [a] and [b] take once
  /// loaded: the recognizers (`listen`, held by the listen isolate) and the
  /// translators and voices (`speak`, held by the speak isolate). The voice
  /// activity detector is small and stays outside both.
  static ({int listen, int speak}) memoryNeeds(
    String a,
    String b, {
    required bool useNemotron,
  }) {
    var listen = 0;
    var speak = 0;
    for (final pack in requiredPacks(a, b, useNemotron: useNemotron)) {
      switch (pack.kind) {
        case PackKind.asr || PackKind.punctuation:
          listen += pack.memoryBytes;
        case PackKind.translation || PackKind.voice:
          speak += pack.memoryBytes;
        case PackKind.vad || PackKind.languageId:
          break;
      }
    }
    return (listen: listen, speak: speak);
  }

  /// The memory the speak isolate needs to translate [from] → [to] and speak
  /// the result: the translation models of the route and the voice of [to].
  static int directionNeed(
    String from,
    String to, {
    VoiceGender gender = VoiceGender.female,
  }) => {
    for (final m in translationRoute(from, to)) m.packId,
    voiceFor(to, gender).packId,
  }.fold(0, (sum, id) => sum + pack(id).memoryBytes);

  /// Every pack one phone of a linked conversation needs, when its person
  /// speaks [own] and the other phone's person [partner]: this phone only
  /// recognizes its own person, and translates and speaks what the partner
  /// says ([partner] → [own]). The partner's phone does the other direction.
  static List<ModelPack> linkedPacks(
    String own,
    String partner, {
    required bool useNemotron,
    VoiceGender gender = VoiceGender.female,
  }) {
    final ids = <String>{
      vadPackId,
      recognizerFor(own, useNemotron: useNemotron).packId,
      for (final m in translationRoute(partner, own)) m.packId,
      voiceFor(own, gender).packId,
      ?language(own).punctuationPackId,
    };
    return [for (final id in ids) pack(id)];
  }

  /// The memory the recognizers of the languages spoken in [mappings] take,
  /// with their punctuation models.
  static int automaticListenNeed(
    List<LanguageMapping> mappings, {
    required bool useNemotron,
  }) => {
    for (final m in mappings) ...[
      recognizerFor(m.from, useNemotron: useNemotron).packId,
      ?language(m.from).punctuationPackId,
    ],
  }.fold(0, (sum, id) => sum + pack(id).memoryBytes);

  /// Every pack the automatic mode needs for [mappings], in download order.
  static List<ModelPack> automaticPacks(
    List<LanguageMapping> mappings, {
    required bool useNemotron,
    VoiceGender gender = VoiceGender.female,
  }) {
    final ids = <String>{
      vadPackId,
      languageIdPackId,
      for (final m in mappings) ...[
        recognizerFor(m.from, useNemotron: useNemotron).packId,
        ?language(m.from).punctuationPackId,
        for (final model in translationRoute(m.from, m.to)) model.packId,
        voiceFor(m.to, gender).packId,
      ],
    };
    return [for (final id in ids) pack(id)];
  }

  /// Every pack a conversation between [a] and [b] needs, in download order.
  static List<ModelPack> requiredPacks(
    String a,
    String b, {
    required bool useNemotron,
    VoiceGender gender = VoiceGender.female,
  }) {
    final ids = <String>{
      vadPackId,
      recognizerFor(a, useNemotron: useNemotron).packId,
      recognizerFor(b, useNemotron: useNemotron).packId,
      for (final m in translationRoute(a, b)) m.packId,
      for (final m in translationRoute(b, a)) m.packId,
      voiceFor(a, gender).packId,
      voiceFor(b, gender).packId,
      ?language(a).punctuationPackId,
      ?language(b).punctuationPackId,
    };
    return [for (final id in ids) pack(id)];
  }
}

const _ownOpusMtLicence =
    'Opus-MT by Helsinki-NLP (Apache-2.0), ONNX export by this project.';

/// The licence of a model this project trained further on the translations of a
/// larger one, [teacher], and of people (decisions 0042, 0043 and 0045).
String _trainedOpusMtLicence(
  String teacher, {
  String licence = 'Apache-2.0',
  String teacherLicence = 'CC BY 4.0',
}) =>
    'Opus-MT by Helsinki-NLP ($licence), trained further by this project on '
    'translations by $teacher ($teacherLicence) and from Tatoeba (CC BY 2.0 '
    'FR); ONNX export by this project.';

const _piperLicence = 'Piper voice; see the MODEL_CARD in the pack.';

/// What a retrained Piper voice owes to the voice it was fine-tuned from
/// (decision 0026); the base of each voice is named on its MODEL_CARD.
const _hifiBase =
    'fine-tuned from Piper\'s hifi_tts_92 voice (reader Cori Samuel of the '
    'Hi-Fi TTS dataset by NVIDIA, CC BY 4.0, LibriVox public-domain '
    'recordings)';
const _rdhBase = 'fine-tuned from Piper\'s rdh voice (CC0 recordings)';

ModelPack _asrPack(
  String id,
  String title,
  String archive,
  int bytes,
  int memoryBytes,
  String licence, {
  required String source,
  bool highTierOnly = false,
}) => ModelPack(
  id: id,
  kind: PackKind.asr,
  title: title,
  sources: [
    ArchiveSource(
      url: '$_sherpaAsr/$archive.tar.bz2',
      bytes: bytes,
      topDir: archive,
      skipPrefixes: const ['test_wavs/'],
    ),
  ],
  memoryBytes: memoryBytes,
  licence: licence,
  source: source,
  highTierOnly: highTierOnly,
);

/// The pack of a TinyASR model, which its publisher names [model]: [bytes] is
/// its size and [memoryBytes] what the process grew by when it was loaded,
/// measured (decision 0060).
ModelPack _tinyAsrPack(
  String id,
  String languages,
  String model,
  int bytes,
  int memoryBytes,
) => ModelPack(
  id: id,
  kind: PackKind.asr,
  title: 'Speech recognition $languages',
  sources: [
    FileSource(
      url: '$_tinyAsrModels/$model.tzf.gz',
      bytes: bytes,
      path: '$model.tzf.gz',
    ),
    const FileSource(
      url: '$_tinyAsrModels/$_tinyAsrDetector',
      bytes: 1936861,
      path: _tinyAsrDetector,
    ),
  ],
  memoryBytes: memoryBytes,
  licence:
      'TinyASR $model by dkaraush (Apache-2.0), trained primarily on YODAS v3 '
      '(ESPnet, CC BY 3.0); with Silero VAD by the Silero Team (MIT), copyright '
      '(c) 2020-present Silero Team.',
  source: 'https://github.com/dkaraush/tinyasr',
);

/// The voice detector TinyASR's models come with.
const _tinyAsrDetector = 'silero_vad.onnx.gz';

/// The pack of NVIDIA's FastConformer for [code], exported and trained further
/// by this project into the release `asr-6` (decision 0044) or `asr-7`
/// (decision 0055): [name] is the language in English, [nvidia] the code in
/// the model's name, [sizes] those of the encoder, decoder, joiner and tokens.
ModelPack _ownAsrPack(
  String code,
  String name,
  String nvidia,
  List<int> sizes,
) => ModelPack(
  id: fastConformerPackId(code),
  kind: PackKind.asr,
  title: 'Speech recognition $name',
  sources: [
    for (final (i, file) in const [
      'encoder.int8.onnx',
      'decoder.int8.onnx',
      'joiner.int8.onnx',
      'tokens.txt',
    ].indexed)
      FileSource(
        url:
            '${_rehearsedAsrLanguages.contains(code) ? _ownAsr7 : _ownAsr6}'
            '/asr-$code.$file',
        bytes: sizes[i],
        path: file,
      ),
  ],
  memoryBytes: sizes[0] + sizes[1] + sizes[2],
  licence:
      'NVIDIA STT $name FastConformer Hybrid Large PC (CC BY 4.0)'
      ', trained further on FLEURS (CC BY 4.0) and Common Voice (CC0)'
      '${_rehearsedAsrLanguages.contains(code) ? ', and on VoxPopuli (CC0) as '
                'the original writes it' : ''}; its '
      'transducer branch exported to ONNX and quantized to int8 by this '
      'project.',
  source:
      'https://huggingface.co/nvidia/stt_${nvidia}_fastconformer_hybrid_large_pc',
);

/// A retrained Piper voice exported by `tool/piper/export_voice.py`, from the
/// [release] (by default [_ownVoices]): [key] names its assets, [stem] is the
/// voice's file name, [files] the size of each file.
ModelPack _ownVoicePack(
  String id,
  String title,
  String key,
  String stem,
  Map<String, int> files,
  String licence, {
  String release = _ownVoices,
}) => ModelPack(
  id: id,
  kind: PackKind.voice,
  title: title,
  sources: [
    for (final MapEntry(key: file, value: bytes) in files.entries)
      FileSource(url: '$release/voice-$key.$file', bytes: bytes, path: file),
  ],
  memoryBytes: files['$stem.onnx']!,
  licence:
      '$licence Packed for sherpa-onnx by this project; weights unchanged.',
  source: _piperVoicePage(stem, revision: _piperVoicesRevision),
);

ModelPack _voicePack(
  String id,
  String title,
  String archive,
  int bytes,
  int memoryBytes, {
  String licence = _piperLicence,
}) => ModelPack(
  id: id,
  kind: PackKind.voice,
  title: title,
  sources: [
    ArchiveSource(
      url: '$_sherpaTts/$archive.tar.bz2',
      bytes: bytes,
      topDir: archive,
      skipPrefixes: const ['espeak-ng-data/'],
    ),
  ],
  memoryBytes: memoryBytes,
  licence: '$licence Packed (int8) by the sherpa-onnx project.',
  source: _piperVoicePage(
    archive.replaceFirst('vits-piper-', '').replaceFirst(RegExp(r'-int8$'), ''),
  ),
);

/// An Opus-MT direction exported by this project: each file is an asset of
/// the [release] (by default [_ownModels]) named `opus-mt-<from>-<to>.<file>`.
/// [sizes] are those of config, vocab, source spm, target spm, encoder,
/// decoder and, for a base model, the target's word list. [tiny] for an `opus-mt_tiny_*` model, whose name uses
/// three-letter codes. [licence] for a model whose card does not say
/// Apache-2.0.
ModelPack _ownMtPack(
  String from,
  String to,
  List<int> sizes, {
  bool tiny = false,
  String release = _ownModels,
  String licence = _ownOpusMtLicence,
}) => _mtPackFrom(
  from,
  to,
  sizes,
  url: (file) => '$release/opus-mt-$from-$to.$file',
  licence: licence,
  source: tiny
      ? '$_helsinki/opus-mt_tiny_${_iso3[from]}-${_iso3[to]}'
      : '$_helsinki/opus-mt-$from-$to',
);

/// [_ownMtPack] for a tiny Opus-MT model (`opus-mt_tiny_*`).
ModelPack _tinyMtPack(
  String from,
  String to,
  List<int> sizes, {
  String release = _ownModels,
  String licence = _ownOpusMtLicence,
}) =>
    _ownMtPack(from, to, sizes, tiny: true, release: release, licence: licence);

/// Three-letter codes of the languages with a tiny Opus-MT model.
const _iso3 = {
  'en': 'eng',
  'es': 'spa',
  'ca': 'cat',
  'fr': 'fra',
  'de': 'deu',
  'it': 'ita',
  'nl': 'nld',
  'ru': 'rus',
};

ModelPack _mtPackFrom(
  String from,
  String to,
  List<int> sizes, {
  required String Function(String file) url,
  required String licence,
  required String source,
}) {
  return ModelPack(
    id: translationPackId(from, to),
    kind: PackKind.translation,
    title: 'Translation ${from.toUpperCase()} → ${to.toUpperCase()}',
    sources: [
      for (final (i, file) in _mtFiles.take(sizes.length).indexed)
        FileSource(url: url(file), bytes: sizes[i], path: file),
    ],
    memoryBytes: sizes[4] + sizes[5],
    licence: licence,
    source: source,
  );
}

/// The files of an Opus-MT pack, in the order of the sizes list. The tiny
/// models have one word list for both languages, and no last file.
const _mtFiles = [
  'config.json',
  'vocab.json',
  'source.spm',
  'target.spm',
  'encoder_model_quantized.onnx',
  'decoder_model_merged_quantized.onnx',
  'target_vocab.json',
];

final List<ModelPack> _packs = [
  const ModelPack(
    id: vadPackId,
    kind: PackKind.vad,
    title: 'Voice detection (Silero VAD)',
    sources: [
      FileSource(
        url: '$_sherpaAsr/silero_vad_v5.onnx',
        bytes: 2313101,
        path: 'silero_vad_v5.onnx',
      ),
    ],
    memoryBytes: 2313101,
    licence:
        'Silero VAD by the Silero Team (MIT), copyright (c) 2020-present '
        'Silero Team.',
    source: 'https://github.com/snakers4/silero-vad',
  ),
  const ModelPack(
    id: languageIdPackId,
    kind: PackKind.languageId,
    title: 'Language identification',
    sources: [
      FileSource(
        url: '$_ownLanguageId/lang-id.model.int8.onnx',
        bytes: 22660729,
        path: 'model.int8.onnx',
      ),
      FileSource(
        url: '$_ownLanguageId/lang-id.labels.txt',
        bytes: 337,
        path: 'labels.txt',
      ),
    ],
    memoryBytes: 22660729,
    licence:
        'SpeechBrain lang-id-voxlingua107-ecapa (Apache-2.0), trained further '
        'on FLEURS (CC BY 4.0), Common Voice and VoxPopuli (both CC0), '
        'converted to ONNX and quantized to int8 by this project.',
    source: 'https://huggingface.co/speechbrain/lang-id-voxlingua107-ecapa',
  ),
  // sherpa-onnx's conversion, its float encoder quantized again by this
  // project with the depthwise convolutions in float (decision 0035); the
  // decoder, joiner and tokens are those of sherpa-onnx's int8 archive.
  ModelPack(
    id: englishAsrPackId,
    kind: PackKind.asr,
    title: 'Speech recognition English',
    sources: [
      for (final (file, bytes) in const [
        ('encoder.int8.onnx', 131320365),
        ('decoder.int8.onnx', 3955863),
        ('joiner.int8.onnx', 1411403),
        ('tokens.txt', 9953),
      ])
        FileSource(url: '$_ownAsr4/asr-en.$file', bytes: bytes, path: file),
    ],
    memoryBytes: 131320365 + 3955863 + 1411403,
    licence:
        'NVIDIA Parakeet-TDT 110M (CC BY 4.0), converted to ONNX by the '
        'sherpa-onnx project; its encoder quantized to int8 by this project.',
    source: 'https://huggingface.co/nvidia/parakeet-tdt_ctc-110m',
  ),
  ModelPack(
    id: frenchAsrPackId,
    kind: PackKind.asr,
    title: 'Speech recognition French',
    sources: [
      // The encoder quantized again (decision 0035), the rest as in asr-2.
      FileSource(
        url: '$_ownAsr4/asr-fr.encoder.int8.onnx',
        bytes: 131320887,
        path: 'encoder.int8.onnx',
      ),
      for (final (file, bytes) in const [
        ('decoder.int8.onnx', 3955863),
        ('joiner.int8.onnx', 1408182),
        ('tokens.txt', 10943),
      ])
        FileSource(url: '$_ownAsr2/asr-fr.$file', bytes: bytes, path: file),
    ],
    memoryBytes: 131320887 + 3955863 + 1408182,
    licence:
        'NVIDIA STT French FastConformer Hybrid Large PC (CC BY 4.0); its '
        'transducer branch exported to ONNX and quantized to int8 by this '
        'project.',
    source:
        'https://huggingface.co/nvidia/stt_fr_fastconformer_hybrid_large_pc',
  ),
  _tinyAsrPack(
    russianUkrainianAsrPackId,
    'Russian and Ukrainian',
    'en-ru-uk',
    33400935,
    55000000,
  ),
  _tinyAsrPack(slovakAsrPackId, 'Slovak', 'pl-cs-sk', 31813790, 56500000),
  _asrPack(
    nemotronPackId,
    'Speech recognition, all languages (Nemotron 3.5)',
    'sherpa-onnx-nemotron-3.5-asr-streaming-0.6b-560ms-int8-2026-06-11',
    475271763,
    657601403 + 14978075 + 9504438,
    'NVIDIA Nemotron 3.5 ASR Streaming 0.6B (OpenMDW-1.1), int8 export by '
        'the sherpa-onnx project.',
    source: 'https://huggingface.co/nvidia/nemotron-3.5-asr-streaming-0.6b',
    highTierOnly: true,
  ),
  ModelPack(
    id: catalanAsrPackId,
    kind: PackKind.asr,
    title: 'Speech recognition Catalan',
    sources: [
      // The encoder quantized again (decision 0035), the rest as in asr-1.
      FileSource(
        url: '$_ownAsr4/asr-ca.encoder.int8.onnx',
        bytes: 138202937,
        path: 'encoder.int8.onnx',
      ),
      for (final (file, bytes) in const [
        ('decoder.int8.onnx', 3464344),
        ('joiner.int8.onnx', 913589),
        ('tokens.txt', 1955),
      ])
        FileSource(url: '$_ownAsr/asr-ca.$file', bytes: bytes, path: file),
    ],
    memoryBytes: 138202937 + 3464344 + 913589,
    licence:
        'stt_ca-es_conformer_transducer_large by the Barcelona Supercomputing '
        'Center (CC BY 4.0), fine-tuned from NVIDIA stt_es_conformer_transducer_large '
        '(CC BY 4.0); int8 export by this project.',
    source: 'https://huggingface.co/projecte-aina/stt_ca-es_conformer_transducer_large',
  ),
  ModelPack(
    id: punctuationPackId,
    kind: PackKind.punctuation,
    title: 'Punctuation Catalan',
    sources: [
      for (final (file, bytes) in const [
        ('model.onnx', 36357575),
        ('sp.model', 593127),
      ])
        FileSource(
          url: '$_ownPunctuation/punct-romance.$file',
          bytes: bytes,
          path: file,
        ),
    ],
    memoryBytes: 36357575 + 593127,
    licence:
        'punctuation_fullstop_truecase_romance by 1-800-BAD-CODE '
        '(Apache-2.0); int8 export by this project.',
    source: 'https://huggingface.co/1-800-BAD-CODE/punctuation_fullstop_truecase_romance',
  ),
  _voicePack(
    'voice-en-3',
    'Voice English (LJSpeech, female)',
    'vits-piper-en_US-ljspeech-medium-int8',
    21090429,
    19349795,
    licence:
        'Piper voice ljspeech; LJ Speech dataset, public domain, trained from '
        'scratch (see the MODEL_CARD in the pack).',
  ),
  _voicePack(
    'voice-en-male-2',
    'Voice English (John, male)',
    'vits-piper-en_US-john-medium-int8',
    20800096,
    18583492,
    licence:
        'Piper voice john by Bryce Beattie; LibriVox recordings, public '
        'domain, fine-tuned from kristin (see the MODEL_CARD in the pack).',
  ),
  _ownVoicePack(
    'voice-es-3',
    'Voice Spanish (Sharvard, female and male)',
    'es-sharvard',
    'es_ES-sharvard-medium',
    {
      'es_ES-sharvard-medium.onnx': 76753969,
      'es_ES-sharvard-medium.onnx.json': 6160,
      'tokens.txt': 1008,
      'MODEL_CARD': 1068,
    },
    'Piper voice sharvard (two speakers); dataset CC BY 3.0 (Harvard sentences, '
        'University of Edinburgh), $_hifiBase.',
  ),
  _ownVoicePack(
    'voice-fr-2',
    'Voice French (Siwis, female)',
    'fr-siwis',
    'fr_FR-siwis-medium',
    {
      'fr_FR-siwis-medium.onnx': 63222111,
      'fr_FR-siwis-medium.onnx.json': 6369,
      'tokens.txt': 1008,
      'MODEL_CARD': 688,
    },
    'Piper voice siwis; dataset CC BY 4.0 (SIWIS, University of Edinburgh), $_hifiBase.',
  ),
  _ownVoicePack(
    'voice-fr-male-2',
    'Voice French (UPMC, male)',
    'fr-upmc',
    'fr_FR-upmc-medium',
    {
      'fr_FR-upmc-medium.onnx': 76753968,
      'fr_FR-upmc-medium.onnx.json': 6307,
      'tokens.txt': 1008,
      'MODEL_CARD': 839,
    },
    'Piper voice upmc, speaker pierre; dataset CC BY-SA 4.0, $_hifiBase.',
  ),
  _ownVoicePack(
    'voice-de-2',
    'Voice German (Thorsten, male)',
    'de-thorsten',
    'de_DE-thorsten-medium',
    {
      'de_DE-thorsten-medium.onnx': 63222111,
      'de_DE-thorsten-medium.onnx.json': 6455,
      'tokens.txt': 1008,
      'MODEL_CARD': 613,
    },
    'Piper voice thorsten; dataset CC0, $_rdhBase.',
  ),
  _ownVoicePack(
    'voice-de-female-2',
    'Voice German (Kerstin, female)',
    'de-kerstin',
    'de_DE-kerstin-medium',
    {
      'de_DE-kerstin-medium.onnx': 63222111,
      'de_DE-kerstin-medium.onnx.json': 6390,
      'tokens.txt': 1008,
      'MODEL_CARD': 574,
    },
    'Piper voice kerstin; dataset CC0, $_hifiBase.',
  ),
  _voicePack(
    'voice-ca-3',
    'Voice Catalan (Ona, female)',
    'vits-piper-ca_ES-upc_ona-x_low-int8',
    13350896,
    7855979,
    licence:
        'Piper voice upc_ona (x_low); dataset CC BY-SA 3.0 ES (UPC FestCat), '
        'trained from scratch (see the MODEL_CARD in the pack).',
  ),
  _voicePack(
    'voice-ca-male',
    'Voice Catalan (Pau, male)',
    'vits-piper-ca_ES-upc_pau-x_low-int8',
    13336411,
    7858425,
    licence:
        'Piper voice upc_pau; dataset CC BY-SA 3.0 ES (UPC FestCat), trained '
        'from scratch (see the MODEL_CARD in the pack).',
  ),
  _ownVoicePack(
    'voice-sk-2',
    'Voice Slovak (Lili, female)',
    'sk-lili',
    'sk_SK-lili-medium',
    {
      'sk_SK-lili-medium.onnx': 63222111,
      'sk_SK-lili-medium.onnx.json': 6151,
      'tokens.txt': 1008,
      'MODEL_CARD': 639,
    },
    'Piper voice lili; dataset CC0, $_hifiBase.',
  ),
  // German (decision 0055), Italian, Dutch, Russian and Ukrainian (0033).
  _ownAsrPack('de', 'German', 'de', [131320882, 3955863, 1408183, 10686]),
  // Spanish: from the version of NVIDIA's model under CC BY 4.0 (decision 0056).
  _ownAsrPack('es', 'Spanish', 'es', [131320901, 3955863, 1408181, 10776]),
  _ownAsrPack('it', 'Italian', 'it', [131320206, 3628183, 1078454, 4365]),
  _ownAsrPack('nl', 'Dutch', 'nl', [131320886, 3955863, 1408183, 10807]),
  _ownVoicePack(
    'voice-it',
    'Voice Italian (Paola, female)',
    'it-paola',
    'it_IT-paola-medium',
    {
      'it_IT-paola-medium.onnx': 63222112,
      'it_IT-paola-medium.onnx.json': 6114,
      'tokens.txt': 1008,
      'MODEL_CARD': 638,
    },
    'Piper voice paola; dataset CC0, $_hifiBase.',
    release: _ownVoices2,
  ),
  _ownVoicePack(
    'voice-nl',
    'Voice Dutch (Nathalie, female)',
    'nl-nathalie',
    'nl_BE-nathalie-medium',
    {
      'nl_BE-nathalie-medium.onnx': 63222110,
      'nl_BE-nathalie-medium.onnx.json': 6251,
      'tokens.txt': 1008,
      'MODEL_CARD': 641,
    },
    'Piper voice nathalie; dataset CC0, $_hifiBase.',
    release: _ownVoices2,
  ),
  _ownVoicePack(
    'voice-nl-male',
    'Voice Dutch (Pim, male)',
    'nl-pim',
    'nl_NL-pim-medium',
    {
      'nl_NL-pim-medium.onnx': 63222110,
      'nl_NL-pim-medium.onnx.json': 6288,
      'tokens.txt': 1008,
      'MODEL_CARD': 606,
    },
    'Piper voice pim; dataset CC0, $_rdhBase.',
    release: _ownVoices2,
  ),
  _ownVoicePack(
    'voice-ru-male',
    'Voice Russian (Denis, male)',
    'ru-denis',
    'ru_RU-denis-medium',
    {
      'ru_RU-denis-medium.onnx': 63222112,
      'ru_RU-denis-medium.onnx.json': 6196,
      'tokens.txt': 1008,
      'MODEL_CARD': 604,
    },
    'Piper voice denis; dataset CC0, $_rdhBase.',
    release: _ownVoices2,
  ),
  _ownVoicePack(
    'voice-uk',
    'Voice Ukrainian (Lada, female)',
    'uk-lada',
    'uk_UA-lada-medium',
    {
      'uk_UA-lada-medium.onnx': 63222114,
      'uk_UA-lada-medium.onnx.json': 6159,
      'tokens.txt': 1008,
      'MODEL_CARD': 847,
    },
    'Piper voice lada; dataset Apache-2.0 (opentts-lada), $_hifiBase.',
    release: _ownVoices2,
  ),
  // The tiny Opus-MT models (opus-mt_tiny_*): English, Spanish and Catalan.
  // English → Spanish is trained further (decision 0043).
  _tinyMtPack(
    'en',
    'es',
    [963, 788996, 819637, 819637, 14894312, 19750311],
    release: _ownModels6,
    licence: _trainedOpusMtLicence('opus-mt-tc-big-en-cat_oci_spa'),
  ),
  // Spanish → English: the base model, 3.2 chrF points better than the tiny
  // one on FLORES (decision 0035).
  // Trained further, for everyday sentences (decision 0043).
  _ownMtPack(
    'es',
    'en',
    [1356, 808411, 825924, 801636, 40428845, 60199562, 623270],
    release: _ownModels6,
    licence: _trainedOpusMtLicence('opus-mt-tc-big-cat_oci_spa-en'),
  ),
  _tinyMtPack('en', 'ca', [957, 784700, 816635, 816635, 14894311, 19750310]),
  _tinyMtPack('ca', 'en', [957, 784803, 816709, 816709, 14894311, 19750310]),
  _tinyMtPack('es', 'ca', [957, 811007, 831362, 831362, 14894311, 19750310]),
  _tinyMtPack('ca', 'es', [957, 811522, 831666, 831666, 14894312, 19750311]),
  // Slovak: no tiny models exist.
  _ownMtPack('en', 'sk', [
    1382,
    654729,
    789505,
    829895,
    37060909,
    59803923,
    646517,
  ], release: _ownModels5),
  _ownMtPack('sk', 'en', [
    1382,
    690004,
    829895,
    789505,
    36973870,
    59801858,
    606101,
  ], release: _ownModels5),
  _ownMtPack('sk', 'es', [
    1382,
    645730,
    827489,
    813993,
    36088110,
    59724383,
    629601,
  ], release: _ownModels5),
  // The tiny models of French, German, Italian, Dutch and Russian (decision
  // 0033); German's became base models (decision 0035).
  _tinyMtPack('en', 'fr', [
    963,
    792468,
    817703,
    817703,
    14894312,
    19750311,
  ], release: _ownModels3),
  _tinyMtPack('fr', 'en', [
    957,
    792743,
    817787,
    817787,
    14894311,
    19750310,
  ], release: _ownModels3),
  // English ↔ German: the base models, 2.3 and 2.6 chrF points better than
  // the tiny ones (decision 0035).
  // Trained further, with three of the six decoder layers (decision 0045).
  _ownMtPack(
    'en',
    'de',
    [1319, 655834, 768489, 796845, 38427949, 46831596, 615663],
    release: _ownModels6,
    licence: _trainedOpusMtLicence(
      'opus-mt-tc-bible-big-deu_eng_fra_por_spa-gmw',
      licence: 'CC BY 4.0',
      teacherLicence: 'Apache-2.0',
    ),
  ),
  _ownMtPack(
    'de',
    'en',
    [1284, 706473, 796845, 768489, 39214381, 46821266, 587160],
    release: _ownModels6,
    licence: _trainedOpusMtLicence(
      'opus-mt-tc-bible-big-gmw-en',
      teacherLicence: 'Apache-2.0',
    ),
  ),
  _tinyMtPack('en', 'it', [
    957,
    775165,
    817016,
    817016,
    14894311,
    19750310,
  ], release: _ownModels3),
  _tinyMtPack('it', 'en', [
    957,
    775633,
    817363,
    817363,
    14894312,
    19750311,
  ], release: _ownModels3),
  _tinyMtPack('en', 'nl', [
    957,
    764526,
    810466,
    810466,
    14894312,
    19750311,
  ], release: _ownModels3),
  _tinyMtPack('nl', 'en', [
    957,
    765325,
    810940,
    810940,
    14894311,
    19750310,
  ], release: _ownModels3),
  _tinyMtPack('en', 'ru', [
    957,
    1457584,
    956510,
    956510,
    14894311,
    19750310,
  ], release: _ownModels3),
  _tinyMtPack('ru', 'en', [
    957,
    1455694,
    956176,
    956176,
    14894311,
    19750310,
  ], release: _ownModels3),
  // Ukrainian has no tiny model; the direct pairs of Slovak and Ukrainian
  // (decision 0033).
  // Trained further, for its answers in Russian (decision 0042).
  _ownMtPack(
    'en',
    'uk',
    [1299, 621978, 808645, 1007605, 35923758, 59735746, 823389],
    release: _ownModels5,
    licence: _trainedOpusMtLicence('opus-mt-tc-big-en-zle'),
  ),
  _ownMtPack('uk', 'en', [
    1382,
    827712,
    1007605,
    808645,
    36174126,
    59634512,
    623543,
  ], release: _ownModels5),
  _ownMtPack('sk', 'fr', [
    1382,
    646346,
    826642,
    807362,
    36153645,
    59728514,
    623015,
  ], release: _ownModels5),
  _ownMtPack('fr', 'sk', [
    1382,
    627155,
    807362,
    826642,
    36155693,
    59742976,
    642479,
  ], release: _ownModels5),
  _ownMtPack('uk', 'es', [
    1382,
    824607,
    1008282,
    833438,
    36034349,
    59784296,
    649989,
  ], release: _ownModels5),
  _ownMtPack('es', 'uk', [
    1395,
    660909,
    840419,
    1027691,
    36165934,
    59737812,
    843437,
  ], release: _ownModels5),
  _ownMtPack('uk', 'ru', [
    1395,
    847330,
    1031670,
    1049819,
    36010285,
    59693392,
    864974,
  ], release: _ownModels5),
  _ownMtPack('ru', 'uk', [
    1395,
    865053,
    1049819,
    1031670,
    35994413,
    59705788,
    846976,
  ], release: _ownModels5),
  _ownMtPack('uk', 'de', [
    1395,
    847241,
    1031063,
    846351,
    36029741,
    59766735,
    662413,
  ], release: _ownModels5),
  _ownMtPack('de', 'uk', [
    1395,
    732344,
    846351,
    1031063,
    37804334,
    59739878,
    846822,
  ], release: _ownModels5),
  _ownMtPack('uk', 'it', [
    1395,
    846962,
    1030728,
    837542,
    36031790,
    59751241,
    653437,
  ], release: _ownModels5),
  _ownMtPack('uk', 'nl', [
    1395,
    846720,
    1031004,
    838009,
    36012845,
    59762603,
    654126,
  ], release: _ownModels5),
  _ownMtPack('nl', 'uk', [
    1395,
    658789,
    838009,
    1031004,
    36176173,
    59730580,
    846634,
  ], release: _ownModels5),
];
