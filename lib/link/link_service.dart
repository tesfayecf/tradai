/// Connecting two phones on the local network, and keeping them connected.
library;

import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../conversation/partner.dart';
import 'discovery.dart';
import 'handshake.dart';
import 'link_connection.dart';
import 'session_messages.dart';

/// Where the link is.
enum LinkPhase {
  /// Not looking for phones, not connected.
  off,

  /// Announcing this phone and listing the others.
  searching,

  /// Two people are comparing their code.
  pairing,

  /// Connected: messages flow.
  connected,

  /// The connection broke; getting it back.
  reconnecting,

  /// The other phone left, or could not be reached again.
  ended,
}

/// A phone in the list of nearby phones.
@immutable
class NearbyPhone {
  /// Creates the entry.
  const NearbyPhone({
    required this.identity,
    required this.host,
    required this.port,
    this.viaGateway = false,
  });

  /// Who it is.
  final LinkIdentity identity;

  /// Its address.
  final String host;

  /// Its port.
  final int port;

  /// Found by calling the Wi-Fi gateway: the phone whose hotspot this phone
  /// is on.
  final bool viaGateway;
}

/// Two people comparing the code of a new connection.
@immutable
class Pairing {
  /// Creates the state.
  const Pairing({
    required this.peer,
    required this.code,
    required this.incoming,
    this.confirmed = false,
  });

  /// The other phone.
  final LinkIdentity peer;

  /// The six digits both phones show.
  final String code;

  /// Whether the other phone called this one.
  final bool incoming;

  /// Whether this phone's person confirmed the code.
  final bool confirmed;
}

/// Finds the other phone, pairs with it after both people compared a code,
/// and keeps the encrypted connection up, resuming it after a break. It is
/// the [PartnerLink] of a linked conversation.
///
/// Nothing goes through a server: the phones talk directly over the Wi-Fi
/// network they share, or the hotspot of one of them.
class LinkService extends ChangeNotifier implements PartnerLink {
  /// Creates the service.
  LinkService({
    required this._discovery,
    this._timeouts = const LinkTimeouts(),
    this.reconnectFor = const Duration(seconds: 60),
    this.retryEvery = const Duration(seconds: 2),
    this.preferredPort = defaultLinkPort,
    this.gatewayProbeEvery = const Duration(seconds: 5),
    this._random,
  });

  /// How long a broken connection is tried again before the link ends.
  final Duration reconnectFor;

  /// The pause between two attempts to reconnect.
  final Duration retryEvery;

  /// The port to listen on when it is free (and to call on the gateway).
  final int preferredPort;

  /// How often the Wi-Fi gateway is asked whether it is a Tradai phone.
  final Duration gatewayProbeEvery;

  final LinkDiscovery _discovery;
  final LinkTimeouts _timeouts;
  final Random? _random;
  final StreamController<PartnerEvent> _events =
      StreamController<PartnerEvent>.broadcast();

  LinkPhase _phase = LinkPhase.off;
  LinkIdentity? _me;
  ServerSocket? _server;
  StreamSubscription<Socket>? _serverSub;
  bool _advertising = false;
  StreamSubscription<DiscoveryEvent>? _browseSub;
  bool _wifiHeld = false;
  final Map<String, NearbyPhone> _found = {};
  NearbyPhone? _gatewayPhone;
  Timer? _gatewayTimer;
  bool _probing = false;

  bool _dialing = false;
  String? _outgoingPeer;
  int _call = 0;
  LinkConnection? _pairingConnection;
  Pairing? _pairing;

  LinkConnection? _connection;
  StreamSubscription<Map<String, Object?>>? _messagesSub;
  LinkIdentity? _partner;
  ResumeTicket? _ticket;
  bool _initiator = false;
  String? _partnerHost;
  int? _partnerPort;
  Timer? _reconnectTimer;
  final List<Map<String, Object?>> _outbox = [];

  String? _problem;
  int _generation = 0;
  bool _disposed = false;

  /// Where the link is.
  LinkPhase get phase => _phase;

  /// This phone, while the link is on.
  LinkIdentity? get me => _me;

  /// The port this phone listens on, while the link is on.
  int? get port => _server?.port;

  /// The phones found on the network, without this one.
  List<NearbyPhone> get nearby {
    final byId = <String, NearbyPhone>{};
    for (final phone in _found.values) {
      byId.putIfAbsent(phone.identity.id, () => phone);
    }
    final gateway = _gatewayPhone;
    if (gateway != null) byId.putIfAbsent(gateway.identity.id, () => gateway);
    return byId.values.toList();
  }

  /// Whether this phone is calling another one.
  bool get dialing => _dialing;

  /// The code check in progress.
  Pairing? get pairing => _pairing;

  /// The other phone, while connected or reconnecting (and after it left).
  LinkIdentity? get partner => _partner;

  /// What went wrong last, in English, until [clearProblem].
  String? get problem => _problem;

  /// Forgets [problem].
  void clearProblem() {
    if (_problem == null) return;
    _problem = null;
    _notify();
  }

  // PartnerLink.

  @override
  String get partnerName => _partner?.name ?? '';

  @override
  String get partnerLanguage => _partner?.language ?? '';

  @override
  Stream<PartnerEvent> get events => _events.stream;

  @override
  void sendLanguage(String language) => setLanguage(language);

  @override
  void sendSpeech({required bool talking, double? level}) =>
      _send(speechMessage(talking: talking, level: level));

  @override
  void sendAloud({required bool playing}) =>
      _send(aloudMessage(playing: playing));

  @override
  void sendPartial(int utterance, String text, {double? level}) =>
      _send(partialMessage(utterance, text, level: level));

  @override
  void sendFinal(
    int utterance,
    String text, {
    required String language,
    required double level,
    required Duration duration,
  }) => _send(
    finalMessage(
      utterance,
      text,
      language: language,
      level: level,
      duration: duration,
    ),
    keep: true,
  );

  @override
  void sendHeard(
    int utterance, {
    String translation = '',
    bool done = false,
    bool failed = false,
    bool dropped = false,
  }) => _send(
    heardMessage(
      utterance,
      translation: translation,
      done: done,
      failed: failed,
      dropped: dropped,
    ),
    keep: done || failed || dropped,
  );

  /// Turns the link on as [name] speaking [language]: listens for calls,
  /// announces this phone and lists the others. Does nothing but change the
  /// language while the link is on.
  Future<void> start({required String name, required String language}) async {
    if (_phase != LinkPhase.off && _phase != LinkPhase.ended) {
      setLanguage(language);
      return;
    }
    await _closeEverything();
    final generation = ++_generation;
    _me = LinkIdentity.random(
      name: name.length > maxNameLength
          ? name.substring(0, maxNameLength)
          : name,
      language: language,
      random: _random,
    );
    _partner = null;
    _ticket = null;
    _problem = null;
    _phase = LinkPhase.searching;
    _notify();
    try {
      // From the first call on, Wi-Fi stays awake and is used even when
      // mobile data is the phone's default network.
      _wifiHeld = true;
      await _discovery.setActive(true);
    } on Object {
      // Linking may still work.
    }
    if (generation != _generation) return;
    try {
      await _listen();
      if (generation != _generation) return;
      await _advertise();
    } on Object catch (e) {
      if (generation != _generation) return;
      _problem = 'Could not start the connection: $e';
      _notify();
    }
    if (generation != _generation) return;
    _browse();
    _gatewayTimer = Timer.periodic(gatewayProbeEvery, (_) => _probeGateway());
    unawaited(_probeGateway());
  }

  /// Turns the link off: tells a connected phone this one leaves, and stops
  /// listening, announcing and looking.
  Future<void> stop() async {
    _generation++;
    await _closeEverything();
    _partner = null;
    _ticket = null;
    _me = null;
    _phase = LinkPhase.off;
    _notify();
  }

  /// Calls [phone].
  Future<void> connect(NearbyPhone phone) =>
      connectTo(phone.host, phone.port, peerId: phone.identity.id);

  /// Calls the phone at [host]:[port]; [peerId] is its id when known.
  Future<void> connectTo(String host, int port, {String? peerId}) async {
    final me = _me;
    if (me == null || _phase != LinkPhase.searching || _dialing) return;
    final generation = _generation;
    final call = ++_call;
    // A call that was cancelled, or lost to the other phone's call, no
    // longer counts.
    bool current() => generation == _generation && call == _call;
    _dialing = true;
    _outgoingPeer = peerId;
    _problem = null;
    _notify();
    try {
      final connection = await LinkConnection.dial(
        host,
        port,
        me: me,
        timeouts: _timeouts,
        random: _random,
      );
      if (!current() ||
          _phase != LinkPhase.searching ||
          connection.peer.id == me.id) {
        unawaited(connection.close(bye: false));
        return;
      }
      _outgoingPeer = connection.peer.id;
      _startPairing(connection, incoming: false);
    } on Object catch (e) {
      // Both phones called each other and the other call won: not a
      // problem worth showing.
      final crossed =
          _phase == LinkPhase.pairing && _pairing?.peer.id == peerId;
      if (current() && !crossed) _problem = _describe(e);
    } finally {
      if (current()) {
        _dialing = false;
        if (_phase != LinkPhase.pairing || (_pairing?.incoming ?? true)) {
          _outgoingPeer = null;
        }
        _notify();
      }
    }
  }

  /// Gives up the call being made, before the code shows.
  void cancelCall() {
    if (!_dialing) return;
    _call++;
    _dialing = false;
    _outgoingPeer = null;
    _notify();
  }

  /// This phone's person saw the same code on both phones.
  Future<void> confirmCode() async {
    final connection = _pairingConnection;
    final pairing = _pairing;
    if (connection == null || pairing == null || pairing.confirmed) return;
    _pairing = Pairing(
      peer: pairing.peer,
      code: pairing.code,
      incoming: pairing.incoming,
      confirmed: true,
    );
    _notify();
    try {
      await connection.confirm();
    } on LinkEndedException {
      return; // The pairing's end handler said why.
    }
    if (_pairingConnection != connection) {
      unawaited(connection.close(bye: false));
      return;
    }
    _pairingConnection = null;
    _pairing = null;
    _outgoingPeer = null;
    _adopt(connection);
  }

  /// This phone's person saw different codes, or does not want to connect.
  void declineCode() {
    final connection = _pairingConnection;
    if (connection == null) return;
    _pairingConnection = null;
    _pairing = null;
    _outgoingPeer = null;
    connection.reject();
    _phase = LinkPhase.searching;
    _notify();
  }

  /// This phone's person now speaks [language]; tells the other phone.
  void setLanguage(String language) {
    final me = _me;
    if (me == null || me.language == language) return;
    _me = me.withLanguage(language);
    if (_advertising) unawaited(_advertise().catchError((Object _) {}));
    _send(profileMessage(language), keep: true);
    _notify();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _generation++;
    unawaited(_closeEverything().catchError((Object _) {}));
    unawaited(_events.close());
    super.dispose();
  }

  Future<void> _listen() async {
    if (_server != null) return;
    ServerSocket? server;
    for (final port in {preferredPort, 0}) {
      try {
        server = await ServerSocket.bind(
          InternetAddress.anyIPv6,
          port,
          v6Only: false,
        );
      } on SocketException {
        try {
          server = await ServerSocket.bind(InternetAddress.anyIPv4, port);
        } on SocketException {
          continue;
        }
      }
      break;
    }
    if (server == null) {
      throw const SocketException('No port to listen on');
    }
    _server = server;
    _serverSub = server.listen(
      (socket) => unawaited(_onIncoming(socket)),
      onError: (Object _) {},
    );
  }

  Future<void> _advertise() async {
    final me = _me;
    final server = _server;
    if (me == null || server == null) return;
    _advertising = true;
    await _discovery.advertise(LinkAdvert(port: server.port, identity: me));
  }

  Future<void> _stopAdvertising() async {
    if (!_advertising) return;
    _advertising = false;
    try {
      await _discovery.stopAdvertising();
    } on Object {
      // Nothing more to stop.
    }
  }

  void _browse() {
    _browseSub ??= _discovery.browse().listen(
      _onDiscovery,
      onError: (Object e) {
        _problem = 'Could not look for phones: $e';
        _notify();
      },
    );
  }

  Future<void> _stopBrowsing() async {
    final sub = _browseSub;
    _browseSub = null;
    _found.clear();
    try {
      await sub?.cancel();
    } on Object {
      // Nothing more to stop.
    }
  }

  void _onDiscovery(DiscoveryEvent event) {
    switch (event) {
      case ServiceFound(:final service):
        final identity = service.identity;
        if (identity == null || identity.id == _me?.id) return;
        _found[service.key] = NearbyPhone(
          identity: identity,
          host: service.host,
          port: service.port,
        );
        // The other phone may have a new address after the break.
        if (_phase == LinkPhase.reconnecting &&
            _initiator &&
            identity.id == _ticket?.peerId) {
          _partnerHost = service.host;
          _partnerPort = service.port;
        }
      case ServiceLost(:final key):
        if (_found.remove(key) == null) return;
    }
    _notify();
  }

  /// A phone that shares its hotspot is this phone's gateway; discovery
  /// does not always work on hotspots, so the gateway is asked directly.
  Future<void> _probeGateway() async {
    if (_phase != LinkPhase.searching || _probing) return;
    _probing = true;
    final generation = _generation;
    NearbyPhone? found;
    try {
      final gateway = await _discovery.gateway();
      if (gateway != null) {
        final identity = await LinkConnection.probe(gateway, preferredPort);
        if (identity.id != _me?.id) {
          found = NearbyPhone(
            identity: identity,
            host: gateway,
            port: preferredPort,
            viaGateway: true,
          );
        }
      }
    } on Object {
      // No Tradai phone there.
    } finally {
      _probing = false;
    }
    if (generation != _generation) return;
    final previous = _gatewayPhone;
    _gatewayPhone = found;
    if (previous?.identity != found?.identity) _notify();
  }

  Future<void> _onIncoming(Socket socket) async {
    final me = _me;
    if (me == null ||
        _phase == LinkPhase.off ||
        _phase == LinkPhase.ended ||
        _disposed) {
      socket.destroy();
      return;
    }
    final generation = _generation;
    final LinkConnection connection;
    try {
      connection = await LinkConnection.answer(
        socket,
        me: me,
        findResume: _findResume,
        refuse: _refuse,
        timeouts: _timeouts,
        random: _random,
      );
    } on Object {
      // A probe, a refused or broken call: nothing to show.
      return;
    }
    if (generation != _generation) {
      unawaited(connection.close(bye: false));
      return;
    }
    if (connection.resumed) {
      await _resume(connection);
      return;
    }
    if (_phase == LinkPhase.pairing &&
        !(_pairing?.incoming ?? true) &&
        _pairing?.peer.id == connection.peer.id) {
      // Both phones called each other; this phone gives up its own call.
      final outgoing = _pairingConnection;
      _pairingConnection = null;
      _pairing = null;
      _outgoingPeer = null;
      unawaited(outgoing?.close(bye: false));
      _phase = LinkPhase.searching;
    }
    if (_phase != LinkPhase.searching) {
      unawaited(connection.close(bye: false));
      return;
    }
    _startPairing(connection, incoming: true);
  }

  ResumeTicket? _findResume(String peerId, List<int> sessionId) {
    final ticket = _ticket;
    if (ticket == null || ticket.peerId != peerId) return null;
    if (_phase != LinkPhase.connected && _phase != LinkPhase.reconnecting) {
      return null;
    }
    return ticket;
  }

  /// Whether a call from [caller] is refused as busy.
  bool _refuse(LinkIdentity caller) {
    switch (_phase) {
      case LinkPhase.searching:
        if (_outgoingPeer == null) return false;
        if (_outgoingPeer != caller.id) return true;
        // Both phones are calling each other: the call of the phone with
        // the smaller id goes through, on both phones.
        if (_me!.id.compareTo(caller.id) < 0) return true;
        _call++;
        _dialing = false;
        return false;
      case LinkPhase.pairing:
        final pairing = _pairing;
        return pairing == null ||
            pairing.incoming ||
            pairing.peer.id != caller.id ||
            _me!.id.compareTo(caller.id) < 0;
      case LinkPhase.connected || LinkPhase.reconnecting:
        // Only the partner, to resume.
        return caller.id != _ticket?.peerId;
      case LinkPhase.off || LinkPhase.ended:
        return true;
    }
  }

  void _startPairing(LinkConnection connection, {required bool incoming}) {
    _pairingConnection = connection;
    _pairing = Pairing(
      peer: connection.peer,
      code: connection.code,
      incoming: incoming,
    );
    _phase = LinkPhase.pairing;
    _problem = null;
    _notify();
    unawaited(
      connection.ended.then((end) {
        if (_pairingConnection != connection) return;
        _pairingConnection = null;
        _pairing = null;
        _outgoingPeer = null;
        if (_phase == LinkPhase.pairing) _phase = LinkPhase.searching;
        if (end != LinkEnd.local) {
          _problem = LinkEndedException(end).toString();
        }
        _notify();
      }),
    );
  }

  Future<void> _resume(LinkConnection connection) async {
    try {
      await connection.confirm();
    } on LinkEndedException {
      return;
    }
    if (_phase != LinkPhase.connected && _phase != LinkPhase.reconnecting) {
      unawaited(connection.close(bye: false));
      return;
    }
    _adopt(connection);
  }

  /// Makes [connection] the link to the partner.
  void _adopt(LinkConnection connection) {
    final previous = _connection;
    _connection = connection;
    unawaited(_messagesSub?.cancel());
    if (previous != null) unawaited(previous.close(bye: false));
    final languageChanged =
        _partner != null && _partner!.language != connection.peer.language;
    _partner = connection.peer;
    _ticket = connection.keys.ticket;
    _initiator = connection.initiator;
    if (connection.initiator) {
      _partnerHost = connection.address;
      _partnerPort = connection.port;
    }
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _phase = LinkPhase.connected;
    _problem = null;
    _messagesSub = connection.messages.listen(_onMessage);
    unawaited(connection.ended.then((end) => _onEnded(connection, end)));
    // Only the partner may call now; nobody else needs to see this phone.
    unawaited(_stopAdvertising());
    unawaited(_stopBrowsing());
    _gatewayTimer?.cancel();
    _gatewayTimer = null;
    _gatewayPhone = null;
    if (languageChanged) {
      _events.add(PartnerLanguageChanged(connection.peer.language));
    }
    // Tell the partner about a language change made during the break.
    if (_me != null) _outbox.insert(0, profileMessage(_me!.language));
    final pending = List.of(_outbox);
    _outbox.clear();
    pending.forEach(connection.send);
    _notify();
  }

  void _onMessage(Map<String, Object?> json) {
    final PartnerEvent? event;
    try {
      event = decodeSessionMessage(json);
    } on LinkProtocolException {
      return; // One bad message is dropped, the link stays.
    }
    if (event == null) return;
    if (event is PartnerLanguageChanged) {
      final partner = _partner;
      if (partner == null || partner.language == event.language) return;
      _partner = partner.withLanguage(event.language);
      _notify();
    }
    _events.add(event);
  }

  void _onEnded(LinkConnection connection, LinkEnd end) {
    if (_connection != connection) return;
    _connection = null;
    unawaited(_messagesSub?.cancel());
    _messagesSub = null;
    if (end == LinkEnd.local || _disposed) return;
    if (end == LinkEnd.bye) {
      _phase = LinkPhase.ended;
      _problem = null;
      unawaited(_closeNetwork());
      _notify();
      return;
    }
    _phase = LinkPhase.reconnecting;
    _notify();
    final generation = _generation;
    _reconnectTimer = Timer(reconnectFor, () {
      if (generation != _generation || _phase != LinkPhase.reconnecting) {
        return;
      }
      _phase = LinkPhase.ended;
      _problem = 'Lost the connection to the other phone.';
      unawaited(_closeNetwork());
      _notify();
    });
    if (_initiator) {
      _browse();
      unawaited(_redial(generation));
    } else {
      // The partner calls back; announce this phone in case its address
      // changed.
      unawaited(_advertise().catchError((Object _) {}));
    }
  }

  Future<void> _redial(int generation) async {
    while (generation == _generation && _phase == LinkPhase.reconnecting) {
      final host = _partnerHost;
      final port = _partnerPort;
      final me = _me;
      if (host != null && port != null && me != null) {
        try {
          final connection = await LinkConnection.dial(
            host,
            port,
            me: me,
            resume: _ticket,
            timeouts: _timeouts,
            random: _random,
          );
          if (generation != _generation || _phase != LinkPhase.reconnecting) {
            unawaited(connection.close(bye: false));
            return;
          }
          if (!connection.resumed) {
            // The other phone no longer knows the session (it restarted):
            // the people have to connect again.
            unawaited(connection.close(bye: false));
            _phase = LinkPhase.ended;
            _problem = 'The other phone restarted the connection.';
            unawaited(_closeNetwork());
            _notify();
            return;
          }
          await _resume(connection);
          if (_phase == LinkPhase.connected) return;
        } on Object {
          // Not reachable yet.
        }
      }
      await Future<void>.delayed(retryEvery);
    }
  }

  void _send(Map<String, Object?> message, {bool keep = false}) {
    final connection = _connection;
    if (connection != null && _phase == LinkPhase.connected) {
      connection.send(message);
    } else if (keep && _phase == LinkPhase.reconnecting) {
      if (_outbox.length >= 50) _outbox.removeAt(0);
      _outbox.add(message);
    }
  }

  /// Stops announcing, looking and listening; the connection, if any, stays.
  Future<void> _closeNetwork() async {
    _gatewayTimer?.cancel();
    _gatewayTimer = null;
    _gatewayPhone = null;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _outbox.clear();
    await _stopAdvertising();
    await _stopBrowsing();
    final server = _server;
    _server = null;
    await _serverSub?.cancel();
    _serverSub = null;
    await server?.close();
    if (!_wifiHeld) return;
    _wifiHeld = false;
    try {
      await _discovery.setActive(false);
    } on Object {
      // Nothing more to release.
    }
  }

  Future<void> _closeEverything() async {
    final connection = _connection;
    _connection = null;
    await _messagesSub?.cancel();
    _messagesSub = null;
    final pairing = _pairingConnection;
    _pairingConnection = null;
    _pairing = null;
    _outgoingPeer = null;
    _dialing = false;
    pairing?.reject();
    await connection?.close();
    await _closeNetwork();
  }

  static String _describe(Object error) => switch (error) {
    LinkBusyException() =>
      'That phone is connected to another phone, or pairing with one.',
    LinkVersionException() => '$error Update both phones.',
    LinkEndedException() => '$error',
    SocketException() || TimeoutException() =>
      'Could not reach that phone. Both phones must be on the same Wi-Fi '
          'network or hotspot.',
    LinkProtocolException() => 'That is not a Tradai phone.',
    _ => 'Could not connect: $error',
  };

  void _notify() {
    if (!_disposed) notifyListeners();
  }
}
