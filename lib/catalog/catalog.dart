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

  /// The sherpa-onnx Omnilingual ASR CTC model: it is offline, so it decodes
  /// the whole utterance buffered so far each time.
  offlineOmnilingualCtc,
}

/// A speech recognizer inside its pack.
class AsrModel {
  /// A streaming transducer.
  const AsrModel({
    required this.packId,
    required String this.encoder,
    required String this.decoder,
    required String this.joiner,
    required this.tokens,
    required this.languages,
    this.languageOptions = const {},
  }) : kind = AsrKind.streamingTransducer,
       model = null;

  /// The offline Omnilingual CTC model, which is language-agnostic and so
  /// takes no language option.
  const AsrModel.omnilingual({
    required this.packId,
    required String this.model,
    required this.tokens,
    required this.languages,
  }) : kind = AsrKind.offlineOmnilingualCtc,
       encoder = null,
       decoder = null,
       joiner = null,
       languageOptions = const {};

  /// Pack holding the model.
  final String packId;

  /// How the model is run.
  final AsrKind kind;

  /// Encoder file of a streaming transducer, otherwise null.
  final String? encoder;

  /// Decoder file of a streaming transducer, otherwise null.
  final String? decoder;

  /// Joiner file of a streaming transducer, otherwise null.
  final String? joiner;

  /// Model file of an offline CTC model, otherwise null.
  final String? model;

  /// Token table.
  final String tokens;

  /// Languages this recognizer understands.
  final Set<String> languages;

  /// For multilingual streaming models: value of the per-stream `language`
  /// option for each language code. Empty for the other models.
  final Map<String, String> languageOptions;

  /// Whether one streaming model serves several languages and so needs the
  /// `language` option. The offline Omnilingual model serves several but
  /// takes none.
  bool get isMultilingual =>
      kind == AsrKind.streamingTransducer && languages.length > 1;

  /// Every file of the model, relative to the pack folder.
  List<String> get files => [?encoder, ?decoder, ?joiner, ?model, tokens];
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
    this.targetLanguageToken,
  });

  /// Pack holding the model.
  final String packId;

  /// Source language.
  final String from;

  /// Target language.
  final String to;

  /// Prefix token required by multi-target models (for example
  /// `>>cmn_Hans<<`), or null.
  final String? targetLanguageToken;
}

/// A language offered in the app.
class Language {
  const Language({
    required this.code,
    required this.englishName,
    required this.nativeName,
    required this.asrPackId,
    required this.voicePackId,
  });

  /// ISO 639-1 code.
  final String code;

  /// Name in English.
  final String englishName;

  /// Name in the language itself.
  final String nativeName;

  /// Recognizer pack used on the standard tier.
  final String asrPackId;

  /// Voice pack.
  final String voicePackId;
}

const _sherpaAsr =
    'https://github.com/k2-fsa/sherpa-onnx/releases/download/asr-models';
const _sherpaTts =
    'https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models';
const _hf = 'https://huggingface.co/Xenova';

/// GitHub release holding our own Opus-MT ONNX exports, one asset per file
/// named `opus-mt-<from>-<to>.<file>` (see DEVELOP.md, "Exporting translation
/// models").
const _ownModels =
    'https://github.com/tesfayecf/tradai/releases/download/models-1';

/// Language code of the pivot language for translation.
const pivotLanguage = 'en';

/// Pack id of the voice activity detector.
const vadPackId = 'vad-silero-v5';

/// Pack id of the multilingual high-tier recognizer.
const nemotronPackId = 'asr-nemotron-3.5-streaming';

/// Pack id of the offline Omnilingual recognizer (Catalan and Slovak).
const omnilingualPackId = 'asr-omnilingual';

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
      asrPackId: 'asr-en',
      voicePackId: 'voice-en',
    ),
    Language(
      code: 'es',
      englishName: 'Spanish',
      nativeName: 'Español',
      asrPackId: 'asr-es',
      voicePackId: 'voice-es',
    ),
    Language(
      code: 'fr',
      englishName: 'French',
      nativeName: 'Français',
      asrPackId: 'asr-fr',
      voicePackId: 'voice-fr',
    ),
    Language(
      code: 'de',
      englishName: 'German',
      nativeName: 'Deutsch',
      asrPackId: 'asr-de',
      voicePackId: 'voice-de',
    ),
    Language(
      code: 'ru',
      englishName: 'Russian',
      nativeName: 'Русский',
      asrPackId: 'asr-ru',
      voicePackId: 'voice-ru',
    ),
    Language(
      code: 'zh',
      englishName: 'Chinese',
      nativeName: '中文',
      asrPackId: 'asr-zh',
      voicePackId: 'voice-zh',
    ),
    Language(
      code: 'ca',
      englishName: 'Catalan',
      nativeName: 'Català',
      asrPackId: omnilingualPackId,
      voicePackId: 'voice-ca',
    ),
    Language(
      code: 'sk',
      englishName: 'Slovak',
      nativeName: 'Slovenčina',
      asrPackId: omnilingualPackId,
      voicePackId: 'voice-sk',
    ),
  ];

  /// The voice activity detector.
  static const VadModel vad = VadModel(
    packId: vadPackId,
    model: 'silero_vad_v5.onnx',
  );

  /// Recognizers by pack id.
  static const Map<String, AsrModel> recognizers = {
    'asr-en': AsrModel(
      packId: 'asr-en',
      encoder: 'encoder.onnx',
      decoder: 'decoder.onnx',
      joiner: 'joiner.onnx',
      tokens: 'tokens.txt',
      languages: {'en'},
    ),
    'asr-es': AsrModel(
      packId: 'asr-es',
      encoder: 'encoder.onnx',
      decoder: 'decoder.onnx',
      joiner: 'joiner.onnx',
      tokens: 'tokens.txt',
      languages: {'es'},
    ),
    'asr-fr': AsrModel(
      packId: 'asr-fr',
      encoder: 'encoder.onnx',
      decoder: 'decoder.onnx',
      joiner: 'joiner.onnx',
      tokens: 'tokens.txt',
      languages: {'fr'},
    ),
    'asr-de': AsrModel(
      packId: 'asr-de',
      encoder: 'encoder.onnx',
      decoder: 'decoder.onnx',
      joiner: 'joiner.onnx',
      tokens: 'tokens.txt',
      languages: {'de'},
    ),
    'asr-ru': AsrModel(
      packId: 'asr-ru',
      encoder: 'encoder.int8.onnx',
      decoder: 'decoder.onnx',
      joiner: 'joiner.int8.onnx',
      tokens: 'tokens.txt',
      languages: {'ru'},
    ),
    'asr-zh': AsrModel(
      packId: 'asr-zh',
      encoder: 'encoder.int8.onnx',
      decoder: 'decoder.onnx',
      joiner: 'joiner.int8.onnx',
      tokens: 'tokens.txt',
      languages: {'zh'},
    ),
    nemotronPackId: AsrModel(
      packId: nemotronPackId,
      encoder: 'encoder.int8.onnx',
      decoder: 'decoder.int8.onnx',
      joiner: 'joiner.int8.onnx',
      tokens: 'tokens.txt',
      languages: {'en', 'es', 'fr', 'de', 'ru', 'zh', 'sk'},
      languageOptions: {
        'en': 'en',
        'es': 'es',
        'fr': 'fr',
        'de': 'de',
        'ru': 'ru',
        'zh': 'zh',
        'sk': 'sk',
      },
    ),
    omnilingualPackId: AsrModel.omnilingual(
      packId: omnilingualPackId,
      model: 'model.int8.onnx',
      tokens: 'tokens.txt',
      languages: {'ca', 'sk'},
    ),
  };

  /// Voices by pack id.
  static const Map<String, VoiceModel> voices = {
    'voice-en': VoiceModel(
      packId: 'voice-en',
      model: 'en_US-amy-medium.onnx',
      modelConfig: 'en_US-amy-medium.onnx.json',
      tokens: 'tokens.txt',
      language: 'en',
      espeakVoice: 'en-us',
    ),
    'voice-es': VoiceModel(
      packId: 'voice-es',
      model: 'es_ES-davefx-medium.onnx',
      modelConfig: 'es_ES-davefx-medium.onnx.json',
      tokens: 'tokens.txt',
      language: 'es',
      espeakVoice: 'es',
    ),
    'voice-fr': VoiceModel(
      packId: 'voice-fr',
      model: 'fr_FR-siwis-medium.onnx',
      modelConfig: 'fr_FR-siwis-medium.onnx.json',
      tokens: 'tokens.txt',
      language: 'fr',
      espeakVoice: 'fr',
    ),
    'voice-de': VoiceModel(
      packId: 'voice-de',
      model: 'de_DE-thorsten-medium.onnx',
      modelConfig: 'de_DE-thorsten-medium.onnx.json',
      tokens: 'tokens.txt',
      language: 'de',
      espeakVoice: 'de',
    ),
    'voice-ru': VoiceModel(
      packId: 'voice-ru',
      model: 'ru_RU-irina-medium.onnx',
      modelConfig: 'ru_RU-irina-medium.onnx.json',
      tokens: 'tokens.txt',
      language: 'ru',
      espeakVoice: 'ru',
    ),
    'voice-zh': VoiceModel(
      packId: 'voice-zh',
      model: 'zh_CN-huayan-medium.onnx',
      modelConfig: 'zh_CN-huayan-medium.onnx.json',
      tokens: 'tokens.txt',
      language: 'zh',
      espeakVoice: 'cmn',
    ),
    'voice-ca': VoiceModel(
      packId: 'voice-ca',
      model: 'ca_ES-upc_ona-medium.onnx',
      modelConfig: 'ca_ES-upc_ona-medium.onnx.json',
      tokens: 'tokens.txt',
      language: 'ca',
      espeakVoice: 'ca',
    ),
    'voice-sk': VoiceModel(
      packId: 'voice-sk',
      model: 'sk_SK-lili-medium.onnx',
      modelConfig: 'sk_SK-lili-medium.onnx.json',
      tokens: 'tokens.txt',
      language: 'sk',
      espeakVoice: 'sk',
    ),
  };

  /// Translation directions by pack id.
  static final Map<String, TranslationModel> translations = {
    for (final code in ['es', 'fr', 'de', 'ru', 'zh', 'ca', 'sk']) ...{
      translationPackId('en', code): TranslationModel(
        packId: translationPackId('en', code),
        from: 'en',
        to: code,
        targetLanguageToken: _targetTokens['en-$code'],
      ),
      translationPackId(code, 'en'): TranslationModel(
        packId: translationPackId(code, 'en'),
        from: code,
        to: 'en',
        targetLanguageToken: _targetTokens['$code-en'],
      ),
    },
  };

  /// Target-language tokens required by multi-target Opus-MT models.
  static const Map<String, String> _targetTokens = {'en-zh': '>>cmn_Hans<<'};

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
  /// Catalan, which Nemotron lacks, the offline Omnilingual one).
  static AsrModel recognizerFor(String language, {required bool useNemotron}) {
    final nemotron = recognizers[nemotronPackId]!;
    return useNemotron && nemotron.languages.contains(language)
        ? nemotron
        : recognizers[Catalog.language(language).asrPackId]!;
  }

  /// The voice for [language].
  static VoiceModel voiceFor(String language) =>
      voices[Catalog.language(language).voicePackId]!;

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

  /// Every pack a conversation between [a] and [b] needs, in download order.
  static List<ModelPack> requiredPacks(
    String a,
    String b, {
    required bool useNemotron,
  }) {
    final ids = <String>{
      vadPackId,
      recognizerFor(a, useNemotron: useNemotron).packId,
      recognizerFor(b, useNemotron: useNemotron).packId,
      for (final m in translationRoute(a, b)) m.packId,
      for (final m in translationRoute(b, a)) m.packId,
      voiceFor(a).packId,
      voiceFor(b).packId,
    };
    return [for (final id in ids) pack(id)];
  }
}

const _opusMtLicence =
    'Opus-MT by Helsinki-NLP (Apache-2.0), ONNX export by Xenova.';
const _ownOpusMtLicence =
    'Opus-MT by Helsinki-NLP (Apache-2.0), ONNX export by this project.';
const _piperLicence = 'Piper voice; see the MODEL_CARD in the pack.';

ModelPack _asrPack(
  String id,
  String title,
  String archive,
  int bytes,
  int memoryBytes,
  String licence, {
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
  highTierOnly: highTierOnly,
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
  licence: licence,
);

/// Sizes of one Opus-MT direction: config, vocab, source spm, target spm,
/// encoder, decoder.
ModelPack _mtPack(String from, String to, List<int> sizes) {
  final repo = '$_hf/opus-mt-$from-$to/resolve/main';
  return _mtPackFrom(
    from,
    to,
    sizes,
    url: (file) => file.endsWith('.onnx') ? '$repo/onnx/$file' : '$repo/$file',
    licence: _opusMtLicence,
  );
}

/// Like [_mtPack] for a direction exported by this project (no Xenova export
/// exists): each file is a release asset named `opus-mt-<from>-<to>.<file>`.
ModelPack _ownMtPack(String from, String to, List<int> sizes) => _mtPackFrom(
  from,
  to,
  sizes,
  url: (file) => '$_ownModels/opus-mt-$from-$to.$file',
  licence: _ownOpusMtLicence,
);

ModelPack _mtPackFrom(
  String from,
  String to,
  List<int> sizes, {
  required String Function(String file) url,
  required String licence,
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
  );
}

/// The files of an Opus-MT pack, in the order of the sizes list.
const _mtFiles = [
  'config.json',
  'vocab.json',
  'source.spm',
  'target.spm',
  'encoder_model_quantized.onnx',
  'decoder_model_quantized.onnx',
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
    licence: 'Silero VAD (MIT).',
  ),
  _asrPack(
    'asr-en',
    'Speech recognition English',
    'sherpa-onnx-streaming-zipformer-en-kroko-2025-08-06',
    57267600,
    70092599 + 617488 + 336817,
    'Kroko streaming Zipformer (see README in the pack).',
  ),
  _asrPack(
    'asr-es',
    'Speech recognition Spanish',
    'sherpa-onnx-streaming-zipformer-es-kroko-2025-08-06',
    124394665,
    154878102 + 617488 + 336817,
    'Kroko streaming Zipformer (see README in the pack).',
  ),
  _asrPack(
    'asr-fr',
    'Speech recognition French',
    'sherpa-onnx-streaming-zipformer-fr-kroko-2025-08-06',
    57220361,
    70092599 + 617488 + 336817,
    'Kroko streaming Zipformer (see README in the pack).',
  ),
  _asrPack(
    'asr-de',
    'Speech recognition German',
    'sherpa-onnx-streaming-zipformer-de-kroko-2025-08-06',
    57565698,
    70091557 + 617489 + 336817,
    'Kroko streaming Zipformer (see README in the pack).',
  ),
  _asrPack(
    'asr-ru',
    'Speech recognition Russian',
    'sherpa-onnx-streaming-zipformer-small-ru-vosk-int8-2025-08-16',
    24110855,
    26214060 + 2093080 + 259417,
    'Vosk streaming Zipformer (Apache-2.0).',
  ),
  _asrPack(
    'asr-zh',
    'Speech recognition Chinese',
    'sherpa-onnx-streaming-zipformer-zh-int8-2025-06-30',
    132634597,
    161141793 + 5165083 + 1033416,
    'k2-fsa streaming Zipformer (Apache-2.0).',
  ),
  _asrPack(
    nemotronPackId,
    'Speech recognition, all languages (Nemotron 3.5)',
    'sherpa-onnx-nemotron-3.5-asr-streaming-0.6b-560ms-int8-2026-06-11',
    475271763,
    657601403 + 14978075 + 9504438,
    'NVIDIA Nemotron 3.5 ASR (see README in the pack).',
    highTierOnly: true,
  ),
  _asrPack(
    omnilingualPackId,
    'Speech recognition, Catalan and Slovak (Omnilingual)',
    'sherpa-onnx-omnilingual-asr-1600-languages-300M-ctc-v2-int8-2026-02-05',
    292313120,
    365841453,
    'Omnilingual ASR CTC 300M v2 by Meta Platforms (Apache-2.0), int8 '
        'export by sherpa-onnx.',
  ),
  _voicePack(
    'voice-en',
    'Voice English (Amy)',
    'vits-piper-en_US-amy-medium-int8',
    21028122,
    18681741,
  ),
  _voicePack(
    'voice-es',
    'Voice Spanish (Davefx)',
    'vits-piper-es_ES-davefx-medium-int8',
    21171632,
    18579718,
  ),
  _voicePack(
    'voice-fr',
    'Voice French (Siwis)',
    'vits-piper-fr_FR-siwis-medium-int8',
    20914888,
    18579718,
  ),
  _voicePack(
    'voice-de',
    'Voice German (Thorsten)',
    'vits-piper-de_DE-thorsten-medium-int8',
    20949833,
    18579705,
  ),
  _voicePack(
    'voice-ru',
    'Voice Russian (Irina)',
    'vits-piper-ru_RU-irina-medium-int8',
    21149417,
    18579710,
  ),
  _voicePack(
    'voice-zh',
    'Voice Chinese (Huayan)',
    'vits-piper-zh_CN-huayan-medium',
    67255926,
    63201423,
  ),
  _voicePack(
    'voice-ca',
    'Voice Catalan (Ona)',
    'vits-piper-ca_ES-upc_ona-medium-int8',
    21037706,
    18579711,
    licence:
        'Piper voice upc_ona; dataset CC BY-SA 3.0 ES (see the MODEL_CARD '
        'in the pack).',
  ),
  _voicePack(
    'voice-sk',
    'Voice Slovak (Lili)',
    'vits-piper-sk_SK-lili-medium-int8',
    21281868,
    18681745,
    licence: 'Piper voice lili; dataset CC0 (see the MODEL_CARD in the pack).',
  ),
  _mtPack('en', 'es', [1468, 1720044, 801636, 825924, 52899742, 59842102]),
  _mtPack('es', 'en', [1433, 1720044, 825924, 801636, 52899742, 59842102]),
  _mtPack('en', 'fr', [1411, 1458196, 778395, 802397, 50090398, 57010810]),
  _mtPack('fr', 'en', [1411, 1458196, 802397, 778395, 50090398, 57010810]),
  _mtPack('en', 'de', [1411, 1389436, 768489, 796845, 49366942, 56281702]),
  _mtPack('de', 'en', [1376, 1389436, 796845, 768489, 49366942, 56281702]),
  _mtPack('en', 'ru', [1376, 2726796, 802781, 1080169, 51628446, 58560874]),
  _mtPack('ru', 'en', [1376, 2726796, 1080169, 802781, 51628446, 58560874]),
  _mtPack('en', 'zh', [1503, 1747795, 806435, 804600, 52899742, 59842102]),
  _mtPack('zh', 'en', [1389, 1747906, 804677, 806530, 52899742, 59842102]),
  _ownMtPack('en', 'ca', [1381, 1255491, 802656, 814870, 47894829, 83345535]),
  _ownMtPack('ca', 'en', [1381, 1255491, 814870, 802656, 47894830, 83345536]),
  _ownMtPack('en', 'sk', [1381, 1461131, 789505, 829895, 50337069, 88272945]),
  _ownMtPack('sk', 'en', [1381, 1461131, 829895, 789505, 50337070, 88272946]),
];
