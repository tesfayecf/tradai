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
/// `decoder_model_quantized.onnx` (the decoder without past key values),
/// `source.spm`, `target.spm`, `vocab.json` and `config.json`, plus
/// `target_vocab.json` for models with separate vocabularies.
class MarianTranslator implements Translator {
  MarianTranslator._(
    this._encoder,
    this._decoder,
    this._sourcePieces,
    this._sourceIds,
    this._targetPieces,
    this._prefixId,
    this._unkId,
    this._startId,
    this._padId,
    this._eosId,
    this.sizeBytes,
  );

  /// Loads the model in [directory] using the runtime [ort].
  ///
  /// Multi-target models such as `opus-mt-en-zh` need
  /// [targetLanguageToken], for example `>>cmn_Hans<<`; it is added to the
  /// start of every source sentence. Throws an [ArgumentError] when the token
  /// is not in the vocabulary.
  factory MarianTranslator(
    String directory,
    OrtRuntime ort, {
    String? targetLanguageToken,
  }) {
    String path(String name) => '$directory${Platform.pathSeparator}$name';

    final config = jsonDecode(
      File(path('config.json')).readAsStringSync(),
    ) as Map<String, dynamic>;
    final sourceVocab = _readVocabulary(path('vocab.json'));
    final targetVocabFile = File(path('target_vocab.json'));
    final targetVocab = targetVocabFile.existsSync()
        ? _readVocabulary(targetVocabFile.path)
        : sourceVocab;

    final unkId = sourceVocab[_unknownPiece];
    if (unkId == null) {
      throw const FormatException('vocab.json has no $_unknownPiece entry');
    }
    final prefixId = targetLanguageToken == null
        ? null
        : sourceVocab[targetLanguageToken] ??
              (throw ArgumentError.value(
                targetLanguageToken,
                'targetLanguageToken',
                'is not in vocab.json',
              ));

    final sourcePieces = SentencePiece.fromBytes(
      File(path('source.spm')).readAsBytesSync(),
    );
    final encoderFile = File(path('encoder_model_quantized.onnx'));
    final decoderFile = File(path('decoder_model_quantized.onnx'));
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
      prefixId,
      unkId,
      config['decoder_start_token_id'] as int,
      config['pad_token_id'] as int,
      config['eos_token_id'] as int,
      sizeBytes,
    );
  }

  static const String _unknownPiece = '<unk>';
  static const int _maxSourceTokens = 256;
  static const int _maxNewTokens = 256;

  final OrtSessionRunner _encoder;
  final OrtSessionRunner _decoder;
  final SentencePiece _sourcePieces;
  final Map<String, int> _sourceIds;
  final List<String?> _targetPieces;
  final int? _prefixId;
  final int _unkId;
  final int _startId;
  final int _padId;
  final int _eosId;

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
    for (var step = 0; step < maxNewTokens; step++) {
      final logits = _decoder.run(
        {
          'input_ids': OrtInput.int64(Int64List.fromList(generated), [
            1,
            generated.length,
          ]),
          'encoder_attention_mask': attention,
          'encoder_hidden_states': hidden,
        },
        const ['logits'],
        lastRowOnly: true,
      )['logits']!;
      final next = _argmax(logits.data);
      generated.add(next);
      if (next == _eosId) break;
      // Greedy decoding can fall into a loop that repeats a phrase (seen with
      // en-zh on short inputs); stop and keep a single copy.
      final trimmed = trimRepeatedTail(_decode(generated));
      if (trimmed != null) return trimmed;
    }
    return _decode(generated);
  }

  List<int> _encode(List<String> pieces) {
    final prefix = _prefixId;
    final ids = [
      ?prefix,
      for (final piece in pieces) _sourceIds[piece] ?? _unkId,
    ];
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
    return SentencePiece.decodePieces(pieces);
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
