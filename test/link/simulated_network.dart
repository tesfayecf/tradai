// A local network in memory: sockets between phones that a test can slow
// down, silence and break, on the clock of VirtualTime.
import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:typed_data';

import 'package:tradai/link/discovery.dart';

import '../support/virtual_time.dart';

/// The network the phones share.
class SimulatedNetwork {
  SimulatedNetwork(this.time);

  final VirtualTime time;
  final Map<(String, int), _SimulatedServer> _servers = {};
  final Set<SimulatedSocket> _open = {};
  final Map<SimulatedDiscovery, LinkAdvert> _adverts = {};
  final Set<SimulatedDiscovery> _browsing = {};
  int _nextPort = 50000;

  /// While it is false, nothing gets through; what was sent arrives later, as
  /// TCP sends again, if the connection is still there.
  bool _up = true;
  bool get up => _up;
  set up(bool value) {
    _up = value;
    if (value) {
      for (final socket in List.of(_open)) {
        socket._deliver();
      }
    }
  }

  int get openSockets => _open.length;
  int get openServers => _servers.length;

  /// Breaks every connection, as when a phone leaves the Wi-Fi.
  void breakAll() {
    for (final socket in List.of(_open)) {
      socket._break();
    }
  }

  /// The zone in which [address] is this phone's.
  Zone zoneOf(String address) => time.run(
    () => IOOverrides.runZoned(
      () => Zone.current,
      socketConnect: (host, port, {sourceAddress, sourcePort = 0, timeout}) =>
          _connect(address, '$host', port, timeout),
      serverSocketBind: (
        host,
        port, {
        backlog = 0,
        v6Only = false,
        shared = false,
      }) => _bind(address, port),
    ),
  );

  Future<ServerSocket> _bind(String address, int port) async {
    await Future<void>.delayed(Duration.zero);
    final chosen = port == 0 ? _nextPort++ : port;
    if (_servers.containsKey((address, chosen))) {
      throw const SocketException('Address already in use');
    }
    return _servers[(address, chosen)] = _SimulatedServer(
      this,
      address,
      chosen,
    );
  }

  Future<Socket> _connect(
    String from,
    String host,
    int port,
    Duration? timeout,
  ) async {
    final deadline = time.now.add(timeout ?? const Duration(seconds: 60));
    while (!_up) {
      if (!time.now.isBefore(deadline)) {
        throw const SocketException('Connection timed out');
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    await Future<void>.delayed(const Duration(milliseconds: 5));
    final server = _servers[(host, port)];
    if (server == null) throw const SocketException('Connection refused');
    final caller = SimulatedSocket._(this, host, port);
    final called = SimulatedSocket._(this, from, _nextPort++);
    caller._peer = called;
    called._peer = caller;
    _open.addAll([caller, called]);
    server._calls.add(called);
    return caller;
  }
}

class _SimulatedServer extends StreamView<Socket> implements ServerSocket {
  factory _SimulatedServer(
    SimulatedNetwork network,
    String address,
    int port,
  ) => _SimulatedServer._(network, address, port, StreamController());

  _SimulatedServer._(this._network, this._host, this.port, this._calls)
    : super(_calls.stream);

  final SimulatedNetwork _network;
  final String _host;
  final StreamController<Socket> _calls;

  @override
  final int port;

  @override
  InternetAddress get address => InternetAddress(_host);

  @override
  Future<ServerSocket> close() async {
    _network._servers.remove((_host, port));
    unawaited(_calls.close());
    return this;
  }
}

/// One end of a connection.
class SimulatedSocket extends StreamView<Uint8List> implements Socket {
  factory SimulatedSocket._(SimulatedNetwork network, String host, int port) =>
      SimulatedSocket.__(network, host, port, StreamController());

  SimulatedSocket.__(this._network, this._host, this.remotePort, this._incoming)
    : super(_incoming.stream);

  final SimulatedNetwork _network;
  final String _host;
  final StreamController<Uint8List> _incoming;
  late final SimulatedSocket _peer;

  /// What this end sent and did not arrive yet; null is the end.
  final Queue<Uint8List?> _sent = Queue();
  final Completer<void> _done = Completer();
  bool _closed = false;

  @override
  final int remotePort;

  @override
  InternetAddress get remoteAddress => InternetAddress(_host);

  @override
  bool setOption(SocketOption option, bool enabled) => true;

  @override
  Future<void> get done => _done.future;

  @override
  void add(List<int> data) {
    if (_closed) return;
    _sent.add(Uint8List.fromList(data));
    _deliver();
  }

  @override
  Future<void> flush() async {
    while (_sent.isNotEmpty && !_closed) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }

  @override
  void destroy() {
    if (_closed) return;
    _closed = true;
    _sent.add(null);
    _end();
    _deliver();
  }

  void _deliver() {
    if (!_network._up) return;
    while (_sent.isNotEmpty) {
      final data = _sent.removeFirst();
      if (data == null) {
        if (!_peer._closed) {
          _peer
            .._closed = true
            .._sent.clear()
            .._end();
        }
      } else if (!_peer._closed) {
        _peer._incoming.add(data);
      }
    }
  }

  void _break() {
    if (_closed) return;
    _closed = true;
    _sent.clear();
    if (!_incoming.isClosed) {
      _incoming.addError(const SocketException('Connection reset by peer'));
    }
    _end();
  }

  void _end() {
    _network._open.remove(this);
    if (!_incoming.isClosed) unawaited(_incoming.close());
    if (!_done.isCompleted) _done.complete();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// How a phone finds the others on a [SimulatedNetwork].
class SimulatedDiscovery implements LinkDiscovery {
  SimulatedDiscovery(this._network, this.address);

  final SimulatedNetwork _network;
  final String address;
  StreamController<DiscoveryEvent>? _events;

  /// Whether Wi-Fi is held awake.
  bool wifiHeld = false;

  bool get advertising => _network._adverts.containsKey(this);
  bool get browsing => _events != null;

  ServiceFound _found(LinkAdvert advert) => ServiceFound(
    DiscoveredService(
      key: 'Tradai $address',
      host: address,
      port: advert.port,
      attributes: advert.attributes,
    ),
  );

  @override
  Future<void> advertise(LinkAdvert advert) async {
    _network._adverts[this] = advert;
    for (final other in _network._browsing) {
      other._events?.add(_found(advert));
    }
  }

  @override
  Future<void> stopAdvertising() async {
    if (_network._adverts.remove(this) == null) return;
    for (final other in _network._browsing) {
      other._events?.add(ServiceLost('Tradai $address'));
    }
  }

  @override
  Stream<DiscoveryEvent> browse() {
    late final StreamController<DiscoveryEvent> events;
    return (events = StreamController(
      onListen: () {
        _events = events;
        _network._browsing.add(this);
        _network._adverts.forEach(
          (owner, advert) => events.add(owner._found(advert)),
        );
      },
      onCancel: () {
        if (_events != events) return;
        _events = null;
        _network._browsing.remove(this);
      },
    )).stream;
  }

  @override
  Future<String?> gateway() async => null;

  @override
  Future<void> setActive(bool active) async {
    await Future<void>.delayed(const Duration(milliseconds: 1));
    wifiHeld = active;
  }
}
