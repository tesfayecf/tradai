/// This phone's addresses on local networks, and addresses a person types:
/// for when the phones do not find each other on their own.
library;

import 'dart:io';

import 'discovery.dart';

/// Interfaces of mobile data, of tunnels and, on a computer running
/// tool/link_peer.dart, of containers: never where the other phone is.
final RegExp _notLocal = RegExp(
  r'^(rmnet|r_rmnet|ccmni|pdp|clat|v4-|tun|ppp|dummy|ims|seth|lo|docker|br-|veth|virbr)',
);

/// The private IPv4 addresses of this phone on its Wi-Fi network or its own
/// hotspot, for the other person to type in.
Future<List<String>> localAddresses() async {
  final List<NetworkInterface> interfaces;
  try {
    interfaces = await NetworkInterface.list(type: InternetAddressType.IPv4);
  } on SocketException {
    return const [];
  }
  return [
    for (final interface in interfaces)
      if (!_notLocal.hasMatch(interface.name))
        for (final address in interface.addresses)
          if (isPrivateIPv4(address.address)) address.address,
  ];
}

/// Whether [address] is an IPv4 address of a local network: 10/8,
/// 172.16/12 or 192.168/16.
bool isPrivateIPv4(String address) {
  final parsed = InternetAddress.tryParse(address);
  if (parsed == null || parsed.type != InternetAddressType.IPv4) return false;
  final [a, b, ...] = parsed.rawAddress;
  return a == 10 || (a == 172 && b >= 16 && b < 32) || (a == 192 && b == 168);
}

/// Reads an address a person typed: `192.168.1.23`, or with a port,
/// `192.168.1.23:47862`. Returns null when it is not one.
(String host, int port)? parseLinkAddress(String text) {
  final trimmed = text.trim();
  final colon = trimmed.lastIndexOf(':');
  final host = colon < 0 ? trimmed : trimmed.substring(0, colon);
  final parsed = InternetAddress.tryParse(host);
  if (parsed == null || parsed.type != InternetAddressType.IPv4) return null;
  if (colon < 0) return (parsed.address, defaultLinkPort);
  final port = int.tryParse(trimmed.substring(colon + 1));
  if (port == null || port < 1 || port > 65535) return null;
  return (parsed.address, port);
}
