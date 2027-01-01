import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

import '../catalog/catalog.dart';
import '../core/ort/ort_api.dart';
import 'automatic_recognizer.dart';
import 'language_identifier.dart';
import 'model_cache.dart';
import 'punctuation/punctuator.dart';
import 'recognizer.dart';
import 'utterance_segmenter.dart';
import 'worker_replies.dart';

/// Settings of a [ListenWorker].
class ListenConfig {
  /// Creates the settings.
  const ListenConfig({
    required this.packsDir,
    required this.budgetBytes,
    this.useNemotron = false,
    this.minSilenceSeconds = 0.8,
    this.anticipateSeconds = 0.2,
    this.preRollSeconds = defaultPreRollSeconds,
    this.sherpaLibPath,
    this.ortLibPath,
    this.tinyAsrLibPath,
  });

  /// Folder holding the installed packs, one subfolder per pack id.
  final String packsDir;

  /// Memory budget of the recognizer cache.
  final int budgetBytes;

  /// Use the multilingual Nemotron recognizer instead of one model per
  /// language.
  final bool useNemotron;

  /// The silence, in seconds, that ends an utterance.
  final double minSilenceSeconds;

  /// The audio before the detector reports speech that the recognizer gets
  /// too. The detector reports speech a few tenths of a second after it
  /// begins, later still for a soft first word: 0.6 s still lost first words,
  /// most in English; 1.0 s lost fewer in nine of the ten languages measured,
  /// and in Dutch too once its quiet recordings are brought to a speaking
  /// level (decision 0036).
  final double preRollSeconds;

  /// [preRollSeconds] unless a setting changes it.
  static const double defaultPreRollSeconds = 1.0;

  /// The silence a streaming recognizer is fed after the detector ends an
  /// utterance, so it emits its last words. The detector's own trailing
  /// silence already went in, and 1.6 s in all were enough to lose no word in
  /// 60 FLEURS utterances in Spanish and Slovak, 1.3 s were not (decision 0019).
  double get streamingPaddingSeconds => math.max(0.8, 1.6 - minSilenceSeconds);

  /// The decode of an offline recognizer allowed for the final text: what the
  /// detector still waits for after the recognizer is told to prepare the end,
  /// at least 0.3 s, plus [ListenRecognizer.finalTextGraceSeconds] after the
  /// pause. A recognizer that decodes long utterances in windows shortens
  /// them on a device that decodes slower than this (decisions 0021 and 0035).
  double get decodeBudgetSeconds =>
      math.max(0.3, minSilenceSeconds - anticipateSeconds) +
      ListenRecognizer.finalTextGraceSeconds;

  /// The quiet, in seconds, after which the recognizer prepares the final text
  /// in advance, so an offline recognizer's decode runs inside the pause the
  /// detector waits out; 0 turns it off (decision 0019).
  final double anticipateSeconds;

  /// Folder holding the sherpa-onnx C library, passed to
  /// `sherpa_onnx.initBindings`; null on Android and iOS, where the library
  /// is part of the app.
  final String? sherpaLibPath;

  /// Path of the ONNX Runtime library file, which runs the punctuation
  /// model; null on Android and iOS.
  final String? ortLibPath;

  /// Path of TinyASR's library file; null on Android, where it is part of the
  /// app.
  final String? tinyAsrLibPath;
}

/// Something the [ListenWorker] reports.
sealed class ListenEvent {
  const ListenEvent();
}

/// Speech started; the caption can start to appear.
final class ListenSpeechStarted extends ListenEvent {
  /// Creates the event.
  const ListenSpeechStarted();
}

/// The running utterance's hypothesis changed.
final class ListenPartial extends ListenEvent {
  /// Creates the event.
  const ListenPartial(this.text);

  /// The current hypothesis.
  final String text;
}

/// An utterance ended.
final class ListenFinal extends ListenEvent {
  /// Creates the event.
  const ListenFinal(this.text, this.language);

  /// The final text; empty when nothing was recognized.
  final String text;

  /// The language that was set when the utterance ended, or the one that was
  /// spoken in the automatic mode.
  final String language;
}

/// Automatic mode: the language of the running utterance is known.
final class ListenLanguage extends ListenEvent {
  /// Creates the event.
  const ListenLanguage(this.language);

  /// The language being spoken, one of those that were set.
  final String language;
}

/// Automatic mode: an utterance ended that was in none of the languages that
/// were set, so it was not recognized.
final class ListenOtherLanguage extends ListenEvent {
  /// Creates the event.
  const ListenOtherLanguage(this.language);

  /// The language of the app it sounded like most.
  final String language;
}

/// Something went wrong; the worker keeps running. An utterance in progress
/// was dropped.
final class ListenError extends ListenEvent {
  /// Creates the event.
  const ListenError(this.message);

  /// A description of the failure.
  final String message;
}

/// The isolate ended because of an error; the worker cannot be used any more.
final class ListenDied extends ListenEvent {
  /// Creates the event.
  const ListenDied(this.message);

  /// The error that ended it.
  final String message;
}

/// Runs voice activity detection and streaming recognition in a background
/// isolate.
///
/// Audio frames go in with [feed]; [events] reports speech, captions and
/// final texts. Frames fed before the first [setLanguage] are dropped.
class ListenWorker {
  ListenWorker._(
    this._isolate,
    this._commands,
    this._receive,
    this._events,
    this._replies,
  );

  /// Starts the isolate and initializes sherpa-onnx in it.
  ///
  /// Throws a [StateError] when the native library cannot be loaded.
  static Future<ListenWorker> spawn(ListenConfig config) async {
    final receive = ReceivePort();
    final events = StreamController<ListenEvent>();
    final ready = Completer<SendPort>();
    final replies = WorkerReplies();

    receive.listen((Object? message) {
      switch (message) {
        case SendPort():
          ready.complete(message);
        case String():
          ready.completeError(StateError(message));
        case _Reply(:final id, :final error):
          replies.complete(id, error);
        case ListenEvent():
          if (!events.isClosed) events.add(message);
        case List<Object?>():
          // Uncaught error forwarded by the isolate's error port. Errors are
          // fatal, so the isolate is gone: fail whatever still waits on it.
          final died = WorkerDied('${message.first}');
          if (!ready.isCompleted) ready.completeError(died);
          replies.close(died);
          if (!events.isClosed) events.add(ListenDied(died.message));
      }
    });

    final isolate = await Isolate.spawn(
      _listenMain,
      _ListenInit(receive.sendPort, config),
      onError: receive.sendPort,
      debugName: 'tradai-listen',
    );
    final SendPort commands;
    try {
      commands = await ready.future;
    } on Object {
      isolate.kill(priority: Isolate.immediate);
      receive.close();
      // Not waited for: a stream nobody listens to never finishes closing.
      unawaited(events.close());
      rethrow;
    }
    return ListenWorker._(isolate, commands, receive, events, replies);
  }

  final Isolate _isolate;
  final SendPort _commands;
  final ReceivePort _receive;
  final StreamController<ListenEvent> _events;
  final WorkerReplies _replies;
  bool _disposed = false;

  /// Speech, caption and final-text events.
  Stream<ListenEvent> get events => _events.stream;

  Future<void> _request(_Command Function(int id) build) =>
      _replies.request((id) => _commands.send(build(id)));

  /// Loads the recognizer for [language] (through the model cache), resets
  /// the segmenter and completes when ready to listen.
  ///
  /// When loading fails the future completes with an error and a
  /// [ListenError] is also emitted. When the isolate is gone, or ends
  /// meanwhile, it completes with a [WorkerDied].
  Future<void> setLanguage(String language) =>
      _request((id) => _SetLanguage(id, language));

  /// Automatic mode: listens to speech in any of [languages] and finds out
  /// which one each utterance is in.
  ///
  /// Loads the language identifier and as many of the recognizers as fit,
  /// the first languages before the others. Fails like [setLanguage].
  Future<void> setLanguages(List<String> languages) =>
      _request((id) => _SetLanguages(id, languages));

  /// Loads the recognizers of [languages] ahead, so that a later
  /// [setLanguage] is quick. Who is listened to does not change, and what
  /// would not fit beside that recognizer is not loaded.
  ///
  /// Audio waits meanwhile, so call it when nobody talks.
  Future<void> loadAhead(List<String> languages) =>
      _request((id) => _LoadAhead(id, languages));

  /// Changes the memory the recognizer cache may use, from the next load on.
  void setBudget(int bytes) {
    if (!_disposed) _commands.send(_SetBudget(bytes));
  }

  /// Frees the models that are not in use, because the phone runs out of
  /// memory: every recognizer but the one that listens, or everything when
  /// not [listening]. The next [setLanguage] loads what it needs again.
  void freeUnused({required bool listening}) {
    if (!_disposed) _commands.send(_FreeUnused(all: !listening));
  }

  /// Feeds one frame of 16 kHz mono audio. The array is copied, not shared.
  void feed(Float32List frame) {
    if (_disposed) return;
    _commands.send(_Feed(TransferableTypedData.fromList([frame])));
  }

  /// Ends the utterance in progress, if any (for example when the speaker
  /// lets go of the button).
  void flush() {
    if (!_disposed) _commands.send(const _Flush());
  }

  /// Drops the utterance in progress and all detector state, for example
  /// after the app has spoken.
  void reset() {
    if (!_disposed) _commands.send(const _Reset());
  }

  /// Frees the models and stops the isolate.
  Future<void> dispose() async {
    if (_disposed) return;
    try {
      await _request(_Dispose.new).timeout(const Duration(seconds: 5));
    } on Object {
      // Kill the isolate below regardless.
    }
    _disposed = true;
    _replies.close(StateError('Worker is disposed'));
    _isolate.kill(priority: Isolate.immediate);
    _receive.close();
    // Not waited for: a stream nobody listens to never finishes closing.
    unawaited(_events.close());
  }
}

class _ListenInit {
  const _ListenInit(this.reply, this.config);

  final SendPort reply;
  final ListenConfig config;
}

sealed class _Command {
  const _Command();
}

class _SetLanguage extends _Command {
  const _SetLanguage(this.id, this.language);

  final int id;
  final String language;
}

class _SetLanguages extends _Command {
  const _SetLanguages(this.id, this.languages);

  final int id;
  final List<String> languages;
}

class _LoadAhead extends _Command {
  const _LoadAhead(this.id, this.languages);

  final int id;
  final List<String> languages;
}

class _SetBudget extends _Command {
  const _SetBudget(this.bytes);

  final int bytes;
}

class _FreeUnused extends _Command {
  const _FreeUnused({required this.all});

  final bool all;
}

class _Feed extends _Command {
  const _Feed(this.data);

  final TransferableTypedData data;
}

class _Flush extends _Command {
  const _Flush();
}

class _Reset extends _Command {
  const _Reset();
}

class _Dispose extends _Command {
  const _Dispose(this.id);

  final int id;
}

class _Reply {
  const _Reply(this.id, [this.error]);

  final int id;
  final String? error;
}

void _listenMain(_ListenInit init) {
  final commands = ReceivePort();
  try {
    sherpa.initBindings(init.config.sherpaLibPath);
  } on Object catch (e) {
    init.reply.send('Failed to load sherpa-onnx: $e');
    return;
  }
  final isolate = _ListenIsolate(init.config, init.reply);
  init.reply.send(commands.sendPort);
  commands.listen((Object? message) {
    if (message is! _Command) return;
    try {
      isolate.handle(message, commands.close);
    } on Object {
      // The error ends the isolate. The models are native memory, which would
      // stay behind and leave no room for those of the next isolate.
      isolate.release();
      rethrow;
    }
  });
}

/// The state and logic that live inside the listen isolate.
class _ListenIsolate {
  _ListenIsolate(this._config, this._out)
    : _cache = ModelCache(_config.budgetBytes);

  final ListenConfig _config;
  final SendPort _out;
  final ModelCache _cache;

  SileroSpeechDetector? _vad;
  UtteranceSegmenter? _segmenter;
  String? _language;
  String? _lastError;

  /// How often recognition failed since an utterance last ended well.
  int _failures = 0;

  /// So many failures in a row are not bad luck: the isolate ends, and
  /// whoever uses it starts another.
  static const int _maxFailures = 3;

  // Automatic mode: finds the language of each utterance; null otherwise.
  AutomaticRecognizer? _automatic;
  String? _announced;
  LanguageIdentifier? _identifier;

  String _packDir(String packId) =>
      '${_config.packsDir}${Platform.pathSeparator}$packId';

  OrtRuntime? _ort;

  OrtRuntime get _runtime =>
      _ort ??= OrtRuntime.open(libraryPath: _config.ortLibPath);

  void handle(_Command command, void Function() closePort) {
    switch (command) {
      case _SetLanguage(:final id, :final language):
        _load(id, language, () => _setLanguage(language));
      case _SetLanguages(:final id, :final languages):
        _load(id, languages.join(', '), () => _setLanguages(languages));
      case _LoadAhead(:final id, :final languages):
        try {
          _loadAhead(languages);
          _out.send(_Reply(id));
        } on Object catch (e) {
          // Whoever is listened to is not affected.
          _out.send(_Reply(id, '$e'));
        }
      case _SetBudget(:final bytes):
        _cache.budgetBytes = bytes;
      case _FreeUnused(:final all):
        if (all) {
          release();
          return;
        }
        // In the automatic mode, between two utterances, the one that listened
        // last is the likeliest to be needed next.
        final language = _language ?? _automatic?.language;
        final keep = language == null
            ? _cache.newest
            : _modelFor(language).packId;
        _cache.trim({?keep});
      case _Feed(:final data):
        final segmenter = _segmenter;
        if (segmenter == null) return;
        try {
          final frame = data.materialize().asFloat32List();
          _publish(segmenter.feed(frame));
        } on Object catch (e) {
          _onRecognitionFailed(segmenter, e);
        }
      case _Flush():
        final segmenter = _segmenter;
        if (segmenter == null) return;
        try {
          _publish(segmenter.flush());
        } on Object catch (e) {
          _onRecognitionFailed(segmenter, e);
        }
      case _Reset():
        try {
          _segmenter?.reset();
        } on Object catch (e) {
          _fail('Reset failed: $e');
        }
      case _Dispose(:final id):
        final error = release();
        _out.send(_Reply(id, error == null ? null : '$error'));
        closePort();
    }
  }

  /// Frees every model; returns the first error, after which it goes on with
  /// the others.
  Object? release() {
    _detach();
    Object? error;
    void free(void Function() model) {
      try {
        model();
      } on Object catch (e) {
        error ??= e;
      }
    }

    while (_cache.length > 0) {
      free(_cache.clear);
    }
    final identifier = _identifier;
    _identifier = null;
    if (identifier != null) free(identifier.dispose);
    final ort = _ort;
    _ort = null;
    if (ort != null) free(ort.dispose);
    final vad = _vad;
    _vad = null;
    if (vad != null) free(vad.free);
    return error;
  }

  /// Drops the utterance the recognizer failed in, so that the next one
  /// starts fresh. A recognizer that keeps failing ends the isolate.
  void _onRecognitionFailed(UtteranceSegmenter segmenter, Object error) {
    if (++_failures >= _maxFailures) {
      throw StateError('Recognition failed $_failures times: $error');
    }
    _out.send(ListenError('Recognition failed: $error'));
    try {
      segmenter.reset();
    } on Object {
      // Then the next frame fails too, and counts.
    }
  }

  void _load(int id, String what, void Function() load) {
    // Detach first: loading may evict the recognizer the segmenter holds.
    _detach();
    try {
      load();
      _lastError = null;
      _out.send(_Reply(id));
    } on Object catch (e) {
      _detach();
      _fail('Cannot load the recognizer for $what: $e');
      _out.send(_Reply(id, '$e'));
    }
  }

  void _detach() {
    _segmenter = null;
    _language = null;
    _automatic = null;
    _announced = null;
  }

  void _setLanguage(String language) {
    // The automatic mode's model is not needed any more.
    _identifier?.dispose();
    _identifier = null;
    _segmenter = _segment(_recognizerFor(language));
    _language = language;
  }

  void _setLanguages(List<String> languages) {
    if (languages.isEmpty) {
      throw ArgumentError.value(languages, 'languages', 'is empty');
    }
    // Small and needed for every utterance: outside the cache, like the
    // detector. The memory plan leaves room for it.
    _identifier ??= EcapaLanguageIdentifier(
      _packDir(languageIdPackId),
      _runtime,
      languages: [for (final l in Catalog.languages) l.code],
    );
    // Those that do not fit are loaded when their language is spoken. The
    // first language last, so it is the last to be evicted.
    _fitting(languages).reversed.forEach(_recognizerFor);
    final automatic = AutomaticRecognizer(
      _identifier!,
      _recognizerFor,
      languages: languages,
    );
    _segmenter = _segment(automatic);
    _automatic = automatic;
  }

  void _loadAhead(List<String> languages) {
    if (_automatic != null) return; // It loaded what fits.
    final current = _language;
    // The current recognizer counts first and is used first: it stays, and
    // those loaded after it take the place of any other.
    final inUse = current == null ? null : _modelFor(current).packId;
    for (final language in _fitting([?current, ...languages])) {
      // One model may serve several languages: the one in use keeps its own.
      if (language != current && _modelFor(language).packId == inUse) continue;
      _recognizerFor(language);
    }
  }

  /// The first of [languages], and those after it whose recognizers fit in
  /// the cache together with it.
  List<String> _fitting(List<String> languages) {
    final fitting = <String>[];
    final counted = <String>{};
    var bytes = 0;
    for (final language in languages) {
      final model = _modelFor(language);
      if (counted.add(model.packId)) bytes += _memoryOf(language, model);
      if (fitting.isNotEmpty && bytes > _cache.budgetBytes) break;
      fitting.add(language);
    }
    return fitting;
  }

  AsrModel _modelFor(String language) {
    final model = Catalog.recognizerFor(
      language,
      useNemotron: _config.useNemotron,
    );
    if (!model.languages.contains(language)) {
      throw ArgumentError.value(language, 'language', 'not supported');
    }
    return model;
  }

  /// The memory of [model] and of what restores its punctuation.
  static int _memoryOf(String language, AsrModel model) {
    final punctuation = Catalog.language(language).punctuationPackId;
    return Catalog.pack(model.packId).memoryBytes +
        (punctuation == null ? 0 : Catalog.pack(punctuation).memoryBytes);
  }

  UtteranceSegmenter _segment(StreamingRecognizer recognizer) {
    // The detector is small and needed for every language, so it is kept
    // outside the cache where it cannot be evicted by a large recognizer.
    final vad = _vad ??= SileroSpeechDetector.fromPack(
      Catalog.vad,
      _packDir(Catalog.vad.packId),
      minSilenceSeconds: _config.minSilenceSeconds,
    );
    return UtteranceSegmenter(
      vad,
      recognizer,
      preRoll: Duration(
        microseconds: (_config.preRollSeconds * 1000000).round(),
      ),
      anticipateAfter: _config.anticipateSeconds <= 0
          ? null
          : Duration(
              microseconds: (_config.anticipateSeconds * 1000000).round(),
            ),
    )..reset();
  }

  /// The recognizer of [language], loaded if it is not, set to it.
  ListenRecognizer _recognizerFor(String language) {
    final model = _modelFor(language);
    // A model larger than the budget (Nemotron, 680 MB) evicts every
    // other recognizer and is then loaded on its own: see ModelCache.
    final punctuation = Catalog.language(language).punctuationPackId;
    final asr = _cache.obtain<ListenRecognizer>(
      model.packId,
      _memoryOf(language, model),
      () {
        final recognizer = ListenRecognizer.fromPack(
          model,
          _packDir(model.packId),
          language: language,
          paddingSeconds: _config.streamingPaddingSeconds,
          decodeBudgetSeconds: _config.decodeBudgetSeconds,
          tinyAsrLibPath: _config.tinyAsrLibPath,
        );
        if (punctuation == null) return recognizer;
        try {
          return PunctuatingRecognizer(
            recognizer,
            Punctuator(_packDir(punctuation), _runtime),
          );
        } on Object {
          recognizer.free();
          rethrow;
        }
      },
      (r) => r.free(),
    );
    return asr..setLanguage(language);
  }

  void _publish(List<SegmenterEvent> events) {
    for (final event in events) {
      switch (event) {
        case SpeechStarted():
          _announced = null;
          _out.send(const ListenSpeechStarted());
        case PartialText(:final text):
          _announce();
          _out.send(ListenPartial(text));
        case UtteranceEnded(:final text):
          _announced = null;
          _failures = 0;
          _out.send(_ended(text));
      }
    }
    _announce();
  }

  /// Automatic mode: tells the language of the utterance as soon as it is
  /// known, so its translation can be loaded while the person talks.
  void _announce() {
    final language = _automatic?.language;
    if (language == null || language == _announced) return;
    _announced = language;
    _out.send(ListenLanguage(language));
  }

  ListenEvent _ended(String text) {
    final result = _automatic?.result;
    if (result == null) return ListenFinal(text, _language!);
    final other = result.otherLanguage;
    if (other != null) return ListenOtherLanguage(other);
    // The recognizer's own result: the segmenter falls back to the last
    // caption, which may be in a language that was guessed wrong.
    return ListenFinal(result.text, result.language ?? '');
  }

  /// Reports an error, skipping exact repeats (a broken model would
  /// otherwise report on every frame).
  void _fail(String message) {
    if (message == _lastError) return;
    _lastError = message;
    _out.send(ListenError(message));
  }
}
