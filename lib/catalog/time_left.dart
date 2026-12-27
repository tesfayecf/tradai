/// How long a download of packs still takes, from how fast it goes.
library;

/// Measures how fast a count of bytes grows, over the last seconds only.
class RateMeter {
  static const _window = Duration(seconds: 10);
  static const _least = Duration(seconds: 3);

  final List<({Duration at, int bytes})> _samples = [];

  /// Notes that [bytes] were done at the time [at].
  void add(int bytes, Duration at) {
    // A file that began again, or another one.
    if (_samples.isNotEmpty && bytes < _samples.last.bytes) _samples.clear();
    _samples.add((at: at, bytes: bytes));
    while (_samples.length > 2 && at - _samples[1].at >= _window) {
      _samples.removeAt(0);
    }
  }

  /// Forgets what was measured, as after a wait.
  void reset() => _samples.clear();

  /// Bytes per second, or null when that is not known yet.
  double? get rate {
    if (_samples.length < 2) return null;
    final time = _samples.last.at - _samples.first.at;
    final bytes = _samples.last.bytes - _samples.first.bytes;
    if (time < _least || bytes <= 0) return null;
    return bytes / time.inMicroseconds * Duration.microsecondsPerSecond;
  }
}

/// Estimates the time a download of packs still takes. Bytes that arrive and
/// bytes that are unpacked each have a speed of their own.
class TimeLeft {
  /// The speed of unpacking until one was measured, in bytes of the unpacked
  /// archive per second. An estimate: a server's processor core did 4.3 MB/s,
  /// taken as three times as fast as a budget phone's.
  static const double unpackingRate = 1.4e6;

  final RateMeter _download = RateMeter();
  final RateMeter _unpack = RateMeter();
  double? _downloadRate;
  double _unpackRate = unpackingRate;

  /// Notes [bytes] downloaded at the time [at].
  void downloaded(int bytes, Duration at) {
    _unpack.reset();
    _download.add(bytes, at);
    _downloadRate = _download.rate ?? _downloadRate;
  }

  /// Notes [bytes] unpacked at the time [at].
  void unpacked(int bytes, Duration at) {
    _download.reset();
    _unpack.add(bytes, at);
    _unpackRate = _unpack.rate ?? _unpackRate;
  }

  /// Notes that nothing happens for a while.
  void waiting() {
    _download.reset();
    _unpack.reset();
  }

  /// The time [download] bytes to fetch and [unpack] bytes to unpack take, or
  /// null while the speed of the connection is not known.
  Duration? estimate({required int download, required int unpack}) {
    final rate = _downloadRate;
    if (download > 0 && rate == null) return null;
    final seconds =
        (download > 0 ? download / rate! : 0) + unpack / _unpackRate;
    return Duration(seconds: seconds.ceil());
  }
}
