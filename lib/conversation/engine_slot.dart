/// The place of one engine: started when it is first needed, replaced when
/// it fails or its settings change.
library;

import 'dart:async';

import 'problem.dart';

/// Holds at most one engine [E] at a time.
class EngineSlot<E extends Object> {
  /// Creates an empty slot. `start` makes an engine, `listen` subscribes to
  /// its events before anybody uses it, `free` ends it.
  EngineSlot({
    required this._start,
    required this._listen,
    required this._free,
  });

  /// The longest an engine may take to end before the next one starts all
  /// the same: it may be stuck, and the conversation must go on.
  static const Duration endWithin = Duration(seconds: 10);

  final Future<E> Function() _start;
  final StreamSubscription<void> Function(E engine) _listen;
  final Future<void> Function(E engine) _free;

  Future<E>? _starting;
  Future<void>? _freed;
  bool _closed = false;
  StreamSubscription<void>? _events;

  /// The engine, once it started.
  E? get engine => _engine;
  E? _engine;

  /// The engine, started if there is none. When it is replaced meanwhile,
  /// this gives the new one.
  Future<E> get() async {
    while (true) {
      if (_closed) throw StateError('The conversation is over');
      final starting = _starting ??= _startOne();
      try {
        final engine = await starting;
        if (!_closed && identical(starting, _starting)) return engine;
      } on Object {
        if (_closed || identical(starting, _starting)) {
          _starting = null;
          rethrow;
        }
      }
    }
  }

  Future<E> _startOne() {
    late final Future<E> starting;
    return starting = () async {
      // The memory of the one before is needed for the next.
      final freed = _freed;
      if (freed != null) await freed;
      final engine = await _start();
      if (!_closed && identical(starting, _starting)) {
        _engine = engine;
        _events = _listen(engine);
      }
      return engine;
    }();
  }

  /// Ends the engine, if there is one; the next [get] starts another once
  /// this one is gone.
  Future<void> drop() {
    final starting = _starting;
    if (starting == null) return _freed ?? Future.value();
    _starting = null;
    _engine = null;
    final events = _events;
    _events = null;
    return _freed = _end(starting, events, _freed);
  }

  Future<void> _end(
    Future<E> starting,
    StreamSubscription<void>? events,
    Future<void>? before,
  ) async {
    if (before != null) await before;
    final E engine;
    try {
      engine = await starting;
    } on Object {
      return; // It never started: nothing to free.
    }
    try {
      await _free(engine).timeout(endWithin);
    } on Object catch (e) {
      logProblem('An engine did not end well: $e');
    }
    // Only now: what the engine still had to say counts.
    unawaited(events?.cancel());
  }

  /// Ends the engine and starts no other.
  Future<void> close() {
    _closed = true;
    return drop();
  }
}
