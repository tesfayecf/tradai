/// Telling a person's own voice from the partner's voice overheard by the
/// wrong phone.
library;

/// When one phone heard speech: from [start] to [end] (open while null), at
/// [level] dBFS (the loudness of the speech, known once some was measured).
class SpeechWindow {
  /// Creates a window that is open until [end] is set.
  SpeechWindow(this.start, {this.end, this.level});

  /// When the speech started.
  final DateTime start;

  /// When it ended; null while it goes on.
  DateTime? end;

  /// How loud it was, in dBFS.
  double? level;

  Duration _length(DateTime now) => (end ?? now).difference(start);
}

/// Two phones a metre apart both hear whoever talks: the talker's own phone
/// loudly, the other phone a good deal quieter. Without care each phone
/// would also recognize and send the other person's words, which would then
/// be translated back to them.
///
/// Each phone keeps when it heard speech and how loud ([local]), and when
/// the other phone did and how loud, as that phone reported ([remote]).
/// Speech that overlaps the other phone's speech for at least [minOverlap]
/// of its length, while the other phone heard it at least [margin] dB louder,
/// is the other person's voice: it is ignored. Both phones apply the same
/// rule to the same numbers, so they agree on which copy is real; when both
/// people talk at once, each phone hears its own person louder and both
/// copies are kept.
class CrossTalkGuard {
  /// Creates the guard.
  CrossTalkGuard({
    this.margin = 8,
    this.minOverlap = 0.5,
    this.memory = const Duration(seconds: 30),
  });

  /// How much louder, in dB, the other phone must have heard the same
  /// speech.
  final double margin;

  /// The share of an utterance that must overlap the other phone's speech.
  final double minOverlap;

  /// How long windows are kept.
  final Duration memory;

  /// This phone's speech.
  final List<SpeechWindow> local = [];

  /// The partner's speech, as their phone reported it.
  final List<SpeechWindow> remote = [];

  /// When the partner's phone played a translation through its
  /// loudspeaker.
  final List<SpeechWindow> aloud = [];

  /// The local window that is still open.
  SpeechWindow? get openLocal => _open(local);

  /// The remote window that is still open.
  SpeechWindow? get openRemote => _open(remote);

  static SpeechWindow? _open(List<SpeechWindow> windows) =>
      windows.isNotEmpty && windows.last.end == null ? windows.last : null;

  /// This phone started hearing speech at [at].
  SpeechWindow localStarted(DateTime at) => _start(local, at, null);

  /// The partner started talking at [at] (as far as this phone can tell),
  /// at [level] when known.
  SpeechWindow remoteStarted(DateTime at, {double? level}) =>
      _start(remote, at, level);

  /// The partner talks on; their phone now measures the utterance at
  /// [level].
  void remoteLevel(DateTime at, double level) {
    (openRemote ?? remoteStarted(at)).level = level;
  }

  /// The partner's utterance of [length] ended at [at], at [level].
  ///
  /// Returns its window: the open one, or one of [length] when the start
  /// was not reported.
  SpeechWindow remoteEnded(DateTime at, {Duration? length, double? level}) {
    var window = openRemote;
    if (window == null) {
      window = SpeechWindow(at.subtract(length ?? Duration.zero));
      remote.add(window);
    }
    window.end = at;
    if (level != null) window.level = level;
    _trim(remote, at);
    return window;
  }

  /// The partner stopped talking without an utterance (noise, or nothing
  /// recognized).
  void remoteStopped(DateTime at) => openRemote?.end = at;

  /// The partner's phone started playing aloud at [at].
  void aloudStarted(DateTime at) {
    if (_open(aloud) == null) _start(aloud, at, null);
  }

  /// The partner's phone stopped playing aloud at [at].
  void aloudStopped(DateTime at) => _open(aloud)?.end = at;

  SpeechWindow _start(List<SpeechWindow> windows, DateTime at, double? level) {
    _open(windows)?.end = at;
    final window = SpeechWindow(at, level: level);
    windows.add(window);
    _trim(windows, at);
    return window;
  }

  void _trim(List<SpeechWindow> windows, DateTime now) {
    windows.removeWhere(
      (w) => w.end != null && now.difference(w.end!) > memory,
    );
  }

  /// Whether [utterance], heard by this phone, is the partner's voice, or
  /// the partner's phone playing aloud.
  bool overheardHere(SpeechWindow utterance, DateTime now) =>
      _overheard(utterance, remote, now) ||
      _overheard(utterance, aloud, now, anyLevel: true);

  /// Whether [utterance], reported by the partner's phone, is this phone's
  /// person overheard by it.
  bool overheardThere(SpeechWindow utterance, DateTime now) =>
      _overheard(utterance, local, now);

  bool _overheard(
    SpeechWindow utterance,
    List<SpeechWindow> others,
    DateTime now, {
    bool anyLevel = false,
  }) {
    final level = utterance.level;
    if (level == null && !anyLevel) return false;
    // Zero just after the speech started: then the other phone's speech
    // must cover that moment.
    final length = utterance._length(now);
    final utteranceEnd = utterance.end ?? now;
    for (final other in others) {
      if (!anyLevel) {
        final otherLevel = other.level;
        if (otherLevel == null || otherLevel - level! < margin) continue;
      }
      final start = other.start.isAfter(utterance.start)
          ? other.start
          : utterance.start;
      final otherEnd = other.end ?? now;
      final end = otherEnd.isBefore(utteranceEnd) ? otherEnd : utteranceEnd;
      final overlap = end.difference(start);
      if (overlap >= Duration.zero &&
          overlap.inMicroseconds >= minOverlap * length.inMicroseconds) {
        return true;
      }
    }
    return false;
  }
}

/// The loudness of an utterance from the levels of its 100 ms frames: the
/// mean of the louder half, so pauses between words do not lower it.
class UtteranceLevel {
  final List<double> _frames = [];

  /// Adds a frame's RMS level in dBFS.
  void add(double db) => _frames.add(db);

  /// Forgets the frames.
  void clear() => _frames.clear();

  /// How many frames were added.
  int get length => _frames.length;

  /// Whether no frame was added.
  bool get isEmpty => _frames.isEmpty;

  /// The level in dBFS; -120 without frames.
  double get value {
    if (_frames.isEmpty) return -120;
    final sorted = List.of(_frames)..sort((a, b) => b.compareTo(a));
    final top = sorted.sublist(0, (sorted.length + 1) ~/ 2);
    return top.reduce((a, b) => a + b) / top.length;
  }
}
