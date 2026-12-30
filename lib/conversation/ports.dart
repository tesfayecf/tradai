/// The interfaces the conversation controller depends on.
///
/// They are implemented by the platform bridge and the isolate workers in the
/// app, and by fakes in tests.
library;

import 'dart:typed_data';

import '../catalog/catalog.dart' show VoiceGender;
import '../pipeline/listen_worker.dart';
import '../pipeline/speak_worker.dart';

/// Where the app's speech is heard.
class AudioRoute {
  /// Creates the route.
  const AudioRoute({required this.headphones, this.name = ''});

  /// Whether headphones (wired, USB, Bluetooth or a hearing aid) are
  /// connected, so only the wearer hears the app.
  final bool headphones;

  /// The headphones' name, empty when unknown or without headphones.
  final String name;
}

/// Whose the phone's sound is.
enum AudioFocus {
  /// This app's.
  held,

  /// Somebody else's for a while (a call, an alarm, a navigation voice);
  /// [held] follows when that is over.
  paused,

  /// Somebody else's (music, a video). It does not come back by itself.
  lost,
}

/// Microphone capture, playback and screen control of the platform.
abstract interface class AudioPort {
  /// Asks for the microphone permission; true when it is granted.
  Future<bool> ensureMicPermission();

  /// After [ensureMicPermission] was false: whether the phone asks no more,
  /// so that only its settings can change it.
  Future<bool> microphoneRefusedForGood();

  /// Opens this app's page in the phone's settings.
  Future<void> openAppSettings();

  /// The phone runs out of memory: whatever can be loaded again should go.
  Stream<void> get lowMemory;

  /// Frames of 16 kHz mono audio while capture runs.
  ///
  /// Every new listener starts a new native subscription, so listen once per
  /// capture session and cancel the subscription when capture stops.
  Stream<Float32List> get micFrames;

  /// Starts capturing.
  Future<void> startCapture();

  /// Stops capturing.
  Future<void> stopCapture();

  /// Gives the microphone back for a while. [startCapture] goes on, also
  /// when the app is in the background by then, where a capture that was
  /// stopped could not start.
  Future<void> pauseCapture();

  /// Asks for the phone's sound, for as long as a conversation lasts. Music
  /// that plays is paused until [abandonFocus].
  Future<AudioFocus> requestFocus();

  /// Gives the phone's sound back.
  Future<void> abandonFocus();

  /// Who has the sound, whenever that changes after a request. Listen once;
  /// every listener starts a new native subscription.
  Stream<AudioFocus> get focusChanges;

  /// Plays [samples] at [sampleRate] hertz; completes when the clip ended.
  /// Returns false when playback was stopped before the end.
  Future<bool> play(Float32List samples, int sampleRate);

  /// Stops the clip being played.
  Future<void> stopPlayback();

  /// Keeps the screen on while [on] is true.
  Future<void> setKeepScreenOn(bool on);

  /// The audio output while listened to: the current one first, then each
  /// change. Listen once; every listener starts a new native subscription.
  Stream<AudioRoute> get routes;

  /// With [on], capture keeps going while a clip plays (only with
  /// headphones: otherwise the microphone would hear the translation), and
  /// a clip is stopped when the headphones go away.
  Future<void> setFullDuplex(bool on);
}

/// Voice activity detection and recognition.
abstract interface class ListenEngine {
  /// Speech, caption and final-text events.
  Stream<ListenEvent> get events;

  /// Loads the recognizer for [language]; completes when ready to listen.
  Future<void> setLanguage(String language);

  /// Automatic mode: listens to speech in any of [languages] and finds out
  /// which one each utterance is in; completes when ready to listen.
  Future<void> setLanguages(List<String> languages);

  /// Loads the recognizers of [languages] ahead, as far as they fit beside
  /// the one in use. Audio waits meanwhile.
  Future<void> loadAhead(List<String> languages);

  /// Sets the memory the loaded recognizers may take, from the next load on.
  void setBudget(int bytes);

  /// Frees the recognizers that are not in use; without [listening], all.
  void freeUnused({required bool listening});

  /// Feeds one microphone frame.
  void feed(Float32List frame);

  /// Ends the utterance in progress so its words are finalized.
  void flush();

  /// Drops the utterance in progress and all detector state.
  void reset();

  /// Frees the models.
  Future<void> dispose();
}

/// Translation and speech synthesis.
abstract interface class SpeakEngine {
  /// Progress and result events of all requests.
  Stream<SpeakEvent> get events;

  /// Queues [r] behind the requests already made.
  void request(SpeakRequest r);

  /// Cancels the request [id].
  void cancel(int id);

  /// Sets the memory the loaded translators and voices may take, from the
  /// next load on.
  void setBudget(int bytes);

  /// Frees the translators and voices that are not in use: all but those of
  /// [keep].
  void freeUnused({SpeakDirection? keep});

  /// Loads what is needed to speak [from] to [to] ahead of the first request;
  /// without [voice] only the translation, for a muted language.
  Future<void> preload(
    String from,
    String to, {
    bool voice = true,
    VoiceGender gender = VoiceGender.female,
  });

  /// Frees the models.
  Future<void> dispose();
}
