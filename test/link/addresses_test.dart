import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/link/addresses.dart';
import 'package:tradai/link/discovery.dart';

void main() {
  test('private IPv4 addresses are the local networks', () {
    for (final address in ['10.0.0.7', '172.16.4.1', '172.31.255.1']) {
      expect(isPrivateIPv4(address), isTrue, reason: address);
    }
    expect(isPrivateIPv4('192.168.43.1'), isTrue);
    for (final address in [
      '172.32.0.1',
      '100.64.0.1',
      '8.8.8.8',
      '127.0.0.1',
      'fe80::1',
      'phone',
    ]) {
      expect(isPrivateIPv4(address), isFalse, reason: address);
    }
  });

  test('a typed address, with or without a port', () {
    expect(parseLinkAddress(' 192.168.1.23 '), (
      '192.168.1.23',
      defaultLinkPort,
    ));
    expect(parseLinkAddress('192.168.1.23:5000'), ('192.168.1.23', 5000));
    for (final text in [
      '',
      'phone',
      '192.168.1',
      '192.168.1.23:',
      '192.168.1.23:99999',
      '192.168.1.23:0',
      '::1',
    ]) {
      expect(parseLinkAddress(text), isNull, reason: text);
    }
  });

  test('this computer\'s local addresses are all private', () async {
    final addresses = await localAddresses();
    expect(addresses.every(isPrivateIPv4), isTrue);
  });
}
