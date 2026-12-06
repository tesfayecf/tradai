import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/core/ort/ort_api.dart';
import 'package:tradai/pipeline/translation/marian_translator.dart';
import 'package:tradai/pipeline/translation/translator.dart';

/// Source text and the greedy translation produced by the Python reference
/// (transformers' `MarianTokenizer` with ONNX Runtime) for each model.
const Map<String, List<(String, String)>> _cases = {
  'en-es': [
    ('Hello, how are you today?', 'Hola, ¿cómo estás hoy?'),
    (
      'The train to Barcelona leaves at 5 pm.',
      'El tren a Barcelona sale a las 5 pm.',
    ),
    ('I don\'t understand.', 'No lo entiendo.'),
  ],
  'en-de': [
    ('Hello, how are you today?', 'Hallo, wie geht\'s dir heute?'),
    (
      'The train to Barcelona leaves at 5 pm.',
      'Der Zug nach Barcelona fährt um 17 Uhr.',
    ),
    ('I don\'t understand.', 'Ich verstehe nicht.'),
  ],
  'en-fr': [
    ('Hello, how are you today?', 'Bonjour, comment allez-vous aujourd\'hui ?'),
    (
      'The train to Barcelona leaves at 5 pm.',
      'Le train pour Barcelone part à 17h.',
    ),
    ('I don\'t understand.', 'Je ne comprends pas.'),
  ],
  'en-ru': [
    ('Hello, how are you today?', 'Привет, как дела?'),
    (
      'The train to Barcelona leaves at 5 pm.',
      'Поезд до Барселоны отправляется в 17:00.',
    ),
    ('I don\'t understand.', 'Я не понимаю.'),
  ],
  'en-zh': [
    ('Hello, how are you today?', '你好,你今天好吗?'),
    ('Where is the train station?', '火车站在哪里?'),
    ('Thank you very much.', '非常感谢。'),
    ('What time is it?', '几点了?'),
  ],
  'es-en': [
    ('¿Dónde está la estación de tren?', 'Where\'s the train station?'),
    ('Me gustaría un café con leche, por favor.', 'I\'d like a latte, please.'),
    ('No entiendo.', 'I don\'t understand.'),
  ],
  'zh-en': [
    ('你好，你今天怎么样？', 'How are you today?'),
    ('火车几点出发？', 'What time does the train leave?'),
    ('我不明白。', 'I don\'t understand.'),
  ],
  'ru-en': [
    ('Привет, как дела?', 'Hey, how you doing?'),
    ('Где находится вокзал?', 'Where is the station?'),
    ('Я не понимаю.', 'I don\'t understand.'),
  ],
  'de-en': [
    ('Wie spät ist es?', 'What time is it?'),
    ('Ich verstehe nicht.', 'I don\'t understand.'),
    (
      'Der Zug nach Berlin fährt um fünf Uhr ab.',
      'The train to Berlin leaves at 5 o\'clock.',
    ),
  ],
  'fr-en': [
    ('Où est la gare ?', 'Where\'s the station?'),
    ('Je ne comprends pas.', 'I don\'t understand.'),
    ('Je voudrais un café, s\'il vous plaît.', 'I\'d like a coffee, please.'),
  ],
  'en-ca': [
    ('Hello, how are you today?', 'Hola, com estàs avui?'),
    ('Where is the train station?', 'On és l\'estació de trens?'),
    (
      'The train to Barcelona leaves at 5 pm.',
      'El tren a Barcelona surt a les 5 pm.',
    ),
    ('I don\'t understand.', 'No ho entenc.'),
  ],
  'ca-en': [
    ('On és l\'estació de tren?', 'Where\'s the train station?'),
    ('No ho entenc.', 'I don\'t understand.'),
    (
      'Voldria un cafè amb llet, si us plau.',
      'I\'d like some milk coffee, please.',
    ),
    ('Bon dia, com estàs avui?', 'Good morning, how are you today?'),
  ],
  'en-sk': [
    ('Good morning.', 'Dobré ráno.'),
    ('Where is the train station?', 'Kde je vlaková stanica?'),
    (
      'The train to Barcelona leaves at 5 pm.',
      'Vlak do Barcelony odchádza o 17:00.',
    ),
    ('What time is it?', 'Koľko je hodín?'),
  ],
  'sk-en': [
    ('Kde je vlaková stanica?', 'Where\'s the train station?'),
    ('Nerozumiem.', 'I don\'t understand.'),
    ('Poprosím si kávu s mliekom.', 'Coffee with milk, please.'),
    ('Dobrý deň, ako sa máte dnes?', 'Hello, how are you today?'),
  ],
};

/// Multi-target models need a target-language token.
// en-ca, ca-en, en-sk and sk-en have no `>>xxx<<` tokens in their vocabularies.
const Map<String, String> _targetTokens = {'en-zh': '>>cmn_Hans<<'};

void main() {
  final libraryPath = Platform.environment['TRADAI_ORT_LIB'];
  final root = Platform.environment['TRADAI_PACKS_ROOT'];
  final skip = libraryPath == null || root == null
      ? 'Set TRADAI_ORT_LIB (libonnxruntime) and TRADAI_PACKS_ROOT (folder with '
            'the installed mt-* packs)'
      : false;

  group('MarianTranslator', () {
    late OrtRuntime ort;

    setUpAll(() => ort = OrtRuntime.open(libraryPath: libraryPath));
    tearDownAll(() => ort.dispose());

    for (final MapEntry(key: pair, value: cases) in _cases.entries) {
      test('translates $pair like the reference', () {
        final translator = MarianTranslator(
          '$root/mt-$pair',
          ort,
          targetLanguageToken: _targetTokens[pair],
        );
        addTearDown(translator.dispose);
        for (final (text, expected) in cases) {
          expect(translator.translate(text), expected, reason: text);
        }
      });
    }

    test('reports the model size and works through the interface', () {
      final dir = '$root/mt-en-es';
      final translator = MarianTranslator(dir, ort);
      addTearDown(translator.dispose);
      expect(
        translator.sizeBytes,
        File('$dir/encoder_model_quantized.onnx').lengthSync() +
            File('$dir/decoder_model_quantized.onnx').lengthSync(),
      );
      final Translator asInterface = translator;
      expect(asInterface.translate("I don't understand."), 'No lo entiendo.');
    });

    test('returns an empty string for blank text', () {
      final translator = MarianTranslator('$root/mt-en-es', ort);
      addTearDown(translator.dispose);
      expect(translator.translate('  '), '');
    });

    test('accepts input longer than the token limit', () {
      final translator = MarianTranslator('$root/mt-en-es', ort);
      addTearDown(translator.dispose);
      final text = List.filled(400, 'hello').join(' ');
      expect(translator.translate(text), isNotEmpty);
    });

    test('rejects a target-language token missing from the vocabulary', () {
      expect(
        () => MarianTranslator(
          '$root/mt-en-es',
          ort,
          targetLanguageToken: '>>nope<<',
        ),
        throwsArgumentError,
      );
    });

    test('fails on a missing model directory', () {
      expect(
        () => MarianTranslator('$root/mt-xx-yy', ort),
        throwsA(isA<FileSystemException>()),
      );
    });
  }, skip: skip);

  group('OrtRuntime', () {
    final skipLibrary = libraryPath == null ? 'Set TRADAI_ORT_LIB' : false;

    test('reports the library version', () {
      final ort = OrtRuntime.open(libraryPath: libraryPath);
      addTearDown(ort.dispose);
      expect(ort.version, matches(RegExp(r'^\d+\.\d+\.\d+')));
    }, skip: skipLibrary);

    test('reports a model that cannot be loaded', () {
      final ort = OrtRuntime.open(libraryPath: libraryPath);
      addTearDown(ort.dispose);
      expect(
        () => ort.createSession('/nonexistent/model.onnx'),
        throwsA(isA<OrtException>()),
      );
    }, skip: skipLibrary);
  });
}
