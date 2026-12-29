import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/catalog/catalog.dart';
import 'package:tradai/core/ort/ort_api.dart';
import 'package:tradai/pipeline/translation/marian_translator.dart';
import 'package:tradai/pipeline/translation/translator.dart';

/// Source text and the greedy translation produced by the Python reference
/// (`tool/opus_mt/reference.py`: transformers' `MarianTokenizer` with ONNX
/// Runtime) for each model. The tiny models came from subtitles and sometimes
/// start a line with a dialogue dash, as in en-it. The en-uk model
/// was trained further so that it no longer answers in Russian, as the published
/// one did to "I don't understand." (decision 0042).
const Map<String, List<(String, String)>> _cases = {
  'en-es': [
    ('Hello, how are you today?', 'Hola, ¿cómo estás hoy?'),
    (
      'The train to Barcelona leaves at 5 pm.',
      'El tren a Barcelona sale a las 5 pm.',
    ),
    ('I don\'t understand.', 'No lo entiendo.'),
  ],
  // The base models of es-en, en-de and de-en (decision 0035), es-en trained
  // further (decision 0043), en-de and de-en with three decoder layers (0045).
  'es-en': [
    ('¿Dónde está la estación de tren?', 'Where\'s the train station?'),
    (
      'Me gustaría un café con leche, por favor.',
      'I\'d like a coffee with milk, please.',
    ),
    ('No entiendo.', 'I don\'t understand.'),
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
  'en-fr': [
    ('Hello, how are you today?', 'Bonjour, comment êtes-vous aujourd\'hui ?'),
    (
      'The train to Barcelona leaves at 5 pm.',
      'Le train jusqu\'à Barcelone part à 17h.',
    ),
    ('I don\'t understand.', 'Je ne comprends pas.'),
  ],
  'fr-en': [
    ('Où est la gare ?', 'Where is the station?'),
    ('Je ne comprends pas.', 'I don\'t understand.'),
    (
      'Je voudrais un café, s\'il vous plaît.',
      'I would like a coffee, please.',
    ),
  ],
  'en-de': [
    ('Hello, how are you today?', 'Hallo, wie geht es dir heute?'),
    (
      'The train to Barcelona leaves at 5 pm.',
      'Der Zug nach Barcelona fährt um 17 Uhr ab.',
    ),
    ('I don\'t understand.', 'Ich verstehe nicht.'),
  ],
  'de-en': [
    ('Wie spät ist es?', 'What time is it?'),
    ('Ich verstehe nicht.', 'I don\'t understand.'),
    (
      'Der Zug nach Berlin fährt um fünf Uhr ab.',
      'The train to Berlin leaves at five o\'clock.',
    ),
  ],
  'en-it': [
    ('Hello, how are you today?', 'Salve, come stai oggi?'),
    (
      'The train to Barcelona leaves at 5 pm.',
      'Il treno per Barcellona parte alle 17:00.',
    ),
    ('I don\'t understand.', '- Non capisco.'),
  ],
  'it-en': [
    ('Dov\'è la stazione dei treni?', 'Where\'s the train station?'),
    ('Non capisco.', 'I don\'t understand.'),
    (
      'Vorrei un caffè con latte, per favore.',
      'I would like coffee with milk, please.',
    ),
  ],
  'en-nl': [
    ('Hello, how are you today?', 'Hallo, hoe gaat het vandaag?'),
    (
      'The train to Barcelona leaves at 5 pm.',
      'De trein naar Barcelona vertrekt om 17.00 uur.',
    ),
    ('I don\'t understand.', 'Ik snap het niet.'),
  ],
  'nl-en': [
    ('Waar is het treinstation?', 'Where is the train station?'),
    ('Ik begrijp het niet.', 'I don\'t understand.'),
    (
      'Ik wil graag een koffie met melk, alstublieft.',
      'I\'d like a coffee with milk, please.',
    ),
  ],
  'en-ru': [
    ('Hello, how are you today?', 'Привет, как ты сегодня?'),
    (
      'The train to Barcelona leaves at 5 pm.',
      'Поезд в Барселону отправляется в 17:00.',
    ),
    ('I don\'t understand.', 'Я не понимаю.'),
  ],
  'ru-en': [
    ('Где железнодорожный вокзал?', 'Where is the train station?'),
    ('Я не понимаю.', 'I don\'t understand.'),
    (
      'Я бы хотел кофе с молоком, пожалуйста.',
      'I\'d like coffee with milk, please.',
    ),
  ],
  'en-uk': [
    ('Hello, how are you today?', 'Привіт, як справи сьогодні?'),
    // Long sentences decode slightly differently with the app's ONNX Runtime
    // (1.28) than with the reference's (1.32), as for en-sk.
    ('Good morning.', 'Доброго ранку.'),
    ('What time is it?', 'Котра година?'),
    ('I don\'t understand.', 'Я не розумію.'),
    ('Where is the train station?', 'Де вокзал?'),
  ],
  'uk-en': [
    ('Де залізничний вокзал?', 'Where\'s the train station?'),
    ('Я не розумію.', 'I don\'t understand.'),
    (
      'Я б хотів каву з молоком, будь ласка.',
      'I\'d like coffee with milk, please.',
    ),
  ],
  // The direct pairs of decision 0033.
  'sk-fr': [
    ('Kde je vlaková stanica?', 'Où est la gare ?'),
    ('Nerozumiem.', 'Je ne comprends pas.'),
    ('Poprosím si kávu s mliekom.', 'Je vais prendre un café au lait.'),
  ],
  'fr-sk': [
    ('Où est la gare ?', 'Kde je stanica?'),
    ('Je ne comprends pas.', 'Nerozumiem.'),
    ('Je voudrais un café, s\'il vous plaît.', '- Chcel by som kávu, prosím.'),
  ],
  'uk-es': [
    ('Де залізничний вокзал?', '¿Dónde está la estación de trenes?'),
    ('Я не розумію.', 'No entiendo.'),
    (
      'Я б хотів каву з молоком, будь ласка.',
      'Me gustaría un café con leche, por favor.',
    ),
  ],
  'es-uk': [
    ('¿Dónde está la estación de tren?', 'Де залізнична станція?'),
    ('No entiendo.', 'Я не розумію.'),
    (
      'Me gustaría un café con leche, por favor.',
      'Я б хотів каву з молоком, будь ласка.',
    ),
  ],
  'uk-ru': [
    ('Де залізничний вокзал?', 'Где железнодорожная станция?'),
    ('Я не розумію.', 'Я не понимаю.'),
    (
      'Я б хотів каву з молоком, будь ласка.',
      'Я бы хотел кофе с молоком, пожалуйста.',
    ),
  ],
  'ru-uk': [
    ('Где железнодорожный вокзал?', 'Де залізничний вокзал?'),
    ('Я не понимаю.', 'Я не розумію.'),
    (
      'Я бы хотел кофе с молоком, пожалуйста.',
      'Я б хотів кави з молоком, будь ласка.',
    ),
  ],
  'uk-de': [
    ('Де залізничний вокзал?', 'Wo ist der Bahnhof?'),
    ('Я не розумію.', 'Ich verstehe nicht.'),
    (
      'Я б хотів каву з молоком, будь ласка.',
      'Ich hätte gern einen Kaffee mit Milch, bitte.',
    ),
  ],
  'de-uk': [
    ('Wie spät ist es?', 'Наскільки пізно?'),
    ('Ich verstehe nicht.', 'Я не розумію.'),
    (
      'Der Zug nach Berlin fährt um fünf Uhr ab.',
      'Поїзд до Берліна їде о п\'ятій ранку.',
    ),
  ],
  'uk-it': [
    ('Де залізничний вокзал?', 'Dov\'è la stazione ferroviaria?'),
    ('Я не розумію.', 'Non capisco.'),
    (
      'Я б хотів каву з молоком, будь ласка.',
      'Vorrei un caffe\' con latte, per favore.',
    ),
  ],
  'uk-nl': [
    ('Де залізничний вокзал?', 'Waar is het station?'),
    ('Я не розумію.', 'Ik begrijp het niet.'),
    (
      'Я б хотів каву з молоком, будь ласка.',
      'Ik wil koffie met melk, alsjeblieft.',
    ),
  ],
  'nl-uk': [
    ('Waar is het treinstation?', 'Де залізнична станція?'),
    ('Ik begrijp het niet.', 'Я не розумію.'),
    (
      'Ik wil graag een koffie met melk, alstublieft.',
      'Я хочу кави з молоком, будь ласка.',
    ),
  ],
};

/// The pack of a pair, such as `mt-en-es`, under the id the catalog gives it.
String _packId(String pair) {
  final [from, to] = pair.split('-');
  return translationPackId(from, to);
}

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
        final translator = MarianTranslator('$root/${_packId(pair)}', ort);
        addTearDown(translator.dispose);
        for (final (text, expected) in cases) {
          expect(translator.translate(text), expected, reason: text);
        }
      });
    }

    test('letters the Catalan models spell in byte codes come out as '
        'letters', () {
      for (final (pair, text, expected) in [
        ('en-ca', 'Obviously.', 'Òbviament.'),
        (
          'ca-es',
          'Les Illes de l\'Àfrica Oriental es troben a l\'Oceà Índic davant '
              'la costa oriental de l\'Àfrica.',
          'Las Islas del África Oriental se encuentran en el Océano Índico '
              'frente a la costa oriental de África.',
        ),
        (
          'ca-en',
          'El torneig anual més important d\'aquest esport té lloc al '
              'desembre als camps de polo de Las Cañitas.',
          'The most important annual tournament of this sport takes place in '
              'December in the polo fields of Las Cañitas.',
        ),
      ]) {
        final translator = MarianTranslator('$root/${_packId(pair)}', ort);
        expect(translator.translate(text), expected);
        translator.dispose();
      }
    });

    test('reports the model size and works through the interface', () {
      final dir = '$root/${_packId('en-es')}';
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
      final translator = MarianTranslator(
        '$root/${_packId('en-es')}',
        withXnnpack,
      );
      addTearDown(translator.dispose);
      expect(
        translator.translate('Hello, how are you today?'),
        'Hola, ¿cómo estás hoy?',
      );
    });

    test('returns an empty string for blank text', () {
      final translator = MarianTranslator('$root/${_packId('en-es')}', ort);
      addTearDown(translator.dispose);
      expect(translator.translate('  '), '');
    });

    test('accepts input longer than the token limit', () {
      final translator = MarianTranslator('$root/${_packId('en-es')}', ort);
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
