import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/pipeline/punctuation/punctuator.dart';
import 'package:tradai/pipeline/recognizer.dart';

Float32List _capitals(List<List<int>> upper, int tokens) {
  final data = Float32List(tokens * Punctuator.capitalSlots);
  for (final [token, slot] in upper) {
    data[token * Punctuator.capitalSlots + slot] = 1;
  }
  return data;
}

void main() {
  group('Punctuator.apply', () {
    test('joins pieces into words, capitalizes and closes the sentence', () {
      // "▁on ▁és ▁l ' est ació" -> "On és l'estació?"
      final pieces = ['▁on', '▁és', '▁l', "'", 'est', 'ació'];
      final sentences = Punctuator.apply(
        pieces,
        pre: Float32List(6),
        post: Float32List.fromList([0, 0, 0, 0, 0, 4]),
        capitals: _capitals([
          [0, 1],
        ], 6),
        boundaries: Float32List.fromList([0, 0, 0, 0, 0, 1]),
      );
      expect(sentences, ["On és l'estació?"]);
    });

    test('splits at sentence boundaries and writes commas and upside-down '
        'marks', () {
      final pieces = ['▁hola', '▁amic', '▁com', '▁va'];
      final sentences = Punctuator.apply(
        pieces,
        pre: Float32List.fromList([0, 0, 1, 0]),
        post: Float32List.fromList([3, 2, 0, 4]),
        capitals: _capitals([
          [0, 1],
          [2, 1],
        ], 4),
        boundaries: Float32List.fromList([0, 1, 0, 1]),
      );
      expect(sentences, ['Hola, amic.', '¿Com va?']);
    });

    test('an acronym gets a period after each character it holds', () {
      final sentences = Punctuator.apply(
        ['▁la', '▁ue'],
        pre: Float32List(2),
        post: Float32List.fromList([0, 1]),
        capitals: _capitals([
          [0, 1],
          [1, 1],
          [1, 2],
        ], 2),
        boundaries: Float32List.fromList([0, 1]),
      );
      expect(sentences, ['La U.E.']);
    });

    test('text after the last boundary is kept as a sentence', () {
      final sentences = Punctuator.apply(
        ['▁sí', '▁vull'],
        pre: Float32List(2),
        post: Float32List(2),
        capitals: Float32List(2 * Punctuator.capitalSlots),
        boundaries: Float32List(2),
      );
      expect(sentences, ['sí vull']);
    });

    test('an unknown label index is ignored', () {
      final sentences = Punctuator.apply(
        ['▁sí'],
        pre: Float32List.fromList([7]),
        post: Float32List.fromList([9]),
        capitals: Float32List(Punctuator.capitalSlots),
        boundaries: Float32List(1),
      );
      expect(sentences, ['sí']);
    });

    test('no pieces give no sentences', () {
      expect(
        Punctuator.apply(
          const [],
          pre: Float32List(0),
          post: Float32List(0),
          capitals: Float32List(0),
          boundaries: Float32List(0),
        ),
        isEmpty,
      );
    });
  });

  group('PunctuatingRecognizer', () {
    test('restores the final text and leaves captions alone', () {
      final inner = _FakeRecognizer(
        text: 'on és l estació',
        finalText: 'on és',
      );
      final restorer = _FakeRestorer(['On és?']);
      final recognizer = PunctuatingRecognizer(inner, restorer);

      expect(recognizer.text, 'on és l estació');
      expect(recognizer.finish(), 'On és?');
      expect(restorer.inputs, ['on és']);
    });

    test('joins several sentences with a space', () {
      final recognizer = PunctuatingRecognizer(
        _FakeRecognizer(finalText: 'hola com va'),
        _FakeRestorer(['Hola.', 'Com va?']),
      );
      expect(recognizer.finish(), 'Hola. Com va?');
    });

    test('blank text is not sent to the model', () {
      final restorer = _FakeRestorer(['x']);
      final recognizer = PunctuatingRecognizer(
        _FakeRecognizer(finalText: '  '),
        restorer,
      );
      expect(recognizer.finish(), '  ');
      expect(restorer.inputs, isEmpty);
    });

    test('falls back to the recognizer text when the model fails', () {
      final recognizer = PunctuatingRecognizer(
        _FakeRecognizer(finalText: 'bon dia'),
        _FakeRestorer(const [], fail: true),
      );
      expect(recognizer.finish(), 'bon dia');
    });

    test('an empty restoration keeps the recognizer text', () {
      final recognizer = PunctuatingRecognizer(
        _FakeRecognizer(finalText: 'bon dia'),
        _FakeRestorer(const []),
      );
      expect(recognizer.finish(), 'bon dia');
    });

    test('free releases both', () {
      final inner = _FakeRecognizer(finalText: '');
      final restorer = _FakeRestorer(const []);
      PunctuatingRecognizer(inner, restorer).free();
      expect(inner.freed, isTrue);
      expect(restorer.disposed, isTrue);
    });
  });
}

class _FakeRecognizer implements ListenRecognizer {
  _FakeRecognizer({this.text = '', required this.finalText});

  @override
  final String text;
  final String finalText;
  bool freed = false;

  @override
  void setLanguage(String language) {}

  @override
  void accept(Float32List samples) {}

  @override
  String finish() => finalText;

  @override
  void reset() {}

  @override
  void anticipateEnd() {}

  @override
  void speechResumed() {}

  @override
  void free() => freed = true;
}

class _FakeRestorer implements TextRestorer {
  _FakeRestorer(this.result, {this.fail = false});

  final List<String> result;
  final bool fail;
  final List<String> inputs = [];
  bool disposed = false;

  @override
  List<String> restore(String text) {
    inputs.add(text);
    if (fail) throw StateError('broken model');
    return result;
  }

  @override
  void dispose() => disposed = true;
}
