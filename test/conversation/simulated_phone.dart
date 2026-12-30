// A phone made of fakes that behave like the real parts, orders and delays
// included, for tests that throw random events at the conversation.
import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

import 'package:tradai/catalog/catalog.dart';
import 'package:tradai/catalog/pack_store.dart';
import 'package:tradai/conversation/conversation_controller.dart';
import 'package:tradai/conversation/partner.dart';
import 'package:tradai/conversation/ports.dart';
import 'package:tradai/core/storage/settings_store.dart';
import 'package:tradai/pipeline/listen_worker.dart';
import 'package:tradai/pipeline/speak_worker.dart';
import 'package:tradai/pipeline/worker_replies.dart';

import '../support/virtual_time.dart';

/// Work done in order. While [held], it waits: a phone that is busy, a model
/// that loads.
class Lane {
  bool _held = false;
  final Queue<void Function()> _waiting = Queue();

  bool get idle => !_held && _waiting.isEmpty;

  void hold() => _held = true;

  void release() {
    _held = false;
    while (!_held && _waiting.isNotEmpty) {
      _waiting.removeFirst()();
    }
  }

  void add(void Function() job) {
    _waiting.add(job);
    if (!_held) release();
  }

  /// Runs [effect] in its turn and answers with its result.
  Future<T> call<T>(T Function() effect) {
    final reply = Completer<T>();
    add(() {
      try {
        reply.complete(effect());
      } on Object catch (e) {
        reply.completeError(e);
      }
    });
    return reply.future;
  }
}

/// What a frame of the microphone carries: someone saying word [word], or
/// silence.
Float32List wordFrame(int word) => Float32List.fromList([0.3, word.toDouble()]);
Float32List silentFrame() => Float32List.fromList([0, 0]);

/// The phone's microphone, loudspeaker and screen, as `TradaiAudio` runs
/// them: one thread, half-duplex unless told otherwise.
class SimulatedAudio implements AudioPort {
  final Lane platform = Lane();
  final Lane permissionDialog = Lane();

  bool permission = true;

  @override
  Future<bool> microphoneRefusedForGood() async => false;

  @override
  Future<void> openAppSettings() async {}

  final StreamController<void> memory = StreamController.broadcast();

  @override
  Stream<void> get lowMemory => memory.stream;

  /// Whether the next starts of the capture fail.
  bool startFails = false;

  /// Whether the next clips fail to play.
  bool playFails = false;

  bool capturing = false;

  /// The recorder broke: no frames until the capture is started again.
  bool broken = false;
  bool screenOn = false;

  /// Whether the service that lets the microphone go on in the background
  /// runs.
  bool service = false;

  /// Whether the phone's sound is this app's, whether it waits for it, and
  /// whether a call has it.
  bool focusHeld = false;
  bool focusAwaited = false;
  bool _call = false;
  final StreamController<AudioFocus> _focus = StreamController.broadcast();
  bool nativeFullDuplex = false;
  Completer<bool>? clip;
  bool _asking = false;

  final StreamController<Float32List> _frames = StreamController.broadcast();
  StreamController<AudioRoute>? _routes;
  AudioRoute route = const AudioRoute(headphones: false);

  /// How many listen to the microphone and to the route now.
  int get micListeners => _frames.hasListener ? 1 : 0;
  bool get routeListened => _routes?.hasListener ?? false;

  @override
  Future<bool> ensureMicPermission() async {
    // As Android: one dialog at a time.
    if (_asking) throw StateError('A permission request is already open');
    _asking = true;
    try {
      return await permissionDialog(() => permission);
    } finally {
      _asking = false;
    }
  }

  @override
  Stream<Float32List> get micFrames => _frames.stream;

  @override
  Future<void> startCapture() => platform(() {
    if (capturing) return;
    if (startFails) throw StateError('AudioRecord did not start');
    capturing = service = true;
    broken = false;
  });

  @override
  Future<void> stopCapture() => platform(() => capturing = service = false);

  @override
  Future<void> pauseCapture() => platform(() => capturing = false);

  @override
  Future<AudioFocus> requestFocus() => platform(() {
    focusHeld = !_call;
    focusAwaited = _call;
    return _call ? AudioFocus.paused : AudioFocus.held;
  });

  @override
  Future<void> abandonFocus() =>
      platform(() => focusHeld = focusAwaited = false);

  @override
  Stream<AudioFocus> get focusChanges => _focus.stream;

  /// Somebody calls: a call has the sound before every app.
  void callBegins() {
    _call = true;
    if (!focusHeld) return;
    focusHeld = false;
    focusAwaited = true;
    _focus.add(AudioFocus.paused);
  }

  void callEnds() {
    _call = false;
    if (!focusAwaited) return;
    focusAwaited = false;
    focusHeld = true;
    _focus.add(AudioFocus.held);
  }

  /// An alarm rings: it has the sound until somebody asks again.
  void alarmBegins() {
    callBegins();
    _call = false;
  }

  /// Another app starts to play something long.
  void musicBegins() {
    if (!focusHeld && !focusAwaited) return;
    focusHeld = focusAwaited = false;
    _focus.add(AudioFocus.lost);
  }

  /// The microphone hears [frame].
  void hear(Float32List frame) {
    if (!capturing || broken) return;
    if (clip != null && !nativeFullDuplex) return;
    _frames.add(frame);
  }

  /// The recorder stops working.
  void breakCapture() {
    if (!capturing || broken) return;
    broken = true;
    _frames.addError(StateError('The microphone stopped (-6)'));
  }

  @override
  Future<bool> play(Float32List samples, int sampleRate) async {
    final ended = await platform(() {
      _endClip(false);
      if (playFails) return Completer<bool>()..complete(false);
      return clip = Completer<bool>();
    });
    return ended.future;
  }

  void _endClip(bool completed) {
    final playing = clip;
    clip = null;
    playing?.complete(completed);
  }

  /// The clip that plays reaches its end.
  void finishClip() => _endClip(true);

  @override
  Future<void> stopPlayback() => platform(() => _endClip(false));

  @override
  Future<void> setKeepScreenOn(bool on) => platform(() => screenOn = on);

  @override
  Stream<AudioRoute> get routes {
    late final StreamController<AudioRoute> controller;
    controller = StreamController<AudioRoute>.broadcast(
      onListen: () => controller.add(route),
    );
    _routes = controller;
    return controller.stream;
  }

  void setRoute(AudioRoute value) {
    route = value;
    _routes?.add(value);
  }

  @override
  Future<void> setFullDuplex(bool on) => platform(() => nativeFullDuplex = on);
}

/// A recognizer isolate: what goes in comes out as text, in order.
class SimulatedListen implements ListenEngine {
  final Lane isolate = Lane();
  // The messages of an isolate arrive one by one, each handled before the
  // next.
  final StreamController<ListenEvent> _events = StreamController(sync: true);

  /// Whether the next languages fail to load.
  bool languageFails = false;
  bool alive = true;
  bool disposed = false;

  /// Whether it never says that it has ended.
  bool neverEnds = false;

  /// The language it listens to; null until one is loaded.
  String? language;
  List<int>? _utterance;
  final List<Completer<void>> _replies = [];

  /// Final texts it gave.
  final List<String> finals = [];

  /// Words it was given that a change of language, or its end, threw away.
  final List<int> lost = [];

  /// Words dropped because the controller asked for it.
  final List<int> reset_ = [];

  @override
  Stream<ListenEvent> get events => _events.stream;

  void _emit(ListenEvent event) {
    if (alive && !disposed) _events.add(event);
  }

  @override
  Future<void> setLanguage(String language) {
    if (disposed) return Future.error(StateError('Worker is disposed'));
    if (!alive) return Future.error(const WorkerDied('gone'));
    final reply = Completer<void>();
    _replies.add(reply);
    isolate.add(() {
      if (!alive || !_replies.remove(reply)) return;
      lost.addAll(_utterance ?? const []);
      _utterance = null;
      this.language = null;
      if (languageFails) {
        reply.completeError(StateError('Load model failed'));
        return;
      }
      this.language = language;
      reply.complete();
    });
    return reply.future;
  }

  @override
  Future<void> setLanguages(List<String> languages) =>
      setLanguage(languages.join('+'));

  @override
  Future<void> loadAhead(List<String> languages) {
    if (disposed) return Future.error(StateError('Worker is disposed'));
    if (!alive) return Future.error(const WorkerDied('gone'));
    final reply = Completer<void>();
    _replies.add(reply);
    isolate.add(() {
      if (!alive || !_replies.remove(reply)) return;
      languageFails
          ? reply.completeError(StateError('Load model failed'))
          : reply.complete();
    });
    return reply.future;
  }

  @override
  void setBudget(int bytes) {}

  @override
  void feed(Float32List frame) => isolate.add(() {
    if (!alive || language == null) return;
    if (frame.first == 0) {
      _end();
      return;
    }
    final utterance = _utterance ??= [];
    if (utterance.isEmpty) _emit(const ListenSpeechStarted());
    utterance.add(frame.last.toInt());
    _emit(ListenPartial(_text(utterance)));
  });

  static String _text(List<int> words) => words.map((w) => 'word$w').join(' ');

  void _end() {
    final utterance = _utterance;
    if (utterance == null) return;
    _utterance = null;
    // Word 0 is a cough.
    final text = utterance.every((w) => w == 0) ? '' : _text(utterance);
    if (text.isNotEmpty && alive && !disposed) finals.add(text);
    _emit(ListenFinal(text, language!.split('+').first));
  }

  @override
  void flush() => isolate.add(() {
    if (alive && language != null) _end();
  });

  @override
  void reset() => isolate.add(() {
    reset_.addAll(_utterance ?? const []);
    _utterance = null;
  });

  @override
  void freeUnused({required bool listening}) => isolate.add(() {
    if (listening) return;
    lost.addAll(_utterance ?? const []);
    _utterance = null;
    language = null;
  });

  /// Recognition failed once; the isolate goes on.
  void fail() => _emit(const ListenError('Recognition failed: bad tensor'));

  /// The isolate dies, as an uncaught error ends it.
  void die() {
    if (!alive || disposed) return;
    const message = 'Null check operator used on a null value';
    alive = false;
    lost.addAll(_utterance ?? const []);
    _utterance = null;
    for (final reply in List.of(_replies)) {
      reply.completeError(const WorkerDied(message));
    }
    _replies.clear();
    _events.add(const ListenDied(message));
  }

  @override
  Future<void> dispose() async {
    if (disposed) return;
    if (alive) {
      try {
        await isolate(() {}).timeout(const Duration(seconds: 5));
      } on TimeoutException {
        // Killed.
      }
      if (disposed) return;
    }
    disposed = true;
    lost.addAll(_utterance ?? const []);
    _utterance = null;
    for (final reply in List.of(_replies)) {
      reply.completeError(StateError('Worker is disposed'));
    }
    _replies.clear();
    unawaited(_events.close());
    if (neverEnds) await Completer<void>().future;
  }
}

/// A translation and speech isolate; [step] does its next piece of work.
class SimulatedSpeak implements SpeakEngine {
  final StreamController<SpeakEvent> _events = StreamController(sync: true);
  final Queue<SpeakRequest> _queue = Queue();
  final Set<int> _cancelled = {};
  final Set<int> _pending = {};
  int _sentence = 0;
  bool _translated = false;

  /// Whether the next requests fail.
  bool fails = false;
  bool alive = true;
  bool disposed = false;
  final List<SpeakRequest> requests = [];

  bool get idle => _queue.isEmpty || !alive || disposed;

  @override
  Stream<SpeakEvent> get events => _events.stream;

  @override
  void request(SpeakRequest r) {
    if (disposed) return;
    requests.add(r);
    _pending.add(r.id);
    _queue.add(r);
  }

  @override
  void cancel(int id) {
    if (_pending.contains(id)) _cancelled.add(id);
  }

  @override
  void setBudget(int bytes) {}

  @override
  void freeUnused({SpeakDirection? keep}) {}

  @override
  Future<void> preload(
    String from,
    String to, {
    bool voice = true,
    VoiceGender gender = VoiceGender.female,
  }) async {
    if (disposed) throw StateError('Worker is disposed');
    if (!alive) throw const WorkerDied('gone');
    if (fails) throw StateError('No such file');
  }

  /// Translates the next sentence, or speaks it: three a request at most.
  void step() {
    if (idle) return;
    final r = _queue.first;
    if (_cancelled.contains(r.id)) {
      _finish(r, SpeakDone(requestId: r.id, cancelled: true));
    } else if (fails) {
      _finish(r, SpeakError(requestId: r.id, message: 'bad tensor'));
    } else if (_sentence > r.id % 3) {
      _finish(r, SpeakDone(requestId: r.id));
    } else if (!_translated) {
      _events.add(
        SpeakSentence(
          requestId: r.id,
          index: _sentence,
          source: r.text,
          translation: '<${r.text}> $_sentence',
        ),
      );
      if (r.speak) {
        _translated = true;
      } else {
        _sentence++;
      }
    } else {
      _events.add(
        SpeakAudio(
          requestId: r.id,
          index: _sentence,
          samples: Float32List(4),
          sampleRate: 22050,
        ),
      );
      _translated = false;
      _sentence++;
    }
  }

  void _finish(SpeakRequest r, SpeakEvent event) {
    _queue.removeFirst();
    _cancelled.remove(r.id);
    _pending.remove(r.id);
    _sentence = 0;
    _translated = false;
    _events.add(event);
  }

  void die() {
    if (!alive || disposed) return;
    alive = false;
    _events.add(const SpeakError(requestId: -1, message: 'Stack overflow'));
  }

  @override
  Future<void> dispose() async {
    if (disposed) return;
    disposed = true;
    unawaited(_events.close());
  }
}

/// The other phone: it answers what it is sent when [answer] is called.
class SimulatedPartner implements PartnerLink {
  @override
  String partnerName = 'Galaxy A14';

  @override
  String partnerLanguage = 'es';

  final StreamController<PartnerEvent> _events = StreamController.broadcast();
  final Queue<int> _unanswered = Queue();

  /// This phone's finals and what the other phone was told about its own.
  final List<String> finals = [];
  final Map<int, String> heard = {};
  int _utterance = 0;

  bool get listened => _events.hasListener;

  /// Whether it still has something to answer.
  bool get waits => _unanswered.isNotEmpty;

  void emit(PartnerEvent event) => _events.add(event);

  /// The other person says something; returns the number of the utterance.
  int say(String text) {
    final utterance = _utterance++;
    emit(PartnerFinal(utterance, text, language: partnerLanguage, level: -20));
    return utterance;
  }

  /// Answers the oldest utterance of this phone's person.
  bool answer({bool failed = false, bool dropped = false}) {
    if (_unanswered.isEmpty) return false;
    emit(
      PartnerHeard(
        _unanswered.removeFirst(),
        translation: 'vale',
        done: !failed && !dropped,
        failed: failed,
        dropped: dropped,
      ),
    );
    return true;
  }

  @override
  Stream<PartnerEvent> get events => _events.stream;

  @override
  void sendLanguage(String language) {}

  @override
  void sendSpeech({required bool talking, double? level}) {}

  @override
  void sendAloud({required bool playing}) => aloud = playing;

  /// Whether this phone last said it plays aloud.
  bool aloud = false;

  @override
  void sendPartial(int utterance, String text, {double? level}) {}

  @override
  void sendFinal(
    int utterance,
    String text, {
    required String language,
    required double level,
    required Duration duration,
  }) {
    finals.add(text);
    _unanswered.add(utterance);
  }

  @override
  void sendHeard(
    int utterance, {
    String translation = '',
    bool done = false,
    bool failed = false,
    bool dropped = false,
  }) {
    if (done) heard[utterance] = 'done';
    if (failed) heard[utterance] = 'failed';
    if (dropped) heard[utterance] = 'dropped';
  }
}

/// Settings in memory.
class MemorySettings extends SettingsStore {
  MemorySettings([this._value = const AppSettings()]) : super('/nonexistent');

  AppSettings _value;

  @override
  AppSettings get value => _value;

  @override
  Future<void> load() async {}

  @override
  Future<void> update(AppSettings settings) async {
    if (settings == _value) return;
    _value = settings;
    notifyListeners();
  }
}

/// Packs that are all installed, but those of [missingLanguage].
class MemoryPacks extends PackStore {
  MemoryPacks() : super('/nonexistent');

  /// A language whose recognizer is not installed.
  String? missingLanguage;

  @override
  Future<void> load() async {}

  @override
  bool isInstalled(String id) {
    final language = missingLanguage;
    return language == null ||
        id != Catalog.recognizerFor(language, useNemotron: false).packId;
  }
}

/// A phone with one conversation on it, made of the parts above.
class SimulatedPhone {
  SimulatedPhone() {
    time.run(() {
      audio = SimulatedAudio();
      controller = ConversationController(
        settings: settings,
        packs: packs,
        audio: audio,
        clock: () => time.now,
        listenFactory: (options) => listenFactory(() {
          if (factoryFails) throw StateError('Failed to load sherpa-onnx');
          final engine = SimulatedListen();
          listens.add(engine);
          return engine;
        }),
        speakFactory: () => speakFactory(() {
          if (factoryFails) throw StateError('Failed to load sherpa-onnx');
          final engine = SimulatedSpeak();
          speaks.add(engine);
          return engine;
        }),
      )..addListener(_remember);
      // As the app does when it opens.
      controller.loadModelsAhead();
    });
  }

  final VirtualTime time = VirtualTime();
  final MemorySettings settings = MemorySettings();
  final MemoryPacks packs = MemoryPacks();
  late final SimulatedAudio audio;
  late final ConversationController controller;
  final Lane listenFactory = Lane();
  final Lane speakFactory = Lane();

  /// Every engine that was started, the last one last.
  final List<SimulatedListen> listens = [];
  final List<SimulatedSpeak> speaks = [];
  SimulatedPartner? partner;
  bool factoryFails = false;

  /// Every text that was ever shown as a turn.
  final Set<String> shown = {};

  void _remember() {
    for (final turn in controller.turns) {
      shown.add(turn.source);
    }
  }

  SimulatedListen? get listen => listens.where((l) => !l.disposed).lastOrNull;
  SimulatedSpeak? get speak => speaks.where((s) => !s.disposed).lastOrNull;

  /// Whether nothing is waiting for a slow part of the phone.
  bool get quiet =>
      audio.platform.idle &&
      audio.permissionDialog.idle &&
      listenFactory.idle &&
      speakFactory.idle &&
      listens.every((l) => l.disposed || l.isolate.idle);

  /// Another phone to link to; the last one is [partner].
  SimulatedPartner newPartner() {
    final other = time.run(SimulatedPartner.new);
    return partner = other;
  }

  /// Runs [action] on this phone and lets what follows happen.
  Future<void> act(FutureOr<void> Function() action) async {
    time.run(() {
      final done = action();
      if (done is Future<void>) unawaited(done);
    });
    await time.settle();
  }

  /// Everything works again and what was asked is done: nothing is held,
  /// the engines finish, the clips end, the timers run out.
  Future<void> comeToRest() async {
    audio
      ..startFails = false
      ..playFails = false
      ..permission = true;
    packs.missingLanguage = null;
    factoryFails = false;
    for (var round = 0; round < 1000; round++) {
      time.run(() {
        audio.platform.release();
        audio.permissionDialog.release();
        listenFactory.release();
        speakFactory.release();
        for (final engine in listens) {
          engine
            ..languageFails = false
            ..isolate.release();
        }
      });
      await time.settle();
      time.run(audio.callEnds);
      await time.settle();
      final speak = this.speak;
      speak?.fails = false;
      final answered = time.run(() {
        // Whoever talks stops.
        audio
          ..hear(silentFrame())
          ..finishClip();
        speak?.step();
        return partner?.answer() ?? false;
      });
      await time.settle();
      final working =
          !(this.speak?.idle ?? true) ||
          audio.clip != null ||
          (partner?.waits ?? false);
      if (!working && !answered && quiet && !controller.hearing) break;
      if (round == 999) throw StateError('It never came to rest');
    }
    await time.advance(const Duration(seconds: 90));
  }
}
