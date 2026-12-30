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
import '../pipeline/worker_replies.dart' show WorkerDied;
import 'cross_talk.dart';
import 'engine_slot.dart';
import 'microphone.dart';
import 'partner.dart';
import 'ports.dart';
import 'problem.dart';
import 'sound_focus.dart';
import 'turn.dart';

export 'partner.dart' show PartnerLink;
export 'ports.dart' show AudioRoute;
export 'problem.dart' show ConversationProblem, ProblemKind;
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

/// How much memory the engines may use for the automatic mode with
/// [mappings].
typedef AutomaticMemoryPlan = ({int listen, int speak}) Function(
  List<LanguageMapping> mappings, {
  required bool useNemotron,
});

/// The sentence of a turn's translation that is being spoken.
class SpokenSentence {
  /// Creates the sentence.
  const SpokenSentence(this.turn, this.sentence, this.length);

  /// The turn.
  final Turn turn;

  /// Which of [Turn.translations] it is.
  final int sentence;

  /// How long the voice needs for it.
  final Duration length;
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
/// Linked to the partner's phone ([startLinked]), each person has their own
/// phone: this phone's person is the bottom side and the partner the top
/// side. This phone listens to its person only and sends what they say; it
/// translates what the partner's phone sends into its person's language and
/// speaks it. With headphones it listens while it speaks (full duplex).
///
/// In the automatic mode ([startAutomatic]) nobody chooses who talks: the
/// phone finds out the language of each utterance and translates it as the
/// settings' [LanguageMapping]s say. There are no sides; everything runs as
/// the bottom one.
///
/// Nothing is thrown at the caller; failures end up in [problem] when they
/// keep the phone from listening, and in [lastProblem] otherwise.
///
/// However the calls and the events overlap, the last wish wins: the
/// microphone follows [phase] ([Microphone]), a start that was overtaken
/// changes nothing ([_listenTo]), and the modes change one after the other
/// ([_changeMode]).
///
/// While a call or an alarm needs the phone's sound, the conversation waits
/// ([interrupted]) and goes on by itself.
class ConversationController extends ChangeNotifier {
  /// Creates a controller. The engines are created lazily by the factories
  /// on the first [toggle]. `clock` gives the time (tests replace it).
  ConversationController({
    required SettingsStore settings,
    required this._packs,
    required this._audio,
    required ListenEngineFactory listenFactory,
    required SpeakEngineFactory speakFactory,
    this._memoryPlan,
    this._automaticMemoryPlan,
    this._clock = DateTime.now,
    this.partnerQuietAfter = const Duration(seconds: 4),
    this.partnerAloudFor = const Duration(seconds: 20),
    this.quietBeforeLoading = const Duration(seconds: 1),
  }) : _settings = settings {
    final value = settings.value;
    _appliedTop = value.topLanguage;
    _appliedBottom = value.bottomLanguage;
    _appliedMappings = value.mappings;
    _appliedListen = _listenOptions(value);
    _settings.addListener(_onSettings);
    _packs.addListener(_onPacks);
    _microphone = Microphone(
      _audio,
      onFrame: _onFrame,
      onBroken: _onMicrophoneBroken,
    );
    _sound = SoundFocus(_audio, onChange: _onSoundChange);
    _memorySub = _audio.lowMemory.listen(
      (_) => _freeUnused(),
      onError: (Object e) => logProblem('The memory watch failed: $e'),
    );
    _listenSlot = EngineSlot(
      start: () => listenFactory(_listenOptions(_settings.value)),
      listen: (engine) =>
          engine.events.listen((event) => _onListenEvent(engine, event)),
      free: (engine) => engine.dispose(),
    );
    _speakSlot = EngineSlot(
      start: speakFactory,
      listen: (engine) =>
          engine.events.listen((event) => _onSpeakEvent(engine, event)),
      free: (engine) => engine.dispose(),
    );
  }

  /// Number of turns that are kept.
  static const int maxTurns = 50;

  /// Linked: the partner counts as quiet when their phone has reported
  /// nothing about their speech for this long (a message was lost).
  final Duration partnerQuietAfter;

  /// Linked: the partner's phone counts as no longer playing aloud this
  /// long after it said it started (a message was lost); each clip renews
  /// it.
  final Duration partnerAloudFor;

  /// How long nothing changes before models are loaded ahead: somebody may
  /// be choosing languages ([loadModelsAhead]).
  final Duration quietBeforeLoading;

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
  final MemoryPlan? _memoryPlan;
  final AutomaticMemoryPlan? _automaticMemoryPlan;
  final DateTime Function() _clock;

  late String _appliedTop;
  late String _appliedBottom;
  late List<LanguageMapping> _appliedMappings;
  late ListenOptions _appliedListen;

  late final Microphone _microphone;
  late final SoundFocus _sound;
  late final StreamSubscription<void> _memorySub;
  late final EngineSlot<ListenEngine> _listenSlot;
  late final EngineSlot<SpeakEngine> _speakSlot;

  final List<Turn> _turns = [];
  final Map<int, Turn> _turnsById = {};

  /// What the speak engine was asked and has not finished, oldest first.
  final Map<int, _Asked> _asked = {};
  final Queue<_Clip> _clips = Queue();
  _Clip? _playing;

  /// The clip an interruption cut off: it is played again afterwards.
  _Clip? _cutOff;
  bool _interrupted = false;

  /// Another app took the sound for good: translations are only shown, until
  /// somebody asks for more.
  bool _silent = false;
  final Map<int, List<_Clip>> _played = {};

  /// The mode as last asked for; [_changeMode] gets there.
  _WaitingLink? _wantedLink;
  bool _wantsAutomatic = false;
  Completer<void>? _modeChange;

  PartnerLink? _partner;
  StreamSubscription<AudioRoute>? _routeSub;
  AudioRoute _route = const AudioRoute(headphones: false);
  bool _fullDuplex = false;
  final CrossTalkGuard _crossTalk = CrossTalkGuard();
  final UtteranceLevel _utteranceLevel = UtteranceLevel();
  final ListQueue<double> _recentLevels = ListQueue<double>();
  int _framesSinceReport = 0;
  SpeechWindow? _localWindow;
  int _nextUtterance = 0;
  final Map<int, int> _turnOfMine = {};
  final Map<int, int> _turnOfPartner = {};
  final Map<int, int> _partnerUtterance = {};

  /// The answers to the partner's utterances that became no turn.
  final Map<int, _Refusal> _refused = {};
  String _partnerPartial = '';
  Timer? _partnerQuietTimer;
  Timer? _partnerAloudTimer;
  bool _aloudSent = false;

  bool _automatic = false;
  String? _heardLanguage;
  String? _otherLanguage;
  Timer? _otherLanguageTimer;

  ConversationPhase _phase = ConversationPhase.idle;
  Side? _activeSide;
  Side? _lastSide;

  /// What the recognizer says belongs to a conversation that is over, until
  /// it is told to listen again.
  bool _stale = false;

  /// An utterance that was ended, with the words that were shown, until its
  /// final text comes.
  ({ListenEngine engine, String text, String language})? _promised;
  Future<bool>? _permission;

  /// Whether the recognizer was already started again after it died, and has
  /// understood nothing since.
  bool _listenRestarted = false;

  /// When the recorder was last started again because it had stopped.
  DateTime? _recorderRestarted;
  String _partial = '';
  final Set<Side> _muted = {};
  bool _speaking = false;
  bool _pumping = false;
  bool _hearing = false;
  bool _finishing = false;
  DateTime? _hearingSince;
  Side? _notHeard;
  Side? _handedOver;
  Timer? _notHeardTimer;
  Timer? _handedOverTimer;
  Side? _playingSpeaker;
  SpokenSentence? _spoken;
  ConversationProblem? _problem;
  final ValueNotifier<double> _level = ValueNotifier(0);
  ConversationProblem? _lastProblem;
  int _nextTurnId = 0;
  int _session = 0;
  bool _disposed = false;

  ListenEngine? get _listen => _listenSlot.engine;
  SpeakEngine? get _speak => _speakSlot.engine;

  /// What the controller is doing.
  ConversationPhase get phase => _phase;

  /// The side that is listening, or being prepared to listen.
  Side? get activeSide => _activeSide;

  /// The live caption of the active side. Linked, words that are the
  /// partner's voice overheard by this phone are not shown.
  String get partial {
    final window = _localWindow;
    if (_partner != null &&
        window != null &&
        _crossTalk.overheardHere(window, _clock())) {
      return '';
    }
    return _partial;
  }

  /// The partner's phone, while linked to it.
  PartnerLink? get partner => _partner;

  /// Whether this phone is linked to the partner's phone.
  bool get linked => _partner != null;

  /// Whether the automatic mode is on.
  bool get automatic => _automatic;

  /// Automatic mode: the language of what is being said, once it is known.
  String? get heardLanguage => _heardLanguage;

  /// Automatic mode: the language someone just spoke that no mapping
  /// translates, for a few seconds.
  String? get otherLanguage => _otherLanguage;

  /// Where speech is heard, while linked or in the automatic mode.
  AudioRoute get audioRoute => _route;

  /// Whether the microphone stays on while the app speaks: linked or in the
  /// automatic mode, with headphones.
  bool get fullDuplex => _fullDuplex;

  /// Whether the partner talks now, as their phone reports (linked).
  bool get partnerTalking {
    final window = _crossTalk.openRemote;
    return window != null && !_crossTalk.overheardThere(window, _clock());
  }

  /// The words the partner's phone recognized so far, in their language.
  String get partnerPartial => partnerTalking ? _partnerPartial : '';

  /// Whether the voice of [side]'s language is muted: what is said to
  /// [side]'s person is still recognized and translated, and shown, but not
  /// spoken. The automatic mode has no sides and nothing is muted in it.
  bool isMuted(Side side) => !_automatic && _muted.contains(side);

  /// Mutes or unmutes the voice of [side]'s language. Muting silences what
  /// is playing or queued for that side at once.
  void setMuted(Side side, bool muted) {
    if (muted ? !_muted.add(side) : !_muted.remove(side)) return;
    if (muted) {
      final dropped = {
        for (final clip in _clips)
          if (_speakerOfClip(clip)?.other == side) clip,
      };
      _clips.removeWhere(dropped.contains);
      final playing = _playing;
      if (playing != null && _speakerOfClip(playing)?.other == side) {
        _cutOff = null;
        unawaited(_stopClip());
      }
      for (final id in {for (final clip in dropped) clip.turnId}) {
        _endTurn(_turnsById[id]);
      }
      _settle();
    }
    _notify();
  }

  /// Whether translated audio is playing (or about to continue).
  bool get speaking => _speaking;

  /// Whether a call, an alarm or another app needs the phone's sound: the
  /// conversation waits, neither listening nor speaking, and goes on by
  /// itself.
  bool get interrupted => _interrupted;

  /// The sentence being spoken; between two sentences, the last one. Null
  /// when nothing is spoken.
  SpokenSentence? get spoken => _spoken;

  /// The side the app speaks to; null when nothing is spoken.
  Side? get spokenTo => _spoken?.turn.speaker.other;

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
  bool canReplay(Turn turn) =>
      !isMuted(turn.speaker.other) && (_played[turn.id]?.isNotEmpty ?? false);

  /// The latest turns, latest last; at most [maxTurns].
  List<Turn> get turns => UnmodifiableListView(_turns);

  /// How much the controller remembers, by what: none of it may grow with the
  /// length of the conversation.
  @visibleForTesting
  Map<String, int> get remembered => {
    'turns': _turns.length,
    'turns by id': _turnsById.length,
    'requests': _asked.length,
    'clips': _clips.length,
    'clips to replay': _played.values.fold(0, (n, clips) => n + clips.length),
    'my utterances': _turnOfMine.length,
    'partner utterances': _turnOfPartner.length + _partnerUtterance.length,
    'refused': _refused.length,
    'speech windows':
        _crossTalk.local.length +
        _crossTalk.remote.length +
        _crossTalk.aloud.length,
    'levels': _recentLevels.length + _utteranceLevel.length,
  };

  /// The most recent failure that did not end listening, until [clearError].
  ConversationProblem? get lastProblem => _lastProblem;

  /// The message of [lastProblem], in English, for the log.
  String? get lastError => _lastProblem?.message;

  /// The sides whose latest speech is still being translated.
  Set<Side> get busy => {
    for (final turn in _turns)
      if (turn.status == TurnStatus.translating) turn.speaker,
  };

  /// The language code of [side]. Linked, the top side is the partner.
  String language(Side side) {
    if (side == Side.top) {
      final partnerLanguage = _partner?.partnerLanguage ?? '';
      return partnerLanguage.isNotEmpty
          ? partnerLanguage
          : _settings.value.topLanguage;
    }
    return _settings.value.bottomLanguage;
  }

  /// Whether this version of the app knows the partner's language.
  bool get partnerLanguageKnown {
    final code = language(Side.top);
    return Catalog.languages.any((l) => l.code == code);
  }

  /// The packs a conversation in the current languages needs. Linked, only
  /// what this phone needs: its person's recognizer and voice, and the
  /// translation from the partner's language. In the automatic mode, those of
  /// its mappings.
  List<ModelPack> requiredPacks() {
    if (_automatic) {
      return Catalog.automaticPacks(
        _settings.value.mappings,
        useNemotron: _settings.value.useNemotron,
        gender: _settings.value.voice,
      );
    }
    if (_partner != null) {
      final own = language(Side.bottom);
      return Catalog.linkedPacks(
        own,
        partnerLanguageKnown ? language(Side.top) : own,
        useNemotron: _settings.value.useNemotron,
        gender: _settings.value.voice,
      );
    }
    return Catalog.requiredPacks(
      _settings.value.topLanguage,
      _settings.value.bottomLanguage,
      useNemotron: _settings.value.useNemotron,
      gender: _settings.value.voice,
    );
  }

  /// Whether every required pack is installed.
  bool get ready => _packs.missing(requiredPacks()).isEmpty;

  /// Forgets [lastProblem] (after it was shown).
  void clearError() {
    if (_lastProblem == null) return;
    _lastProblem = null;
    _notify();
  }

  /// What a tap on [side]'s microphone button does, depending on the moment:
  ///
  /// - while the app speaks: stops speaking and listens to [side] (a tap is
  ///   how people interrupt);
  /// - while [side] is talking: ends what it says now instead of waiting for
  ///   the pause (once: a second tap stops, whatever became of the first);
  /// - while the conversation waits for a call or an alarm: takes the sound
  ///   back, or stops when that is not possible;
  /// - otherwise [toggle]: starts listening, or stops when [side] listens.
  Future<void> tap(Side side) async {
    await _modeSettled();
    if (_interrupted) {
      final session = _session;
      final sound = await _sound.request(insist: true);
      // The mode may change while the phone answers: the tap is meant for the
      // new one. Anything else that was asked for meanwhile comes first.
      if (_modeChange != null) return toggle(side);
      if (session != _session) return;
      if (sound != AudioFocus.held) return toggle(side);
      _goOn();
      return _active && _activeSide == side ? null : _start(side);
    }
    // In full duplex the app speaks into headphones while listening; the
    // button only turns listening on and off.
    if (_speaking && !_fullDuplex) {
      await stopSpeaking();
      if (_activeSide == side && _phase == ConversationPhase.listening) return;
      return toggle(side);
    }
    if (_activeSide == side &&
        _phase == ConversationPhase.listening &&
        _hearing &&
        !_finishing) {
      finishUtterance();
      return;
    }
    return toggle(side);
  }

  /// Ends the utterance in progress now; listening continues.
  void finishUtterance() {
    if (!_hearing) return;
    _finishing = true;
    _flush();
  }

  /// Asks the recognizer for the final text of the utterance in progress.
  void _flush() {
    final listen = _listen;
    if (listen == null) return;
    final spoken = _spokenLanguage;
    if (_hearing && _partial.isNotEmpty && spoken != null) {
      _promised = (engine: listen, text: _partial, language: spoken);
    }
    listen.flush();
  }

  /// The language the utterance in progress is recognized in, once known.
  String? get _spokenLanguage => _automatic
      ? _heardLanguage
      : language(_activeSide ?? _lastSide ?? Side.bottom);

  /// Plays [turn]'s translation again, after whatever is playing.
  void replay(Turn turn) {
    final clips = _played[turn.id];
    if (clips == null || clips.isEmpty) return;
    _silent = false;
    for (final clip in clips) {
      _clips.add(
        _Clip(
          clip.turnId,
          clip.sentence,
          clip.samples,
          clip.sampleRate,
          replay: true,
        ),
      );
    }
    unawaited(_pump());
  }

  /// Starts listening on [side], or stops when it already listens. Linked,
  /// only this phone's person (the bottom side) listens; the automatic mode
  /// has only that side too.
  Future<void> toggle(Side side) async {
    await _modeSettled();
    if ((_partner != null || _automatic) && side == Side.top) return;
    if (_activeSide == side && _active) return stop();
    return _start(side);
  }

  /// Whether the phone listens or prepares to.
  bool get _active =>
      _phase == ConversationPhase.listening ||
      _phase == ConversationPhase.preparing;

  /// Starts listening on [side], as somebody asked. Whatever stands in the
  /// way ends in [problem], and listening on the other side ends with it.
  Future<void> _start(Side side) async {
    if (_disposed) return;
    final session = ++_session;
    _silent = false;
    if (_partner != null && !partnerLanguageKnown) {
      return _fail(
        ConversationProblem(
          ProblemKind.partnerLanguage,
          'This version of Tradai cannot translate the other phone\'s '
          'language (${language(Side.top)}). Update the app.',
        ),
      );
    }
    if (!ready) {
      return _fail(
        const ConversationProblem(
          ProblemKind.packs,
          'The language packs are not installed.',
        ),
      );
    }
    final ConversationProblem? refused;
    try {
      refused = await _askPermission()
          ? null
          : ConversationProblem(
              await _audio.microphoneRefusedForGood()
                  ? ProblemKind.microphoneBlocked
                  : ProblemKind.microphone,
              'Microphone permission was denied.',
            );
    } on Object catch (e) {
      if (session != _session) return;
      return _fail(ConversationProblem(ProblemKind.microphoneFailed, '$e'));
    }
    if (session != _session) return;
    if (refused != null) return _fail(refused);
    _listenRestarted = false;
    _recorderRestarted = null;
    return _listenTo(side);
  }

  /// Opens the phone's settings of this app, where a microphone that was
  /// refused for good ([ProblemKind.microphoneBlocked]) can be allowed.
  Future<void> openPhoneSettings() async {
    try {
      await _audio.openAppSettings();
    } on Object catch (e) {
      logProblem('The settings did not open: $e');
    }
  }

  /// Asks for the microphone; a tap while the phone is still asking waits for
  /// the same answer.
  Future<bool> _askPermission() async {
    final asking = _permission ??= _audio.ensureMicPermission();
    try {
      return await asking;
    } finally {
      if (identical(asking, _permission)) _permission = null;
    }
  }

  /// The one way to listening, from wherever the conversation is: turns the
  /// microphone on, starts the engines and loads what [side] needs.
  ///
  /// The last call wins. An earlier one that is still waiting gives up, and
  /// so does every one when [stop] is called or a start fails.
  Future<void> _listenTo(Side side) async {
    final session = ++_session;
    if (_phase == ConversationPhase.listening) {
      // Keep what the previous speaker already said: it is finalized (and
      // translated) in their language before the new language is loaded.
      _flush();
    }
    _phase = ConversationPhase.preparing;
    _activeSide = side;
    _lastSide = side;
    _partial = '';
    _problem = null;
    _setHearing(false);
    if (_handedOver != side) _clearHandedOver();
    _notify();
    final sound = await _sound.request();
    if (session != _session) return;
    if (sound == AudioFocus.lost) return _fail(_soundTaken);
    _interrupted = sound == AudioFocus.paused;
    try {
      await _followPhase();
    } on Object catch (e) {
      if (session != _session) return;
      return _fail(ConversationProblem(ProblemKind.microphoneFailed, '$e'));
    }
    if (session != _session) return;
    try {
      final engines = await Future.wait<Object>([
        _listenSlot.get(),
        _speakSlot.get(),
      ]);
      if (session != _session) return;
      await _prepare(engines[0] as ListenEngine, side, session);
    } on WorkerDied catch (e) {
      // The engine says it too: [_onListenDied] starts it again.
      logProblem(e);
    } on Object catch (e) {
      if (session != _session) return;
      await _fail(_describeProblem('$e'));
    }
  }

  /// Turns the microphone on or off, as the phase says, and gives the sound
  /// back when nothing needs it any more.
  Future<void> _followPhase() {
    if (_disposed || !_needsSound) {
      _sound.release();
      _interrupted = false;
    }
    return _microphone.want(
      !_active || _disposed
          ? MicrophoneUse.off
          : _interrupted
          ? MicrophoneUse.paused
          : MicrophoneUse.on,
    );
  }

  /// Whether something is said, or will be once it is translated.
  bool get _needsSound =>
      _active ||
      _speaking ||
      _clips.isNotEmpty ||
      (!_silent && _asked.values.any((a) => a.spoken && !a.cancelled));

  static const _soundTaken = ConversationProblem(
    ProblemKind.interrupted,
    'Another app took the sound.',
  );

  void _onSoundChange(AudioFocus state) {
    if (_disposed) return;
    switch (state) {
      case AudioFocus.held:
        if (_interrupted) _goOn();
      case AudioFocus.paused:
        if (!_interrupted) _wait();
      case AudioFocus.lost:
        _giveUp();
    }
  }

  /// A call, an alarm or a voice of another app: the conversation waits. What
  /// was said until now is translated meanwhile, and the clip that is cut off
  /// is played again afterwards, so nothing is missed.
  void _wait() {
    _interrupted = true;
    if (_phase == ConversationPhase.listening) _flush();
    _level.value = 0;
    _tellAloud(false);
    if (_playing != null) {
      _cutOff = _playing;
      unawaited(_stopClip());
    }
    unawaited(_followPhase());
    _notify();
  }

  /// The interruption is over.
  void _goOn() {
    _interrupted = false;
    _notify();
    unawaited(
      _followPhase().catchError((Object e) {
        if (_disposed || !_active) return;
        unawaited(
          _fail(ConversationProblem(ProblemKind.microphoneFailed, '$e')),
        );
      }),
    );
    if (_clips.isNotEmpty) {
      unawaited(_pump());
    } else {
      _settle();
    }
  }

  /// Another app took the sound for good, for example because somebody
  /// started a video: the conversation stops and says so. What is still being
  /// translated is shown, not spoken.
  void _giveUp() {
    _interrupted = false;
    _silent = true;
    _cutOff = null;
    final speaking = _speaking;
    final unheard = {for (final clip in _clips) clip.turnId};
    _clips.clear();
    if (_playing != null) unawaited(_stopClip());
    _speaking = false;
    _playingSpeaker = null;
    _spoken = null;
    _tellAloud(false);
    for (final id in unheard) {
      _endTurn(_turnsById[id]);
    }
    if (_active) {
      unawaited(_fail(_soundTaken));
    } else {
      if (speaking) _report(_soundTaken.kind, _soundTaken.message);
      unawaited(_followPhase());
    }
  }

  /// Ends listening: finalizes the last words, stops capture and the
  /// screen lock. Translation and speech in progress continue.
  Future<void> stop() async {
    _session++;
    if (_phase == ConversationPhase.listening) _flush();
    _partial = '';
    _phase = ConversationPhase.idle;
    _activeSide = null;
    _setHearing(false);
    _clearHandedOver();
    if (!_disposed) _level.value = 0;
    _notify();
    await _followPhase();
  }

  /// Cancels translation in progress, empties the playback queue and stops
  /// the clip being played.
  Future<void> stopSpeaking() async {
    // Full duplex: the microphone was on, and what it hears goes on.
    final halfDuplex = !_fullDuplex;
    final spoke = _speaking;
    for (final turn in _turns) {
      if (turn.status != TurnStatus.translating &&
          turn.status != TurnStatus.speaking) {
        continue;
      }
      // Linked, this phone's own turns are translated by the partner's
      // phone; there is nothing to stop here.
      if (_isMine(turn)) continue;
      _cancelRequest(turn.id);
      turn.status = TurnStatus.done;
      _reportHeard(turn, done: true);
    }
    _clips.clear();
    _cutOff = null;
    _speaking = false;
    _playingSpeaker = null;
    _spoken = null;
    _tellAloud(false);
    if (halfDuplex && spoke) {
      // Half duplex: what the microphone caught before the playback went
      // quiet is dropped.
      _endLocalSpeech();
      _setHearing(false);
      _partial = '';
      _listen?.reset();
    }
    _notify();
    await _stopClip();
    if (!_active) await _followPhase();
  }

  /// Stops the clip being played; the loop in [_pump] goes on.
  Future<void> _stopClip() async {
    try {
      await _audio.stopPlayback();
    } on Object catch (e) {
      _report(ProblemKind.playback, e);
    }
  }

  /// Links this phone to the partner's phone: from now on this phone
  /// listens to its own person only (the bottom side) and the top side is
  /// the partner. The earlier conversation is cleared.
  Future<void> startLinked(PartnerLink partner) async {
    if (_disposed || _wantedLink?.partner == partner) return;
    unawaited(_wantedLink?.events.cancel());
    _wantsAutomatic = false;
    // Listen at once but hold the events: what the other phone sends while
    // this one gets ready is handled once it is, not lost.
    final wanted = _wantedLink = _WaitingLink(
      partner,
      partner.events.listen(_onPartnerEvent)..pause(),
    );
    await _changeMode();
    if (wanted == _wantedLink && !_active) await _start(Side.bottom);
  }

  /// Ends the link: listening and speaking stop, the conversation is
  /// cleared, and the phone is shared by two people again.
  Future<void> endLinked() {
    unawaited(_wantedLink?.events.cancel());
    _wantedLink = null;
    return _changeMode();
  }

  /// Turns the automatic mode on: from now on [toggle] listens to the
  /// languages of the settings' mappings. The earlier conversation is
  /// cleared.
  Future<void> startAutomatic() {
    if (_disposed) return Future.value();
    unawaited(_wantedLink?.events.cancel());
    _wantedLink = null;
    _wantsAutomatic = true;
    return _changeMode();
  }

  /// Turns the automatic mode off: listening and speaking stop, the
  /// conversation is cleared, and the phone is shared by two people again.
  Future<void> endAutomatic() {
    _wantsAutomatic = false;
    return _changeMode();
  }

  /// Goes from the mode the conversation is in to the one that was last
  /// asked for. One change at a time: a screen that closes while its mode is
  /// still starting ends it all the same.
  Future<void> _changeMode() {
    final running = _modeChange;
    if (running != null) return running.future;
    if (_inWantedMode) return Future.value();
    final change = _modeChange = Completer<void>();
    unawaited(() async {
      while (!_inWantedMode && !_disposed) {
        await _enterWantedMode();
      }
      _modeChange = null;
      change.complete();
    }());
    return change.future;
  }

  /// What somebody asks for while the mode changes is meant for the new one.
  Future<void> _modeSettled() async {
    final change = _modeChange;
    if (change != null) await change.future;
  }

  bool get _inWantedMode =>
      _partner == _wantedLink?.partner && _automatic == _wantsAutomatic;

  Future<void> _enterWantedMode() async {
    _tellAloud(false);
    // The old mode is over at once, whatever takes time below.
    _partner = null;
    _automatic = false;
    _aloudSent = false;
    final routes = _routeSub;
    _routeSub = null;
    unawaited(routes?.cancel());
    _route = const AudioRoute(headphones: false);
    await _setFullDuplex(false);
    // What was being said belonged to the old conversation.
    _stale = true;
    _partial = '';
    _setHearing(false);
    _promised = null;
    _listen?.reset();
    await stop();
    await stopSpeaking();
    _clearConversation();
    _problem = null;
    if (_disposed) return;
    final wanted = _wantedLink;
    _partner = wanted?.partner;
    _automatic = _wantsAutomatic;
    if (_partner != null || _automatic) {
      _routeSub = _audio.routes.listen(
        _onRoute,
        onError: (Object e) => _report(ProblemKind.other, e),
      );
    }
    _notify();
    wanted?.start();
  }

  /// Applies changed settings: new languages reset the recognizer, a changed
  /// recognizer family replaces the listen engine.
  Future<void> applySettings() async {
    final value = _settings.value;
    final side = _activeSide;
    // Linked, the top side is the partner's phone, whatever the settings say.
    final topChanged = _partner == null && value.topLanguage != _appliedTop;
    final bottomChanged = value.bottomLanguage != _appliedBottom;
    final languagesChanged = _automatic
        ? !listEquals(value.mappings, _appliedMappings)
        : topChanged || bottomChanged;
    // The language that is being listened to, or that was last.
    final heardChanged = _automatic
        ? languagesChanged
        : switch (side) {
            null => languagesChanged,
            Side.top => topChanged,
            Side.bottom => bottomChanged,
          };
    if (_partner != null && bottomChanged) {
      // What the person was saying is dropped with the old language.
      _endLocalSpeech();
      _partner!.sendLanguage(value.bottomLanguage);
    }
    final options = _listenOptions(value);
    final engineChanged = options != _appliedListen;
    _appliedTop = value.topLanguage;
    _appliedBottom = value.bottomLanguage;
    _appliedMappings = value.mappings;
    _appliedListen = options;
    if (!heardChanged && !engineChanged) {
      // Whoever talks is not interrupted; only the translation changes.
      final budgets = _budgets;
      if (languagesChanged && side != null) {
        if (budgets != null) _listen?.setBudget(budgets.listen);
        unawaited(_preloadSpeech(side));
      }
      _notify();
      return;
    }
    if (heardChanged) {
      // Recognized in a language it was not said in, most likely.
      _endLocalSpeech();
      _partial = '';
      _setHearing(false);
      _listen?.reset();
    }
    if (engineChanged) {
      // The words so far still come out of the old engine.
      _flush();
      unawaited(_listenSlot.drop());
    }
    if (side == null) {
      _notify();
      return;
    }
    // Not a new start: what the engine was given above is all it needs.
    _phase = ConversationPhase.preparing;
    await _listenTo(side);
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _session++;
    _settings.removeListener(_onSettings);
    _packs.removeListener(_onPacks);
    _loadAheadTimer?.cancel();
    unawaited(_wantedLink?.events.cancel());
    _wantedLink = null;
    unawaited(_routeSub?.cancel());
    _partnerQuietTimer?.cancel();
    _partnerAloudTimer?.cancel();
    if (_fullDuplex) {
      unawaited(_audio.setFullDuplex(false).catchError((Object _) {}));
    }
    _clips.clear();
    _played.clear();
    _notHeardTimer?.cancel();
    _handedOverTimer?.cancel();
    _otherLanguageTimer?.cancel();
    _level.dispose();
    unawaited(_audio.stopPlayback().catchError((Object _) {}));
    unawaited(_followPhase());
    unawaited(_memorySub.cancel());
    _sound.close();
    unawaited(_listenSlot.close());
    unawaited(_speakSlot.close());
    super.dispose();
  }

  void _onSettings() {
    unawaited(applySettings());
    _loadAheadSoon();
  }

  void _onPacks() {
    _notify();
    _loadAheadSoon();
  }

  bool _loadsAhead = false;
  Object? _loadedAhead;
  Timer? _loadAheadTimer;

  /// Loads models before they are needed from now on (decision 0059):
  ///
  /// - while nothing happens, the engines and what the person at the bottom
  ///   needs to talk, who holds the phone and usually starts. Only that: a tap
  ///   during a load has to wait for its end;
  /// - while the app speaks, the recognizer of the person who answers.
  ///
  /// A failure is only logged: the tap that needs the model tries again and
  /// says what is wrong.
  void loadModelsAhead() {
    _loadsAhead = true;
    _loadAheadSoon();
  }

  void _loadAheadSoon() {
    _loadAheadTimer?.cancel();
    if (!_loadsAhead || _disposed) return;
    _loadAheadTimer = Timer(
      quietBeforeLoading,
      () => unawaited(_loadForFirstTap()),
    );
  }

  Future<void> _loadForFirstTap() async {
    bool idle() =>
        !_disposed &&
        _phase == ConversationPhase.idle &&
        _partner == null &&
        !_automatic;
    if (!idle() || !ready) return;
    final own = language(Side.bottom);
    final other = language(Side.top);
    final gender = _settings.value.voice;
    final what = (own, other, gender, _listenOptions(_settings.value));
    if (_loadedAhead == what) return;
    _loadedAhead = what;
    try {
      final listen = await _listenSlot.get();
      if (!idle()) return;
      final budgets = _budgets;
      if (budgets != null) listen.setBudget(budgets.listen);
      await listen.loadAhead([own]);
      if (!idle()) return;
      final speak = await _speakSlot.get();
      if (!idle()) return;
      if (budgets != null) speak.setBudget(budgets.speak);
      await speak.preload(
        own,
        other,
        voice: !isMuted(Side.top),
        gender: gender,
      );
    } on Object catch (e) {
      _loadedAhead = null;
      if (!_disposed) logProblem('Not loaded ahead: $e');
    }
  }

  /// The app begins to speak and the microphone is off: time to load the
  /// recognizer of the person who answers.
  void _loadForAnswer() {
    final side = _activeSide;
    final listen = _listen;
    if (!_loadsAhead ||
        side == null ||
        listen == null ||
        _fullDuplex ||
        _partner != null ||
        _automatic) {
      return;
    }
    unawaited(
      listen
          .loadAhead([language(side.other)])
          .then<void>(
            (_) {},
            onError: (Object e) => logProblem('Not loaded ahead: $e'),
          ),
    );
  }

  static ListenOptions _listenOptions(AppSettings value) => ListenOptions(
    useNemotron: value.useNemotron,
    pauseSeconds: value.pause.seconds,
  );

  /// The memory split for the current pair of languages (linked: this phone's
  /// person and the partner), when the app has a plan for it.
  ({int listen, int speak})? get _budgets {
    if (_automatic) {
      return _automaticMemoryPlan?.call(
        _settings.value.mappings,
        useNemotron: _settings.value.useNemotron,
      );
    }
    final own = language(Side.bottom);
    return _memoryPlan?.call(
      _partner != null && !partnerLanguageKnown ? own : language(Side.top),
      own,
      useNemotron: _settings.value.useNemotron,
    );
  }

  Future<void> _prepare(ListenEngine listen, Side side, int session) async {
    final budgets = _budgets;
    if (budgets != null) listen.setBudget(budgets.listen);
    if (_automatic) {
      await listen.setLanguages([
        for (final m in _settings.value.mappings) m.from,
      ]);
    } else {
      await listen.setLanguage(language(side));
    }
    if (session != _session) return;
    _stale = false;
    _phase = ConversationPhase.listening;
    _notify();
    unawaited(_preloadSpeech(side));
  }

  Future<void> _preloadSpeech(Side side) async {
    try {
      final budgets = _budgets;
      if (budgets != null) _speak?.setBudget(budgets.speak);
      final direction = _directionOf(side);
      if (direction == null) return;
      await _speak?.preload(
        direction.from,
        direction.to,
        voice:
            _automatic || !isMuted((_partner != null ? Side.top : side).other),
        gender: direction.gender,
      );
    } on Object catch (e) {
      _report(ProblemKind.translating, e);
    }
  }

  /// What is spoken next when [side] listens; null when this version cannot.
  SpeakDirection? _directionOf(Side side) {
    final gender = _settings.value.voice;
    if (_automatic) {
      // What was heard, or before that the first mapping.
      final mapping =
          _mappingOf(_heardLanguage) ?? _settings.value.mappings.first;
      return (from: mapping.from, to: mapping.to, gender: gender);
    }
    if (_partner != null && !partnerLanguageKnown) return null;
    // Linked, this phone only speaks what the partner says.
    final from = _partner != null ? Side.top : side;
    return (from: language(from), to: language(from.other), gender: gender);
  }

  /// The phone runs out of memory: the models that nobody uses now go, before
  /// Android ends the app. A change of speaker loads them again, within the
  /// same budgets.
  void _freeUnused() {
    if (_disposed) return;
    logProblem('Memory is low: the unused models are freed');
    final side = _activeSide;
    _listen?.freeUnused(listening: _active);
    _speak?.freeUnused(keep: side == null ? null : _directionOf(side));
  }

  /// Automatic mode: how speech in [language] is translated; null when no
  /// mapping says.
  LanguageMapping? _mappingOf(String? language) {
    for (final m in _settings.value.mappings) {
      if (m.from == language) return m;
    }
    return null;
  }

  /// Ends listening, or the attempt to, because of [problem].
  Future<void> _fail(ConversationProblem problem) async {
    _session++;
    logProblem(problem);
    if (_active) {
      // What was said so far is still translated.
      if (_phase == ConversationPhase.listening) _flush();
      _phase = ConversationPhase.error;
      _activeSide = null;
      _partial = '';
      _endLocalSpeech();
      _setHearing(false);
      _clearHandedOver();
      _level.value = 0;
    }
    _problem = problem;
    _notify();
    await _followPhase();
  }

  /// A recorder that stops twice within this time does not work.
  static const Duration _recorderLasts = Duration(seconds: 10);

  /// The recorder stopped by itself, for example because another app took the
  /// microphone: starts it again.
  void _onMicrophoneBroken(Object error) {
    logProblem('The microphone stopped: $error');
    final last = _recorderRestarted;
    final now = _recorderRestarted = _clock();
    if (last != null && now.difference(last) < _recorderLasts) {
      unawaited(
        _fail(ConversationProblem(ProblemKind.microphoneFailed, '$error')),
      );
      return;
    }
    unawaited(
      _microphone.restart().catchError((Object e) {
        if (_disposed || !_active) return;
        unawaited(
          _fail(ConversationProblem(ProblemKind.microphoneFailed, '$e')),
        );
      }),
    );
  }

  /// Half-duplex: the native side already drops frames during playback;
  /// this also keeps frames that were in flight from reaching the listener.
  /// In full duplex (with headphones) frames are used while the app
  /// speaks.
  void _onFrame(Float32List frame) {
    if (_phase == ConversationPhase.listening && (!_speaking || _fullDuplex)) {
      _listen?.feed(frame);
      if (frame.isEmpty) {
        _level.value *= 0.7;
        return;
      }
      final db = frameLevel(frame);
      _level.value = _nextLevel(_level.value, db);
      if (_partner != null) _measure(db);
    } else if (_level.value != 0) {
      _level.value = 0;
    }
  }

  /// The voice detector reports speech after 250 ms of it: the frames just
  /// before count towards the loudness of an utterance.
  static const _leadFrames = 5;

  /// Frames between two reports that this phone's person still talks.
  static const _reportEvery = 10;

  /// Linked: measures how loud this phone hears the utterance in progress,
  /// or keeps the frame for the next one.
  void _measure(double db) {
    if (_hearing) {
      _utteranceLevel.add(db);
      final level = _utteranceLevel.value;
      _localWindow?.level = level;
      // A recognizer without live captions says nothing while the person
      // talks: the partner's phone hears every second that they still do.
      if (++_framesSinceReport >= _reportEvery) {
        _framesSinceReport = 0;
        _partner?.sendSpeech(talking: true, level: level);
      }
      return;
    }
    _recentLevels.addLast(db);
    while (_recentLevels.length > _leadFrames) {
      _recentLevels.removeFirst();
    }
  }

  /// The RMS level of [frame] in dBFS.
  static double frameLevel(Float32List frame) {
    var sum = 0.0;
    for (final v in frame) {
      sum += v * v;
    }
    final rms = math.sqrt(sum / math.max(frame.length, 1));
    return 20 * math.log(rms + 1e-9) / math.ln10;
  }

  /// A level meter that rises at once and falls slowly: the frame's level
  /// on a -55 dBFS (0) to -15 dBFS (1) scale, against the previous value
  /// decayed.
  static double _nextLevel(double previous, double db) {
    final level = ((db + 55) / 40).clamp(0.0, 1.0);
    return math.max(level, previous * 0.7);
  }

  void _onListenEvent(ListenEngine engine, ListenEvent event) {
    if (_disposed) return;
    if (event is ListenDied) {
      if (!_stale) _keepCaption(engine);
      if (identical(engine, _listen)) _onListenDied(event.message);
      return;
    }
    if (_stale) return;
    final partner = _partner;
    switch (event) {
      case ListenSpeechStarted():
        _promised = null;
        if (_phase != ConversationPhase.listening) return;
        _setHearing(true);
        _clearHandedOver();
        _clearOtherLanguage();
        if (partner != null) {
          _utteranceLevel.clear();
          _recentLevels.forEach(_utteranceLevel.add);
          _recentLevels.clear();
          _framesSinceReport = 0;
          final level = _utteranceLevel.isEmpty ? null : _utteranceLevel.value;
          _localWindow = _crossTalk.localStarted(_clock())..level = level;
          partner.sendSpeech(talking: true, level: level);
        }
        _notify();
      case ListenPartial(:final text):
        if (_phase != ConversationPhase.listening) return;
        _partial = text;
        final window = _localWindow;
        // The partner's own voice, overheard here: their phone has it.
        if (partner != null &&
            !(window != null && _crossTalk.overheardHere(window, _clock()))) {
          partner.sendPartial(
            _nextUtterance,
            text,
            level: _utteranceLevel.isEmpty ? null : _utteranceLevel.value,
          );
        }
        _notify();
      case ListenFinal(:final text, :final language) when partner != null:
        final since = _hearingSince;
        _promised = null;
        _partial = '';
        _setHearing(false);
        _finishLocalUtterance(partner, text.trim(), language, since);
      case ListenFinal(:final text, :final language):
        final since = _hearingSince;
        _promised = null;
        _partial = '';
        _setHearing(false);
        final trimmed = text.trim();
        if (!_understood(trimmed)) {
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
      case ListenLanguage(:final language):
        if (_phase != ConversationPhase.listening) return;
        _heardLanguage = language;
        _notify();
        unawaited(_preloadSpeech(Side.bottom));
      case ListenOtherLanguage(:final language):
        _promised = null;
        _partial = '';
        _setHearing(false);
        _otherLanguage = language;
        _otherLanguageTimer?.cancel();
        _otherLanguageTimer = Timer(hintDuration, _clearOtherLanguage);
        _notify();
      case ListenDied():
        break; // Handled above.
      case ListenError(:final message):
        // While a language loads, the answer to that says it.
        if (_phase == ConversationPhase.preparing) return;
        _keepCaption(engine);
        _report(ProblemKind.listening, message);
    }
  }

  /// The listen isolate died: starts another and listens on, once. When that
  /// one dies too before it understood anything, the person is told.
  void _onListenDied(String message) {
    unawaited(_listenSlot.drop());
    final side = _activeSide;
    if (side == null) {
      logProblem('The recognizer died: $message');
      _setHearing(false);
      _notify();
    } else if (_listenRestarted) {
      unawaited(_fail(ConversationProblem(ProblemKind.listening, message)));
    } else {
      logProblem('The recognizer died and is started again: $message');
      _listenRestarted = true;
      // There is nothing left to flush.
      _phase = ConversationPhase.preparing;
      unawaited(_listenTo(side));
    }
  }

  /// The recognizer failed in the middle of an utterance: what it had
  /// understood so far counts as what was said.
  /// The same goes for an utterance that was ended and whose final text
  /// [engine] still owed.
  void _keepCaption(ListenEngine engine) {
    final spoken = _spokenLanguage;
    final promised = _promised;
    if (_hearing && _partial.isNotEmpty && spoken != null) {
      _onListenEvent(engine, ListenFinal(_partial, spoken));
    } else if (promised != null && identical(promised.engine, engine)) {
      _onListenEvent(engine, ListenFinal(promised.text, promised.language));
    }
  }

  /// Recognized [text] is worth something: the recognizer works.
  bool _understood(String text) {
    if (!isMeaningful(text)) return false;
    _listenRestarted = false;
    return true;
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
    if (_automatic) {
      // Null when the mapping was removed while its language was spoken.
      final mapping = _mappingOf(recognizedLanguage);
      if (mapping != null) {
        _clearNotHeard();
        final turn = _addTurn(
          Side.bottom,
          text,
          from: mapping.from,
          to: mapping.to,
        );
        unawaited(_requestSpeech(turn));
      }
      _notify();
      return;
    }
    final side = _speakerOf(recognizedLanguage);
    if (side == null) {
      _notify();
      return;
    }
    _clearNotHeard();
    // The language it was recognized in, which may no longer be the side's.
    final turn = _addTurn(side, text, from: recognizedLanguage);
    _notify();
    unawaited(_requestSpeech(turn));
  }

  /// A new turn of [speaker] saying [text] in [from], into [to] or else the
  /// other side's language.
  Turn _addTurn(Side speaker, String text, {required String from, String? to}) {
    final turn = Turn(
      id: _nextTurnId++,
      speaker: speaker,
      from: from,
      to: to ?? language(speaker.other),
      source: text,
    );
    _turns.add(turn);
    _turnsById[turn.id] = turn;
    while (_turns.length > maxTurns) {
      _forget(_turns.removeAt(0));
    }
    return turn;
  }

  void _forget(Turn old) {
    _turnsById.remove(old.id);
    _played.remove(old.id);
    _turnOfMine.removeWhere((_, id) => id == old.id);
    final utterance = _partnerUtterance.remove(old.id);
    if (utterance != null) _turnOfPartner.remove(utterance);
  }

  /// Linked: this phone's person finished an utterance. It is sent to the
  /// partner's phone, which translates and speaks it, unless it was the
  /// partner's own voice overheard by this phone.
  void _finishLocalUtterance(
    PartnerLink partner,
    String text,
    String recognizedLanguage,
    DateTime? since,
  ) {
    final now = _clock();
    final window = _localWindow ?? _crossTalk.localStarted(since ?? now);
    _localWindow = null;
    window.end = now;
    if (!_utteranceLevel.isEmpty) window.level = _utteranceLevel.value;
    final overheard = _crossTalk.overheardHere(window, now);
    if (!_understood(text) || overheard) {
      partner.sendSpeech(talking: false);
      if (!overheard &&
          since != null &&
          now.difference(since) >= noticeableSpeech) {
        _showNotHeard(Side.bottom);
      }
      _notify();
      return;
    }
    _clearNotHeard();
    final turn = _addTurn(Side.bottom, text, from: recognizedLanguage);
    final utterance = _nextUtterance++;
    _turnOfMine[utterance] = turn.id;
    partner.sendFinal(
      utterance,
      text,
      language: recognizedLanguage,
      level: window.level ?? -120,
      duration: now.difference(window.start),
    );
    _notify();
  }

  /// Linked: the utterance in progress was dropped without a final text.
  void _endLocalSpeech() {
    final partner = _partner;
    final window = _localWindow;
    if (partner == null || window == null) return;
    _localWindow = null;
    window.end = _clock();
    partner.sendSpeech(talking: false);
  }

  void _onPartnerEvent(PartnerEvent event) {
    final partner = _partner;
    if (partner == null || _disposed) return;
    final now = _clock();
    switch (event) {
      case PartnerLanguageChanged():
        unawaited(_preloadSpeech(Side.top));
      case PartnerSpeech(:final talking, :final level):
        if (!talking) {
          _partnerPartial = '';
          _crossTalk.remoteStopped(now);
          _partnerQuietTimer?.cancel();
        } else if (_crossTalk.openRemote == null) {
          _partnerPartial = '';
          _crossTalk.remoteStarted(now, level: level);
          _watchPartnerQuiet();
        } else {
          // The partner still talks.
          if (level != null) _crossTalk.remoteLevel(now, level);
          _watchPartnerQuiet();
        }
      case PartnerAloud(:final playing):
        _partnerAloudTimer?.cancel();
        if (playing) {
          _crossTalk.aloudStarted(now);
          // A lost message must not keep this phone deaf.
          _partnerAloudTimer = Timer(partnerAloudFor, () {
            _crossTalk.aloudStopped(_clock());
          });
        } else {
          _crossTalk.aloudStopped(now);
        }
      case PartnerPartial(:final text, :final level):
        if (level != null) {
          _crossTalk.remoteLevel(now, level);
        } else if (_crossTalk.openRemote == null) {
          _crossTalk.remoteStarted(now);
        }
        _partnerPartial = text;
        _watchPartnerQuiet();
      case PartnerFinal(
        :final utterance,
        :final text,
        :final language,
        :final level,
        :final duration,
      ):
        if (_answerAgain(utterance)) return;
        _partnerPartial = '';
        _partnerQuietTimer?.cancel();
        final window = _crossTalk.remoteEnded(
          now,
          length: duration,
          level: level,
        );
        if (_crossTalk.overheardThere(window, now)) {
          // This phone's own person, heard from across the table by the
          // partner's phone: this phone sent it already.
          _refuse(utterance, _Refusal.overheard);
          break;
        }
        if (!Catalog.languages.any((l) => l.code == language)) {
          _refuse(utterance, _Refusal.unknownLanguage);
          break;
        }
        final turn = _addTurn(Side.top, text, from: language);
        _turnOfPartner[utterance] = turn.id;
        _partnerUtterance[turn.id] = utterance;
        unawaited(_requestSpeech(turn));
      case PartnerHeard(
        :final utterance,
        :final translation,
        :final done,
        :final failed,
        :final dropped,
      ):
        final id = _turnOfMine[utterance];
        final turn = id == null ? null : _turnsById[id];
        if (turn == null) return;
        if (dropped) {
          _turns.remove(turn);
          _forget(turn);
        } else if (failed) {
          turn.status = TurnStatus.failed;
          turn.problem = const ConversationProblem(
            ProblemKind.partnerFailed,
            'The other phone could not translate this.',
          );
        } else {
          turn.translations
            ..clear()
            ..add(translation);
          if (done) turn.status = TurnStatus.done;
        }
      case PartnerGone():
        _partnerPartial = '';
        _partnerQuietTimer?.cancel();
        _partnerAloudTimer?.cancel();
        _crossTalk
          ..remoteStopped(now)
          ..aloudStopped(now);
        for (final turn in _turns) {
          if (turn.status != TurnStatus.translating || !_isMine(turn)) continue;
          turn.status = TurnStatus.failed;
          turn.problem = const ConversationProblem(
            ProblemKind.partnerLeft,
            'The other phone left before it translated this.',
          );
        }
    }
    _notify();
  }

  /// Linked: tells the partner that their [utterance] became no turn here.
  void _refuse(int utterance, _Refusal why) {
    _refused[utterance] = why;
    while (_refused.length > maxTurns) {
      _refused.remove(_refused.keys.first);
    }
    _partner?.sendHeard(
      utterance,
      dropped: why == _Refusal.overheard,
      failed: why == _Refusal.unknownLanguage,
    );
  }

  /// Linked: whether this phone knows [utterance] already. The partner's phone
  /// sends again what it got no answer to, when the connection broke; the
  /// answer goes out again instead of a second translation.
  bool _answerAgain(int utterance) {
    final refused = _refused[utterance];
    if (refused != null) {
      _refuse(utterance, refused);
      return true;
    }
    final turn = _turnsById[_turnOfPartner[utterance]];
    if (turn == null) return false;
    final failed = turn.status == TurnStatus.failed;
    _reportHeard(
      turn,
      failed: failed,
      done:
          !failed &&
          (turn.status == TurnStatus.done || !_asked.containsKey(turn.id)),
    );
    return true;
  }

  /// The partner's phone reports while its person talks; when it stops
  /// reporting (the message telling it ended was lost), the partner counts
  /// as quiet again.
  void _watchPartnerQuiet() {
    _partnerQuietTimer?.cancel();
    _partnerQuietTimer = Timer(partnerQuietAfter, () {
      _crossTalk.remoteStopped(_clock());
      _partnerPartial = '';
      _notify();
    });
  }

  /// Linked: whether [turn] is this phone's person's, translated by the
  /// partner's phone.
  bool _isMine(Turn turn) => _turnOfMine.containsValue(turn.id);

  /// Linked without headphones: the partner's phone hears this phone's
  /// loudspeaker and must not take it for its person.
  void _tellAloud(bool playing) {
    final partner = _partner;
    if (partner == null || (!playing && !_aloudSent)) return;
    _aloudSent = playing;
    partner.sendAloud(playing: playing);
  }

  /// Linked: tells the partner what became of their utterance in [turn].
  void _reportHeard(Turn turn, {bool done = false, bool failed = false}) {
    final utterance = _partnerUtterance[turn.id];
    if (utterance == null) return;
    _partner?.sendHeard(
      utterance,
      translation: turn.translation,
      done: done,
      failed: failed,
    );
  }

  void _onRoute(AudioRoute route) {
    if (_partner == null && !_automatic) return;
    final lost = _route.headphones && !route.headphones;
    _route = route;
    // Android's guideline: when headphones go away, what played in them
    // stops instead of going on aloud. Before full duplex ends, so that what
    // the person was saying meanwhile is kept.
    if (lost && _speaking) unawaited(stopSpeaking());
    unawaited(_setFullDuplex(route.headphones));
    _notify();
  }

  Future<void> _setFullDuplex(bool on) async {
    if (_fullDuplex == on) return;
    _fullDuplex = on;
    try {
      await _audio.setFullDuplex(on);
    } on Object catch (e) {
      _report(ProblemKind.other, e);
    }
  }

  void _clearConversation() {
    _turns.clear();
    _turnsById.clear();
    _clips.clear();
    _played.clear();
    _turnOfMine.clear();
    _turnOfPartner.clear();
    _partnerUtterance.clear();
    _refused.clear();
    _crossTalk.local.clear();
    _crossTalk.remote.clear();
    _crossTalk.aloud.clear();
    _partnerAloudTimer?.cancel();
    _localWindow = null;
    _utteranceLevel.clear();
    _recentLevels.clear();
    _partnerPartial = '';
    _partnerQuietTimer?.cancel();
    _clearNotHeard();
    _clearHandedOver();
    _clearOtherLanguage();
  }

  /// Sends [turn] to the speak engine, starting it if it is not running.
  /// With [again], what an engine that died had left of it.
  Future<void> _requestSpeech(Turn turn, {_Asked? again}) async {
    final asked = _asked[turn.id] = again ?? _Asked();
    final SpeakEngine speak;
    try {
      speak = _speak ?? await _speakSlot.get();
    } on Object catch (e) {
      if (!identical(_asked[turn.id], asked)) return;
      _asked.remove(turn.id);
      _failTurn(turn, '$e');
      _settle();
      return;
    }
    // Stopped or cleared meanwhile.
    if (!identical(_asked[turn.id], asked)) return;
    asked
      ..sent = true
      ..spoken = !isMuted(turn.speaker.other);
    speak.request(
      SpeakRequest(
        id: turn.id,
        text: turn.source,
        from: turn.from,
        to: turn.to,
        speed: _settings.value.speechSpeed,
        speak: asked.spoken,
        gender: _settings.value.voice,
        firstSentence: asked.nextSentence,
      ),
    );
  }

  /// Tells the speak engine that nobody waits for [id] any more.
  void _cancelRequest(int id) {
    final asked = _asked[id];
    if (asked == null || asked.cancelled) return;
    if (!asked.sent) {
      _asked.remove(id);
      return;
    }
    asked.cancelled = true;
    _speak?.cancel(id);
  }

  void _failTurn(Turn turn, String message) {
    turn.status = TurnStatus.failed;
    turn.problem = ConversationProblem(ProblemKind.translating, message);
    _reportHeard(turn, failed: true);
    _report(ProblemKind.translating, message);
  }

  /// [turn] is over once the engine is done with it and its clips were
  /// played.
  void _endTurn(Turn? turn) {
    if (turn == null || turn.status != TurnStatus.speaking) return;
    final id = turn.id;
    if (_asked.containsKey(id) ||
        _clips.any((c) => !c.replay && c.turnId == id)) {
      return;
    }
    final playing = _playing;
    if (playing != null && !playing.replay && playing.turnId == id) return;
    turn.status = TurnStatus.done;
    _notify();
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

  void _onSpeakEvent(SpeakEngine engine, SpeakEvent event) {
    if (_disposed || !identical(engine, _speak)) return;
    final id = event.requestId;
    if (event is SpeakError && id < 0) {
      _onSpeakDied(event.message);
      return;
    }
    final asked = _asked[id];
    if (asked == null) return;
    final over = event is SpeakDone || event is SpeakError;
    if (over) _asked.remove(id);
    final turn = _turnsById[id];
    if (asked.cancelled || turn == null) {
      if (over) _settle();
      return;
    }
    switch (event) {
      case SpeakSentence(:final index, :final translation):
        while (turn.translations.length <= index) {
          turn.translations.add('');
        }
        turn.translations[index] = translation;
        if (!asked.spoken) asked.nextSentence = index + 1;
        _reportHeard(turn);
        _notify();
      case SpeakAudio(:final index, :final samples, :final sampleRate):
        asked.nextSentence = index + 1;
        // Muted since the request was made: only the text is wanted.
        if (isMuted(turn.speaker.other)) return;
        final clip = _Clip(id, index, samples, sampleRate);
        _keepForReplay(clip);
        if (_silent) {
          _notify();
          return;
        }
        turn.status = TurnStatus.speaking;
        _clips.add(clip);
        _boundClips();
        _notify();
        unawaited(_pump());
      case SpeakDone():
        if (turn.status == TurnStatus.translating) {
          turn.status = TurnStatus.done;
        }
        _reportHeard(turn, done: true);
        _endTurn(turn);
        _notify();
        _settle();
      case SpeakError(:final message):
        _failTurn(turn, message);
        _settle();
    }
  }

  /// The speak isolate died: starts another and asks it for what is left of
  /// every turn in flight. The oldest is the one it died of, most likely: a
  /// turn that ends two isolates fails, and the person is told.
  void _onSpeakDied(String message) {
    logProblem('The speech engine died: $message');
    final lost = Map.of(_asked)..removeWhere((_, asked) => !asked.sent);
    lost.keys.forEach(_asked.remove);
    unawaited(_speakSlot.drop());
    var oldest = true;
    for (final MapEntry(key: id, value: asked) in lost.entries) {
      final turn = _turnsById[id];
      final suspect = oldest;
      oldest = false;
      if (turn == null || asked.cancelled) continue;
      if (suspect && asked.suspect) {
        _failTurn(turn, message);
        continue;
      }
      asked
        ..suspect = suspect
        ..sent = false;
      unawaited(_requestSpeech(turn, again: asked));
    }
    // Loads what this side's words will need, in the memory it may use.
    final side = _activeSide;
    if (side != null) {
      unawaited(
        _speakSlot.get().then(
          (_) => _preloadSpeech(side),
          onError: (Object _) {},
        ),
      );
    }
    _settle();
  }

  /// Drops the oldest clips when those of more than [replayTurns] turns wait,
  /// which happens when a linked partner talks on during a call. They can be
  /// read, and most of them played again.
  void _boundClips() {
    final waiting = {for (final clip in _clips) clip.turnId};
    final over = math.max(0, waiting.length - replayTurns);
    for (final id in waiting.take(over)) {
      _clips.removeWhere((clip) => clip.turnId == id);
      _endTurn(_turnsById[id]);
    }
  }

  Side? _speakerOfClip(_Clip clip) => _turnsById[clip.turnId]?.speaker;

  /// Plays the queued clips one after the other.
  Future<void> _pump() async {
    if (_pumping || _interrupted || _disposed) return;
    _pumping = true;
    while (_clips.isNotEmpty && !_interrupted && !_disposed) {
      if (!_sound.held) {
        final sound = await _sound.request();
        if (sound == AudioFocus.lost) {
          _giveUp();
        } else if (sound == AudioFocus.paused) {
          _interrupted = true;
          _notify();
        }
        // Whatever came meanwhile counts: look again.
        continue;
      }
      final clip = _playing = _clips.removeFirst();
      final turn = _turnsById[clip.turnId];
      _spoken = turn == null
          ? null
          : SpokenSentence(turn, clip.sentence, clip.length);
      if (!_speaking) {
        // Half-duplex: whatever the speaker said until now is finalized
        // before the microphone goes quiet, instead of being cut by the
        // playback.
        if (!_fullDuplex) _flush();
        _speaking = true;
        _loadForAnswer();
      }
      if (!clip.replay) _playingSpeaker = _speakerOfClip(clip);
      _notify();
      // Each clip renews it: the partner's phone forgets it after a while.
      if (!_route.headphones) _tellAloud(true);
      try {
        await _audio.play(clip.samples, clip.sampleRate);
      } on Object catch (e) {
        _report(ProblemKind.playback, e);
      }
      _playing = null;
      if (identical(_cutOff, clip)) {
        _cutOff = null;
        _clips.addFirst(clip);
      }
      if (!clip.replay) _endTurn(_turnsById[clip.turnId]);
    }
    _pumping = false;
    _settle();
  }

  void _keepForReplay(_Clip clip) {
    (_played[clip.turnId] ??= []).add(clip);
    while (_played.length > replayTurns) {
      _played.remove(_played.keys.first);
    }
  }

  /// When playback has drained and no turn is waiting for more audio, ends
  /// speaking so the microphone frames reach the listener again.
  void _settle() {
    if (_pumping || _interrupted || _clips.isNotEmpty) return;
    final waiting = _turns.any(
      (t) => t.status == TurnStatus.speaking && _asked.containsKey(t.id),
    );
    if (waiting) return;
    if (!_speaking) {
      if (!_active) unawaited(_followPhase());
      return;
    }
    _speaking = false;
    final spoke = _playingSpeaker;
    _playingSpeaker = null;
    _spoken = null;
    _tellAloud(false);
    _notify();
    if (!_active) unawaited(_followPhase());
    _handOver(spoke);
  }

  /// Hands-free turn-taking: the translation of what the listening side
  /// said has been spoken, so the other person answers now.
  void _handOver(Side? spoke) {
    final side = _activeSide;
    // Linked, each person has a phone, and the automatic mode listens to
    // everybody: there is no turn to hand over.
    if (_partner != null ||
        _automatic ||
        !_settings.value.handsFree ||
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
    _finishing = false;
    _hearingSince = value ? _clock() : null;
    _heardLanguage = null;
  }

  void _clearOtherLanguage() {
    _otherLanguageTimer?.cancel();
    _otherLanguageTimer = null;
    if (_otherLanguage == null) return;
    _otherLanguage = null;
    _notify();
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
    return ConversationProblem(ProblemKind.other, message);
  }

  /// A failure that does not end listening: [lastProblem] has it.
  void _report(ProblemKind kind, Object error) {
    final problem = ConversationProblem(kind, '$error');
    logProblem(problem);
    _lastProblem = problem;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }
}

/// Why an utterance of the partner became no turn.
enum _Refusal {
  /// It was this phone's own person, overheard.
  overheard,

  /// This version does not know its language.
  unknownLanguage,
}

/// The other phone to link to, and what it sends until the link is on.
class _WaitingLink {
  _WaitingLink(this.partner, this.events);

  final PartnerLink partner;
  final StreamSubscription<PartnerEvent> events;
  bool _started = false;

  /// Lets the events through, those that waited first.
  void start() {
    if (_started) return;
    _started = true;
    events.resume();
  }
}

/// A turn the speak engine was asked for.
class _Asked {
  /// Whether the engine has it, or is still starting.
  bool sent = false;

  /// Whether nobody waits for it any more.
  bool cancelled = false;

  /// Whether the engine speaks it, or only translates it.
  bool spoken = true;

  /// The first sentence that is not finished yet.
  int nextSentence = 0;

  /// Whether an engine died while it worked on this.
  bool suspect = false;
}

class _Clip {
  const _Clip(
    this.turnId,
    this.sentence,
    this.samples,
    this.sampleRate, {
    this.replay = false,
  });

  final int turnId;

  /// Which of the turn's translations it says.
  final int sentence;
  final Float32List samples;
  final int sampleRate;

  Duration get length => Duration(
    microseconds: samples.length * Duration.microsecondsPerSecond ~/ sampleRate,
  );

  /// Played again on request: it does not count towards the turn's
  /// progress and does not hand the turn over.
  final bool replay;
}
