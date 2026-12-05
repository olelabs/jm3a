// NsdLanBonjour (the real Bonjour adapter) against a fake nsd platform.
//
// Regression: on the iOS simulator the plugin had already found a room by
// the time startDiscovery() returned; its listeners only hear about later
// additions, so that room never reached the join screen. The adapter now
// replays what the discovery already holds.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
// Transitive dependency of `nsd`; only the test needs its platform seam.
// ignore: depend_on_referenced_packages
import 'package:nsd_platform_interface/nsd_platform_interface.dart';
import 'package:jma3a/features/offline/services/lan_discovery.dart';
import 'package:jma3a/features/offline/services/lan_service.dart';

class _FakeNsd extends NsdPlatformInterface {
  _FakeNsd(this.preFound);
  final List<Service> preFound;
  Discovery? discovery;

  @override
  Future<Discovery> startDiscovery(
    String serviceType, {
    bool autoResolve = true,
    IpLookupType ipLookupType = IpLookupType.none,
  }) async {
    final d = Discovery('fake');
    preFound.forEach(d.add); // found before the caller can listen
    return discovery = d;
  }

  @override
  Future<void> stopDiscovery(Discovery discovery) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Service _room(String name, String sid) => Service(
  name: name,
  type: kLanServiceType,
  port: kLanDataPort,
  host: '$name.local.',
  txt: {
    'v': Uint8List.fromList(utf8.encode(kLanProtocolVersion)),
    'sid': Uint8List.fromList(utf8.encode(sid)),
    'gt': Uint8List.fromList(utf8.encode('meme_game')),
    'hn': Uint8List.fromList(utf8.encode(name)),
  },
);

void main() {
  test('rooms found before the listener attaches are still reported', () async {
    final fake = _FakeNsd([_room('Early', 'early-1')]);
    NsdPlatformInterface.instance = fake;

    final seen = <(String, bool)>[];
    await const NsdLanBonjour().browse((s, found) => seen.add((s.name, found)));
    expect(seen, [('Early', true)]);

    // Later additions and losses still arrive through the listener.
    final late = _room('Late', 'late-1');
    fake.discovery!.add(late);
    fake.discovery!.remove(late);
    expect(seen, [('Early', true), ('Late', true), ('Late', false)]);
  });

  test('iOS-style resolve (host name, no addresses) still yields a room', () {
    final s = _room('Mac', 'mac-1');
    final room = decodeLanTxt(s.txt, port: s.port, host: s.host);
    expect(room?.hostAddress, 'Mac.local');
  });
}
