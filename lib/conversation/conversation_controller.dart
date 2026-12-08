/// The conversation: who is listening, what was said, what is being spoken.
library;

import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../catalog/catalog.dart';
import '../catalog/pack_store.dart';
import '../core/storage/settings_store.dart';
import '../pipeline/listen_worker.dart';
import '../pipeline/speak_worker.dart';
import 'ports.dart';
import 'turn.dart';

export 'turn.dart';

/// What the listen engine is created with.
@immutable
class ListenOptions {
  /// Creates the options.
  const ListenOptions({required this.useNemotron, required this.pauseSeconds});

  /// Use the multilingual Nemotron recognizer.
  final bool useNemotron;

  /// The silence, in seconds, that ends an utterance.
  final double pauseSeconds;

  @override
  bool operator ==(Object other) =>
      other is ListenOptions &&
      other.useNemotron == useNemotron &&
      other.pauseSeconds == pauseSeconds;

  @override
  int get hashCode => Object.hash(useNemotron, pauseSeconds);
}

/// Creates the listen engine.
typedef ListenEngineFactory = Future<ListenEngine> Function(
  ListenOptions options,
);

/// How much memory the listen and the speak engine may use for a
/// conversation between languages [a] and [b].
typedef MemoryPlan = ({int listen, int speak}) Function(
  String a,
  String b, {
  required bool useNemotron,
});

/// What kind of [ConversationProblem] it is, so the screen can say it in
/// each person's language and offer the fix.
enum ProblemKind {
  /// A language pack is missing or cannot be loaded: reinstall it.
  packs,

  /// The microphone permission was refused.
  microphone,

  /// Anything else: [ConversationProblem.message] says what.
  other,
}

/// A problem that keeps a side from listening, shown until the next start.
@immutable
class ConversationProblem {
  /// Creates the problem.
  const ConversationProblem(this.kind, this.message);

  /// What kind of problem it is.
  final ProblemKind kind;

  /// What went wrong, in English, for the log and for [ProblemKind.other].
  final String message;
}

/// Creates the speak engine.
typedef SpeakEngineFactory = Future<SpeakEngine> Function();

/// Drives a two-person conversation.
///
/// One side at a time listens: [tap] and [toggle] start capture and
/// recognition for that side. Each final text becomes a [Turn], is
/// translated and spoken sentence by sentence. The microphone is ignored
/// while the app speaks, so it never hears itself. With hands-free
/// turn-taking, once the translation of a side's words has been spoken the
/// other side listens, so a conversation needs no taps after the first.
///
/// Nothing is thrown at the caller; failures end up in [lastError].
class ConversationController extends ChangeNotifier {
  /// Creates a controller. The engines are created lazily by the factories
  /// on the first [toggle]. `clock` gives the time (tests replace it).
  ConversationController({
    required SettingsStore settings,
    required this._packs,
    required this._audio,
    required this._listenFactory,
    required this._speakFactory,
    this._memoryPlan,
    this._clock = DateTime.now,
  }) : _settings = settings {
    final value = settings.value;
    _appliedTop = value.topLanguage;
    _appliedBottom = value.bottomLanguage;
    _appliedListen = _listenOptions(value);
    _settings.addListener(_onSettings);
    _packs.addListener(notifyListeners);
  }

  /// Number of turns that are kept.
  static const int maxTurns = 50;

  /// Number of recent turns whose audio is kept for [replay].
  static const int replayTurns = 10;

  /// Speech that lasted at least this long and gave no text is reported
  /// with [notHeard]; shorter detections are taken for noise.
  static const Duration noticeableSpeech = Duration(milliseconds: 900);

  /// How long [notHeard] and [handedOver] are shown.
  static const Duration hintDuration = Duration(seconds: 4);

  final SettingsStore _settings;
  final PackStore _packs;
  final AudioPort _audio;
  final ListenEngineFactory _listenFactory;
  final SpeakEngineFactory _speakFactory;
  final MemoryPlan? _memoryPlan;
  final DateTime Function() _clock;

  late String _appliedTop;
  late String _appliedBottom;
  late ListenOptions _appliedListen;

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
  final Map<int, List<_Clip>> _played = {};

  ConversationPhase _phase = ConversationPhase.idle;
  Side? _activeSide;
  Side? _lastSide;
  String _partial = '';
  bool _speaking = false;
  bool _pumping = false;
  bool _hearing = false;
  DateTime? _hearingSince;
  Side? _notHeard;
  Side? _handedOver;
  Timer? _notHeardTimer;
  Timer? _handedOverTimer;
  Side? _playingSpeaker;
  ConversationProblem? _problem;
  final ValueNotifier<double> _level = ValueNotifier(0);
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

  /// Whether the active side is talking right now (voice detected, the
  /// utterance not ended yet).
  bool get hearing => _hearing;

  /// The microphone level of the active side, 0 (silence) to 1 (loud),
  /// updated with every audio frame while listening.
  ValueListenable<double> get inputLevel => _level;

  /// The side that spoke but was not understood, for a few seconds.
  Side? get notHeard => _notHeard;

  /// The side that started listening on its own after the other side's
  /// translation was spoken (hands-free), for a few seconds.
  Side? get handedOver => _handedOver;

  /// Why listening could not start, until it starts again.
  ConversationProblem? get problem => _problem;

  /// Whether [turn]'s spoken translation can be played again.
  bool canReplay(Turn turn) => _played[turn.id]?.isNotEmpty ?? false;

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

  /// What a tap on [side]'s microphone button does, depending on the moment:
  ///
  /// - while the app speaks: stops speaking and listens to [side] (a tap is
  ///   how people interrupt);
  /// - while [side] is talking: ends what it says now instead of waiting for
  ///   the pause;
  /// - otherwise [toggle]: starts listening, or stops when [side] listens.
  Future<void> tap(Side side) async {
    if (_speaking) {
      await stopSpeaking();
      if (_activeSide == side && _phase == ConversationPhase.listening) return;
      return toggle(side);
    }
    if (_activeSide == side &&
        _phase == ConversationPhase.listening &&
        _hearing) {
      finishUtterance();
      return;
    }
    return toggle(side);
  }

  /// Ends the utterance in progress now; listening continues.
  void finishUtterance() {
    if (!_hearing) return;
    _listen?.flush();
  }

  /// Plays [turn]'s translation again, after whatever is playing.
  void replay(Turn turn) {
    final clips = _played[turn.id];
    if (clips == null || clips.isEmpty) return;
    for (final clip in clips) {
      _clips.add(
        _Clip(clip.turnId, clip.samples, clip.sampleRate, replay: true),
      );
    }
    unawaited(_pump());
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
        _problem = const ConversationProblem(
          ProblemKind.packs,
          'The language packs are not installed.',
        );
        _notify();
        return;
      }
      if (!await _audio.ensureMicPermission()) {
        if (session != _session) return;
        _problem = const ConversationProblem(
          ProblemKind.microphone,
          'Microphone permission was denied.',
        );
        _notify();
        return;
      }
      if (session != _session) return;
      final switching = _phase == ConversationPhase.listening;
      _phase = ConversationPhase.preparing;
      _activeSide = side;
      _lastSide = side;
      _partial = '';
      _problem = null;
      _setHearing(false);
      if (_handedOver != side) _clearHandedOver();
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
      _setHearing(false);
      _clearHandedOver();
      _level.value = 0;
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
      _playingSpeaker = null;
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
    final options = _listenOptions(value);
    final engineChanged = options != _appliedListen;
    _appliedTop = value.topLanguage;
    _appliedBottom = value.bottomLanguage;
    _appliedListen = options;
    if (!languagesChanged && !engineChanged) {
      _notify();
      return;
    }
    final session = _session;
    try {
      _partial = '';
      _setHearing(false);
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
    _played.clear();
    _notHeardTimer?.cancel();
    _handedOverTimer?.cancel();
    _level.dispose();
    unawaited(_audio.stopPlayback().catchError((Object _) {}));
    unawaited(_audio.stopCapture().catchError((Object _) {}));
    unawaited(_audio.setKeepScreenOn(false).catchError((Object _) {}));
    unawaited(_disposeListen().catchError((Object _) {}));
    unawaited(_disposeSpeak().catchError((Object _) {}));
    super.dispose();
  }

  void _onSettings() => unawaited(applySettings());

  static ListenOptions _listenOptions(AppSettings value) => ListenOptions(
    useNemotron: value.useNemotron,
    pauseSeconds: value.pause.seconds,
  );

  /// The memory split for the current pair of languages, when the app has
  /// a plan for it.
  ({int listen, int speak})? get _budgets => _memoryPlan?.call(
    _settings.value.topLanguage,
    _settings.value.bottomLanguage,
    useNemotron: _settings.value.useNemotron,
  );

  Future<void> _prepare(ListenEngine listen, Side side, int session) async {
    final budgets = _budgets;
    if (budgets != null) listen.setBudget(budgets.listen);
    await listen.setLanguage(language(side));
    if (session != _session) return;
    _phase = ConversationPhase.listening;
    _activeSide = side;
    _problem = null;
    _notify();
    unawaited(_preloadSpeech(side));
  }

  Future<void> _preloadSpeech(Side side) async {
    try {
      final budgets = _budgets;
      if (budgets != null) _speak?.setBudget(budgets.speak);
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
    _setHearing(false);
    _level.value = 0;
    _problem = _describeProblem(message);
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
      _level.value = _nextLevel(_level.value, frame);
    } else if (_level.value != 0) {
      _level.value = 0;
    }
  }

  /// A level meter that rises at once and falls slowly: the frame's RMS on a
  /// -55 dBFS (0) to -15 dBFS (1) scale, against the previous value decayed.
  static double _nextLevel(double previous, Float32List frame) {
    if (frame.isEmpty) return previous * 0.7;
    var sum = 0.0;
    for (final v in frame) {
      sum += v * v;
    }
    final rms = math.sqrt(sum / frame.length);
    final db = 20 * math.log(rms + 1e-9) / math.ln10;
    final level = ((db + 55) / 40).clamp(0.0, 1.0);
    return math.max(level, previous * 0.7);
  }

  Future<ListenEngine> _ensureListen() => _listenInit ??= () async {
    final generation = _listenGeneration;
    try {
      final engine = await _listenFactory(_listenOptions(_settings.value));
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
        if (_phase != ConversationPhase.listening) return;
        _setHearing(true);
        _clearHandedOver();
        _notify();
      case ListenPartial(:final text):
        if (_phase != ConversationPhase.listening) return;
        _partial = text;
        _notify();
      case ListenFinal(:final text, :final language):
        final since = _hearingSince;
        _partial = '';
        _setHearing(false);
        final trimmed = text.trim();
        if (!isMeaningful(trimmed)) {
          // Noise (a cough, a door) gives nothing or a stray letter: ignore
          // it, but tell people when they clearly spoke and nothing came.
          final side = _activeSide ?? _lastSide;
          if (side != null &&
              since != null &&
              _clock().difference(since) >= noticeableSpeech) {
            _showNotHeard(side);
          }
          _notify();
          return;
        }
        _startTurn(trimmed, language);
      case ListenError(:final message):
        _setError(message);
    }
  }

  /// Whether recognized [text] is worth translating: at least two letters,
  /// or one Han, Hiragana or Katakana character.
  static bool isMeaningful(String text) {
    if (_ideograph.hasMatch(text)) return true;
    return _letter.allMatches(text).length >= 2;
  }

  static final RegExp _letter = RegExp(r'\p{L}', unicode: true);
  static final RegExp _ideograph = RegExp(
    r'[\p{Script=Han}\p{Script=Hiragana}\p{Script=Katakana}]',
    unicode: true,
  );

  void _startTurn(String text, String recognizedLanguage) {
    final side = _speakerOf(recognizedLanguage);
    if (side == null) {
      _notify();
      return;
    }
    _clearNotHeard();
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
      _played.remove(old.id);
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
        final clip = _Clip(id, samples, sampleRate);
        _clips.add(clip);
        _keepForReplay(clip);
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
        if (!clip.replay) _playingSpeaker = _turnsById[clip.turnId]?.speaker;
        try {
          await _audio.play(clip.samples, clip.sampleRate);
        } on Object catch (e) {
          _setError('$e');
        }
        if (!clip.replay) _clipPlayed(clip.turnId);
      }
    } finally {
      _pumping = false;
    }
    _settle();
  }

  void _keepForReplay(_Clip clip) {
    (_played[clip.turnId] ??= []).add(clip);
    while (_played.length > replayTurns) {
      _played.remove(_played.keys.first);
    }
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
    final spoke = _playingSpeaker;
    _playingSpeaker = null;
    _notify();
    _handOver(spoke);
  }

  /// Hands-free turn-taking: the translation of what the listening side
  /// said has been spoken, so the other person answers now.
  void _handOver(Side? spoke) {
    final side = _activeSide;
    if (!_settings.value.handsFree ||
        side == null ||
        side != spoke ||
        _phase != ConversationPhase.listening ||
        _disposed) {
      return;
    }
    final next = side.other;
    _handedOver = next;
    _handedOverTimer?.cancel();
    _handedOverTimer = Timer(hintDuration, _clearHandedOver);
    unawaited(toggle(next));
  }

  void _setHearing(bool value) {
    _hearing = value;
    _hearingSince = value ? _clock() : null;
  }

  void _showNotHeard(Side side) {
    _notHeard = side;
    _notHeardTimer?.cancel();
    _notHeardTimer = Timer(hintDuration, _clearNotHeard);
  }

  void _clearNotHeard() {
    _notHeardTimer?.cancel();
    _notHeardTimer = null;
    if (_notHeard == null) return;
    _notHeard = null;
    _notify();
  }

  void _clearHandedOver() {
    _handedOverTimer?.cancel();
    _handedOverTimer = null;
    if (_handedOver == null) return;
    _handedOver = null;
    _notify();
  }

  /// Turns a start failure into something people can act on. A model that
  /// cannot be loaded means a damaged or incomplete pack.
  static ConversationProblem _describeProblem(String message) {
    final lower = message.toLowerCase();
    if (lower.contains('protobuf') ||
        lower.contains('load model') ||
        lower.contains('failed to create') ||
        lower.contains('cannot load the recognizer') ||
        lower.contains('no such file')) {
      return ConversationProblem(ProblemKind.packs, message);
    }
    if (lower.contains('permission')) {
      return ConversationProblem(ProblemKind.microphone, message);
    }
    return ConversationProblem(ProblemKind.other, message);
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
  const _Clip(
    this.turnId,
    this.samples,
    this.sampleRate, {
    this.replay = false,
  });

  final int turnId;
  final Float32List samples;
  final int sampleRate;

  /// Played again on request: it does not count towards the turn's
  /// progress and does not hand the turn over.
  final bool replay;
}
