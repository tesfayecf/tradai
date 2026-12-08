import 'dart:io';
import 'dart:typed_data';

import '../../core/ort/ort_api.dart';
import '../translation/sentencepiece.dart';

/// Something that writes punctuation and capitals into recognized text.
abstract interface class TextRestorer {
  /// Returns [text] with punctuation and capitals, one entry per sentence.
  List<String> restore(String text);

  /// Releases the native resources.
  void dispose();
}

/// Restores punctuation, capitals and sentence boundaries in the lower-case,
/// unpunctuated text some recognizers write (the Catalan one).
///
/// The model is the Romance-language model of 1-800-BAD-CODE
/// (`punctuation_fullstop_truecase_romance`, Apache-2.0): a Transformer
/// encoder over SentencePiece tokens that predicts, per token, a mark before
/// it (`¿`), a mark after it (`.`, `,`, `?` or an acronym's periods), the
/// characters that are capitals and whether a sentence ends. The pack holds
/// our export of it (`tool/punct/export.py`) and its `sp.model`. The code
/// that turns predictions into text is a port of the authors' `punctuators`
/// package.
class Punctuator implements TextRestorer {
  Punctuator._(this._session, this._pieces);

  /// Loads the model and the SentencePiece model in [directory], using the
  /// runtime [ort].
  factory Punctuator(String directory, OrtRuntime ort) {
    final pieces = SentencePiece.fromBytes(
      File('$directory${Platform.pathSeparator}sp.model').readAsBytesSync(),
      keepIds: true,
    );
    final session = ort.createSession(
      '$directory${Platform.pathSeparator}$modelFileName',
    );
    return Punctuator._(session, pieces);
  }

  /// The model file of a punctuation pack.
  static const String modelFileName = 'model.onnx';

  /// The tokens a window may hold, the model's 256 less the begin and end.
  static const int maxTokens = 254;

  /// Names of the outputs of the exported model, in the order of
  /// [apply]'s arguments.
  static const List<String> outputNames = [
    'pre_preds_float',
    'post_preds_float',
    'cap_preds_float',
    'seg_preds_float',
  ];

  /// Characters per token the model predicts capitals for.
  static const int capitalSlots = 16;

  static const List<String?> _preLabels = [null, '¿'];
  static const List<String?> _postLabels = [null, _acronym, '.', ',', '?'];
  static const String _acronym = '<ACRONYM>';

  final OrtSessionRunner _session;
  final SentencePiece _pieces;

  /// Returns [text] with punctuation and capitals, one entry per sentence.
  ///
  /// Blank text gives an empty list. Long text is cut into windows at word
  /// boundaries that fit the model, each restored on its own.
  @override
  List<String> restore(String text) {
    final words = text.toLowerCase().split(RegExp(r'\s+'))
      ..removeWhere((w) => w.isEmpty);
    return [for (final window in _windows(words)) ..._restoreWindow(window)];
  }

  /// Splits [words] so that each part encodes to at most [maxTokens] tokens.
  Iterable<List<String>> _windows(List<String> words) sync* {
    if (words.isEmpty) return;
    final pieces = _pieces.encode(words.join(' '));
    if (pieces.length <= maxTokens || words.length == 1) {
      yield words;
      return;
    }
    final half = words.length ~/ 2;
    yield* _windows(words.sublist(0, half));
    yield* _windows(words.sublist(half));
  }

  List<String> _restoreWindow(List<String> words) {
    final pieces = _pieces
        .encode(words.join(' '))
        .take(maxTokens)
        .toList(growable: false);
    if (pieces.isEmpty) return const [];
    final ids = Int64List(pieces.length + 2)
      ..[0] = _pieces.beginId
      ..[pieces.length + 1] = _pieces.endId;
    for (var i = 0; i < pieces.length; i++) {
      ids[i + 1] = _pieces.idOf(pieces[i]);
    }
    final out = _session.run({
      'input_ids': OrtInput.int64(ids, [1, ids.length]),
    }, outputNames);
    return apply(
      pieces,
      pre: _trim(out[outputNames[0]]!.data, 1),
      post: _trim(out[outputNames[1]]!.data, 1),
      capitals: _trim(out[outputNames[2]]!.data, capitalSlots),
      boundaries: _trim(out[outputNames[3]]!.data, 1),
    );
  }

  /// Drops the begin and end tokens' predictions (each [width] values).
  static Float32List _trim(Float32List all, int width) =>
      Float32List.sublistView(all, width, all.length - width);

  /// Builds sentences from the model's predictions for [pieces] (SentencePiece
  /// pieces, `▁` marking a word start).
  ///
  /// [pre] and [post] hold the label index per token (rounded), [capitals]
  /// [capitalSlots] flags per token (one per character of the piece, the `▁`
  /// counted) and [boundaries] whether a sentence ends after the token.
  static List<String> apply(
    List<String> pieces, {
    required Float32List pre,
    required Float32List post,
    required Float32List capitals,
    required Float32List boundaries,
  }) {
    final sentences = <String>[];
    final current = StringBuffer();
    var currentEmpty = true;
    for (var i = 0; i < pieces.length; i++) {
      final runes = pieces[i].runes.toList();
      final startsWord = runes.isNotEmpty && runes.first == 0x2581;
      if (startsWord && !currentEmpty) current.write(' ');
      final first = startsWord ? 1 : 0;
      final preLabel = _preLabels[_label(pre[i], _preLabels.length)];
      final postLabel = _postLabels[_label(post[i], _postLabels.length)];
      for (var j = first; j < runes.length; j++) {
        if (j == first && preLabel != null) current.write(preLabel);
        var char = String.fromCharCode(runes[j]);
        if (j < capitalSlots && capitals[i * capitalSlots + j] > 0.5) {
          char = char.toUpperCase();
        }
        current.write(char);
        currentEmpty = false;
        final last = j == runes.length - 1;
        if (postLabel == _acronym) {
          current.write('.');
        } else if (last && postLabel != null) {
          current.write(postLabel);
        }
        if (last && boundaries[i] > 0.5) {
          sentences.add(current.toString());
          current.clear();
          currentEmpty = true;
        }
      }
    }
    if (!currentEmpty) sentences.add(current.toString());
    return sentences;
  }

  static int _label(double value, int count) {
    final index = value.round();
    return index < 0 || index >= count ? 0 : index;
  }

  /// Releases the session.
  @override
  void dispose() => _session.dispose();
}
