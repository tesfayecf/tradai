/// The fixed catalog of languages and downloadable model packs.
///
/// Every URL, file name and size here was checked against the published
/// archives (see `_agents/workflows/add-a-language.md` before changing it).
/// Paths inside a pack are relative to the pack's install folder.
library;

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
       languageOptions = const {},
       beamSearch = false;

  /// Pack holding the model.
  final String packId;

  /// How the model is run.
  final AsrKind kind;

  /// Encoder file.
  final String encoder;

  /// Decoder file.
  final String decoder;

  /// Joiner file.
  final String joiner;

  /// Token table.
  final String tokens;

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
  List<String> get files => [encoder, decoder, joiner, tokens];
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
    required this.femaleVoicePackId,
    this.maleVoicePackId,
    this.femaleSpeaker = 0,
    this.maleSpeaker = 0,
    this.punctuationPackId,
  });

  /// ISO 639-1 code.
  final String code;

  /// Name in English.
  final String englishName;

  /// Name in the language itself.
  final String nativeName;

  /// Recognizer pack used on the standard tier.
  final String asrPackId;

  /// Pack of the female voice.
  final String femaleVoicePackId;

  /// Pack of the male voice; null when the language has none (Slovak).
  final String? maleVoicePackId;

  /// Speaker of the female voice inside its pack (0 unless the pack holds
  /// several speakers).
  final int femaleSpeaker;

  /// Speaker of the male voice inside its pack.
  final int maleSpeaker;

  /// Whether the language has a voice of [gender].
  bool hasVoice(VoiceGender gender) =>
      gender == VoiceGender.female || maleVoicePackId != null;

  /// The voice pack for [gender]; the female one when there is no male one.
  String voicePackIdFor(VoiceGender gender) => gender == VoiceGender.male
      ? (maleVoicePackId ?? femaleVoicePackId)
      : femaleVoicePackId;

  /// The speaker inside [voicePackIdFor] for [gender].
  int speakerFor(VoiceGender gender) => gender == VoiceGender.male
      ? (maleVoicePackId != null ? maleSpeaker : femaleSpeaker)
      : femaleSpeaker;

  /// Pack of the punctuation model run on the recognized text, for a language
  /// whose recognizer writes lower-case text without punctuation; null for
  /// the others.
  final String? punctuationPackId;
}

const _sherpaAsr =
    'https://github.com/k2-fsa/sherpa-onnx/releases/download/asr-models';
const _sherpaTts =
    'https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models';
const _hf = 'https://huggingface.co/Xenova';

/// The Slovak streaming Zipformer on Hugging Face, at a fixed revision so the
/// files cannot change under the app.
const _slovakAsr =
    'https://huggingface.co/neurlang/zipformer2-66m-streaming-sk/resolve/'
    '724357ffb7c7fa1c7137ac05b5fb3699b175c71a/sherpa-onnx';

/// GitHub release holding our own Opus-MT ONNX exports, one asset per file
/// named `opus-mt-<from>-<to>.<file>` (see DEVELOP.md, "Exporting translation
/// models").
const _ownModels =
    'https://github.com/tesfayecf/tradai/releases/download/models-2';

/// GitHub release holding our export of the punctuation model, one asset per
/// file named `punct-romance.<file>` (see DEVELOP.md, "Exporting the
/// punctuation model").
const _ownPunctuation =
    'https://github.com/tesfayecf/tradai/releases/download/punct-1';

/// GitHub releases holding our own speech recognizer exports, one asset per
/// file named `asr-<language>.<file>` (see DEVELOP.md, "Exporting the Catalan
/// and French recognizers"): Catalan in `asr-1`, French in `asr-2`.
const _ownAsr = 'https://github.com/tesfayecf/tradai/releases/download/asr-1';
const _ownAsr2 = 'https://github.com/tesfayecf/tradai/releases/download/asr-2';

/// GitHub release holding our exports of the Piper voices retrained by the
/// Piper project (decision 0026), one asset per file named
/// `voice-<voice>.<file>` (see DEVELOP.md, "Exporting the voices").
const _ownVoices =
    'https://github.com/tesfayecf/tradai/releases/download/voices-1';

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

/// Revisions of the Xenova Opus-MT exports, so the files cannot change under
/// the app.
const _xenovaRevisions = {
  'en-fr': '28726206f80896b90035bd99cccd5cc1e151f916',
  'fr-en': '6b166a182780e118c997879d0ad5be4b53671644',
  'en-de': '1ca130c44c4c5441ef16d48aae521a424ab644f7',
  'de-en': '399dfd68706739fffd503f876093e455ae268a06',
};

/// Language code of the pivot language for translation.
const pivotLanguage = 'en';

/// Pack id of the voice activity detector.
const vadPackId = 'vad-silero-v5';

/// Pack id of the multilingual high-tier recognizer.
const nemotronPackId = 'asr-nemotron-3.5-streaming';

/// Pack id of the offline Catalan recognizer.
const catalanAsrPackId = 'asr-ca';

/// Pack id of the Romance punctuation model.
const punctuationPackId = 'punct-romance';

/// Pack id of the offline English recognizer.
const englishAsrPackId = 'asr-en-2';

/// Pack id of the offline Spanish recognizer (decision 0032).
const spanishAsrPackId = 'asr-es-2';

/// Pack id of the offline French recognizer, our own export (decision 0032).
const frenchAsrPackId = 'asr-fr-2';

/// Pack id of the offline German recognizer (decision 0032).
const germanAsrPackId = 'asr-de-2';

/// Pack id of the translation direction [from] → [to].
String translationPackId(String from, String to) => 'mt-$from-$to';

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
      asrPackId: 'asr-sk',
      femaleVoicePackId: 'voice-sk-2',
    ),
  ];

  /// The voice activity detector.
  static const VadModel vad = VadModel(
    packId: vadPackId,
    model: 'silero_vad_v5.onnx',
  );

  /// Recognizers by pack id.
  static const Map<String, AsrModel> recognizers = {
    englishAsrPackId: AsrModel.nemoTransducer(
      packId: englishAsrPackId,
      encoder: 'encoder.int8.onnx',
      decoder: 'decoder.int8.onnx',
      joiner: 'joiner.int8.onnx',
      tokens: 'tokens.txt',
      languages: {'en'},
      windowed: true,
    ),
    spanishAsrPackId: AsrModel.nemoTransducer(
      packId: spanishAsrPackId,
      encoder: 'encoder.int8.onnx',
      decoder: 'decoder.int8.onnx',
      joiner: 'joiner.int8.onnx',
      tokens: 'tokens.txt',
      languages: {'es'},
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
    germanAsrPackId: AsrModel.nemoTransducer(
      packId: germanAsrPackId,
      encoder: 'encoder.int8.onnx',
      decoder: 'decoder.int8.onnx',
      joiner: 'joiner.int8.onnx',
      tokens: 'tokens.txt',
      languages: {'de'},
      windowed: true,
    ),
    'asr-sk': AsrModel(
      packId: 'asr-sk',
      encoder: 'encoder.int8.onnx',
      decoder: 'decoder.int8.onnx',
      joiner: 'joiner.int8.onnx',
      tokens: 'tokens.txt',
      languages: {'sk'},
    ),
    nemotronPackId: AsrModel(
      packId: nemotronPackId,
      encoder: 'encoder.int8.onnx',
      decoder: 'decoder.int8.onnx',
      joiner: 'joiner.int8.onnx',
      tokens: 'tokens.txt',
      // Nemotron also knows Slovak, but makes far more errors on it than
      // Slovak's own recognizer (decision 0014), so it is not offered for it.
      languages: {'en', 'es', 'fr', 'de'},
      languageOptions: {'en': 'en', 'es': 'es', 'fr': 'fr', 'de': 'de'},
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
  };

  /// Translation directions by pack id: to and from English for every
  /// language, plus the direct directions between other languages.
  static final Map<String, TranslationModel> translations = {
    for (final (from, to) in [
      for (final code in ['es', 'fr', 'de', 'ca', 'sk']) ...[
        ('en', code),
        (code, 'en'),
      ],
      ('ca', 'es'),
      ('es', 'ca'),
      ('sk', 'es'),
    ])
      translationPackId(from, to): TranslationModel(
        packId: translationPackId(from, to),
        from: from,
        to: to,
      ),
  };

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
        case PackKind.vad:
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

const _opusMtLicence =
    'Opus-MT by Helsinki-NLP (Apache-2.0), ONNX export by Xenova.';

/// The model card of `Helsinki-NLP/opus-mt-en-de` says CC-BY-4.0, not
/// Apache-2.0 (checked 2026-12-12, decision 0026); the other directions say
/// Apache-2.0.
const _opusMtEnDeLicence =
    'Opus-MT en-de by Helsinki-NLP (CC BY 4.0), ONNX export by Xenova.';
const _ownOpusMtLicence =
    'Opus-MT by Helsinki-NLP (Apache-2.0), ONNX export by this project.';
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

/// A retrained Piper voice exported by `tool/piper/export_voice.py`, from the
/// release [_ownVoices]: [key] names its assets, [stem] is the voice's file
/// name, [files] the size of each file.
ModelPack _ownVoicePack(
  String id,
  String title,
  String key,
  String stem,
  Map<String, int> files,
  String licence,
) => ModelPack(
  id: id,
  kind: PackKind.voice,
  title: title,
  sources: [
    for (final MapEntry(key: file, value: bytes) in files.entries)
      FileSource(url: '$_ownVoices/voice-$key.$file', bytes: bytes, path: file),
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

/// Sizes of one Opus-MT direction: config, vocab, source spm, target spm,
/// encoder, decoder.
ModelPack _mtPack(String from, String to, List<int> sizes) {
  final repo =
      '$_hf/opus-mt-$from-$to/resolve/${_xenovaRevisions['$from-$to']}';
  return _mtPackFrom(
    from,
    to,
    sizes,
    url: (file) => file.endsWith('.onnx') ? '$repo/onnx/$file' : '$repo/$file',
    licence: from == 'en' && to == 'de' ? _opusMtEnDeLicence : _opusMtLicence,
    source: '$_helsinki/opus-mt-$from-$to',
  );
}

/// Like [_mtPack] for a direction exported by this project (no Xenova export
/// exists): each file is a release asset named `opus-mt-<from>-<to>.<file>`.
/// [tiny] for an `opus-mt_tiny_*` model, whose name uses three-letter codes.
ModelPack _ownMtPack(
  String from,
  String to,
  List<int> sizes, {
  bool tiny = false,
}) => _mtPackFrom(
  from,
  to,
  sizes,
  url: (file) => '$_ownModels/opus-mt-$from-$to.$file',
  licence: _ownOpusMtLicence,
  source: tiny
      ? '$_helsinki/opus-mt_tiny_${_iso3[from]}-${_iso3[to]}'
      : '$_helsinki/opus-mt-$from-$to',
);

/// [_ownMtPack] for a tiny Opus-MT model (`opus-mt_tiny_*`).
ModelPack _tinyMtPack(String from, String to, List<int> sizes) =>
    _ownMtPack(from, to, sizes, tiny: true);

/// Three-letter codes of the languages with a tiny Opus-MT model.
const _iso3 = {'en': 'eng', 'es': 'spa', 'ca': 'cat'};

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
      for (final (i, file) in _mtFiles.indexed)
        FileSource(url: url(file), bytes: sizes[i], path: file),
    ],
    memoryBytes: sizes[4] + sizes[5],
    licence: licence,
    source: source,
  );
}

/// The files of an Opus-MT pack, in the order of the sizes list.
const _mtFiles = [
  'config.json',
  'vocab.json',
  'source.spm',
  'target.spm',
  'encoder_model_quantized.onnx',
  'decoder_model_merged_quantized.onnx',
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
  _asrPack(
    englishAsrPackId,
    'Speech recognition English',
    'sherpa-onnx-nemo-parakeet_tdt_transducer_110m-en-36000-int8',
    108035095,
    131113202 + 3955863 + 1411403,
    'NVIDIA Parakeet-TDT 110M (CC BY 4.0), int8 conversion by the sherpa-onnx '
        'project.',
    source: 'https://huggingface.co/nvidia/parakeet-tdt_ctc-110m',
  ),
  _asrPack(
    spanishAsrPackId,
    'Speech recognition Spanish',
    'sherpa-onnx-nemo-fast-conformer-transducer-es-1424-int8',
    107246685,
    131113475 + 3955863 + 1408182,
    'NVIDIA STT Spanish FastConformer Hybrid Large PC (CC BY 4.0); its '
        'transducer branch converted to int8 by the sherpa-onnx project.',
    source:
        'https://huggingface.co/nvidia/stt_es_fastconformer_hybrid_large_pc',
  ),
  ModelPack(
    id: frenchAsrPackId,
    kind: PackKind.asr,
    title: 'Speech recognition French',
    sources: [
      for (final (file, bytes) in const [
        ('encoder.int8.onnx', 131113725),
        ('decoder.int8.onnx', 3955863),
        ('joiner.int8.onnx', 1408182),
        ('tokens.txt', 10943),
      ])
        FileSource(url: '$_ownAsr2/asr-fr.$file', bytes: bytes, path: file),
    ],
    memoryBytes: 131113725 + 3955863 + 1408182,
    licence:
        'NVIDIA STT French FastConformer Hybrid Large PC (CC BY 4.0); its '
        'transducer branch exported to ONNX and quantized to int8 by this '
        'project.',
    source:
        'https://huggingface.co/nvidia/stt_fr_fastconformer_hybrid_large_pc',
  ),
  _asrPack(
    germanAsrPackId,
    'Speech recognition German',
    'sherpa-onnx-nemo-transducer-stt_de_fastconformer_hybrid_large_pc-int8',
    108124747,
    131114014 + 3955863 + 1408183,
    'NVIDIA STT German FastConformer Hybrid Large PC (CC BY 4.0); its '
        'transducer branch converted to int8 by the sherpa-onnx project.',
    source:
        'https://huggingface.co/nvidia/stt_de_fastconformer_hybrid_large_pc',
  ),
  ModelPack(
    id: 'asr-sk',
    kind: PackKind.asr,
    title: 'Speech recognition Slovak',
    sources: [
      for (final (file, bytes) in const [
        ('encoder.int8.onnx', 70478964),
        ('decoder.int8.onnx', 1044051),
        ('joiner.int8.onnx', 766711),
        ('tokens.txt', 16568),
      ])
        FileSource(url: '$_slovakAsr/$file', bytes: bytes, path: file),
    ],
    memoryBytes: 70478964 + 1044051 + 766711,
    licence:
        'zipformer2-66m-streaming-sk by neurlang (CC BY 4.0), fine-tuned '
        'from the k2-fsa icefall streaming Zipformer (Apache-2.0).',
    source: 'https://huggingface.co/neurlang/zipformer2-66m-streaming-sk',
  ),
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
      for (final (file, bytes) in const [
        ('encoder.int8.onnx', 137421319),
        ('decoder.int8.onnx', 3464344),
        ('joiner.int8.onnx', 913589),
        ('tokens.txt', 1955),
      ])
        FileSource(url: '$_ownAsr/asr-ca.$file', bytes: bytes, path: file),
    ],
    memoryBytes: 137421319 + 3464344 + 913589,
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
  _mtPack('en', 'fr', [1411, 1458196, 778395, 802397, 50090398, 57381512]),
  _mtPack('fr', 'en', [1411, 1458196, 802397, 778395, 50090398, 57381512]),
  _mtPack('en', 'de', [1411, 1389436, 768489, 796845, 49366942, 56652404]),
  _mtPack('de', 'en', [1376, 1389436, 796845, 768489, 49366942, 56652404]),
  // The tiny Opus-MT models (opus-mt_tiny_*): English, Spanish and Catalan.
  _tinyMtPack('en', 'es', [957, 788996, 819637, 819637, 14894312, 19750311]),
  _tinyMtPack('es', 'en', [957, 788609, 819359, 819359, 14894312, 19750311]),
  _tinyMtPack('en', 'ca', [957, 784700, 816635, 816635, 14894311, 19750310]),
  _tinyMtPack('ca', 'en', [957, 784803, 816709, 816709, 14894311, 19750310]),
  _tinyMtPack('es', 'ca', [957, 811007, 831362, 831362, 14894311, 19750310]),
  _tinyMtPack('ca', 'es', [957, 811522, 831666, 831666, 14894312, 19750311]),
  // Slovak: no tiny models exist.
  _ownMtPack('en', 'sk', [1381, 1461131, 789505, 829895, 50337069, 88638054]),
  _ownMtPack('sk', 'en', [1381, 1461131, 829895, 789505, 50337070, 88638055]),
  _ownMtPack('sk', 'es', [1381, 1436382, 827489, 813993, 49524014, 86997651]),
];
