/// The answers a worker still waits for from its isolate.
library;

import 'dart:async';

/// The isolate of a worker ended because of an error nobody caught; the
/// worker cannot be used any more.
class WorkerDied implements Exception {
  /// Creates the exception.
  const WorkerDied(this.message);

  /// The error that ended the isolate.
  final String message;

  @override
  String toString() => 'The isolate ended: $message';
}

/// Matches requests with their replies, and fails those that can no longer
/// be answered: whoever waits for a worker learns that it is gone.
class WorkerReplies {
  final Map<int, Completer<void>> _waiting = {};
  int _nextId = 0;
  Object? _over;

  /// Whether the isolate still answers.
  bool get open => _over == null;

  /// Sends a request with its number through [send]; completes with the
  /// reply.
  Future<void> request(void Function(int id) send) {
    final over = _over;
    if (over != null) return Future.error(over);
    final id = _nextId++;
    final completer = _waiting[id] = Completer<void>();
    send(id);
    return completer.future;
  }

  /// The isolate answered the request [id], with [error] when it failed.
  void complete(int id, String? error) {
    final completer = _waiting.remove(id);
    if (error == null) {
      completer?.complete();
    } else {
      completer?.completeError(StateError(error));
    }
  }

  /// No more replies come: every request, made or still to be made, fails
  /// with [reason].
  void close(Object reason) {
    if (_over != null) return;
    _over = reason;
    final waiting = List.of(_waiting.values);
    _waiting.clear();
    for (final completer in waiting) {
      completer.completeError(reason);
    }
  }
}
