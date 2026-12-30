/// Turning the microphone on and off without losing track of it.
library;

import 'dart:async';
import 'dart:typed_data';

import 'ports.dart';
import 'problem.dart';

/// How the conversation uses the microphone.
enum MicrophoneUse {
  /// Not at all.
  off,

  /// Somebody else needs it for a while; it goes on afterwards.
  paused,

  /// It listens.
  on,
}

/// Keeps the microphone, and the screen with it, as [want] last asked.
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
  MicrophoneUse _wanted = MicrophoneUse.off;
  MicrophoneUse _is = MicrophoneUse.off;
  bool _broken = false;
  Completer<void>? _change;

  /// Turns the microphone on, off or to a pause. Completes once it is as last
  /// asked; fails when it was to be turned on and does not start.
  Future<void> want(MicrophoneUse use) async {
    _wanted = use;
    try {
      await _sync();
    } on Object {
      // Turning it off cannot fail; a start that somebody asked for
      // meanwhile can.
      if (use == MicrophoneUse.on) rethrow;
    }
  }

  /// Starts the recorder again, if the microphone is on. Fails when it does
  /// not start.
  Future<void> restart() {
    _broken = _is == MicrophoneUse.on;
    return _sync();
  }

  Future<void> _sync() {
    final running = _change;
    if (running != null) return running.future;
    if (_wanted == _is && !_broken) return Future.value();
    final change = _change = Completer<void>();
    unawaited(_run(change));
    return change.future;
  }

  Future<void> _run(Completer<void> change) async {
    (Object, StackTrace)? failure;
    while (failure == null && (_wanted != _is || _broken)) {
      // A recorder that broke is taken away first.
      if (_broken || _wanted != MicrophoneUse.on) {
        await _leave(_wanted == MicrophoneUse.off);
        continue;
      }
      try {
        await _start();
      } on Object catch (e, stack) {
        // Not wanted any more: then it does not matter.
        if (_wanted == MicrophoneUse.on) failure = (e, stack);
      }
    }
    _change = null;
    if (failure == null) {
      change.complete();
    } else {
      _wanted = _is;
      change.completeError(failure.$1, failure.$2);
    }
  }

  Future<void> _start() async {
    final frames = _frames = _audio.micFrames.listen(
      onFrame,
      onError: (Object e) {
        if (_is == MicrophoneUse.on && !_broken) onBroken(e);
      },
    );
    try {
      await _audio.startCapture();
    } on Object {
      _frames = null;
      unawaited(frames.cancel());
      rethrow;
    }
    _is = MicrophoneUse.on;
    await _keepScreenOn(true);
  }

  /// Ends the capture, for good with [off] or for a while.
  Future<void> _leave(bool off) async {
    final was = _is;
    _is = off ? MicrophoneUse.off : MicrophoneUse.paused;
    _broken = false;
    final frames = _frames;
    _frames = null;
    // The subscription ends at once; nothing here depends on its future.
    unawaited(frames?.cancel());
    try {
      if (off) {
        await _audio.stopCapture();
      } else if (was == MicrophoneUse.on) {
        await _audio.pauseCapture();
      }
    } on Object catch (e) {
      logProblem('The microphone did not stop: $e');
    }
    await _keepScreenOn(!off);
  }

  Future<void> _keepScreenOn(bool on) async {
    try {
      await _audio.setKeepScreenOn(on);
    } on Object catch (e) {
      logProblem('The screen setting failed: $e');
    }
  }
}
