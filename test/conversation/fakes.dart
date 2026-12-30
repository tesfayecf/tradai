import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:tradai/catalog/catalog.dart';
import 'package:tradai/catalog/pack_store.dart';
import 'package:tradai/conversation/partner.dart';
import 'package:tradai/conversation/ports.dart';
import 'package:tradai/core/storage/settings_store.dart';
import 'package:tradai/pipeline/listen_worker.dart';
import 'package:tradai/pipeline/speak_worker.dart';

/// Lets queued microtasks and zero-delay events run.
Future<void> settle() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

class FakeAudio implements AudioPort {
  bool permission = true;
  int startCalls = 0;
  int stopCalls = 0;
  int stopPlaybackCalls = 0;
  final List<bool> keepScreenOn = [];
  int frameListens = 0;
  int frameCancels = 0;
  final List<Completer<bool>> plays = [];
  final List<int> playedLengths = [];

  late final StreamController<Float32List> frames =
      StreamController<Float32List>.broadcast(
        onListen: () => frameListens++,
        onCancel: () => frameCancels++,
      );

  @override
  Future<bool> ensureMicPermission() async => permission;

  /// Whether the phone asks no more for the microphone.
  bool refusedForGood = false;
  int settingsOpened = 0;

  @override
  Future<bool> microphoneRefusedForGood() async => refusedForGood;

  @override
  Future<void> openAppSettings() async => settingsOpened++;

  final StreamController<void> memory = StreamController<void>.broadcast();

  @override
  Stream<void> get lowMemory => memory.stream;

  @override
  Stream<Float32List> get micFrames => frames.stream;

  @override
  Future<void> startCapture() async => startCalls++;

  @override
  Future<void> stopCapture() async => stopCalls++;

  @override
  Future<void> pauseCapture() async => pauseCalls++;
  int pauseCalls = 0;

  @override
  Future<AudioFocus> requestFocus() async => AudioFocus.held;

  @override
  Future<void> abandonFocus() async {}

  @override
  Stream<AudioFocus> get focusChanges => focus.stream;

  final StreamController<AudioFocus> focus =
      StreamController<AudioFocus>.broadcast();

  @override
  Future<bool> play(Float32List samples, int sampleRate) {
    playedLengths.add(samples.length);
    final completer = Completer<bool>();
    plays.add(completer);
    return completer.future;
  }

  @override
  Future<void> stopPlayback() async {
    stopPlaybackCalls++;
    for (final play in plays) {
      if (!play.isCompleted) play.complete(false);
    }
  }

  @override
  Future<void> setKeepScreenOn(bool on) async => keepScreenOn.add(on);

  /// The audio output; [setRoute] changes it.
  AudioRoute route = const AudioRoute(headphones: false);
  final List<bool> fullDuplex = [];
  late final StreamController<AudioRoute> _routes =
      StreamController<AudioRoute>.broadcast();

  @override
  Stream<AudioRoute> get routes async* {
    yield route;
    yield* _routes.stream;
  }

  void setRoute(AudioRoute value) {
    route = value;
    _routes.add(value);
  }

  @override
  Future<void> setFullDuplex(bool on) async => fullDuplex.add(on);
}

/// The partner's phone, as a log of what was sent to it.
class FakePartner implements PartnerLink {
  FakePartner({this.partnerName = 'Galaxy A14', this.partnerLanguage = 'es'});

  @override
  String partnerName;

  @override
  String partnerLanguage;

  final StreamController<PartnerEvent> controller =
      StreamController<PartnerEvent>.broadcast();

  /// What this phone sent, one line per message.
  final List<String> sent = [];

  void emit(PartnerEvent event) => controller.add(event);

  @override
  Stream<PartnerEvent> get events => controller.stream;

  @override
  void sendLanguage(String language) => sent.add('language $language');

  /// How many times this phone said its person talks, the reports every
  /// second included.
  int talkingReports = 0;

  @override
  void sendSpeech({required bool talking, double? level}) {
    if (talking) talkingReports++;
    // A person who still talks is reported every second: logged once.
    if (talking && sent.isNotEmpty && sent.last == 'speech true') return;
    sent.add('speech $talking');
  }

  @override
  void sendAloud({required bool playing}) => sent.add('aloud $playing');

  @override
  void sendPartial(int utterance, String text, {double? level}) =>
      sent.add('partial $utterance $text');

  @override
  void sendFinal(
    int utterance,
    String text, {
    required String language,
    required double level,
    required Duration duration,
  }) => sent.add('final $utterance $text ($language)');

  @override
  void sendHeard(
    int utterance, {
    String translation = '',
    bool done = false,
    bool failed = false,
    bool dropped = false,
  }) => sent.add(
    [
      'heard $utterance $translation',
      if (done) 'done',
      if (failed) 'failed',
      if (dropped) 'dropped',
    ].join(' ').trim(),
  );
}

class FakeListen implements ListenEngine {
  final StreamController<ListenEvent> controller =
      StreamController<ListenEvent>.broadcast();
  final List<String> log = [];
  final List<Float32List> fed = [];
  Completer<void>? languageGate;
  Object? languageError;
  bool disposed = false;

  @override
  Stream<ListenEvent> get events => controller.stream;

  @override
  Future<void> setLanguage(String language) async {
    log.add('setLanguage:$language');
    await languageGate?.future;
    final error = languageError;
    if (error != null) throw error;
  }

  @override
  Future<void> setLanguages(List<String> languages) =>
      setLanguage(languages.join('+'));

  @override
  Future<void> loadAhead(List<String> languages) async {
    log.add('loadAhead:${languages.join('+')}');
    final error = languageError;
    if (error != null) throw error;
  }

  @override
  void setBudget(int bytes) => log.add('setBudget:$bytes');

  @override
  void freeUnused({required bool listening}) =>
      log.add(listening ? 'freeUnused' : 'freeAll');

  @override
  void feed(Float32List frame) => fed.add(frame);

  @override
  void flush() => log.add('flush');

  @override
  void reset() => log.add('reset');

  @override
  Future<void> dispose() async {
    disposed = true;
    log.add('dispose');
  }

  int count(String entry) => log.where((e) => e == entry).length;
}

class FakeSpeak implements SpeakEngine {
  final StreamController<SpeakEvent> controller =
      StreamController<SpeakEvent>.broadcast();
  final List<SpeakRequest> requests = [];
  final List<int> cancelled = [];
  final List<String> preloads = [];
  final List<int> budgets = [];
  bool disposed = false;

  @override
  Stream<SpeakEvent> get events => controller.stream;

  @override
  void request(SpeakRequest r) => requests.add(r);

  @override
  void cancel(int id) => cancelled.add(id);

  @override
  void setBudget(int bytes) => budgets.add(bytes);

  /// What was kept each time the unused models were freed.
  final List<SpeakDirection?> kept = [];

  @override
  void freeUnused({SpeakDirection? keep}) => kept.add(keep);

  @override
  Future<void> preload(
    String from,
    String to, {
    bool voice = true,
    VoiceGender gender = VoiceGender.female,
  }) async => preloads.add(
    voice
        ? (gender == VoiceGender.female ? '$from>$to' : '$from>$to (male)')
        : '$from>$to (no voice)',
  );

  @override
  Future<void> dispose() async => disposed = true;

  void sentence(int id, int index, String source, String translation) =>
      controller.add(
        SpeakSentence(
          requestId: id,
          index: index,
          source: source,
          translation: translation,
        ),
      );

  void audio(int id, int index, [int length = 4]) => controller.add(
    SpeakAudio(
      requestId: id,
      index: index,
      samples: Float32List(length),
      sampleRate: 22050,
    ),
  );

  void done(int id, {bool cancelled = false}) =>
      controller.add(SpeakDone(requestId: id, cancelled: cancelled));

  void error(int id, String message) =>
      controller.add(SpeakError(requestId: id, message: message));
}

/// Marks the packs of [languages] as installed in [packsDir] and loads them.
///
/// Single-file sources are created as empty (sparse) files of the catalog
/// size, which is what [PackInstaller.isInstalled] checks.
Future<PackStore> installedPackStore(
  String packsDir, {
  List<String> languages = const ['es', 'en'],
  bool useNemotron = false,
}) async {
  // Both genders, so a test can choose either voice.
  final packs = {
    for (final gender in VoiceGender.values)
      for (final pack in Catalog.requiredPacks(
        languages[0],
        languages[1],
        useNemotron: useNemotron,
        gender: gender,
      ))
        pack.id: pack,
    // The automatic mode's.
    languageIdPackId: Catalog.pack(languageIdPackId),
  }.values;
  for (final pack in packs) {
    final dir = Directory('$packsDir/${pack.id}')..createSync(recursive: true);
    for (final source in pack.sources) {
      if (source case FileSource(:final path, :final bytes)) {
        final file = File('${dir.path}/$path')..createSync(recursive: true);
        file.openSync(mode: FileMode.write)
          ..truncateSync(bytes)
          ..closeSync();
      }
    }
    File('${dir.path}/.installed').writeAsStringSync('');
  }
  final store = PackStore(packsDir);
  await store.load();
  return store;
}

Future<SettingsStore> settingsStoreIn(String dir) async {
  final store = SettingsStore(dir);
  await store.load();
  return store;
}
