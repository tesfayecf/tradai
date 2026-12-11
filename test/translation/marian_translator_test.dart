import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/core/ort/ort_api.dart';
import 'package:tradai/pipeline/translation/marian_translator.dart';
import 'package:tradai/pipeline/translation/translator.dart';

/// Source text and the greedy translation produced by the Python reference
/// (`tool/opus_mt/reference.py`: transformers' `MarianTokenizer` with ONNX
/// Runtime) for each model. The tiny models came from subtitles and sometimes
/// start a line with a dialogue dash, as in en-es.
const Map<String, List<(String, String)>> _cases = {
  'en-es': [
    ('Hello, how are you today?', 'Hola, ¿cómo estás hoy?'),
    (
      'The train to Barcelona leaves at 5 pm.',
      'El tren a Barcelona sale a las 5 pm.',
    ),
    ('I don\'t understand.', '- No lo entiendo.'),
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
  'es-en': [
    ('¿Dónde está la estación de tren?', 'Where\'s the train station?'),
    (
      'Me gustaría un café con leche, por favor.',
      'I\'d like a coffee with milk, please.',
    ),
    ('No entiendo.', 'I don\'t understand.'),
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
    ('Where is the train station?', 'On és l’estació de tren?'),
    (
      'The train to Barcelona leaves at 5 pm.',
      'El tren cap a Barcelona surt a les 17 hores.',
    ),
    ('I don\'t understand.', 'Jo no ho entenc.'),
  ],
  'ca-en': [
    ('On és l\'estació de tren?', 'Where is the train station?'),
    ('No ho entenc.', 'I do not understand.'),
    (
      'Voldria un cafè amb llet, si us plau.',
      'I would like a coffee with milk, please.',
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
  'ca-es': [
    ('On és l\'estació de tren?', '¿Dónde está la estación de tren?'),
    ('No ho entenc.', 'No lo entiendo.'),
    (
      'Voldria un cafè amb llet, si us plau.',
      'Quisiera un café con leche, por favor.',
    ),
    (
      'El tren surt a les cinc de la tarda.',
      'El tren sale a las cinco de la tarde.',
    ),
  ],
  'es-ca': [
    ('¿Dónde está la estación de tren?', 'On és l\'estació de tren?'),
    ('No entiendo.', 'No entenc.'),
    (
      'Me gustaría un café con leche, por favor.',
      'M\'agradaria un cafè amb llet, si us plau.',
    ),
    (
      'El tren sale a las cinco de la tarde.',
      'El tren surt a les cinc de la tarda.',
    ),
  ],
  'sk-es': [
    ('Kde je vlaková stanica?', '¿Dónde está la estación de tren?'),
    ('Nerozumiem.', 'No entiendo.'),
    ('Poprosím si kávu s mliekom.', 'Café con leche, por favor.'),
    ('Dobrý deň, ako sa máte dnes?', 'Hola, ¿cómo estás hoy?'),
  ],
};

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
        final translator = MarianTranslator('$root/mt-$pair', ort);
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
            File('$dir/${MarianTranslator.decoderFileName}').lengthSync(),
      );
      final Translator asInterface = translator;
      expect(
        asInterface.translate('Hello, how are you today?'),
        'Hola, ¿cómo estás hoy?',
      );
    });

    test('asking for XNNPACK keeps the translation when it is missing', () {
      // The libraries sherpa-onnx ships have no XNNPACK: the CPU provider
      // runs the model and the text is the same (decision 0024).
      final withXnnpack = OrtRuntime.open(
        libraryPath: libraryPath,
        xnnpack: true,
      );
      addTearDown(withXnnpack.dispose);
      final translator = MarianTranslator('$root/mt-en-es', withXnnpack);
      addTearDown(translator.dispose);
      expect(
        translator.translate('Hello, how are you today?'),
        'Hola, ¿cómo estás hoy?',
      );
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
