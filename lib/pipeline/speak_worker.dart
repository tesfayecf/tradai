import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

import '../catalog/catalog.dart';
import '../core/ort/ort_api.dart';
import 'model_cache.dart';
import 'sentence_splitter.dart';
import 'speech_text.dart';
import 'synthesizer.dart';
import 'translation/marian_translator.dart';
import 'translation/translator.dart';
import 'worker_replies.dart';

/// Settings of a [SpeakWorker].
class SpeakConfig {
  /// Creates the settings.
  const SpeakConfig({
    required this.packsDir,
    required this.budgetBytes,
    required this.espeakDataDir,
    this.ortLibPath,
    this.sherpaLibPath,
    this.phonemizeLibPath,
  });

  /// Folder holding the installed packs, one subfolder per pack id.
  final String packsDir;

  /// Memory budget of the model cache shared by translators and voices.
  final int budgetBytes;

  /// The extracted `espeak-ng-data` folder.
  final String espeakDataDir;

  /// Path of the ONNX Runtime library file; null on Android and iOS.
  final String? ortLibPath;

  /// Folder holding the sherpa-onnx C library, passed to
  /// `sherpa_onnx.initBindings`; null on Android and iOS.
  final String? sherpaLibPath;

  /// Folder holding the piper-phonemize library, passed to
  /// `piper_phonemize.initBindings`; null on Android and iOS.
  final String? phonemizeLibPath;
}

/// A request to translate and speak [text].
class SpeakRequest {
  /// Creates a request; [id] ties the resulting events to it.
  const SpeakRequest({
    required this.id,
    required this.text,
    required this.from,
    required this.to,
    this.speed = 1.0,
    this.speak = true,
    this.gender = VoiceGender.female,
    this.firstSentence = 0,
  });

  /// Caller-chosen identifier, echoed in every event.
  final int id;

  /// The text to translate, in language [from].
  final String text;

  /// Source language code.
  final String from;

  /// Target language code, also the language of the voice.
  final String to;

  /// Speech speed; 1.0 is normal.
  final double speed;

  /// Whether to synthesize the translation. When false only the
  /// [SpeakSentence] events and the [SpeakDone] are sent, and the voice of
  /// [to] is not loaded.
  final bool speak;

  /// The voice to speak with, when the language has one of that gender.
  final VoiceGender gender;

  /// The sentence to start at: those before it were translated and spoken
  /// by an isolate that ended in the middle of the request.
  final int firstSentence;
}

/// What is translated into what, and with which voice.
typedef SpeakDirection = ({String from, String to, VoiceGender gender});

/// Something the [SpeakWorker] reports about a request.
///
/// A request ends with exactly one [SpeakDone] or [SpeakError].
sealed class SpeakEvent {
  const SpeakEvent(this.requestId);

  /// The [SpeakRequest.id] this event belongs to.
  final int requestId;
}

/// One sentence was translated.
final class SpeakSentence extends SpeakEvent {
  /// Creates the event.
  const SpeakSentence({
    required int requestId,
    required this.index,
    required this.source,
    required this.translation,
  }) : super(requestId);

  /// Position of the sentence in the request, from 0.
  final int index;

  /// The sentence in the source language.
  final String source;

  /// The sentence in the target language.
  final String translation;
}

/// Audio of one translated sentence.
final class SpeakAudio extends SpeakEvent {
  /// Creates the event.
  const SpeakAudio({
    required int requestId,
    required this.index,
    required this.samples,
    required this.sampleRate,
  }) : super(requestId);

  /// Index of the [SpeakSentence] this audio belongs to.
  final int index;

  /// Mono samples in `[-1, 1]`.
  final Float32List samples;

  /// Sample rate of [samples] in hertz.
  final int sampleRate;
}

/// The request finished, or stopped early because it was cancelled.
final class SpeakDone extends SpeakEvent {
  /// Creates the event.
  const SpeakDone({required int requestId, this.cancelled = false})
    : super(requestId);

  /// Whether the request was cancelled before all sentences were spoken.
  final bool cancelled;
}

/// The request failed and was abandoned.
final class SpeakError extends SpeakEvent {
  /// Creates the event.
  const SpeakError({required int requestId, required this.message})
    : super(requestId);

  /// A description of the failure.
  final String message;
}

/// Translates and synthesizes speech in a background isolate.
///
/// Requests run one after another in the order they were made. For each
/// sentence of a request the worker emits a [SpeakSentence], then the
/// matching [SpeakAudio], so playback can start before the rest is ready.
class SpeakWorker {
  SpeakWorker._(
    this._isolate,
    this._commands,
    this._receive,
    this._events,
    this._replies,
  );

  /// Starts the isolate and initializes sherpa-onnx and the phonemizer in it.
  ///
  /// Throws a [StateError] when a native library cannot be loaded.
  static Future<SpeakWorker> spawn(SpeakConfig config) async {
    final receive = ReceivePort();
    final events = StreamController<SpeakEvent>();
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
        case SpeakEvent():
          if (!events.isClosed) events.add(message);
        case List<Object?>():
          // Uncaught error forwarded by the isolate's error port. Errors are
          // fatal, so the isolate is gone: fail whatever still waits on it.
          final died = WorkerDied('${message.first}');
          if (!ready.isCompleted) ready.completeError(died);
          replies.close(died);
          if (!events.isClosed) {
            events.add(SpeakError(requestId: -1, message: died.message));
          }
      }
    });

    final isolate = await Isolate.spawn(
      _speakMain,
      _SpeakInit(receive.sendPort, config),
      onError: receive.sendPort,
      debugName: 'tradai-speak',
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
    return SpeakWorker._(isolate, commands, receive, events, replies);
  }

  final Isolate _isolate;
  final SendPort _commands;
  final ReceivePort _receive;
  final StreamController<SpeakEvent> _events;
  final WorkerReplies _replies;
  bool _disposed = false;

  /// Progress and result events of all requests.
  ///
  /// An event with `requestId` -1 says that the isolate ended because of an
  /// error: the requests in flight are lost and the worker cannot be used any
  /// more.
  Stream<SpeakEvent> get events => _events.stream;

  /// Queues [request] behind the ones already made.
  void request(SpeakRequest request) {
    if (_disposed) return;
    _commands.send(_Request(request));
  }

  /// Stops the request with [id], whether it is running or still queued.
  ///
  /// The sentence in progress is finished first; a [SpeakDone] with
  /// `cancelled` set follows.
  void cancel(int id) {
    if (!_disposed) _commands.send(_Cancel(id));
  }

  /// Loads everything needed to speak [from] to [to] (the translation models
  /// and the voice of [to], unless [voice] is false) so the first request
  /// starts quickly.
  ///
  /// Completes with an error when a model cannot be loaded. The loading
  /// happens between requests, in queue order.
  Future<void> preload(
    String from,
    String to, {
    bool voice = true,
    VoiceGender gender = VoiceGender.female,
  }) => _replies.request(
    (id) => _commands.send(_Preload(id, from, to, voice, gender)),
  );

  /// Changes the memory the translator and voice cache may use, from the
  /// next load on.
  void setBudget(int bytes) {
    if (!_disposed) _commands.send(_SetBudget(bytes));
  }

  /// Frees the models that are not in use, because the phone runs out of
  /// memory: all but those of [keep], after the requests already made. The
  /// next request loads what it needs again.
  void freeUnused({SpeakDirection? keep}) {
    if (!_disposed) _commands.send(_FreeUnused(keep));
  }

  /// Frees the models and stops the isolate.
  Future<void> dispose() async {
    if (_disposed) return;
    try {
      await _replies
          .request((id) => _commands.send(_Dispose(id)))
          .timeout(const Duration(seconds: 5));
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

class _SpeakInit {
  const _SpeakInit(this.reply, this.config);

  final SendPort reply;
  final SpeakConfig config;
}

sealed class _Command {
  const _Command();
}

class _Request extends _Command {
  const _Request(this.request);

  final SpeakRequest request;
}

class _Cancel extends _Command {
  const _Cancel(this.id);

  final int id;
}

class _SetBudget extends _Command {
  const _SetBudget(this.bytes);

  final int bytes;
}

class _FreeUnused extends _Command {
  const _FreeUnused(this.keep);

  final SpeakDirection? keep;
}

class _Preload extends _Command {
  const _Preload(this.id, this.from, this.to, this.voice, this.gender);

  final int id;
  final String from;
  final String to;
  final bool voice;
  final VoiceGender gender;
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

void _speakMain(_SpeakInit init) {
  final commands = ReceivePort();
  try {
    sherpa.initBindings(init.config.sherpaLibPath);
    Synthesizer.initializePhonemizer(
      espeakDataDir: init.config.espeakDataDir,
      libraryDir: init.config.phonemizeLibPath,
    );
  } on Object catch (e) {
    init.reply.send('Failed to initialize the speech libraries: $e');
    return;
  }
  final isolate = _SpeakIsolate(init.config, init.reply);
  init.reply.send(commands.sendPort);
  commands.listen((Object? message) {
    if (message is _Command) isolate.handle(message, commands.close);
  });
}

/// The state and logic that live inside the speak isolate.
class _SpeakIsolate {
  _SpeakIsolate(this._config, this._out)
    : _cache = ModelCache(_config.budgetBytes);

  final SpeakConfig _config;
  final SendPort _out;
  final ModelCache _cache;

  final Queue<_Command> _queue = Queue();
  final Set<int> _cancelled = {};
  final Set<int> _pending = {};
  bool _running = false;
  OrtRuntime? _ort;

  String _packDir(String packId) =>
      '${_config.packsDir}${Platform.pathSeparator}$packId';

  void handle(_Command command, void Function() closePort) {
    switch (command) {
      case _Cancel(:final id):
        // Only known requests are remembered, so the set cannot leak.
        if (_pending.contains(id)) _cancelled.add(id);
      case _Request(:final request):
        _pending.add(request.id);
        _enqueue(command);
      case _SetBudget(:final bytes):
        _cache.budgetBytes = bytes;
      case _Preload() || _FreeUnused():
        _enqueue(command);
      case _Dispose():
        // Abandon what is queued and stop the request in progress.
        _disposing = true;
        _closePort = closePort;
        _queue.clear();
        _enqueue(command);
    }
  }

  void Function()? _closePort;
  bool _disposing = false;

  void _enqueue(_Command command) {
    _queue.add(command);
    if (!_running) unawaited(_drain());
  }

  Future<void> _drain() async {
    _running = true;
    try {
      while (_queue.isNotEmpty) {
        final command = _queue.removeFirst();
        switch (command) {
          case _Request(:final request):
            await _process(request);
          case _Preload(
            :final id,
            :final from,
            :final to,
            :final voice,
            :final gender,
          ):
            try {
              _preload(from, to, voice: voice, gender: gender);
              _out.send(_Reply(id));
            } on Object catch (e) {
              _out.send(_Reply(id, '$e'));
            }
          case _FreeUnused(:final keep):
            _cache.trim({if (keep != null) ..._packsOf(keep)});
          case _Dispose(:final id):
            final error = _release();
            _out.send(_Reply(id, error == null ? null : '$error'));
            _closePort?.call();
            return;
          case _Cancel() || _SetBudget():
            break;
        }
      }
    } on Object {
      // The error ends the isolate. The models are native memory, which would
      // stay behind and leave no room for those of the next isolate.
      _release();
      rethrow;
    } finally {
      _running = false;
    }
  }

  /// Frees every model; returns the first error, after which it goes on with
  /// the others.
  Object? _release() {
    Object? error;
    while (_cache.length > 0) {
      try {
        _cache.clear();
      } on Object catch (e) {
        error ??= e;
      }
    }
    final ort = _ort;
    _ort = null;
    try {
      ort?.dispose();
    } on Object catch (e) {
      error ??= e;
    }
    return error;
  }

  OrtRuntime get _runtime =>
      _ort ??= OrtRuntime.open(libraryPath: _config.ortLibPath);

  Translator _translator(String from, String to) {
    final model = Catalog.translations[translationPackId(from, to)];
    if (model == null) {
      throw StateError('No translation model from $from to $to');
    }
    return _cache.obtain<MarianTranslator>(
      model.packId,
      Catalog.pack(model.packId).memoryBytes,
      () => MarianTranslator(_packDir(model.packId), _runtime),
      (t) => t.dispose(),
    );
  }

  Synthesizer _voice(String language, VoiceGender gender) {
    final voice = Catalog.voiceFor(language, gender);
    return _cache.obtain<Synthesizer>(
      voice.packId,
      Catalog.pack(voice.packId).memoryBytes,
      () => Synthesizer(voice, _packDir(voice.packId)),
      (s) => s.free(),
    );
  }

  static Set<String> _packsOf(SpeakDirection direction) => {
    for (final model in Catalog.translationRoute(direction.from, direction.to))
      Catalog.translations[translationPackId(model.from, model.to)]!.packId,
    Catalog.voiceFor(direction.to, direction.gender).packId,
  };

  void _preload(
    String from,
    String to, {
    required bool voice,
    required VoiceGender gender,
  }) {
    for (final model in Catalog.translationRoute(from, to)) {
      _translator(model.from, model.to);
    }
    if (voice) _voice(to, gender);
  }

  Future<void> _process(SpeakRequest request) async {
    final id = request.id;
    try {
      final pivot = PivotTranslator(_translator, Catalog.hasDirectTranslation);
      final sentences = splitSentences(request.text);
      for (
        var index = request.firstSentence;
        index < sentences.length;
        index++
      ) {
        // Let queued cancel messages arrive before each sentence.
        await Future<void>.delayed(Duration.zero);
        if (_disposing || _cancelled.contains(id)) {
          _out.send(SpeakDone(requestId: id, cancelled: true));
          return;
        }
        final source = sentences[index];
        final translation = pivot.translate(source, request.from, request.to);
        _out.send(
          SpeakSentence(
            requestId: id,
            index: index,
            source: source,
            translation: translation,
          ),
        );
        if (!request.speak) continue;
        final voice = _voice(request.to, request.gender);
        final samples = voice.synthesize(
          normalizeForSpeech(translation, request.to),
          speed: request.speed,
          speaker: Catalog.speakerFor(request.to, request.gender),
        );
        _out.send(
          SpeakAudio(
            requestId: id,
            index: index,
            samples: samples,
            sampleRate: voice.sampleRate,
          ),
        );
      }
      _out.send(SpeakDone(requestId: id));
    } on Object catch (e) {
      _out.send(SpeakError(requestId: id, message: '$e'));
    } finally {
      _pending.remove(id);
      _cancelled.remove(id);
    }
  }
}
