import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/pipeline/translation/sentencepiece.dart';

/// Builds protobuf wire-format messages for tiny hand-made models.
class _Proto {
  final BytesBuilder _out = BytesBuilder();

  Uint8List get bytes => _out.toBytes();

  static List<int> varint(int value) {
    final bytes = <int>[];
    var rest = value;
    while (rest > 0x7F) {
      bytes.add((rest & 0x7F) | 0x80);
      rest >>= 7;
    }
    return bytes..add(rest);
  }

  void _key(int field, int wireType) =>
      _out.add(varint((field << 3) | wireType));

  _Proto varintField(int field, int value) {
    _key(field, 0);
    _out.add(varint(value));
    return this;
  }

  _Proto fixed64Field(int field) {
    _key(field, 1);
    _out.add(List.filled(8, 0xAB));
    return this;
  }

  _Proto bytesField(int field, List<int> value) {
    _key(field, 2);
    _out.add(varint(value.length));
    _out.add(value);
    return this;
  }

  _Proto fixed32Field(int field, double value) {
    _key(field, 5);
    final data = ByteData(4)..setFloat32(0, value, Endian.little);
    _out.add(data.buffer.asUint8List());
    return this;
  }
}

const int _normal = 1;
const int _unknown = 2;
const int _control = 3;
const int _userDefined = 4;

/// A vocabulary entry: piece text, score and optional type (default normal).
typedef _Entry = (String, double, int?);

Uint8List _piece(_Entry entry) {
  final (text, score, type) = entry;
  final piece = _Proto()
      .bytesField(1, utf8.encode(text))
      .fixed32Field(2, score);
  if (type != null) piece.varintField(3, type);
  // A field that SentencePiece does not know must be skipped.
  return piece.varintField(15, 7).bytes;
}

/// A model with unknown fields of every wire type around the pieces.
Uint8List _model(List<_Entry> entries, {Uint8List? charsMap}) {
  final model = _Proto()
      .bytesField(2, [1, 2, 3])
      .varintField(9, 300)
      .fixed64Field(10);
  for (final entry in entries) {
    model.bytesField(1, _piece(entry));
  }
  if (charsMap != null) {
    final normalizer = _Proto()
        .bytesField(1, utf8.encode('custom'))
        .bytesField(2, charsMap);
    model.bytesField(3, normalizer.bytes);
  }
  return model.fixed32Field(11, 1.5).bytes;
}

/// A character map that rewrites "x" to "ab" (a one-key Darts double array).
Uint8List _xToAbCharsMap() {
  final units = ByteData(0x7A * 4);
  // The root has offset 1. The unit for the key 'x' (0x78) has a label, a leaf
  // flag and offset 1, which leads to the leaf unit holding the position of
  // the replacement in the string pool.
  units.setUint32(0, 1 << 10, Endian.little);
  units.setUint32(0x79 * 4, 0x78 | (1 << 8) | (1 << 10), Endian.little);
  units.setUint32(0x78 * 4, 0, Endian.little);
  final size = ByteData(4)..setUint32(0, units.lengthInBytes, Endian.little);
  return (BytesBuilder()
        ..add(size.buffer.asUint8List())
        ..add(units.buffer.asUint8List())
        ..add([...utf8.encode('ab'), 0]))
      .toBytes();
}

SentencePiece _tiny() => SentencePiece.fromBytes(
  _model([
    ('<unk>', 0, _unknown),
    ('<s>', 0, _control),
    ('▁', -3, null),
    ('a', -4, _normal),
    ('b', -4, _normal),
    ('c', -4, _normal),
    ('ab', -2, _normal),
    ('bc', -9, _normal),
    ('▁ab', -6, _normal),
    ('xyz', 0, _userDefined),
    ('z', 0, _control),
  ]),
);

/// Ground truth from transformers' `MarianTokenizer` on the Opus-MT models:
/// text, source ids (with the end-of-sentence id) and pieces.
const Map<String, List<(String, List<int>, List<String>)>> _cases = {
  'en-es': [
    (
      'Hello, how are you today?',
      [23067, 2, 284, 43, 37, 798, 63, 0],
      ['▁Hello', ',', '▁how', '▁are', '▁you', '▁today', '?'],
    ),
    (
      'The train to Barcelona leaves at 5 pm.',
      [32, 2423, 12, 1699, 7507, 77, 271, 898, 153, 4, 0],
      [
        '▁The',
        '▁train',
        '▁to',
        '▁Barcelona',
        '▁leaves',
        '▁at',
        '▁5',
        '▁p',
        'm',
        '.',
      ],
    ),
    (
      'I don\'t understand.',
      [65, 660, 59, 69, 1402, 4, 0],
      ['▁I', '▁don', '\'', 't', '▁understand', '.'],
    ),
  ],
  'en-de': [
    (
      'Hello, how are you today?',
      [16816, 2, 406, 48, 41, 950, 31, 0],
      ['▁Hello', ',', '▁how', '▁are', '▁you', '▁today', '?'],
    ),
    (
      'The train to Barcelona leaves at 5 pm.',
      [36, 4339, 12, 2669, 4867, 67, 173, 15754, 3, 0],
      [
        '▁The',
        '▁train',
        '▁to',
        '▁Barcelona',
        '▁leaves',
        '▁at',
        '▁5',
        '▁pm',
        '.',
      ],
    ),
    (
      'I don\'t understand.',
      [38, 413, 22, 46, 2104, 3, 0],
      ['▁I', '▁don', '\'', 't', '▁understand', '.'],
    ),
  ],
  'en-fr': [
    (
      'Hello, how are you today?',
      [10537, 2, 541, 52, 55, 1394, 54, 0],
      ['▁Hello', ',', '▁how', '▁are', '▁you', '▁today', '?'],
    ),
    (
      'The train to Barcelona leaves at 5 pm.',
      [35, 2238, 12, 7255, 9387, 71, 177, 19087, 3, 0],
      [
        '▁The',
        '▁train',
        '▁to',
        '▁Barcelona',
        '▁leaves',
        '▁at',
        '▁5',
        '▁pm',
        '.',
      ],
    ),
    (
      'I don\'t understand.',
      [47, 531, 6, 75, 2462, 3, 0],
      ['▁I', '▁don', '\'', 't', '▁understand', '.'],
    ),
  ],
  'es-en': [
    (
      '¿Dónde está la estación de tren?',
      [106, 10087, 103, 8, 3075, 3, 3677, 62, 0],
      ['▁¿', 'Dónde', '▁está', '▁la', '▁estación', '▁de', '▁tren', '?'],
    ),
    (
      'Me gustaría un café con leche, por favor.',
      [651, 5553, 19, 4603, 23, 6212, 2, 30, 1151, 4, 0],
      [
        '▁Me',
        '▁gustaría',
        '▁un',
        '▁café',
        '▁con',
        '▁leche',
        ',',
        '▁por',
        '▁favor',
        '.',
      ],
    ),
    ('No entiendo.', [150, 10, 8268, 4, 0], ['▁No', '▁en', 'tiendo', '.']),
    (
      'Bueno… no sé.',
      [8510, 167, 36, 6110, 4, 0],
      ['▁Bueno', '...', '▁no', '▁sé', '.'],
    ),
  ],
  'de-en': [
    (
      'Wie spät ist es?',
      [423, 8239, 29, 65, 31, 0],
      ['▁Wie', '▁spät', '▁ist', '▁es', '?'],
    ),
    (
      'Ich verstehe nicht.',
      [105, 11342, 51, 3, 0],
      ['▁Ich', '▁verstehe', '▁nicht', '.'],
    ),
    (
      'Der Zug nach Berlin fährt um fünf Uhr ab.',
      [119, 5064, 96, 668, 15646, 91, 1766, 1336, 245, 3, 0],
      [
        '▁Der',
        '▁Zug',
        '▁nach',
        '▁Berlin',
        '▁fährt',
        '▁um',
        '▁fünf',
        '▁Uhr',
        '▁ab',
        '.',
      ],
    ),
  ],
  'fr-en': [
    (
      'Où est la gare ?',
      [3716, 43, 8, 11090, 99, 0],
      ['▁Où', '▁est', '▁la', '▁gare', '▁?'],
    ),
    (
      'Je ne comprends pas.',
      [131, 76, 14425, 53, 3, 0],
      ['▁Je', '▁ne', '▁comprends', '▁pas', '.'],
    ),
    (
      'Je voudrais un café, s\'il vous plaît.',
      [131, 4329, 34, 6017, 2, 62, 6, 107, 88, 5631, 3, 0],
      [
        '▁Je',
        '▁voudrais',
        '▁un',
        '▁café',
        ',',
        '▁s',
        '\'',
        'il',
        '▁vous',
        '▁plaît',
        '.',
      ],
    ),
  ],
  'en-ca': [
    (
      'Hello, how are you today?',
      [23250, 2, 297, 47, 42, 896, 52, 0],
      ['▁Hello', ',', '▁how', '▁are', '▁you', '▁today', '?'],
    ),
    (
      'Where is the train station?',
      [4320, 27, 5, 3422, 3435, 52, 0],
      ['▁Where', '▁is', '▁the', '▁train', '▁station', '?'],
    ),
    (
      'The train to Barcelona leaves at 5 pm.',
      [39, 3422, 16, 145, 5512, 81, 418, 1360, 129, 3, 0],
      [
        '▁The',
        '▁train',
        '▁to',
        '▁Barcelona',
        '▁leaves',
        '▁at',
        '▁5',
        '▁p',
        'm',
        '.',
      ],
    ),
    (
      'I don\'t understand.',
      [60, 625, 11, 53, 1111, 3, 0],
      ['▁I', '▁don', '\'', 't', '▁understand', '.'],
    ),
  ],
  'ca-en': [
    (
      'On és l\'estació de tren?',
      [524, 34, 20, 8, 3533, 4, 3397, 49, 0],
      ['▁On', '▁és', '▁l', '\'', 'estació', '▁de', '▁tren', '?'],
    ),
    ('No ho entenc.', [165, 315, 23275, 3, 0], ['▁No', '▁ho', '▁entenc', '.']),
    (
      'Voldria un cafè amb llet, si us plau.',
      [31808, 26, 4313, 29, 6678, 2, 133, 119, 3678, 3, 0],
      [
        '▁Voldria',
        '▁un',
        '▁cafè',
        '▁amb',
        '▁llet',
        ',',
        '▁si',
        '▁us',
        '▁plau',
        '.',
      ],
    ),
    (
      'Bon dia, com estàs avui?',
      [5310, 266, 2, 46, 4441, 1193, 49, 0],
      ['▁Bon', '▁dia', ',', '▁com', '▁estàs', '▁avui', '?'],
    ),
  ],
  'en-sk': [
    ('Good morning.', [1591, 3246, 3, 0], ['▁Good', '▁morning', '.']),
    (
      'Where is the train station?',
      [746, 26, 4, 5987, 6244, 19, 0],
      ['▁Where', '▁is', '▁the', '▁train', '▁station', '?'],
    ),
    (
      'The train to Barcelona leaves at 5 pm.',
      [44, 5987, 7, 16419, 9160, 77, 166, 172, 30, 3, 0],
      [
        '▁The',
        '▁train',
        '▁to',
        '▁Barcelona',
        '▁leaves',
        '▁at',
        '▁5',
        '▁p',
        'm',
        '.',
      ],
    ),
    (
      'What time is it?',
      [184, 214, 26, 51, 19, 0],
      ['▁What', '▁time', '▁is', '▁it', '?'],
    ),
  ],
  'sk-en': [
    (
      'Kde je vlaková stanica?',
      [1925, 28, 19039, 62, 19542, 19, 0],
      ['▁Kde', '▁je', '▁vlakov', 'á', '▁stanica', '?'],
    ),
    ('Nerozumiem.', [393, 25503, 3, 0], ['▁Ne', 'rozumiem', '.']),
    (
      'Poprosím si kávu s mliekom.',
      [233, 2672, 11, 622, 64, 15124, 22, 32272, 3, 0],
      ['▁Po', 'pro', 's', 'ím', '▁si', '▁kávu', '▁s', '▁mliekom', '.'],
    ),
    (
      'Dobrý deň, ako sa máte dnes?',
      [7160, 812, 2, 57, 13, 1404, 1176, 19, 0],
      ['▁Dobrý', '▁deň', ',', '▁ako', '▁sa', '▁máte', '▁dnes', '?'],
    ),
  ],
};

void main() {
  group('SentencePiece ids', () {
    SentencePiece withIds() => SentencePiece.fromBytes(
      _model([
        ('<unk>', 0, _unknown),
        ('<s>', 0, _control),
        ('</s>', 0, _control),
        ('▁', -3, null),
        ('a', -4, _normal),
        ('▁ab', -2, _normal),
      ]),
      keepIds: true,
    );

    test('are the positions of the pieces, control pieces included', () {
      final model = withIds();
      expect(model.unknownId, 0);
      expect(model.beginId, 1);
      expect(model.endId, 2);
      expect(model.idOf('▁'), 3);
      expect(model.idOf('a'), 4);
      expect(model.idOf('▁ab'), 5);
    });

    test('an unknown piece gets the unknown id', () {
      final model = withIds();
      expect(model.idOf('▁zz'), 0);
      expect(model.encode('ab q').map(model.idOf).toList(), [5, 3, 0]);
    });

    test('are only available when asked for', () {
      final model = _tiny();
      expect(() => model.idOf('a'), throwsStateError);
      expect(() => model.beginId, throwsStateError);
    });
  });

  group('SentencePiece (hand-built models)', () {
    test('segments with the best total score', () {
      // "▁ab" scores -6 as one piece but -5 as "▁" + "ab".
      expect(_tiny().encode('ab'), ['▁', 'ab']);
      expect(_tiny().encode('abc'), ['▁', 'ab', 'c']);
    });

    test('collapses whitespace and adds the dummy prefix', () {
      expect(_tiny().encode('  a \t\n b  '), ['▁', 'a', '▁', 'b']);
    });

    test('returns nothing for blank text', () {
      expect(_tiny().encode(''), isEmpty);
      expect(_tiny().encode(' \t '), isEmpty);
    });

    test('prefers the earliest start on equal scores', () {
      final model = SentencePiece.fromBytes(
        _model([
          ('▁', -1, null),
          ('a', -2, null),
          ('b', -2, null),
          ('ab', -4, null),
        ]),
      );
      expect(model.encode('ab'), ['▁', 'ab']);
    });

    test('merges consecutive unknown characters into one piece', () {
      expect(_tiny().encode('aqqb'), ['▁', 'a', 'qq', 'b']);
      expect(_tiny().encode('qaq'), ['▁', 'q', 'a', 'q']);
    });

    test('does not use control pieces and allows user-defined ones', () {
      expect(_tiny().encode('z'), ['▁', 'z']);
      expect(_tiny().encode('xyz'), ['▁', 'xyz']);
    });

    test('keeps characters outside the basic plane whole', () {
      expect(_tiny().encode('a😀b'), ['▁', 'a', '😀', 'b']);
    });

    test('applies the character map of the model', () {
      final model = SentencePiece.fromBytes(
        _model([
          ('▁', -3, null),
          ('a', -4, null),
          ('b', -4, null),
          ('ab', -2, null),
          ('c', -4, null),
        ], charsMap: _xToAbCharsMap()),
      );
      expect(model.encode('xc'), ['▁', 'ab', 'c']);
    });

    test('decodePieces restores spaces and trims', () {
      expect(
        SentencePiece.decodePieces(['▁Hello', ',', '▁world', '!']),
        'Hello, world!',
      );
      expect(SentencePiece.decodePieces(['▁', '▁a', '▁']), 'a');
      expect(SentencePiece.decodePieces([]), '');
    });

    test('rejects truncated and empty models', () {
      final bytes = _model([('a', -1, null)]);
      expect(
        () => SentencePiece.fromBytes(
          Uint8List.sublistView(bytes, 0, bytes.length - 3),
        ),
        throwsFormatException,
      );
      expect(
        () => SentencePiece.fromBytes(Uint8List(0)),
        throwsFormatException,
      );
    });

    test('rejects unsupported wire types', () {
      // Field 1 with wire type 3 (start group).
      expect(
        () => SentencePiece.fromBytes(Uint8List.fromList([0x0B])),
        throwsFormatException,
      );
    });
  });

  final root = Platform.environment['TRADAI_PACKS_ROOT'];
  group(
    'SentencePiece (Opus-MT models)',
    () {
      for (final MapEntry(key: pair, value: cases) in _cases.entries) {
        test(pair, () {
          final dir = '$root/mt-$pair';
          final model = SentencePiece.fromBytes(
            File('$dir/source.spm').readAsBytesSync(),
          );
          final vocab = (jsonDecode(
            File('$dir/vocab.json').readAsStringSync(),
          ) as Map).cast<String, int>();
          final config = jsonDecode(
            File('$dir/config.json').readAsStringSync(),
          ) as Map<String, dynamic>;
          for (final (text, ids, pieces) in cases) {
            final actual = model.encode(text);
            expect(actual, pieces, reason: text);
            expect(
              [
                for (final piece in actual) vocab[piece] ?? vocab['<unk>']!,
                config['eos_token_id'] as int,
              ],
              ids,
              reason: text,
            );
          }
        });
      }
    },
    skip: root == null
        ? 'Set TRADAI_PACKS_ROOT to the folder with the installed mt-* packs'
        : false,
  );
}
