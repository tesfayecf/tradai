/// Adapters that run the conversation engines in background isolates.
library;

import 'dart:typed_data';

import '../catalog/catalog.dart' show VoiceGender;
import '../pipeline/listen_worker.dart';
import '../pipeline/speak_worker.dart';
import 'ports.dart';

/// A [ListenEngine] backed by a [ListenWorker] isolate.
class WorkerListenEngine implements ListenEngine {
  WorkerListenEngine._(this._worker);

  /// Spawns the listen isolate described by [config].
  static Future<WorkerListenEngine> spawn(ListenConfig config) async =>
      WorkerListenEngine._(await ListenWorker.spawn(config));

  final ListenWorker _worker;

  @override
  Stream<ListenEvent> get events => _worker.events;

  @override
  Future<void> setLanguage(String language) => _worker.setLanguage(language);

  @override
  Future<void> setLanguages(List<String> languages) =>
      _worker.setLanguages(languages);

  @override
  Future<void> loadAhead(List<String> languages) =>
      _worker.loadAhead(languages);

  @override
  void setBudget(int bytes) => _worker.setBudget(bytes);

  @override
  void freeUnused({required bool listening}) =>
      _worker.freeUnused(listening: listening);

  @override
  void feed(Float32List frame) => _worker.feed(frame);

  @override
  void flush() => _worker.flush();

  @override
  void reset() => _worker.reset();

  @override
  Future<void> dispose() => _worker.dispose();
}

/// A [SpeakEngine] backed by a [SpeakWorker] isolate.
class WorkerSpeakEngine implements SpeakEngine {
  WorkerSpeakEngine._(this._worker);

  /// Spawns the speak isolate described by [config].
  static Future<WorkerSpeakEngine> spawn(SpeakConfig config) async =>
      WorkerSpeakEngine._(await SpeakWorker.spawn(config));

  final SpeakWorker _worker;

  @override
  Stream<SpeakEvent> get events => _worker.events;

  @override
  void request(SpeakRequest r) => _worker.request(r);

  @override
  void cancel(int id) => _worker.cancel(id);

  @override
  void setBudget(int bytes) => _worker.setBudget(bytes);

  @override
  void freeUnused({SpeakDirection? keep}) => _worker.freeUnused(keep: keep);

  @override
  Future<void> preload(
    String from,
    String to, {
    bool voice = true,
    VoiceGender gender = VoiceGender.female,
  }) => _worker.preload(from, to, voice: voice, gender: gender);

  @override
  Future<void> dispose() => _worker.dispose();
}
