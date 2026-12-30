/// Holding the phone's sound while a conversation needs it.
library;

import 'dart:async';

import 'ports.dart';
import 'problem.dart';

/// Asks for the phone's sound once, keeps track of who has it, and gives it
/// back.
class SoundFocus {
  /// Creates it; nothing is asked for. [onChange] hears what somebody else
  /// did to the sound this app asked for.
  SoundFocus(this._audio, {required this.onChange});

  final AudioPort _audio;

  /// Told when the sound is taken away or comes back.
  final void Function(AudioFocus state) onChange;

  StreamSubscription<AudioFocus>? _changes;
  AudioFocus? _state;
  Future<AudioFocus>? _asking;
  int _requests = 0;

  /// Whether the sound is this app's now.
  bool get held => _state == AudioFocus.held;

  /// Asks for the sound, unless it is held or waited for already. With
  /// [insist] a sound that is waited for is asked for again, which takes it
  /// from an alarm or a video, but not from a call.
  Future<AudioFocus> request({bool insist = false}) {
    final state = _state;
    if (state != null && !(insist && state == AudioFocus.paused)) {
      return Future.value(state);
    }
    return _asking ??= _ask(++_requests);
  }

  Future<AudioFocus> _ask(int request) async {
    _changes ??= _audio.focusChanges.listen(
      _onChange,
      onError: (Object e) => logProblem('The sound changes failed: $e'),
    );
    AudioFocus answer;
    try {
      answer = await _audio.requestFocus();
    } on Object catch (e) {
      // A phone that cannot say is no reason not to talk.
      logProblem('The sound could not be asked for: $e');
      answer = AudioFocus.held;
    }
    if (request != _requests) return answer;
    _asking = null;
    _state = answer == AudioFocus.lost ? null : answer;
    return answer;
  }

  void _onChange(AudioFocus state) {
    // Given back meanwhile.
    if (_state == null) return;
    _state = state == AudioFocus.lost ? null : state;
    onChange(state);
  }

  /// Gives the sound back.
  void release() {
    if (_state == null && _asking == null) return;
    _requests++;
    _asking = null;
    _state = null;
    unawaited(
      _audio.abandonFocus().catchError((Object e) {
        logProblem('The sound could not be given back: $e');
      }),
    );
  }

  /// Gives the sound back and stops listening to changes.
  void close() {
    release();
    unawaited(_changes?.cancel());
    _changes = null;
  }
}
