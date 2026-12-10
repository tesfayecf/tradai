import 'dart:convert';
import 'dart:typed_data';

/// A SentencePiece unigram tokenizer, read from a serialized `.spm` model.
///
/// It reproduces SentencePiece's segmentation for models that use the default
/// settings of the Opus-MT models: the text is normalized with the model's
/// character map (NFKC for these models), whitespace is collapsed, a dummy
/// prefix is added, and the Viterbi path over piece scores is chosen.
class SentencePiece {
  SentencePiece._(
    this._scores,
    this._maxPieceLength,
    this._unknownScore,
    this._charsMap,
    this._ids,
  );

  /// Parses a serialized SentencePiece `ModelProto`.
  ///
  /// With [keepIds] the position of every piece in the model is kept, so
  /// [idOf] can map the pieces of [encode] to the ids the model was trained
  /// with. (The Opus-MT models use their own `vocab.json` instead.)
  ///
  /// Throws a [FormatException] if [bytes] is not a valid protobuf message.
  factory SentencePiece.fromBytes(Uint8List bytes, {bool keepIds = false}) {
    final scores = <String, double>{};
    final ids = keepIds ? <String, int>{} : null;
    var pieceCount = 0;
    var maxLength = 1;
    var minScore = double.infinity;
    _CharsMap? charsMap;
    final model = _ProtoReader(bytes);
    while (!model.isAtEnd) {
      final (field, wireType) = model.readTag();
      switch ((field, wireType)) {
        case (1, _wireLengthDelimited):
          final piece = _readPiece(model.readBytes());
          ids?[piece.text] = pieceCount;
          pieceCount++;
          if (piece.type != _typeNormal && piece.type != _typeUserDefined) {
            break;
          }
          if (piece.type == _typeNormal && piece.score < minScore) {
            minScore = piece.score;
          }
          scores[piece.text] = piece.score;
          final length = piece.text.runes.length;
          if (length > maxLength) maxLength = length;
        case (3, _wireLengthDelimited):
          charsMap = _readNormalizer(model.readBytes());
        default:
          model.skip(wireType);
      }
    }
    if (scores.isEmpty) {
      throw const FormatException('The model contains no usable pieces');
    }
    // SentencePiece scores an unknown character just below the worst piece.
    final unknownScore = _toFloat32(
      (minScore.isFinite ? minScore : 0) - _unknownPenalty,
    );
    return SentencePiece._(scores, maxLength, unknownScore, charsMap, ids);
  }

  static const int _wireVarint = 0;
  static const int _wireFixed64 = 1;
  static const int _wireLengthDelimited = 2;
  static const int _wireFixed32 = 5;

  static const int _typeNormal = 1;
  static const int _typeUserDefined = 4;

  static const double _unknownPenalty = 10;

  /// The marker that stands for a space inside pieces.
  static const String spaceMarker = '▁';

  final Map<String, double> _scores;
  final int _maxPieceLength;
  final double _unknownScore;
  final _CharsMap? _charsMap;
  final Map<String, int>? _ids;

  static final Float32List _float32 = Float32List(1);

  /// Rounds [value] to single precision, as SentencePiece computes in floats.
  static double _toFloat32(double value) {
    _float32[0] = value;
    return _float32[0];
  }

  static ({String text, double score, int type}) _readPiece(Uint8List bytes) {
    final reader = _ProtoReader(bytes);
    var text = '';
    var score = 0.0;
    var type = _typeNormal;
    while (!reader.isAtEnd) {
      final (field, wireType) = reader.readTag();
      switch ((field, wireType)) {
        case (1, _wireLengthDelimited):
          text = utf8.decode(reader.readBytes());
        case (2, _wireFixed32):
          score = reader.readFloat32();
        case (3, _wireVarint):
          type = reader.readVarint();
        default:
          reader.skip(wireType);
      }
    }
    return (text: text, score: score, type: type);
  }

  /// The precompiled character map of a `NormalizerSpec`, if it has one.
  static _CharsMap? _readNormalizer(Uint8List bytes) {
    final reader = _ProtoReader(bytes);
    while (!reader.isAtEnd) {
      final (field, wireType) = reader.readTag();
      if (field == 2 && wireType == _wireLengthDelimited) {
        final blob = reader.readBytes();
        return blob.isEmpty ? null : _CharsMap(blob);
      }
      reader.skip(wireType);
    }
    return null;
  }

  /// The id of [piece] in the model: its position in the piece list, or
  /// [unknownId] for a piece that is not in it (an unknown character).
  ///
  /// Throws a [StateError] unless the model was read with `keepIds`.
  int idOf(String piece) => _idTable[piece] ?? unknownId;

  /// The id of the unknown-character piece `<unk>` (0 in practice).
  int get unknownId => _idTable['<unk>'] ?? 0;

  /// The id of the beginning-of-sentence piece `<s>`.
  int get beginId => _idTable['<s>'] ?? (throw StateError('no <s> piece'));

  /// The id of the end-of-sentence piece `</s>`.
  int get endId => _idTable['</s>'] ?? (throw StateError('no </s> piece'));

  Map<String, int> get _idTable =>
      _ids ?? (throw StateError('The model was read without keepIds'));

  /// Splits [text] into pieces, each starting a word with [spaceMarker].
  ///
  /// Runs of unknown characters become one piece holding the raw characters.
  /// Empty or blank text gives an empty list.
  List<String> encode(String text) {
    final normalized = (_charsMap?.normalize(text) ?? text).trim().replaceAll(
      RegExp(r'\s+'),
      ' ',
    );
    if (normalized.isEmpty) return const [];
    final marked = '$spaceMarker${normalized.replaceAll(' ', spaceMarker)}';

    // Offsets of each code point; the last entry is the end of the text.
    final starts = <int>[];
    var offset = 0;
    for (final rune in marked.runes) {
      starts.add(offset);
      offset += rune > 0xFFFF ? 2 : 1;
    }
    starts.add(marked.length);
    final count = starts.length - 1;

    // best[e] is the best score of a segmentation of the first e code points;
    // from[e] is where its last piece starts. Ties go to the longest piece.
    final best = Float32List(count + 1);
    final from = List<int>.filled(count + 1, 0);
    final isUnknown = List<bool>.filled(count + 1, false);
    best.fillRange(1, count + 1, double.negativeInfinity);
    for (var begin = 0; begin < count; begin++) {
      final limit = begin + _maxPieceLength < count
          ? begin + _maxPieceLength
          : count;
      var hasSingle = false;
      for (var end = begin + 1; end <= limit; end++) {
        final score = _scores[marked.substring(starts[begin], starts[end])];
        if (score == null) continue;
        if (end == begin + 1) hasSingle = true;
        _relax(best, from, isUnknown, begin, end, score, unknown: false);
      }
      if (!hasSingle) {
        _relax(
          best,
          from,
          isUnknown,
          begin,
          begin + 1,
          _unknownScore,
          unknown: true,
        );
      }
    }

    final pieces = <String>[];
    var wasUnknown = false;
    for (var end = count; end > 0; end = from[end]) {
      final piece = marked.substring(starts[from[end]], starts[end]);
      if (isUnknown[end] && wasUnknown) {
        pieces[pieces.length - 1] = piece + pieces.last;
      } else {
        pieces.add(piece);
      }
      wasUnknown = isUnknown[end];
    }
    return pieces.reversed.toList();
  }

  /// Keeps the edge `begin -> end` when it beats the best path to [end].
  ///
  /// Edges are relaxed in order of [begin], so the strict comparison keeps the
  /// earliest start (the longest piece) on equal scores.
  static void _relax(
    Float32List best,
    List<int> from,
    List<bool> isUnknown,
    int begin,
    int end,
    double score, {
    required bool unknown,
  }) {
    final candidate = _toFloat32(best[begin] + score);
    if (candidate > best[end]) {
      best[end] = candidate;
      from[end] = begin;
      isUnknown[end] = unknown;
    }
  }

  /// Joins [pieces] back into text: spaces are restored and the ends trimmed.
  static String decodePieces(List<String> pieces) =>
      pieces.join().replaceAll(spaceMarker, ' ').trim();
}

/// SentencePiece's precompiled character map: a Darts double-array trie that
/// maps byte sequences to replacement strings (NFKC and similar rules).
class _CharsMap {
  _CharsMap(Uint8List blob)
    : _units = ByteData.sublistView(blob, 4, 4 + _trieSize(blob)),
      _replacements = Uint8List.sublistView(blob, 4 + _trieSize(blob));

  final ByteData _units;
  final Uint8List _replacements;

  static int _trieSize(Uint8List blob) {
    if (blob.length < 4) {
      throw const FormatException('Truncated character map');
    }
    final size = ByteData.sublistView(blob).getUint32(0, Endian.little);
    if (size % 4 != 0 || 4 + size > blob.length) {
      throw const FormatException('Invalid character map');
    }
    return size;
  }

  /// The unit at [index]; one past the end reads as a unit that matches no
  /// byte.
  int _unit(int index) => index * 4 < _units.lengthInBytes
      ? _units.getUint32(index * 4, Endian.little)
      : 0x80000000;

  /// Applies the longest matching rule at each position of [text].
  String normalize(String text) {
    final input = utf8.encode(text);
    final output = BytesBuilder(copy: false);
    var position = 0;
    while (position < input.length) {
      var matchLength = 0;
      var matchValue = 0;
      // Walk the trie along the bytes, remembering the longest key found.
      var node = 0;
      var unit = _unit(node);
      node ^= _offset(unit);
      for (var i = position; i < input.length; i++) {
        node ^= input[i];
        unit = _unit(node);
        if (_label(unit) != input[i]) break;
        node ^= _offset(unit);
        if ((unit >> 8) & 1 == 1) {
          matchLength = i - position + 1;
          matchValue = _unit(node) & 0x7FFFFFFF;
        }
      }
      if (matchLength == 0) {
        final length = _characterLength(input[position]);
        final end = position + length < input.length
            ? position + length
            : input.length;
        output.add(input.sublist(position, end));
        position = end;
      } else {
        var end = matchValue;
        while (end < _replacements.length && _replacements[end] != 0) {
          end++;
        }
        output.add(_replacements.sublist(matchValue, end));
        position += matchLength;
      }
    }
    return utf8.decode(output.takeBytes(), allowMalformed: true);
  }

  static int _offset(int unit) => (unit >> 10) << ((unit & 0x200) >> 6);

  static int _label(int unit) => unit & 0x800000FF;

  /// The byte length of the UTF-8 character that starts with [lead].
  static int _characterLength(int lead) => switch (lead) {
    >= 0xF0 => 4,
    >= 0xE0 => 3,
    >= 0xC0 => 2,
    _ => 1,
  };
}

/// A minimal reader for the protobuf wire format.
class _ProtoReader {
  _ProtoReader(this._bytes) : _data = ByteData.sublistView(_bytes);

  final Uint8List _bytes;
  final ByteData _data;
  int _position = 0;

  bool get isAtEnd => _position >= _bytes.length;

  /// Reads a field key and returns its number and wire type.
  (int field, int wireType) readTag() {
    final key = readVarint();
    return (key >> 3, key & 7);
  }

  int readVarint() {
    var result = 0;
    for (var shift = 0; shift < 64; shift += 7) {
      _require(1);
      final byte = _bytes[_position++];
      result |= (byte & 0x7F) << shift;
      if (byte & 0x80 == 0) return result;
    }
    throw const FormatException('Varint is longer than 10 bytes');
  }

  double readFloat32() {
    _require(4);
    final value = _data.getFloat32(_position, Endian.little);
    _position += 4;
    return value;
  }

  /// Reads a length-delimited payload without copying it.
  Uint8List readBytes() {
    final length = readVarint();
    _require(length);
    final view = Uint8List.sublistView(_bytes, _position, _position + length);
    _position += length;
    return view;
  }

  /// Skips a field value of the given wire type.
  void skip(int wireType) {
    switch (wireType) {
      case SentencePiece._wireVarint:
        readVarint();
      case SentencePiece._wireFixed64:
        _require(8);
        _position += 8;
      case SentencePiece._wireLengthDelimited:
        readBytes();
      case SentencePiece._wireFixed32:
        _require(4);
        _position += 4;
      default:
        throw FormatException('Unsupported protobuf wire type $wireType');
    }
  }

  void _require(int length) {
    if (length < 0 || _position + length > _bytes.length) {
      throw const FormatException('Truncated protobuf message');
    }
  }
}
