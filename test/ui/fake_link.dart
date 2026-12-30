import 'dart:async';

import 'package:tradai/conversation/partner.dart';
import 'package:tradai/link/handshake.dart';
import 'package:tradai/link/link_service.dart';

import '../link/fakes.dart' show FakeDiscovery, FakeNetwork;

/// A [LinkService] whose state the test sets, without a network: for the
/// screens. The real one is tested in test/link/.
class FakeLinkService extends LinkService {
  FakeLinkService() : super(discovery: FakeDiscovery(FakeNetwork()));

  /// What the screens asked of the link, one line per call.
  final List<String> calls = [];

  /// What the conversation sent to the other phone.
  final List<String> sent = [];

  LinkPhase phaseValue = LinkPhase.off;
  List<NearbyPhone> nearbyValue = [];
  Pairing? pairingValue;
  LinkIdentity? partnerValue;
  LinkProblem? problemValue;
  bool dialingValue = false;
  int? portValue = 47862;
  LinkIdentity? meValue;

  final StreamController<PartnerEvent> eventsValue =
      StreamController<PartnerEvent>.broadcast();

  /// Sets the state, as the network would, and tells the screens.
  void set({
    LinkPhase? phase,
    List<NearbyPhone>? nearby,
    Pairing? pairing,
    LinkIdentity? partner,
    LinkProblem? problem,
    bool? dialing,
    bool clearPairing = false,
  }) {
    phaseValue = phase ?? phaseValue;
    nearbyValue = nearby ?? nearbyValue;
    pairingValue = clearPairing ? null : (pairing ?? pairingValue);
    partnerValue = partner ?? partnerValue;
    problemValue = problem ?? problemValue;
    dialingValue = dialing ?? dialingValue;
    notifyListeners();
  }

  @override
  LinkPhase get phase => phaseValue;

  @override
  LinkIdentity? get me => meValue;

  @override
  int? get port => portValue;

  @override
  List<NearbyPhone> get nearby => nearbyValue;

  @override
  bool get dialing => dialingValue;

  @override
  Pairing? get pairing => pairingValue;

  @override
  LinkIdentity? get partner => partnerValue;

  @override
  LinkProblem? get problem => problemValue;

  @override
  void clearProblem() {
    calls.add('clearProblem');
    problemValue = null;
    notifyListeners();
  }

  @override
  String get partnerName => partnerValue?.name ?? '';

  @override
  String get partnerLanguage => partnerValue?.language ?? '';

  @override
  Stream<PartnerEvent> get events => eventsValue.stream;

  @override
  Future<void> start({required String name, required String language}) async {
    calls.add('start $name $language');
    meValue = LinkIdentity(
      id: '0123456789abcdef',
      name: name,
      language: language,
    );
    if (phaseValue == LinkPhase.off || phaseValue == LinkPhase.ended) {
      set(phase: LinkPhase.searching);
    }
  }

  @override
  Future<void> stop() async {
    calls.add('stop');
    set(phase: LinkPhase.off);
  }

  Completer<void>? _ringing;

  /// Starts a call that rings until [endCall] or [cancelCall].
  Future<void> _ring(String call) {
    calls.add(call);
    final ringing = _ringing = Completer<void>();
    set(dialing: true);
    return ringing.future;
  }

  /// Ends the call being made, as the network would: answered or not.
  void endCall() {
    _ringing?.complete();
    _ringing = null;
    set(dialing: false);
  }

  @override
  Future<void> connect(NearbyPhone phone) =>
      _ring('connect ${phone.identity.name}');

  @override
  Future<void> connectTo(String host, int port, {String? peerId}) =>
      _ring('connectTo $host:$port');

  @override
  void cancelCall() {
    calls.add('cancelCall');
    endCall();
  }

  @override
  Future<void> confirmCode() async => calls.add('confirmCode');

  @override
  void declineCode() => calls.add('declineCode');

  @override
  void setLanguage(String language) {
    if (meValue?.language == language) return;
    calls.add('setLanguage $language');
    meValue = meValue?.withLanguage(language);
  }

  @override
  void sendLanguage(String language) => setLanguage(language);

  @override
  void sendSpeech({required bool talking, double? level}) =>
      sent.add('speech $talking');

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
  }) => sent.add('final $utterance $text');

  @override
  void sendHeard(
    int utterance, {
    String translation = '',
    bool done = false,
    bool failed = false,
    bool dropped = false,
  }) => sent.add('heard $utterance $translation');
}
