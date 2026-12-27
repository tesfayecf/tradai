/// Turning the microphone on and off without losing track of it.
library;

import 'dart:async';
import 'dart:typed_data';

import 'ports.dart';
import 'problem.dart';

/// Keeps the microphone, and the screen with it, on or off as [want] last
/// asked.
///
/// The platform takes a while to start and to stop, and people tap in the
/// meantime. One change runs at a time and the last wish wins, so the
/// microphone can neither stay on after a stop nor stay off after a start,
/// however the calls overlap.
class Microphone {
  /// Creates it, off. [onFrame] gets the audio while it is on; [onBroken] is
  /// told when the recorder stops by itself.
  Microphone(this._audio, {required this.onFrame, required this.onBroken});

  final AudioPort _audio;

  /// Gets the frames.
  final void Function(Float32List frame) onFrame;

  /// The recorder stopped working: [restart] may help.
  final void Function(Object error) onBroken;

  StreamSubscription<Float32List>? _frames;
  bool _wanted = false;
  bool _on = false;
  bool _broken = false;
  Completer<void>? _change;

  /// Turns the microphone on or off. Completes once it is as last asked;
  /// fails when it was to be turned on and does not start.
  Future<void> want(bool on) async {
    _wanted = on;
    try {
      await _sync();
    } on Object {
      // Turning it off cannot fail; a start that somebody asked for
      // meanwhile can.
      if (on) rethrow;
    }
  }

  /// Starts the recorder again, if the microphone is on. Fails when it does
  /// not start.
  Future<void> restart() {
    _broken = _on;
    return _sync();
  }

  Future<void> _sync() {
    final running = _change;
    if (running != null) return running.future;
    if (_wanted == _on && !_broken) return Future.value();
    final change = _change = Completer<void>();
    unawaited(_run(change));
    return change.future;
  }

  Future<void> _run(Completer<void> change) async {
    (Object, StackTrace)? failure;
    while (failure == null && (_wanted != _on || _broken)) {
      if (_on) {
        await _stop();
        continue;
      }
      _broken = false;
      if (!_wanted) break;
      try {
        await _start();
      } on Object catch (e, stack) {
        // Not wanted any more: then it does not matter.
        if (_wanted) failure = (e, stack);
      }
    }
    _change = null;
    if (failure == null) {
      change.complete();
    } else {
      _wanted = false;
      change.completeError(failure.$1, failure.$2);
    }
  }

  Future<void> _start() async {
    final frames = _frames = _audio.micFrames.listen(
      onFrame,
      onError: (Object e) {
        if (_on && !_broken) onBroken(e);
      },
    );
    try {
      await _audio.startCapture();
    } on Object {
      _frames = null;
      unawaited(frames.cancel());
      rethrow;
    }
    _on = true;
    await _keepScreenOn(true);
  }

  Future<void> _stop() async {
    _on = false;
    final frames = _frames;
    _frames = null;
    // The subscription ends at once; nothing here depends on its future.
    unawaited(frames?.cancel());
    try {
      await _audio.stopCapture();
    } on Object catch (e) {
      logProblem('The microphone did not stop: $e');
    }
    await _keepScreenOn(false);
  }

  Future<void> _keepScreenOn(bool on) async {
    try {
      await _audio.setKeepScreenOn(on);
    } on Object catch (e) {
      logProblem('The screen setting failed: $e');
    }
  }
}
