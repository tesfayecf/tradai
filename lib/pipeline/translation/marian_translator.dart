import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../../core/ort/ort_api.dart';
import 'sentencepiece.dart';
import 'translator.dart';

/// An Opus-MT (Marian) translator that runs the ONNX encoder and decoder
/// through [OrtRuntime] and decodes greedily.
///
/// The model directory holds `encoder_model_quantized.onnx`,
/// `decoder_model_merged_quantized.onnx`, `source.spm`, `target.spm`,
/// `vocab.json` and `config.json`, plus `target_vocab.json` for models with
/// separate vocabularies. The merged decoder runs the first step without past
/// key values and every later step with them (`use_cache_branch`), so each
/// step feeds only the newest token instead of the whole prefix.
class MarianTranslator implements Translator {
  MarianTranslator._(
    this._encoder,
    this._decoder,
    this._sourcePieces,
    this._sourceIds,
    this._targetPieces,
    this._unkId,
    this._startId,
    this._padId,
    this._eosId,
    this._layers,
    this._heads,
    this._headSize,
    this.sizeBytes,
  );

  /// Loads the model in [directory] using the runtime [ort].
  ///
  /// Only single-target models are supported: no `>>xxx<<` target-language
  /// token is added to the source.
  factory MarianTranslator(String directory, OrtRuntime ort) {
    String path(String name) => '$directory${Platform.pathSeparator}$name';

    final config = jsonDecode(
      File(path('config.json')).readAsStringSync(),
    ) as Map<String, dynamic>;
    final heads = config['decoder_attention_heads'] as int;
    final sourceVocab = _readVocabulary(path('vocab.json'));
    final targetVocabFile = File(path('target_vocab.json'));
    final targetVocab = targetVocabFile.existsSync()
        ? _readVocabulary(targetVocabFile.path)
        : sourceVocab;

    final unkId = sourceVocab[_unknownPiece];
    if (unkId == null) {
      throw const FormatException('vocab.json has no $_unknownPiece entry');
    }
    final sourcePieces = SentencePiece.fromBytes(
      File(path('source.spm')).readAsBytesSync(),
    );
    final encoderFile = File(path('encoder_model_quantized.onnx'));
    final decoderFile = File(path(decoderFileName));
    final sizeBytes = encoderFile.lengthSync() + decoderFile.lengthSync();

    final encoder = ort.createSession(encoderFile.path);
    final OrtSessionRunner decoder;
    try {
      decoder = ort.createSession(decoderFile.path);
    } catch (_) {
      encoder.dispose();
      rethrow;
    }
    return MarianTranslator._(
      encoder,
      decoder,
      sourcePieces,
      sourceVocab,
      _invert(targetVocab),
      unkId,
      config['decoder_start_token_id'] as int,
      config['pad_token_id'] as int,
      config['eos_token_id'] as int,
      config['decoder_layers'] as int,
      heads,
      (config['d_model'] as int) ~/ heads,
      sizeBytes,
    );
  }

  /// The decoder file of a translation pack.
  static const String decoderFileName = 'decoder_model_merged_quantized.onnx';

  static const String _unknownPiece = '<unk>';
  static const int _maxSourceTokens = 256;
  static const int _maxNewTokens = 256;

  final OrtSessionRunner _encoder;
  final OrtSessionRunner _decoder;
  final SentencePiece _sourcePieces;
  final Map<String, int> _sourceIds;
  final List<String?> _targetPieces;
  final int _unkId;
  final int _startId;
  final int _padId;
  final int _eosId;
  final int _layers;
  final int _heads;
  final int _headSize;

  /// The combined size of the encoder and decoder files, in bytes.
  final int sizeBytes;

  static Map<String, int> _readVocabulary(String path) {
    final json = jsonDecode(File(path).readAsStringSync()) as Map;
    return {
      for (final MapEntry(:key, :value) in json.entries)
        key as String: value as int,
    };
  }

  static List<String?> _invert(Map<String, int> vocabulary) {
    final pieces = List<String?>.filled(
      vocabulary.values.reduce((a, b) => a > b ? a : b) + 1,
      null,
    );
    for (final MapEntry(:key, :value) in vocabulary.entries) {
      pieces[value] = key;
    }
    return pieces;
  }

  /// Translates [text], which should be a single sentence.
  ///
  /// The source is cut to 256 tokens, so callers split long input first.
  /// Blank text gives an empty string.
  @override
  String translate(String text) {
    final pieces = _sourcePieces.encode(text);
    if (pieces.isEmpty) return '';
    final ids = _encode(pieces);
    final length = ids.length;
    final attention = OrtInput.int64(
      Int64List(length)..fillRange(0, length, 1),
      [1, length],
    );

    final encoded = _encoder.run(
      {
        'input_ids': OrtInput.int64(Int64List.fromList(ids), [1, length]),
        'attention_mask': attention,
      },
      const ['last_hidden_state'],
    )['last_hidden_state']!;
    final hidden = OrtInput.float32(encoded.data, encoded.shape);

    final maxNewTokens = _min(_maxNewTokens, 2 * length + 16);
    final generated = <int>[_startId];
    // Past key values by input name: empty before the first step, then the
    // previous step's `present.*` outputs. The cross-attention ones
    // (`.encoder.`) depend only on the source, so they come from the first
    // step and are not read again.
    final past = <String, OrtInput>{
      for (final name in _pastNames)
        name: OrtInput.float32(Float32List(0), [1, _heads, 0, _headSize]),
    };
    for (var step = 0; step < maxNewTokens; step++) {
      final first = step == 0;
      final outputs = _decoder.run(
        {
          'input_ids': OrtInput.int64(Int64List.fromList([generated.last]), [
            1,
            1,
          ]),
          'encoder_attention_mask': attention,
          'encoder_hidden_states': hidden,
          'use_cache_branch': OrtInput.boolean([!first], [1]),
          ...past,
        },
        [
          'logits',
          for (final name in _pastNames)
            if (first || !name.contains('.encoder.'))
              name.replaceFirst('past_key_values', 'present'),
        ],
      );
      for (final MapEntry(key: name, value: tensor) in outputs.entries) {
        if (name == 'logits') continue;
        past[name.replaceFirst('present', 'past_key_values')] =
            OrtInput.float32(tensor.data, tensor.shape);
      }
      final next = _argmax(outputs['logits']!.data);
      generated.add(next);
      if (next == _eosId) break;
      // Greedy decoding can fall into a loop that repeats a phrase; stop and
      // keep a single copy.
      final trimmed = trimRepeatedTail(_decode(generated));
      if (trimmed != null) return trimmed;
    }
    return _decode(generated);
  }

  /// Names of the decoder's past key value inputs, layer by layer.
  late final List<String> _pastNames = [
    for (var layer = 0; layer < _layers; layer++)
      for (final kind in ['decoder', 'encoder'])
        for (final part in ['key', 'value'])
          'past_key_values.$layer.$kind.$part',
  ];

  List<int> _encode(List<String> pieces) {
    final ids = [for (final piece in pieces) _sourceIds[piece] ?? _unkId];
    if (ids.length > _maxSourceTokens - 1) {
      ids.length = _maxSourceTokens - 1;
    }
    return ids..add(_eosId);
  }

  /// The index of the largest logit, never choosing the padding token.
  int _argmax(Float32List logits) {
    var best = -1;
    var bestValue = double.negativeInfinity;
    for (var i = 0; i < logits.length; i++) {
      if (i == _padId) continue;
      if (best < 0 || logits[i] > bestValue) {
        best = i;
        bestValue = logits[i];
      }
    }
    return best;
  }

  String _decode(List<int> ids) {
    final pieces = <String>[];
    for (final id in ids) {
      if (id == _padId || id == _eosId || id >= _targetPieces.length) continue;
      final piece = _targetPieces[id];
      if (piece == null || piece == _unknownPiece || _isLanguageToken(piece)) {
        continue;
      }
      pieces.add(piece);
    }
    return restoreByteCodes(SentencePiece.decodePieces(pieces));
  }

  static bool _isLanguageToken(String piece) =>
      piece.startsWith('>>') && piece.endsWith('<<');

  static int _min(int a, int b) => a < b ? a : b;

  /// Releases the encoder and decoder sessions.
  @override
  void dispose() {
    _encoder.dispose();
    _decoder.dispose();
  }
}

/// If [text] ends with the same segment twice or more (`… S S`), returns the
/// text with a single copy, trimmed; otherwise null. Segments shorter than
/// [minUnit] characters are ignored so that intended repeats such as
/// "muy, muy" stay.
String? trimRepeatedTail(String text, {int minUnit = 4}) {
  var current = text.trimRight();
  var trimmed = false;
  var found = true;
  while (found) {
    found = false;
    for (var size = minUnit; size <= current.length ~/ 2; size++) {
      final end = current.length;
      final unit = current.substring(end - size).trim();
      if (unit.length < minUnit) continue;
      final before = current.substring(0, end - size).trimRight();
      if (before.endsWith(unit)) {
        current = before;
        trimmed = found = true;
        break;
      }
    }
  }
  return trimmed ? current.trim() : null;
}

/// [text] with the letters that stand in it as codes of their UTF-8 bytes
/// written as letters: `<0xC3><0x92>bviament` is `Òbviament` and `Bras0xC30xADlia`
/// is `Brasília`.
///
/// The published Catalan models learnt from text in which another program had
/// left such codes, and spell letters they have no word piece for that way
/// (decision 0053). Bytes that make no letter, as when the answer was cut in
/// the middle of one, are dropped.
String restoreByteCodes(String text) => text.replaceAllMapped(
  _byteCodes,
  (run) => utf8
      .decode([
        for (final byte in _byteCode.allMatches(run[0]!))
          int.parse(byte[1]!, radix: 16),
      ], allowMalformed: true)
      .replaceAll('\uFFFD', ''),
);

/// One byte code; those of letters outside ASCII begin at 0x80.
final RegExp _byteCode = RegExp('<?0x([89A-F][0-9A-F])>?');
final RegExp _byteCodes = RegExp('(?:<?0x[89A-F][0-9A-F]>?)+(?:<?0x\$)?');
