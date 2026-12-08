/// How phones find each other on the local network.
library;

import 'handshake.dart';

/// The DNS-SD service type Tradai phones announce (mDNS on the local
/// network, `NsdManager` on Android).
const String linkServiceType = '_tradai._tcp';

/// The TCP port a phone listens on when it is free. A phone that joined
/// another phone's hotspot also calls this port on its gateway, which is
/// that phone, in case discovery does not work there.
const int defaultLinkPort = 47862;

/// What a phone announces: where it listens and who it is.
class LinkAdvert {
  /// Creates the announcement.
  const LinkAdvert({required this.port, required this.identity});

  /// The listening port.
  final int port;

  /// The phone.
  final LinkIdentity identity;

  /// The TXT attributes of the DNS-SD service.
  Map<String, String> get attributes => {
    'id': identity.id,
    'name': identity.name,
    'lang': identity.language,
    'v': '$linkProtocolVersion',
  };
}

/// A service found on the network, resolved to an address.
class DiscoveredService {
  /// Creates the service.
  const DiscoveredService({
    required this.key,
    required this.host,
    required this.port,
    required this.attributes,
  });

  /// Identifies the service while it is announced (its DNS-SD name).
  final String key;

  /// Its address.
  final String host;

  /// Its port.
  final int port;

  /// Its TXT attributes.
  final Map<String, String> attributes;

  /// The phone this service announces; null when the attributes are not a
  /// Tradai phone's.
  LinkIdentity? get identity {
    try {
      return LinkIdentity.fromJson({
        'id': attributes['id'],
        'name': attributes['name'] ?? '',
        'lang': attributes['lang'],
      });
    } on LinkProtocolException {
      return null;
    }
  }
}

/// A change in the services on the network.
sealed class DiscoveryEvent {
  const DiscoveryEvent();
}

/// A service appeared (or its address changed).
final class ServiceFound extends DiscoveryEvent {
  /// Creates the event.
  const ServiceFound(this.service);

  /// The service.
  final DiscoveredService service;
}

/// A service is gone.
final class ServiceLost extends DiscoveryEvent {
  /// Creates the event.
  const ServiceLost(this.key);

  /// The [DiscoveredService.key] of the service.
  final String key;
}

/// Announcing this phone and finding the others; implemented by the
/// platform bridge and by fakes in tests.
abstract interface class LinkDiscovery {
  /// Announces [advert], replacing an earlier announcement.
  Future<void> advertise(LinkAdvert advert);

  /// Stops announcing.
  Future<void> stopAdvertising();

  /// The Tradai services on the network while the stream is listened to.
  Stream<DiscoveryEvent> browse();

  /// The IPv4 gateway of the Wi-Fi network this phone is on, if any.
  Future<String?> gateway();

  /// While [active], keeps the Wi-Fi from sleeping between packets, so
  /// messages arrive without the power-save delay.
  Future<void> setActive(bool active);
}
