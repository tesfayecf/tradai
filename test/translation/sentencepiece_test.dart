import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/catalog/catalog.dart';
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
  // The base es-en and de-en models (decision 0035).
  'es-en': [
    (
      '¿Dónde está la estación de tren?',
      [47, 1840, 88, 6, 3613, 4, 4672, 21, 0],
      ['▁¿', 'Dónde', '▁está', '▁la', '▁estación', '▁de', '▁tren', '?'],
    ),
    (
      'Me gustaría un café con leche, por favor.',
      [274, 2525, 28, 3680, 29, 4705, 2, 36, 436, 3, 0],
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
    ('No entiendo.', [64, 5014, 3, 0], ['▁No', '▁entiendo', '.']),
    (
      'Bueno… no sé.',
      [699, 60, 37, 649, 3, 0],
      ['▁Bueno', '...', '▁no', '▁sé', '.'],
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
    ('Good morning.', [1169, 2208, 3, 0], ['▁Good', '▁morning', '.']),
    (
      'Where is the train station?',
      [585, 26, 4, 3816, 3963, 19, 0],
      ['▁Where', '▁is', '▁the', '▁train', '▁station', '?'],
    ),
    (
      'The train to Barcelona leaves at 5 pm.',
      [43, 3816, 7, 8743, 5489, 72, 151, 157, 30, 3, 0],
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
      [167, 191, 26, 50, 19, 0],
      ['▁What', '▁time', '▁is', '▁it', '?'],
    ),
  ],
  'sk-en': [
    (
      'Kde je vlaková stanica?',
      [1298, 28, 13073, 59, 13411, 19, 0],
      ['▁Kde', '▁je', '▁vlakov', 'á', '▁stanica', '?'],
    ),
    ('Nerozumiem.', [304, 17411, 3, 0], ['▁Ne', 'rozumiem', '.']),
    (
      'Poprosím si kávu s mliekom.',
      [193, 1797, 11, 465, 60, 10383, 22, 21672, 3, 0],
      ['▁Po', 'pro', 's', 'ím', '▁si', '▁kávu', '▁s', '▁mliekom', '.'],
    ),
    (
      'Dobrý deň, ako sa máte dnes?',
      [4903, 589, 2, 54, 13, 960, 817, 19, 0],
      ['▁Dobrý', '▁deň', ',', '▁ako', '▁sa', '▁máte', '▁dnes', '?'],
    ),
  ],
  'en-fr': [
    (
      'Hello, how are you today?',
      [17727, 2, 350, 48, 45, 900, 97, 0],
      ['▁Hello', ',', '▁how', '▁are', '▁you', '▁today', '?'],
    ),
    (
      'The train to Barcelona leaves at 5 pm.',
      [37, 1231, 12, 6484, 8202, 77, 326, 1025, 214, 3, 0],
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
      [65, 783, 8, 69, 1543, 3, 0],
      ['▁I', '▁don', '\'', 't', '▁understand', '.'],
    ),
  ],
  'fr-en': [
    (
      'Où est la gare ?',
      [6266, 36, 9, 8182, 187, 0],
      ['▁Où', '▁est', '▁la', '▁gare', '▁?'],
    ),
    (
      'Je ne comprends pas.',
      [235, 72, 1491, 5, 56, 3, 0],
      ['▁Je', '▁ne', '▁comprend', 's', '▁pas', '.'],
    ),
    (
      'Je voudrais un café, s\'il vous plaît.',
      [235, 8868, 29, 3625, 2, 87, 8, 98, 49, 6417, 3, 0],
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
  'de-en': [
    (
      'Wie spät ist es?',
      [342, 5866, 29, 65, 31, 0],
      ['▁Wie', '▁spät', '▁ist', '▁es', '?'],
    ),
    (
      'Ich verstehe nicht.',
      [103, 8099, 51, 3, 0],
      ['▁Ich', '▁verstehe', '▁nicht', '.'],
    ),
    (
      'Der Zug nach Berlin fährt um fünf Uhr ab.',
      [117, 3596, 95, 521, 11182, 90, 1275, 996, 213, 3, 0],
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
  'it-en': [
    (
      'Dov\'è la stazione dei treni?',
      [14261, 14, 324, 16, 2897, 55, 5941, 63, 0],
      ['▁Dov', '\'', 'è', '▁la', '▁stazione', '▁dei', '▁treni', '?'],
    ),
    ('Non capisco.', [213, 18920, 3, 0], ['▁Non', '▁capisco', '.']),
    (
      'Vorrei un caffè con latte, per favore.',
      [9829, 20, 3530, 30, 6436, 2, 18, 2549, 3, 0],
      [
        '▁Vorrei',
        '▁un',
        '▁caffè',
        '▁con',
        '▁latte',
        ',',
        '▁per',
        '▁favore',
        '.',
      ],
    ),
  ],
  'nl-en': [
    (
      'Waar is het treinstation?',
      [1379, 13, 15, 14055, 42, 0],
      ['▁Waar', '▁is', '▁het', '▁treinstation', '?'],
    ),
    (
      'Ik begrijp het niet.',
      [127, 13893, 15, 48, 2, 0],
      ['▁Ik', '▁begrijp', '▁het', '▁niet', '.'],
    ),
    (
      'Ik wil graag een koffie met melk, alstublieft.',
      [127, 407, 1189, 14, 2798, 24, 6124, 3, 15564, 2, 0],
      [
        '▁Ik',
        '▁wil',
        '▁graag',
        '▁een',
        '▁koffie',
        '▁met',
        '▁melk',
        ',',
        '▁alstublieft',
        '.',
      ],
    ),
  ],
  'ru-en': [
    (
      'Где железнодорожный вокзал?',
      [9241, 9513, 130, 24288, 43, 0],
      ['▁Где', '▁железнодорожн', 'ый', '▁вокзал', '?'],
    ),
    ('Я не понимаю.', [206, 21, 11033, 3, 0], ['▁Я', '▁не', '▁понимаю', '.']),
    (
      'Я бы хотел кофе с молоком, пожалуйста.',
      [206, 169, 2523, 9162, 17, 19254, 30, 2, 6933, 3, 0],
      [
        '▁Я',
        '▁бы',
        '▁хотел',
        '▁кофе',
        '▁с',
        '▁молоко',
        'м',
        ',',
        '▁пожалуйста',
        '.',
      ],
    ),
  ],
  'uk-en': [
    (
      'Де залізничний вокзал?',
      [579, 18006, 96, 19061, 9, 0],
      ['▁Де', '▁залізничн', 'ий', '▁вокзал', '?'],
    ),
    ('Я не розумію.', [50, 17, 2689, 3, 0], ['▁Я', '▁не', '▁розумію', '.']),
    (
      'Я б хотів каву з молоком, будь ласка.',
      [50, 143, 723, 9531, 24, 22130, 2, 441, 734, 3, 0],
      [
        '▁Я',
        '▁б',
        '▁хотів',
        '▁каву',
        '▁з',
        '▁молоком',
        ',',
        '▁будь',
        '▁ласка',
        '.',
      ],
    ),
  ],
  'en-uk': [
    (
      'Hello, how are you today?',
      [1486, 2, 127, 32, 17, 280, 9, 0],
      ['▁Hello', ',', '▁how', '▁are', '▁you', '▁today', '?'],
    ),
    (
      'The train to Barcelona leaves at 5 pm.',
      [39, 1842, 6, 20215, 2702, 63, 333, 1111, 75, 3, 0],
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
      [15, 132, 7, 31, 474, 3, 0],
      ['▁I', '▁don', '\'', 't', '▁understand', '.'],
    ),
  ],
  // The direct pairs of decision 0033.
  'sk-fr': [
    (
      'Kde je vlaková stanica?',
      [1344, 26, 13643, 69, 18352, 32, 0],
      ['▁Kde', '▁je', '▁vlakov', 'á', '▁stanica', '?'],
    ),
    ('Nerozumiem.', [216, 19093, 3, 0], ['▁Ne', 'rozumiem', '.']),
    (
      'Poprosím si kávu s mliekom.',
      [217, 1218, 20, 433, 48, 12363, 22, 21664, 3, 0],
      ['▁Po', 'pro', 's', 'ím', '▁si', '▁kávu', '▁s', '▁mliekom', '.'],
    ),
  ],
  'fr-sk': [
    (
      'Où est la gare ?',
      [1277, 40, 7, 11880, 65, 0],
      ['▁Où', '▁est', '▁la', '▁gare', '▁?'],
    ),
    (
      'Je ne comprends pas.',
      [64, 51, 3144, 43, 3, 0],
      ['▁Je', '▁ne', '▁comprends', '▁pas', '.'],
    ),
    (
      'Je voudrais un café, s\'il vous plaît.',
      [64, 1856, 36, 3382, 2, 22, 4, 97, 86, 2407, 3, 0],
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
  'uk-es': [
    (
      'Де залізничний вокзал?',
      [611, 17774, 72, 23737, 8, 0],
      ['▁Де', '▁залізничн', 'ий', '▁вокзал', '?'],
    ),
    ('Я не розумію.', [44, 12, 3092, 3, 0], ['▁Я', '▁не', '▁розумію', '.']),
    (
      'Я б хотів каву з молоком, будь ласка.',
      [44, 95, 805, 13319, 20, 22911, 2, 405, 788, 3, 0],
      [
        '▁Я',
        '▁б',
        '▁хотів',
        '▁каву',
        '▁з',
        '▁молоком',
        ',',
        '▁будь',
        '▁ласка',
        '.',
      ],
    ),
  ],
  'es-uk': [
    (
      '¿Dónde está la estación de tren?',
      [16, 1597, 76, 6, 4843, 4, 3241, 11, 0],
      ['▁¿', 'Dónde', '▁está', '▁la', '▁estación', '▁de', '▁tren', '?'],
    ),
    ('No entiendo.', [56, 4144, 3, 0], ['▁No', '▁entiendo', '.']),
    (
      'Me gustaría un café con leche, por favor.',
      [238, 1510, 17, 3437, 22, 4060, 2, 29, 426, 3, 0],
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
  ],
  'uk-ru': [
    (
      'Де залізничний вокзал?',
      [660, 14614, 66, 16892, 7, 0],
      ['▁Де', '▁залізничн', 'ий', '▁вокзал', '?'],
    ),
    ('Я не розумію.', [28, 5, 3167, 3, 0], ['▁Я', '▁не', '▁розумію', '.']),
    (
      'Я б хотів каву з молоком, будь ласка.',
      [28, 88, 832, 13258, 14, 19696, 2, 352, 877, 3, 0],
      [
        '▁Я',
        '▁б',
        '▁хотів',
        '▁каву',
        '▁з',
        '▁молоком',
        ',',
        '▁будь',
        '▁ласка',
        '.',
      ],
    ),
  ],
  'ru-uk': [
    (
      'Где железнодорожный вокзал?',
      [1662, 17396, 353, 16763, 8, 0],
      ['▁Где', '▁железнодорожн', 'ый', '▁вокзал', '?'],
    ),
    ('Я не понимаю.', [28, 5, 2714, 3, 0], ['▁Я', '▁не', '▁понимаю', '.']),
    (
      'Я бы хотел кофе с молоком, пожалуйста.',
      [28, 96, 810, 4529, 18, 4739, 26, 2, 1941, 3, 0],
      [
        '▁Я',
        '▁бы',
        '▁хотел',
        '▁кофе',
        '▁с',
        '▁молоко',
        'м',
        ',',
        '▁пожалуйста',
        '.',
      ],
    ),
  ],
  'uk-de': [
    (
      'Де залізничний вокзал?',
      [759, 14750, 59, 27096, 4, 0],
      ['▁Де', '▁залізничн', 'ий', '▁вокзал', '?'],
    ),
    ('Я не розумію.', [57, 12, 3169, 3, 0], ['▁Я', '▁не', '▁розумію', '.']),
    (
      'Я б хотів каву з молоком, будь ласка.',
      [57, 80, 720, 13320, 10, 21250, 2, 332, 751, 3, 0],
      [
        '▁Я',
        '▁б',
        '▁хотів',
        '▁каву',
        '▁з',
        '▁молоком',
        ',',
        '▁будь',
        '▁ласка',
        '.',
      ],
    ),
  ],
  'de-uk': [
    (
      'Wie spät ist es?',
      [96, 2992, 12, 26, 7, 0],
      ['▁Wie', '▁spät', '▁ist', '▁es', '?'],
    ),
    (
      'Ich verstehe nicht.',
      [68, 4627, 17, 3, 0],
      ['▁Ich', '▁verstehe', '▁nicht', '.'],
    ),
    (
      'Der Zug nach Berlin fährt um fünf Uhr ab.',
      [120, 2791, 91, 13626, 7027, 65, 1043, 1870, 238, 3, 0],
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
  'uk-it': [
    (
      'Де залізничний вокзал?',
      [736, 15277, 64, 26526, 6, 0],
      ['▁Де', '▁залізничн', 'ий', '▁вокзал', '?'],
    ),
    ('Я не розумію.', [56, 14, 2982, 3, 0], ['▁Я', '▁не', '▁розумію', '.']),
    (
      'Я б хотів каву з молоком, будь ласка.',
      [56, 85, 745, 13632, 15, 21082, 2, 362, 776, 3, 0],
      [
        '▁Я',
        '▁б',
        '▁хотів',
        '▁каву',
        '▁з',
        '▁молоком',
        ',',
        '▁будь',
        '▁ласка',
        '.',
      ],
    ),
  ],
  'uk-nl': [
    (
      'Де залізничний вокзал?',
      [688, 14733, 66, 27090, 6, 0],
      ['▁Де', '▁залізничн', 'ий', '▁вокзал', '?'],
    ),
    ('Я не розумію.', [55, 10, 2788, 3, 0], ['▁Я', '▁не', '▁розумію', '.']),
    (
      'Я б хотів каву з молоком, будь ласка.',
      [55, 80, 689, 12901, 12, 20507, 2, 346, 738, 3, 0],
      [
        '▁Я',
        '▁б',
        '▁хотів',
        '▁каву',
        '▁з',
        '▁молоком',
        ',',
        '▁будь',
        '▁ласка',
        '.',
      ],
    ),
  ],
  'nl-uk': [
    (
      'Waar is het treinstation?',
      [530, 14, 6, 3325, 8817, 9, 0],
      ['▁Waar', '▁is', '▁het', '▁trein', 'station', '?'],
    ),
    (
      'Ik begrijp het niet.',
      [53, 3465, 6, 21, 3, 0],
      ['▁Ik', '▁begrijp', '▁het', '▁niet', '.'],
    ),
    (
      'Ik wil graag een koffie met melk, alstublieft.',
      [53, 160, 481, 8, 3509, 23, 3656, 2, 3463, 3, 0],
      [
        '▁Ik',
        '▁wil',
        '▁graag',
        '▁een',
        '▁koffie',
        '▁met',
        '▁melk',
        ',',
        '▁alstublieft',
        '.',
      ],
    ),
  ],
};

/// The pack of a pair, such as `mt-en-es`, under the id the catalog gives it.
String _packId(String pair) {
  final [from, to] = pair.split('-');
  return translationPackId(from, to);
}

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
          final dir = '$root/${_packId(pair)}';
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
