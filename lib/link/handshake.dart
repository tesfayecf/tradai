/// How two phones agree on keys and on the code their owners compare.
///
/// Four plain JSON frames, then everything is encrypted:
///
/// 1. responder → initiator `hello`: who the responder is;
/// 2. initiator → responder `hello`: who the initiator is, a commitment
///    (SHA-256) to its ephemeral X25519 key and nonce, and the id of a
///    session to resume, if any;
/// 3. responder → initiator `key`: its ephemeral key and nonce, and whether
///    it resumes the session;
/// 4. initiator → responder `reveal`: the committed key and nonce.
///
/// Both derive the keys and a 6-digit code with HKDF from the X25519 secret
/// and the hash of the four frames. The initiator commits before it sees the
/// responder's key and the responder reveals before the initiator does, so a
/// man in the middle cannot steer the two codes to be equal (the numeric
/// comparison of Bluetooth Secure Simple Pairing works the same way): when
/// both people see the same code, nobody is in between. A resumed session
/// also mixes in a secret of the earlier session, so it needs no code.
library;

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'crypto/chacha20_poly1305.dart';
import 'crypto/sha256.dart';
import 'crypto/x25519.dart';

/// Version of the link protocol; phones with different versions refuse to
/// connect.
const int linkProtocolVersion = 1;

/// Length of the random nonces in the handshake.
const int _nonceLength = 16;

/// The longest name a phone may announce.
const int maxNameLength = 60;

/// Who a phone says it is: a random id for this run of the app, a name for
/// the list of nearby phones and the language its owner speaks.
class LinkIdentity {
  /// Creates an identity.
  const LinkIdentity({
    required this.id,
    required this.name,
    required this.language,
  });

  /// Reads the identity fields of a `hello` frame; throws a
  /// [LinkProtocolException] when one is missing or malformed.
  factory LinkIdentity.fromJson(Map<String, Object?> json) {
    final id = json['id'];
    final name = json['name'];
    final language = json['lang'];
    if (id is! String || id.isEmpty || id.length > 64) {
      throw const LinkProtocolException('bad id');
    }
    if (name is! String || name.length > maxNameLength) {
      throw const LinkProtocolException('bad name');
    }
    if (language is! String || !_languageCode.hasMatch(language)) {
      throw const LinkProtocolException('bad language');
    }
    return LinkIdentity(id: id, name: name, language: language);
  }

  static final RegExp _languageCode = RegExp(r'^[a-z]{2,3}$');

  /// A new identity with a random id.
  factory LinkIdentity.random({
    required String name,
    required String language,
    Random? random,
  }) => LinkIdentity(
    id: base64UrlEncode(randomBytes(12, random)),
    name: name,
    language: language,
  );

  /// Random id of the app's run on that phone.
  final String id;

  /// The phone's name, for example its model.
  final String name;

  /// The code of the language its owner speaks.
  final String language;

  /// A copy with another [language].
  LinkIdentity withLanguage(String language) =>
      LinkIdentity(id: id, name: name, language: language);

  /// The identity fields of a `hello` frame.
  Map<String, Object?> toJson() => {'id': id, 'name': name, 'lang': language};

  @override
  bool operator ==(Object other) =>
      other is LinkIdentity &&
      other.id == id &&
      other.name == name &&
      other.language == language;

  @override
  int get hashCode => Object.hash(id, name, language);

  @override
  String toString() => 'LinkIdentity($name, $language)';
}

/// The other side broke the protocol, or sent something unreadable.
class LinkProtocolException implements Exception {
  /// Creates the exception.
  const LinkProtocolException(this.message);

  /// What was wrong.
  final String message;

  @override
  String toString() => 'Link protocol error: $message';
}

/// The other phone runs a version of the link protocol this one does not
/// speak.
class LinkVersionException implements Exception {
  /// Creates the exception.
  const LinkVersionException(this.version);

  /// The other phone's protocol version.
  final int version;

  @override
  String toString() =>
      'The other phone runs another version of Tradai '
      '(link protocol $version, this one $linkProtocolVersion).';
}

/// The other phone is already connected or pairing with someone else.
class LinkBusyException implements Exception {
  /// Creates the exception.
  const LinkBusyException();

  @override
  String toString() => 'The other phone is busy.';
}

/// What two phones remember to resume their session without a new code.
class ResumeTicket {
  /// Creates a ticket.
  const ResumeTicket({
    required this.peerId,
    required this.sessionId,
    required this.secret,
  });

  /// The id of the other phone.
  final String peerId;

  /// The id both phones know the session by.
  final Uint8List sessionId;

  /// The secret only the two phones know.
  final Uint8List secret;
}

/// The keys of one connection, and the code people compare.
class SessionKeys {
  /// Creates the keys.
  const SessionKeys({
    required this.sendKey,
    required this.receiveKey,
    required this.code,
    required this.ticket,
    required this.resumed,
  });

  /// Encrypts what this phone sends.
  final Uint8List sendKey;

  /// Decrypts what the other phone sends.
  final Uint8List receiveKey;

  /// Six digits, the same on both phones when nobody is in between.
  final String code;

  /// Resumes this session after the connection breaks.
  final ResumeTicket ticket;

  /// Whether an earlier session was resumed (no code to compare).
  final bool resumed;
}

/// Looks up the ticket of a session that [peerId] wants to resume.
typedef ResumeLookup = ResumeTicket? Function(
  String peerId,
  Uint8List sessionId,
);

Uint8List _encodeJson(Map<String, Object?> message) =>
    Uint8List.fromList(utf8.encode(jsonEncode(message)));

/// Decodes a JSON object frame; throws a [LinkProtocolException] otherwise.
Map<String, Object?> decodeJsonFrame(Uint8List frame) {
  try {
    final decoded = jsonDecode(utf8.decode(frame));
    if (decoded is Map<String, Object?>) return decoded;
  } on FormatException {
    // Reported below.
  }
  throw const LinkProtocolException('not a JSON object');
}

Uint8List _bytes(Map<String, Object?> json, String key, int length) {
  final value = json[key];
  if (value is String) {
    try {
      final bytes = base64Decode(value);
      if (bytes.length == length) return bytes;
    } on FormatException {
      // Reported below.
    }
  }
  throw LinkProtocolException('bad $key');
}

void _expectType(Map<String, Object?> json, String type) {
  if (json['t'] == 'busy') throw const LinkBusyException();
  if (json['t'] != type) {
    throw LinkProtocolException('expected $type, got ${json['t']}');
  }
}

LinkIdentity _readHello(Map<String, Object?> json) {
  _expectType(json, 'hello');
  if (json['app'] != 'tradai') {
    throw const LinkProtocolException('not a Tradai phone');
  }
  final version = json['v'];
  if (version is! int) throw const LinkProtocolException('bad version');
  if (version != linkProtocolVersion) throw LinkVersionException(version);
  return LinkIdentity.fromJson(json);
}

Map<String, Object?> _hello(LinkIdentity me) => {
  't': 'hello',
  'v': linkProtocolVersion,
  'app': 'tradai',
  ...me.toJson(),
};

/// Reads the identity in a responder's first frame, without starting a
/// handshake (to tell whether a Tradai phone answers at an address).
LinkIdentity readResponderHello(Uint8List frame) =>
    _readHello(decodeJsonFrame(frame));

class _Transcript {
  final BytesBuilder _bytes = BytesBuilder();

  void add(Uint8List frame) {
    _bytes.add((ByteData(4)..setUint32(0, frame.length)).buffer.asUint8List());
    _bytes.add(frame);
  }

  Uint8List hash() => sha256(_bytes.toBytes());
}

Uint8List _commitment(Uint8List publicKey, Uint8List nonce) =>
    sha256([...utf8.encode('tradai commit'), ...publicKey, ...nonce]);

SessionKeys _derive({
  required Uint8List shared,
  required Uint8List transcript,
  required bool initiator,
  required String peerId,
  ResumeTicket? resumed,
}) {
  final okm = hkdf(
    [...shared, ...?resumed?.secret],
    salt: transcript,
    info: utf8.encode('tradai link v$linkProtocolVersion'),
    length: 32 + 32 + 16 + 32 + 4,
  );
  final toResponder = okm.sublist(0, 32);
  final toInitiator = okm.sublist(32, 64);
  final number = ByteData.sublistView(okm, 112, 116).getUint32(0) % 1000000;
  return SessionKeys(
    sendKey: initiator ? toResponder : toInitiator,
    receiveKey: initiator ? toInitiator : toResponder,
    code: number.toString().padLeft(6, '0'),
    ticket: ResumeTicket(
      peerId: peerId,
      sessionId: okm.sublist(64, 80),
      secret: okm.sublist(80, 112),
    ),
    resumed: resumed != null,
  );
}

/// The handshake of the phone that connects.
class InitiatorHandshake {
  /// Starts a handshake as [me]; [resume] is the ticket of an earlier
  /// session with the phone being called, if any.
  InitiatorHandshake(this.me, {this.resume, Random? random})
    : _keys = X25519KeyPair.generate(random),
      _nonce = randomBytes(_nonceLength, random);

  /// This phone.
  final LinkIdentity me;

  /// The session to resume, if the responder still knows it.
  final ResumeTicket? resume;

  final X25519KeyPair _keys;
  final Uint8List _nonce;
  final _Transcript _transcript = _Transcript();
  LinkIdentity? _peer;
  bool _askedResume = false;

  /// The responder, once its hello was read.
  LinkIdentity get peer => _peer ?? (throw StateError('No hello yet'));

  /// Reads the responder's hello and returns this phone's hello.
  Uint8List onResponderHello(Uint8List frame) {
    final peer = _readHello(decodeJsonFrame(frame));
    _peer = peer;
    _transcript.add(frame);
    final ticket = resume;
    _askedResume = ticket != null && ticket.peerId == peer.id;
    final hello = _encodeJson({
      ..._hello(me),
      'commit': base64Encode(_commitment(_keys.publicKey, _nonce)),
      if (_askedResume) 'resume': base64Encode(ticket!.sessionId),
    });
    _transcript.add(hello);
    return hello;
  }

  /// Reads the responder's key; returns this phone's reveal and the keys.
  ///
  /// Throws a [LinkBusyException] when the responder refused.
  (Uint8List, SessionKeys) onKey(Uint8List frame) {
    final peer = this.peer;
    final json = decodeJsonFrame(frame);
    _expectType(json, 'key');
    final publicKey = _bytes(json, 'pub', x25519KeyLength);
    // The responder's nonce counts through the transcript.
    _bytes(json, 'nonce', _nonceLength);
    final resumed = json['resume'] == true;
    if (resumed && !_askedResume) {
      throw const LinkProtocolException('resume not asked for');
    }
    _transcript.add(frame);
    final reveal = _encodeJson({
      't': 'reveal',
      'pub': base64Encode(_keys.publicKey),
      'nonce': base64Encode(_nonce),
    });
    _transcript.add(reveal);
    final Uint8List shared;
    try {
      shared = _keys.sharedSecret(publicKey);
    } on StateError {
      throw const LinkProtocolException('bad key');
    }
    return (
      reveal,
      _derive(
        shared: shared,
        transcript: _transcript.hash(),
        initiator: true,
        peerId: peer.id,
        resumed: resumed ? resume : null,
      ),
    );
  }
}

/// The handshake of the phone that is called.
class ResponderHandshake {
  /// Starts a handshake as [me]; [findResume] returns the ticket of a
  /// session the caller asks to resume, or null to pair again.
  ResponderHandshake(this.me, {this._findResume, Random? random})
    : _keys = X25519KeyPair.generate(random),
      _nonce = randomBytes(_nonceLength, random);

  /// This phone.
  final LinkIdentity me;

  final ResumeLookup? _findResume;
  final X25519KeyPair _keys;
  final Uint8List _nonce;
  final _Transcript _transcript = _Transcript();
  LinkIdentity? _peer;
  Uint8List? _commit;
  ResumeTicket? _resumed;

  /// The initiator, once its hello was read.
  LinkIdentity get peer => _peer ?? (throw StateError('No hello yet'));

  /// This phone's first frame.
  Uint8List hello() {
    final hello = _encodeJson(_hello(me));
    _transcript.add(hello);
    return hello;
  }

  /// Reads the initiator's hello. Returns this phone's key frame.
  Uint8List onInitiatorHello(Uint8List frame) {
    final json = decodeJsonFrame(frame);
    final peer = _readHello(json);
    _commit = _bytes(json, 'commit', 32);
    _peer = peer;
    if (json.containsKey('resume')) {
      final sessionId = _bytes(json, 'resume', 16);
      final ticket = _findResume?.call(peer.id, sessionId);
      if (ticket != null &&
          ticket.peerId == peer.id &&
          constantTimeEquals(ticket.sessionId, sessionId)) {
        _resumed = ticket;
      }
    }
    _transcript.add(frame);
    final key = _encodeJson({
      't': 'key',
      'pub': base64Encode(_keys.publicKey),
      'nonce': base64Encode(_nonce),
      'resume': _resumed != null,
    });
    _transcript.add(key);
    return key;
  }

  /// Reads the initiator's reveal, checks it against the commitment and
  /// returns the keys.
  SessionKeys onReveal(Uint8List frame) {
    final peer = this.peer;
    final json = decodeJsonFrame(frame);
    _expectType(json, 'reveal');
    final publicKey = _bytes(json, 'pub', x25519KeyLength);
    final nonce = _bytes(json, 'nonce', _nonceLength);
    if (!constantTimeEquals(_commitment(publicKey, nonce), _commit!)) {
      throw const LinkProtocolException('commitment does not match');
    }
    _transcript.add(frame);
    final Uint8List shared;
    try {
      shared = _keys.sharedSecret(publicKey);
    } on StateError {
      throw const LinkProtocolException('bad key');
    }
    return _derive(
      shared: shared,
      transcript: _transcript.hash(),
      initiator: false,
      peerId: peer.id,
      resumed: _resumed,
    );
  }

  /// The frame that tells a caller this phone is busy.
  static Uint8List busy() => _encodeJson({'t': 'busy'});
}

/// Encrypts and decrypts the frames of one connection.
///
/// Each direction has its own key and counts its frames; the count is the
/// nonce, so a frame that is replayed, dropped or reordered fails to open.
class SecureChannel {
  /// Creates the channel from the handshake's [keys].
  SecureChannel(SessionKeys keys)
    : _sendKey = keys.sendKey,
      _receiveKey = keys.receiveKey;

  final Uint8List _sendKey;
  final Uint8List _receiveKey;
  int _sent = 0;
  int _received = 0;

  static Uint8List _nonce(int counter) {
    final nonce = Uint8List(12);
    ByteData.sublistView(nonce).setUint64(4, counter);
    return nonce;
  }

  /// [plaintext], encrypted for the other phone.
  Uint8List seal(List<int> plaintext) =>
      chachaPolySeal(_sendKey, _nonce(_sent++), plaintext);

  /// The plaintext of the next frame from the other phone; throws a
  /// [LinkProtocolException] when it does not open.
  Uint8List open(List<int> sealed) {
    final plaintext = chachaPolyOpen(_receiveKey, _nonce(_received), sealed);
    if (plaintext == null) {
      throw const LinkProtocolException('frame does not decrypt');
    }
    _received++;
    return plaintext;
  }
}
