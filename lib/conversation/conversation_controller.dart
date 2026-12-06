/// The conversation: who is listening, what was said, what is being spoken.
library;

import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';

import '../catalog/catalog.dart';
import '../catalog/pack_store.dart';
import '../core/storage/settings_store.dart';
import '../pipeline/listen_worker.dart';
import '../pipeline/speak_worker.dart';
import 'ports.dart';
import 'turn.dart';

export 'turn.dart';

/// Creates the listen engine; [useNemotron] selects the recognizer family.
typedef ListenEngineFactory = Future<ListenEngine> Function(bool useNemotron);

/// Creates the speak engine.
typedef SpeakEngineFactory = Future<SpeakEngine> Function();

/// Drives a two-person conversation.
///
/// One side at a time listens: [toggle] starts capture and recognition for
/// that side. Each final text becomes a [Turn], is translated and spoken
/// sentence by sentence while the listener keeps listening. Audio plays
/// through one first-in first-out queue and the recognizer is reset when it
/// drains, so the app never hears itself.
///
/// Nothing is thrown at the caller; failures end up in [lastError].
class ConversationController extends ChangeNotifier {
  /// Creates a controller. The engines are created lazily by the factories
  /// on the first [toggle].
  ConversationController({
    required SettingsStore settings,
    required this._packs,
    required this._audio,
    required this._listenFactory,
    required this._speakFactory,
  }) : _settings = settings {
    final value = settings.value;
    _appliedTop = value.topLanguage;
    _appliedBottom = value.bottomLanguage;
    _appliedNemotron = value.useNemotron;
    _settings.addListener(_onSettings);
    _packs.addListener(notifyListeners);
  }

  /// Number of turns that are kept.
  static const int maxTurns = 50;

  final SettingsStore _settings;
  final PackStore _packs;
  final AudioPort _audio;
  final ListenEngineFactory _listenFactory;
  final SpeakEngineFactory _speakFactory;

  late String _appliedTop;
  late String _appliedBottom;
  late bool _appliedNemotron;

  ListenEngine? _listen;
  SpeakEngine? _speak;
  Future<ListenEngine>? _listenInit;
  Future<SpeakEngine>? _speakInit;
  StreamSubscription<ListenEvent>? _listenSub;
  StreamSubscription<SpeakEvent>? _speakSub;
  StreamSubscription<Float32List>? _frameSub;

  final List<Turn> _turns = [];
  final Map<int, Turn> _turnsById = {};
  final Map<int, int> _clipsLeft = {};
  final Set<int> _finished = {};
  final Set<int> _cancelled = {};
  final Queue<_Clip> _clips = Queue();

  ConversationPhase _phase = ConversationPhase.idle;
  Side? _activeSide;
  Side? _lastSide;
  String _partial = '';
  bool _speaking = false;
  bool _pumping = false;
  String? _lastError;
  int _nextTurnId = 0;
  int _session = 0;
  int _listenGeneration = 0;
  int _speakGeneration = 0;
  bool _disposed = false;

  /// What the controller is doing.
  ConversationPhase get phase => _phase;

  /// The side that is listening, or being prepared to listen.
  Side? get activeSide => _activeSide;

  /// The live caption of the active side.
  String get partial => _partial;

  /// Whether translated audio is playing (or about to continue).
  bool get speaking => _speaking;

  /// The latest turns, latest last; at most [maxTurns].
  List<Turn> get turns => UnmodifiableListView(_turns);

  /// The most recent failure, until [clearError].
  String? get lastError => _lastError;

  /// The sides whose latest speech is still being translated.
  Set<Side> get busy => {
    for (final turn in _turns)
      if (turn.status == TurnStatus.translating) turn.speaker,
  };

  /// The language code of [side].
  String language(Side side) => side == Side.top
      ? _settings.value.topLanguage
      : _settings.value.bottomLanguage;

  /// The packs a conversation in the current languages needs.
  List<ModelPack> requiredPacks() => Catalog.requiredPacks(
    _settings.value.topLanguage,
    _settings.value.bottomLanguage,
    useNemotron: _settings.value.useNemotron,
  );

  /// Whether every required pack is installed.
  bool get ready => _packs.missing(requiredPacks()).isEmpty;

  /// Forgets [lastError] (after it was shown).
  void clearError() {
    if (_lastError == null) return;
    _lastError = null;
    _notify();
  }

  /// Starts listening on [side], or stops when it already listens.
  Future<void> toggle(Side side) async {
    if (_activeSide == side &&
        (_phase == ConversationPhase.listening ||
            _phase == ConversationPhase.preparing)) {
      return stop();
    }
    final session = ++_session;
    try {
      if (!ready) {
        _setError('The language packs are not installed.');
        return;
      }
      if (!await _audio.ensureMicPermission()) {
        if (session != _session) return;
        _setError('Microphone permission was denied.');
        return;
      }
      if (session != _session) return;
      final switching = _phase == ConversationPhase.listening;
      _phase = ConversationPhase.preparing;
      _activeSide = side;
      _lastSide = side;
      _partial = '';
      _notify();
      await _startCapture();
      if (session != _session) {
        // Stopped while capture was starting: do not leave it running.
        if (_phase == ConversationPhase.idle) await _stopCapture();
        return;
      }
      await _audio.setKeepScreenOn(true);
      final engines = await Future.wait<Object>([
        _ensureListen(),
        _ensureSpeak(),
      ]);
      if (session != _session) return;
      final listen = engines[0] as ListenEngine;
      // Keep what the previous speaker already said: it is finalized (and
      // translated) in their language before the new language is loaded.
      if (switching) listen.flush();
      await _prepare(listen, side, session);
    } on Object catch (e) {
      if (session != _session) {
        _setError('$e');
        return;
      }
      await _failStart('$e');
    }
  }

  /// Ends listening: finalizes the last words, stops capture and the
  /// screen lock. Translation and speech in progress continue.
  Future<void> stop() async {
    _session++;
    try {
      _listen?.flush();
      _partial = '';
      _phase = ConversationPhase.idle;
      _activeSide = null;
      _notify();
      await _stopCapture();
      await _audio.setKeepScreenOn(false);
    } on Object catch (e) {
      _setError('$e');
    }
  }

  /// Cancels translation in progress, empties the playback queue and stops
  /// the clip being played.
  Future<void> stopSpeaking() async {
    try {
      final speak = _speak;
      for (final turn in _turns) {
        if (turn.status != TurnStatus.translating &&
            turn.status != TurnStatus.speaking) {
          continue;
        }
        if (!_finished.contains(turn.id)) {
          _cancelled.add(turn.id);
          speak?.cancel(turn.id);
        }
        turn.status = TurnStatus.done;
      }
      _clips.clear();
      _clipsLeft.clear();
      _speaking = false;
      _notify();
      await _audio.stopPlayback();
      _listen?.reset();
    } on Object catch (e) {
      _setError('$e');
    }
  }

  /// Applies changed settings: new languages reset the recognizer, a changed
  /// recognizer family replaces the listen engine.
  Future<void> applySettings() async {
    final value = _settings.value;
    final languagesChanged =
        value.topLanguage != _appliedTop ||
        value.bottomLanguage != _appliedBottom;
    final engineChanged = value.useNemotron != _appliedNemotron;
    _appliedTop = value.topLanguage;
    _appliedBottom = value.bottomLanguage;
    _appliedNemotron = value.useNemotron;
    if (!languagesChanged && !engineChanged) {
      _notify();
      return;
    }
    final session = _session;
    try {
      _partial = '';
      if (engineChanged) {
        await _disposeListen();
      } else {
        _listen?.reset();
      }
      final side = _activeSide;
      if (side != null && _phase != ConversationPhase.idle) {
        _phase = ConversationPhase.preparing;
        _notify();
        final listen = await _ensureListen();
        if (session != _session) return;
        await _prepare(listen, side, session);
      } else {
        _notify();
      }
    } on Object catch (e) {
      if (session != _session) {
        _setError('$e');
        return;
      }
      await _failStart('$e');
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _session++;
    _settings.removeListener(_onSettings);
    _packs.removeListener(notifyListeners);
    unawaited(_frameSub?.cancel().catchError((Object _) {}));
    _frameSub = null;
    _clips.clear();
    unawaited(_audio.stopPlayback().catchError((Object _) {}));
    unawaited(_audio.stopCapture().catchError((Object _) {}));
    unawaited(_audio.setKeepScreenOn(false).catchError((Object _) {}));
    unawaited(_disposeListen().catchError((Object _) {}));
    unawaited(_disposeSpeak().catchError((Object _) {}));
    super.dispose();
  }

  void _onSettings() => unawaited(applySettings());

  Future<void> _prepare(ListenEngine listen, Side side, int session) async {
    await listen.setLanguage(language(side));
    if (session != _session) return;
    _phase = ConversationPhase.listening;
    _activeSide = side;
    _notify();
    unawaited(_preloadSpeech(side));
  }

  Future<void> _preloadSpeech(Side side) async {
    try {
      await _speak?.preload(language(side), language(side.other));
    } on Object catch (e) {
      _setError('$e');
    }
  }

  Future<void> _failStart(String message) async {
    _session++;
    _phase = ConversationPhase.error;
    _activeSide = null;
    _partial = '';
    _lastError = message;
    _notify();
    try {
      await _stopCapture();
      await _audio.setKeepScreenOn(false);
    } on Object {
      // The original failure is the one worth reporting.
    }
  }

  Future<void> _startCapture() async {
    if (_frameSub != null) return;
    _frameSub = _audio.micFrames.listen(
      _onFrame,
      onError: (Object e) => _setError('$e'),
    );
    try {
      await _audio.startCapture();
    } on Object {
      await _frameSub?.cancel();
      _frameSub = null;
      rethrow;
    }
  }

  Future<void> _stopCapture() async {
    final sub = _frameSub;
    _frameSub = null;
    await sub?.cancel();
    await _audio.stopCapture();
  }

  /// Half-duplex: the native side already drops frames during playback;
  /// this also keeps frames that were in flight from reaching the listener.
  void _onFrame(Float32List frame) {
    if (_phase == ConversationPhase.listening && !_speaking) {
      _listen?.feed(frame);
    }
  }

  Future<ListenEngine> _ensureListen() => _listenInit ??= () async {
    final generation = _listenGeneration;
    try {
      final engine = await _listenFactory(_settings.value.useNemotron);
      // Disposed while starting: the disposer frees the engine.
      if (_disposed || generation != _listenGeneration) return engine;
      _listen = engine;
      _listenSub = engine.events.listen(_onListenEvent);
      return engine;
    } on Object {
      if (generation == _listenGeneration) _listenInit = null;
      rethrow;
    }
  }();

  Future<SpeakEngine> _ensureSpeak() => _speakInit ??= () async {
    final generation = _speakGeneration;
    try {
      final engine = await _speakFactory();
      // Disposed while starting: the disposer frees the engine.
      if (_disposed || generation != _speakGeneration) return engine;
      _speak = engine;
      _speakSub = engine.events.listen(_onSpeakEvent);
      return engine;
    } on Object {
      if (generation == _speakGeneration) _speakInit = null;
      rethrow;
    }
  }();

  Future<void> _disposeListen() async {
    _listenGeneration++;
    final init = _listenInit;
    _listenInit = null;
    _listen = null;
    final sub = _listenSub;
    _listenSub = null;
    await sub?.cancel();
    if (init == null) return;
    try {
      await (await init).dispose();
    } on Object {
      // Failed to start, so there is nothing to free.
    }
  }

  Future<void> _disposeSpeak() async {
    _speakGeneration++;
    final init = _speakInit;
    _speakInit = null;
    _speak = null;
    final sub = _speakSub;
    _speakSub = null;
    await sub?.cancel();
    if (init == null) return;
    try {
      await (await init).dispose();
    } on Object {
      // Failed to start, so there is nothing to free.
    }
  }

  void _onListenEvent(ListenEvent event) {
    switch (event) {
      case ListenSpeechStarted():
        break;
      case ListenPartial(:final text):
        if (_phase != ConversationPhase.listening) return;
        _partial = text;
        _notify();
      case ListenFinal(:final text, :final language):
        _partial = '';
        final trimmed = text.trim();
        if (trimmed.isEmpty) {
          _notify();
          return;
        }
        _startTurn(trimmed, language);
      case ListenError(:final message):
        _setError(message);
    }
  }

  void _startTurn(String text, String recognizedLanguage) {
    final side = _speakerOf(recognizedLanguage);
    if (side == null) {
      _notify();
      return;
    }
    final turn = Turn(
      id: _nextTurnId++,
      speaker: side,
      from: language(side),
      to: language(side.other),
      source: text,
    );
    _turns.add(turn);
    _turnsById[turn.id] = turn;
    while (_turns.length > maxTurns) {
      final old = _turns.removeAt(0);
      _turnsById.remove(old.id);
      _clipsLeft.remove(old.id);
      _finished.remove(old.id);
    }
    _notify();
    unawaited(_requestSpeech(turn));
  }

  /// Sends [turn] to the speak engine, starting it again if it is not
  /// running (for example after its isolate failed).
  Future<void> _requestSpeech(Turn turn) async {
    try {
      final speak = _speak ?? await _ensureSpeak();
      if (_disposed) return;
      speak.request(
        SpeakRequest(
          id: turn.id,
          text: turn.source,
          from: turn.from,
          to: turn.to,
          speed: _settings.value.speechSpeed,
        ),
      );
    } on Object catch (e) {
      _finished.add(turn.id);
      turn.status = TurnStatus.failed;
      turn.error = '$e';
      _setError('$e');
    }
  }

  /// The side that spoke: the one that was listening, unless the recognizer
  /// reports a language that only the other side has (a final that arrived
  /// after the sides were switched).
  Side? _speakerOf(String recognizedLanguage) {
    final side = _activeSide ?? _lastSide;
    if (side == null) return null;
    if (language(side) != recognizedLanguage &&
        language(side.other) == recognizedLanguage) {
      return side.other;
    }
    return side;
  }

  void _onSpeakEvent(SpeakEvent event) {
    final id = event.requestId;
    if (event is SpeakError && id < 0) {
      _onSpeakEngineFailed(event.message);
      return;
    }
    if (_cancelled.contains(id)) {
      if (event is SpeakDone || event is SpeakError) _cancelled.remove(id);
      return;
    }
    final turn = _turnsById[id];
    switch (event) {
      case SpeakSentence(:final index, :final translation):
        if (turn == null) return;
        while (turn.translations.length <= index) {
          turn.translations.add('');
        }
        turn.translations[index] = translation;
        _notify();
      case SpeakAudio(:final samples, :final sampleRate):
        if (turn == null) return;
        turn.status = TurnStatus.speaking;
        _clipsLeft[id] = (_clipsLeft[id] ?? 0) + 1;
        _clips.add(_Clip(id, samples, sampleRate));
        _notify();
        unawaited(_pump());
      case SpeakDone():
        if (turn != null) _finished.add(id);
        if (turn != null &&
            turn.status != TurnStatus.failed &&
            (_clipsLeft[id] ?? 0) == 0) {
          turn.status = TurnStatus.done;
        }
        _notify();
        _settle();
      case SpeakError(:final message):
        if (turn != null) {
          _finished.add(id);
          turn.status = TurnStatus.failed;
          turn.error = message;
        }
        _lastError = message;
        _notify();
        _settle();
    }
  }

  /// The speak isolate died: every request in flight is lost, so those
  /// turns fail, and the engine is recreated on the next turn.
  void _onSpeakEngineFailed(String message) {
    for (final turn in _turns) {
      if (_finished.contains(turn.id)) continue;
      if (turn.status == TurnStatus.translating ||
          turn.status == TurnStatus.speaking) {
        _finished.add(turn.id);
        if ((_clipsLeft[turn.id] ?? 0) == 0) {
          turn.status = TurnStatus.failed;
          turn.error = message;
        }
      }
    }
    _lastError = message;
    unawaited(_disposeSpeak().catchError((Object _) {}));
    _notify();
    _settle();
  }

  /// Plays the queued clips one after the other.
  Future<void> _pump() async {
    if (_pumping) return;
    _pumping = true;
    if (!_speaking) {
      // Half-duplex: whatever the speaker said until now is finalized before
      // the microphone goes quiet, instead of being cut by the playback.
      _listen?.flush();
    }
    _speaking = true;
    _notify();
    try {
      while (_clips.isNotEmpty) {
        final clip = _clips.removeFirst();
        try {
          await _audio.play(clip.samples, clip.sampleRate);
        } on Object catch (e) {
          _setError('$e');
        }
        _clipPlayed(clip.turnId);
      }
    } finally {
      _pumping = false;
    }
    _settle();
  }

  void _clipPlayed(int id) {
    final left = (_clipsLeft[id] ?? 1) - 1;
    if (left > 0) {
      _clipsLeft[id] = left;
      return;
    }
    _clipsLeft.remove(id);
    final turn = _turnsById[id];
    if (turn != null &&
        turn.status == TurnStatus.speaking &&
        _finished.contains(id)) {
      turn.status = TurnStatus.done;
      _notify();
    }
  }

  /// When playback has drained and no turn is waiting for more audio, ends
  /// speaking so the microphone frames reach the listener again.
  void _settle() {
    if (_pumping || _clips.isNotEmpty) return;
    final waiting = _turns.any(
      (t) => t.status == TurnStatus.speaking && !_finished.contains(t.id),
    );
    if (waiting) return;
    if (!_speaking) return;
    _speaking = false;
    _notify();
  }

  void _setError(String message) {
    _lastError = message;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }
}

class _Clip {
  const _Clip(this.turnId, this.samples, this.sampleRate);

  final int turnId;
  final Float32List samples;
  final int sampleRate;
}
