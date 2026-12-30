import 'package:tradai/link/handshake.dart';
import 'package:tradai/link/link_service.dart';
import 'package:tradai/ui/link_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fits.dart';

const _peer = LinkIdentity(
  id: 'fedcba9876543210',
  name: 'Samsung Galaxy A14 5G',
  language: 'uk',
);

/// Its packs are installed.
const _spanish = LinkIdentity(
  id: '0011223344556677',
  name: 'Samsung Galaxy A14 5G',
  language: 'es',
);

Future<List<String>> _addresses() async => const ['192.168.100.140'];

Widget _link() => const LinkScreen(addresses: _addresses);

void main() => checkFits([
  FitCase(
    'link, phones nearby',
    _link,
    prepare: (link) => link.set(
      nearby: const [
        NearbyPhone(identity: _peer, host: '192.168.100.141', port: 47862),
      ],
    ),
  ),
  FitCase(
    'link, incoming code',
    _link,
    prepare: (link) => link.set(
      phase: LinkPhase.pairing,
      pairing: const Pairing(peer: _peer, code: '042917', incoming: true),
    ),
  ),
  FitCase(
    'link, outgoing code',
    _link,
    prepare: (link) => link.set(
      phase: LinkPhase.pairing,
      pairing: const Pairing(peer: _peer, code: '042917', incoming: false),
    ),
  ),
  FitCase(
    'link, connected, packs missing',
    _link,
    prepare: (link) => link.set(phase: LinkPhase.connected, partner: _peer),
  ),
  FitCase(
    'link, connected',
    _link,
    prepare: (link) => link.set(phase: LinkPhase.connected, partner: _spanish),
  ),
  FitCase(
    'link, reconnecting',
    _link,
    prepare: (link) =>
        link.set(phase: LinkPhase.reconnecting, partner: _spanish),
  ),
  FitCase(
    'link, ended',
    _link,
    prepare: (link) => link.set(phase: LinkPhase.ended, partner: _spanish),
  ),
]);
