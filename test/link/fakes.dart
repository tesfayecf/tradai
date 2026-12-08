import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/link/discovery.dart';
import 'package:tradai/link/link_service.dart';

/// A local network for [FakeDiscovery]: what one phone announces, the
/// others find, at 127.0.0.1.
class FakeNetwork {
  final Map<FakeDiscovery, LinkAdvert> _adverts = {};
  final Set<StreamController<DiscoveryEvent>> _browsers = {};

  static String _key(FakeDiscovery owner) => 'Tradai ${owner.hashCode}';

  static DiscoveredService _service(FakeDiscovery owner, LinkAdvert advert) =>
      DiscoveredService(
        key: _key(owner),
        host: owner.address,
        port: advert.port,
        attributes: advert.attributes,
      );

  void _publish(FakeDiscovery owner, LinkAdvert advert) {
    _adverts[owner] = advert;
    for (final browser in _browsers) {
      browser.add(ServiceFound(_service(owner, advert)));
    }
  }

  void _withdraw(FakeDiscovery owner) {
    if (_adverts.remove(owner) == null) return;
    for (final browser in _browsers) {
      browser.add(ServiceLost(_key(owner)));
    }
  }
}

/// A [LinkDiscovery] on a [FakeNetwork].
class FakeDiscovery implements LinkDiscovery {
  FakeDiscovery(
    this.network, {
    this.gatewayAddress,
    this.address = '127.0.0.1',
  });

  final FakeNetwork network;

  /// What [gateway] returns.
  String? gatewayAddress;

  /// The address other phones find this one at.
  String address;

  final List<bool> active = [];
  int browsers = 0;

  bool get advertising => network._adverts.containsKey(this);

  LinkAdvert? get advert => network._adverts[this];

  @override
  Future<void> advertise(LinkAdvert advert) async =>
      network._publish(this, advert);

  @override
  Future<void> stopAdvertising() async => network._withdraw(this);

  @override
  Stream<DiscoveryEvent> browse() {
    late final StreamController<DiscoveryEvent> controller;
    controller = StreamController<DiscoveryEvent>(
      onListen: () {
        browsers++;
        network._browsers.add(controller);
        network._adverts.forEach(
          (owner, advert) =>
              controller.add(ServiceFound(FakeNetwork._service(owner, advert))),
        );
      },
      onCancel: () {
        browsers--;
        network._browsers.remove(controller);
      },
    );
    return controller.stream;
  }

  @override
  Future<String?> gateway() async => gatewayAddress;

  @override
  Future<void> setActive(bool on) async => active.add(on);
}

/// Forwards TCP connections to [target], and can break them the ways a
/// Wi-Fi network does.
class TcpProxy {
  TcpProxy._(this._server, this.target);

  static Future<TcpProxy> start(int target) async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final proxy = TcpProxy._(server, target);
    server.listen(proxy._accept);
    return proxy;
  }

  final ServerSocket _server;
  final int target;
  final List<(Socket, Socket)> _pairs = [];

  /// When false, new connections are refused (the other phone is away).
  bool accepting = true;

  /// When true, bytes are swallowed (the network went silent).
  bool silent = false;

  int get port => _server.port;

  Future<void> _accept(Socket client) async {
    if (!accepting) {
      client.destroy();
      return;
    }
    final Socket upstream;
    try {
      upstream = await Socket.connect(InternetAddress.loopbackIPv4, target);
    } on SocketException {
      client.destroy();
      return;
    }
    _pairs.add((client, upstream));
    void pipe(Socket from, Socket to) {
      from.listen(
        (data) {
          if (!silent) to.add(data);
        },
        onDone: to.destroy,
        onError: (Object _) => to.destroy(),
        cancelOnError: true,
      );
      unawaited(to.done.then<void>((_) {}, onError: (Object _) {}));
    }

    pipe(client, upstream);
    pipe(upstream, client);
  }

  /// Breaks every connection, as when a phone leaves the Wi-Fi.
  void dropAll() {
    for (final (a, b) in _pairs) {
      a.destroy();
      b.destroy();
    }
    _pairs.clear();
  }

  Future<void> close() async {
    dropAll();
    await _server.close();
  }
}

/// A free TCP port on the loopback interface.
Future<int> freePort() async {
  final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final port = socket.port;
  await socket.close();
  return port;
}

/// Waits until [condition] holds, checking every few milliseconds.
Future<void> until(
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 10),
  String? reason,
}) async {
  final deadline = DateTime.now().add(timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      throw TimeoutException('Condition not met: ${reason ?? ''}', timeout);
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

/// Pairs [caller] with [called] (both started), confirming on both.
Future<void> pairPhones(LinkService caller, LinkService called) async {
  await until(
    () => caller.nearby.any((p) => p.identity.id == called.me!.id),
    reason: 'found',
  );
  final phone = caller.nearby.firstWhere((p) => p.identity.id == called.me!.id);
  await caller.connect(phone);
  await until(() => called.pairing != null, reason: 'called sees the code');
  expect(caller.pairing!.code, called.pairing!.code);
  await Future.wait([caller.confirmCode(), called.confirmCode()]);
  await until(
    () =>
        caller.phase == LinkPhase.connected &&
        called.phase == LinkPhase.connected,
    reason: 'connected',
  );
}
