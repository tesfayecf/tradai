// Time a test moves by hand, for code that runs thousands of times in a few
// seconds.
import 'dart:async';

/// A zone whose timers run on a clock the test moves. Microtasks stay real,
/// so futures and streams behave as in the app; [settle] waits for them.
///
/// Errors nobody handled are kept in [errors] instead of failing the test.
class VirtualTime {
  /// Creates the zone, with the clock at 2026.
  VirtualTime();

  DateTime _now = DateTime(2026);
  int _order = 0;
  final List<_Timer> _timers = [];

  /// The errors that nothing handled.
  final List<(Object, StackTrace)> errors = [];

  /// The time.
  DateTime get now => _now;

  /// How many timers are waiting.
  int get pendingTimers => _timers.length;

  late final Zone _zone = Zone.current.fork(
    specification: ZoneSpecification(
      createTimer: (self, parent, zone, duration, callback) =>
          _add(duration, null, (_) => zone.runGuarded(callback)),
      createPeriodicTimer: (self, parent, zone, period, callback) => _add(
        period,
        period,
        (timer) => zone.runUnaryGuarded(callback, timer),
      ),
      handleUncaughtError: (self, parent, zone, error, stack) =>
          errors.add((error, stack)),
    ),
  );

  /// Runs [body] in the zone.
  T run<T>(T Function() body) => _zone.run(body);

  _Timer _add(Duration delay, Duration? period, void Function(Timer) fire) {
    final timer = _Timer(
      this,
      _now.add(delay.isNegative ? Duration.zero : delay),
      _order++,
      period,
      fire,
    );
    _timers.add(timer);
    return timer;
  }

  /// Lets everything that is ready run: microtasks and the timers that are
  /// due.
  Future<void> settle() => advance(Duration.zero);

  /// Moves the clock by [duration], running the timers on the way in order.
  Future<void> advance(Duration duration) async {
    final end = _now.add(duration);
    while (true) {
      // A real turn of the event loop: every microtask runs before it.
      await Future<void>.delayed(Duration.zero);
      _Timer? next;
      for (final timer in _timers) {
        if (timer.at.isAfter(end)) continue;
        if (next == null ||
            timer.at.isBefore(next.at) ||
            (timer.at == next.at && timer.order < next.order)) {
          next = timer;
        }
      }
      if (next == null) break;
      if (next.at.isAfter(_now)) _now = next.at;
      next.fire();
    }
    _now = end;
  }
}

class _Timer implements Timer {
  _Timer(this._time, this.at, this.order, this._period, this._callback);

  final VirtualTime _time;
  DateTime at;
  final int order;
  final Duration? _period;
  final void Function(Timer) _callback;

  @override
  int tick = 0;

  @override
  bool get isActive => _time._timers.contains(this);

  @override
  void cancel() => _time._timers.remove(this);

  void fire() {
    tick++;
    final period = _period;
    if (period == null) {
      cancel();
    } else {
      at = at.add(
        period == Duration.zero ? const Duration(microseconds: 1) : period,
      );
    }
    _callback(this);
  }
}
