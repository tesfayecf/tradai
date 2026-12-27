/// One encrypted connection to the other phone, over TCP on the local
/// network.
library;

import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'frames.dart';
import 'handshake.dart';

/// The time limits of a connection.
class LinkTimeouts {
  /// Creates the limits; tests shorten them.
  const LinkTimeouts({
    this.connect = const Duration(seconds: 4),
    this.handshake = const Duration(seconds: 8),
    this.ping = const Duration(seconds: 2),
    this.silence = const Duration(seconds: 8),
  });

  /// To open the TCP connection.
  final Duration connect;

  /// For each frame of the handshake.
  final Duration handshake;

  /// How often a connection says it is alive.
  final Duration ping;

  /// How long a connection may hear nothing before it counts as broken.
  final Duration silence;
}

/// How a connection ended.
enum LinkEnd {
  /// The other phone left.
  bye,

  /// The other person did not confirm the code.
  rejected,

  /// This phone closed it.
  local,

  /// The network connection closed or failed.
  closed,

  /// Nothing arrived for [LinkTimeouts.silence].
  timeout,

  /// The other phone sent something that is not the protocol.
  failed,
}

/// The connection ended before both people confirmed the code.
class LinkEndedException implements Exception {
  /// Creates the exception.
  const LinkEndedException(this.end);

  /// How it ended.
  final LinkEnd end;

  @override
  String toString() => switch (end) {
    LinkEnd.rejected => 'The other phone declined.',
    LinkEnd.bye || LinkEnd.local => 'The connection was cancelled.',
    LinkEnd.timeout => 'The other phone stopped answering.',
    LinkEnd.closed => 'The connection closed.',
    LinkEnd.failed => 'The other phone sent something unexpected.',
  };
}

/// Reads frames from a socket: one at a time during the handshake, then
/// all of them as they come.
class _FrameReader {
  _FrameReader(Socket socket) {
    _subscription = socket.listen(
      _onData,
      onError: (Object e) => _end(e),
      onDone: () => _end(null),
      cancelOnError: true,
    );
  }

  late final StreamSubscription<Uint8List> _subscription;
  final FrameDecoder _decoder = FrameDecoder();
  final Queue<Uint8List> _queue = Queue();
  Completer<Uint8List>? _waiting;
  void Function(Uint8List frame)? _onFrame;
  void Function()? _onEnd;
  bool _ended = false;
  Object? _error;

  void _onData(Uint8List data) {
    final List<Uint8List> frames;
    try {
      frames = _decoder.add(data);
    } on FormatException catch (e) {
      unawaited(_subscription.cancel());
      _end(e);
      return;
    }
    for (final frame in frames) {
      final onFrame = _onFrame;
      final waiting = _waiting;
      if (onFrame != null) {
        onFrame(frame);
      } else if (waiting != null) {
        _waiting = null;
        waiting.complete(frame);
      } else {
        _queue.add(frame);
      }
    }
  }

  void _end(Object? error) {
    if (_ended) return;
    _ended = true;
    _error = error;
    final waiting = _waiting;
    _waiting = null;
    waiting?.completeError(error ?? const SocketException('Connection closed'));
    _onEnd?.call();
  }

  /// The next frame of the handshake.
  Future<Uint8List> next(Duration timeout) {
    if (_queue.isNotEmpty) return Future.value(_queue.removeFirst());
    if (_ended) {
      return Future.error(_error ?? const SocketException('Connection closed'));
    }
    final waiting = _waiting = Completer<Uint8List>();
    return waiting.future.timeout(
      timeout,
      onTimeout: () {
        _waiting = null;
        throw TimeoutException('No answer from the other phone', timeout);
      },
    );
  }

  /// From now on, every frame goes to [onFrame], and [onEnd] is called once
  /// the socket ends.
  void deliver(void Function(Uint8List frame) onFrame, void Function() onEnd) {
    _onFrame = onFrame;
    _onEnd = onEnd;
    while (_queue.isNotEmpty && _onFrame != null) {
      onFrame(_queue.removeFirst());
    }
    if (_ended) onEnd();
  }

  void cancel() => unawaited(_subscription.cancel());
}

/// An encrypted connection to the other phone.
///
/// After the handshake both people compare [code]; once both called
/// [confirm], [messages] carries what the other phone sends. Pings keep it
/// alive; [ended] completes when it ends, however that happens.
class LinkConnection {
  LinkConnection._(
    this._socket,
    this._reader,
    this.peer,
    this.keys, {
    required this.initiator,
    required this.address,
    required this.port,
    required LinkTimeouts timeouts,
  }) : _channel = SecureChannel(keys),
       _timeouts = timeouts {
    _pinger = Timer.periodic(timeouts.ping, (_) => _tick());
    // May deliver frames that already arrived, or the end, at once.
    _reader.deliver(_onFrame, () => _finish(LinkEnd.closed));
  }

  /// Calls the phone at [host]:[port] as [me]. With [resume], the session of
  /// that ticket is resumed if the other phone still knows it.
  static Future<LinkConnection> dial(
    String host,
    int port, {
    required LinkIdentity me,
    ResumeTicket? resume,
    LinkTimeouts timeouts = const LinkTimeouts(),
    Random? random,
  }) async {
    final socket = await Socket.connect(host, port, timeout: timeouts.connect);
    _prepare(socket);
    final reader = _FrameReader(socket);
    try {
      final handshake = InitiatorHandshake(me, resume: resume, random: random);
      final hello = await reader.next(timeouts.handshake);
      socket.add(encodeFrame(handshake.onResponderHello(hello)));
      final key = await reader.next(timeouts.handshake);
      final (reveal, keys) = handshake.onKey(key);
      socket.add(encodeFrame(reveal));
      return LinkConnection._(
        socket,
        reader,
        handshake.peer,
        keys,
        initiator: true,
        address: host,
        port: port,
        timeouts: timeouts,
      );
    } on Object {
      reader.cancel();
      socket.destroy();
      rethrow;
    }
  }

  /// Answers a phone that called this one on [socket], as [me].
  ///
  /// [findResume] finds the ticket of a session the caller wants to resume.
  /// When [refuse] returns true for the caller, it is told this phone is
  /// busy and a [LinkBusyException] is thrown.
  static Future<LinkConnection> answer(
    Socket socket, {
    required LinkIdentity me,
    ResumeLookup? findResume,
    bool Function(LinkIdentity caller)? refuse,
    LinkTimeouts timeouts = const LinkTimeouts(),
    Random? random,
  }) async {
    _prepare(socket);
    final reader = _FrameReader(socket);
    try {
      final handshake = ResponderHandshake(
        me,
        findResume: findResume,
        random: random,
      );
      socket.add(encodeFrame(handshake.hello()));
      final hello = await reader.next(timeouts.handshake);
      final key = handshake.onInitiatorHello(hello);
      if (refuse?.call(handshake.peer) ?? false) {
        socket.add(encodeFrame(ResponderHandshake.busy()));
        await socket.flush().timeout(timeouts.handshake);
        throw const LinkBusyException();
      }
      socket.add(encodeFrame(key));
      final keys = handshake.onReveal(await reader.next(timeouts.handshake));
      return LinkConnection._(
        socket,
        reader,
        handshake.peer,
        keys,
        initiator: false,
        address: socket.remoteAddress.address,
        port: socket.remotePort,
        timeouts: timeouts,
      );
    } on Object {
      reader.cancel();
      socket.destroy();
      rethrow;
    }
  }

  /// Who answers at [host]:[port], without connecting to it; throws when
  /// it is not a Tradai phone or does not answer in [timeout].
  static Future<LinkIdentity> probe(
    String host,
    int port, {
    Duration timeout = const Duration(seconds: 2),
  }) async {
    final socket = await Socket.connect(host, port, timeout: timeout);
    _prepare(socket);
    final reader = _FrameReader(socket);
    try {
      return readResponderHello(await reader.next(timeout));
    } finally {
      reader.cancel();
      socket.destroy();
    }
  }

  static void _prepare(Socket socket) {
    socket.setOption(SocketOption.tcpNoDelay, true);
    // Write errors also end the read side; nothing to report twice.
    unawaited(socket.done.then<void>((_) {}, onError: (Object _) {}));
  }

  final Socket _socket;
  final _FrameReader _reader;
  final SecureChannel _channel;
  final LinkTimeouts _timeouts;

  /// Pings sent since something arrived. Counted, not timed: a phone that
  /// slept has not listened meanwhile, and what the other one sent is still
  /// waiting to be read.
  int _unheard = 0;
  late final Timer _pinger;

  /// The other phone.
  final LinkIdentity peer;

  /// The keys and the code of this connection.
  final SessionKeys keys;

  /// Whether this phone called the other one.
  final bool initiator;

  /// The other phone's address.
  final String address;

  /// The other phone's port (its listening port when this phone called).
  final int port;

  bool _confirmedHere = false;
  bool _confirmedThere = false;
  final Completer<void> _established = Completer<void>();
  final StreamController<Map<String, Object?>> _messages = StreamController();
  final Completer<LinkEnd> _ended = Completer<LinkEnd>();

  /// The six digits both people compare.
  String get code => keys.code;

  /// Whether an earlier session was resumed, so there is no code to
  /// compare: [confirm] at once.
  bool get resumed => keys.resumed;

  /// Whether both phones confirmed.
  bool get established => _established.isCompleted && !_ended.isCompleted;

  /// What the other phone sends once the connection is established.
  Stream<Map<String, Object?>> get messages => _messages.stream;

  /// Completes with how the connection ended.
  Future<LinkEnd> get ended => _ended.future;

  /// Confirms the code on this phone. Completes when the other phone has
  /// confirmed too; throws a [LinkEndedException] when the connection ends
  /// first (for example because the other person declined).
  Future<void> confirm() {
    if (!_confirmedHere && !_ended.isCompleted) {
      _confirmedHere = true;
      _sendJson({'t': 'confirm'});
      _checkEstablished();
    }
    return _established.future;
  }

  /// Declines the code: tells the other phone and closes.
  void reject() {
    if (_ended.isCompleted) return;
    _sendJson({'t': 'reject'});
    unawaited(_closeSocket(LinkEnd.local));
  }

  /// Sends [message] once the connection is established; dropped before
  /// and after.
  void send(Map<String, Object?> message) {
    if (!established) return;
    _sendJson(message);
  }

  /// Closes the connection; with [bye] the other phone learns this phone
  /// left on purpose, so it does not try to reconnect.
  Future<void> close({bool bye = true}) async {
    if (_ended.isCompleted) return;
    if (bye) _sendJson({'t': 'bye'});
    await _closeSocket(LinkEnd.local);
  }

  Future<void> _closeSocket(LinkEnd end) async {
    _finish(end);
    try {
      await _socket.flush().timeout(const Duration(seconds: 1));
    } on Object {
      // Closing anyway.
    }
    _socket.destroy();
  }

  void _sendJson(Map<String, Object?> message) {
    if (_ended.isCompleted) return;
    try {
      _socket.add(encodeFrame(_channel.seal(utf8.encode(jsonEncode(message)))));
    } on Object {
      _finish(LinkEnd.closed);
    }
  }

  void _checkEstablished() {
    if (_confirmedHere && _confirmedThere && !_established.isCompleted) {
      _established.complete();
    }
  }

  void _onFrame(Uint8List frame) {
    if (_ended.isCompleted) return;
    _unheard = 0;
    final Map<String, Object?> json;
    try {
      json = decodeJsonFrame(_channel.open(frame));
    } on LinkProtocolException {
      _finish(LinkEnd.failed);
      return;
    }
    switch (json['t']) {
      case 'ping':
        _sendJson({'t': 'pong'});
      case 'pong':
        break;
      case 'confirm':
        _confirmedThere = true;
        _checkEstablished();
      case 'reject':
        _finish(LinkEnd.rejected);
      case 'bye':
        _finish(LinkEnd.bye);
      default:
        if (_established.isCompleted) _messages.add(json);
    }
  }

  void _tick() {
    if (_timeouts.ping * ++_unheard > _timeouts.silence) {
      _finish(LinkEnd.timeout);
      return;
    }
    _sendJson({'t': 'ping'});
  }

  void _finish(LinkEnd end) {
    if (_ended.isCompleted) return;
    _pinger.cancel();
    _ended.complete(end);
    if (!_established.isCompleted) {
      _established.completeError(LinkEndedException(end));
      // Nobody may be waiting for it.
      unawaited(_established.future.catchError((Object _) {}));
    }
    unawaited(_messages.close());
    _reader.cancel();
    if (end != LinkEnd.local) _socket.destroy();
  }
}
