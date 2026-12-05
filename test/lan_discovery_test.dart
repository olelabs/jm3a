// LAN discovery: protocol codecs, address selection, the room registry and
// the LanService host/joiner flow over real loopback sockets with a fake
// Bonjour layer.
//
// SIMULATED: no physical devices. Bonjour itself (Android NsdManager / iOS
// NetService) is faked; the iOS Local Network permission and multicast
// policy cannot be exercised here and need real-device validation.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jma3a/features/games/engine/base_game_engine.dart';
import 'package:jma3a/features/offline/data/offline_game_provider.dart';
import 'package:jma3a/features/offline/domain/offline_session.dart';
import 'package:jma3a/features/offline/services/lan_discovery.dart';
import 'package:jma3a/features/offline/services/lan_service.dart';

LanRoomDescriptor room({
  String sid = 'session-1',
  String host = 'Sara',
  String address = '192.168.1.20',
  int port = kLanDataPort,
  GameType type = GameType.neverHaveIEver,
  int players = 1,
  DateTime? at,
}) => LanRoomDescriptor(
  sessionId: sid,
  hostName: host,
  hostAddress: address,
  port: port,
  gameType: type,
  playerCount: players,
  maxPlayers: 12,
  packName: 'Classics',
  advertisedAt: at ?? DateTime(2026),
  maxRounds: 7,
  turnTimerSeconds: 30,
  allowSpicy: true,
  allowSkip: false,
);

class FakeBonjour implements LanBonjour {
  final registered = <(String, int, Map<String, Uint8List>)>[];
  int unregisterCount = 0;
  void Function(LanBonjourSighting, bool)? onEvent;
  Object? registerError;
  Object? browseError;
  bool browsing = false;

  @override
  Future<Object> register(
    String name,
    int port,
    Map<String, Uint8List> txt,
  ) async {
    if (registerError != null) throw registerError!;
    registered.add((name, port, txt));
    return registered.length;
  }

  @override
  Future<void> unregister(Object handle) async => unregisterCount++;

  @override
  Future<Object> browse(
    void Function(LanBonjourSighting, bool) onEvent,
  ) async {
    if (browseError != null) throw browseError!;
    this.onEvent = onEvent;
    browsing = true;
    return 'browse';
  }

  @override
  Future<void> stopBrowse(Object handle) async => browsing = false;
}

Future<List<LanIfaceAddress>> loopbackIfaces() async => const [
  LanIfaceAddress('lo0', '127.0.0.1'),
  LanIfaceAddress('en0', '192.168.1.20'),
];

void main() {
  setUpAll(() => dotenv.testLoad(fileInput: ''));

  group('UDP datagram codec', () {
    test('round-trips and takes the address from the packet source', () {
      final bytes = encodeLanDatagram(room(address: '10.9.9.9'));
      final parsed = parseLanDatagram(bytes, '192.168.1.44')!;
      expect(parsed.sessionId, 'session-1');
      expect(parsed.hostAddress, '192.168.1.44');
      expect(parsed.gameType, GameType.neverHaveIEver);
      expect(parsed.maxRounds, 7);
      expect(parsed.turnTimerSeconds, 30);
      expect(parsed.allowSpicy, isTrue);
      expect(parsed.allowSkip, isFalse);
    });

    test('accepts the exact packet older Android builds send', () {
      final legacy = utf8.encode(
        jsonEncode({
          'session_id': 'old',
          'host_name': 'Ahmed',
          'host_address': '0.0.0.0',
          'port': 47890,
          'game_type': 'truth_or_dare',
          'player_count': 2,
          'max_players': 12,
          'pack_name': 'P',
          'ts': 1,
          'max_rounds': 10,
          'turn_timer_secs': 0,
          'allow_spicy': false,
          'allow_skip': true,
        }),
      );
      final r = parseLanDatagram(legacy, '192.168.0.7')!;
      expect(r.hostName, 'Ahmed');
      expect(r.playerCount, 2);
      expect(r.hostAddress, '192.168.0.7');
    });

    test('rejects invalid packets', () {
      final bad = <List<int>>[
        [],
        utf8.encode('M-SEARCH * HTTP/1.1\r\n'), // SSDP on the same group
        utf8.encode('[1,2,3]'),
        utf8.encode('{"session_id": 5}'),
        utf8.encode(jsonEncode({...room().toJson(), 'game_type': 'chess'})),
        utf8.encode(jsonEncode({...room().toJson(), 'port': 70000})),
        utf8.encode(jsonEncode({...room().toJson(), 'session_id': ''})),
        [0xff, 0xfe, 0x00],
        List.filled(kLanMaxAdvertBytes + 1, 0x20),
      ];
      for (final b in bad) {
        expect(parseLanDatagram(b, '192.168.1.2'), isNull, reason: '$b');
      }
    });
  });

  group('Bonjour TXT codec', () {
    test('round-trips a room', () {
      final txt = encodeLanTxt(room(), hostIp: '192.168.1.20');
      for (final v in txt.values) {
        expect(v.length, lessThan(255));
      }
      final r = decodeLanTxt(
        txt,
        port: 47890,
        addresses: const ['192.168.1.20'],
      )!;
      expect(r.sessionId, 'session-1');
      expect(r.hostName, 'Sara');
      expect(r.gameType, GameType.neverHaveIEver);
      expect(r.playerCount, 1);
      expect(r.maxRounds, 7);
      expect(r.allowSpicy, isTrue);
      expect(r.allowSkip, isFalse);
      expect(r.hostAddress, '192.168.1.20');
    });

    test('long Arabic host names are clipped by bytes, not corrupted', () {
      final name = 'سارة' * 60;
      final txt = encodeLanTxt(room(host: name));
      expect(txt['hn']!.length, lessThanOrEqualTo(120));
      final decoded = utf8.decode(txt['hn']!); // must still be valid UTF-8
      expect(name.startsWith(decoded), isTrue);
    });

    test('foreign or broken records are ignored', () {
      Map<String, Uint8List> t(Map<String, String> m) => {
        for (final e in m.entries)
          e.key: Uint8List.fromList(utf8.encode(e.value)),
      };
      expect(decodeLanTxt(null, port: 1), isNull);
      expect(decodeLanTxt(t({'v': '1', 'sid': 'x'}), port: 1), isNull);
      expect(
        decodeLanTxt(
          t({'v': '2', 'sid': 'x', 'gt': 'meme_game'}),
          port: 1,
          addresses: const ['192.168.1.2'],
        ),
        isNull,
        reason: 'unknown protocol version',
      );
      expect(
        decodeLanTxt(
          t({'v': '1', 'sid': 'x', 'gt': 'meme_game'}),
          port: null,
          addresses: const ['192.168.1.2'],
        ),
        isNull,
      );
    });

    test('join address: resolved IPv4, then TXT ip, then host name', () {
      expect(
        chooseJoinAddress(
          resolved: const ['169.254.3.3', '192.168.1.9'],
          txtIp: '10.0.0.2',
          host: 'iPhone.local.',
        ),
        '192.168.1.9',
      );
      expect(
        chooseJoinAddress(
          resolved: const [],
          txtIp: '10.0.0.2',
          host: 'iPhone.local.',
        ),
        '10.0.0.2',
      );
      expect(
        chooseJoinAddress(resolved: const [], host: 'iPhone.local.'),
        'iPhone.local',
      );
      expect(chooseJoinAddress(resolved: const []), isNull);
    });

    test('instance names are unique per session and fit DNS-SD limits', () {
      final a = lanServiceInstanceName(room(sid: 'aaaaaaaa-1'));
      final b = lanServiceInstanceName(room(sid: 'bbbbbbbb-1'));
      expect(a, isNot(b));
      final long = lanServiceInstanceName(room(host: 'محمد' * 40));
      expect(utf8.encode(long).length, lessThanOrEqualTo(63));
    });
  });

  group('interface / address selection', () {
    test('iPhone on Wi-Fi with cellular, VPN and AWDL: picks en0', () {
      expect(
        pickLanAddress(const [
          LanIfaceAddress('pdp_ip0', '10.122.33.4'),
          LanIfaceAddress('utun3', '10.8.0.2'),
          LanIfaceAddress('awdl0', '169.254.9.9'),
          LanIfaceAddress('ap1', '192.168.99.1'),
          LanIfaceAddress('en0', '192.168.1.37'),
          LanIfaceAddress('lo0', '127.0.0.1'),
        ]),
        '192.168.1.37',
      );
    });

    test('Android on Wi-Fi with mobile data: picks wlan0', () {
      expect(
        pickLanAddress(const [
          LanIfaceAddress('rmnet_data0', '100.70.1.2'),
          LanIfaceAddress('wlan0', '192.168.0.12'),
        ]),
        '192.168.0.12',
      );
    });

    test('phone sharing its hotspot can host', () {
      expect(
        pickLanAddress(const [
          LanIfaceAddress('rmnet_data0', '100.70.1.2'),
          LanIfaceAddress('ap0', '192.168.43.1'),
        ]),
        '192.168.43.1',
      );
      expect(
        pickLanAddress(const [
          LanIfaceAddress('pdp_ip0', '10.1.1.1'),
          LanIfaceAddress('bridge100', '172.20.10.1'),
        ]),
        '172.20.10.1',
      );
    });

    test('cellular only / no network: no LAN address', () {
      expect(
        pickLanAddress(const [LanIfaceAddress('pdp_ip0', '10.1.1.1')]),
        isNull,
      );
      expect(pickLanAddress(const []), isNull);
      expect(
        pickLanAddress(const [LanIfaceAddress('en0', '169.254.1.2')]),
        isNull,
        reason: 'self-assigned (no DHCP) is not a usable LAN',
      );
    });

    test('regression: subnet broadcast is a real address', () {
      // Was '\${parts[0]}…' — a literal string, never a valid address.
      expect(subnetBroadcastFor('192.168.1.37'), '192.168.1.255');
      expect(subnetBroadcastFor('not-an-ip'), isNull);
      expect(
        lanAddresses(const [
          LanIfaceAddress('lo0', '127.0.0.1'),
          LanIfaceAddress('en0', '192.168.1.37'),
          LanIfaceAddress('pdp_ip0', '10.0.0.1'),
        ]),
        ['192.168.1.37'],
      );
    });

    test('manual address entry', () {
      expect(parseManualHost(' 192.168.1.20 '), ('192.168.1.20', 47890));
      expect(parseManualHost('192.168.1.20:5000'), ('192.168.1.20', 5000));
      for (final bad in ['', 'abc', '192.168.1', '192.168.1.20:0', '1.2.3.4:x']) {
        expect(parseManualHost(bad), isNull, reason: bad);
      }
    });
  });

  group('room registry', () {
    final t0 = DateTime(2026, 1, 1, 12);

    test('multiple rooms on the same network are all listed', () {
      final reg = LanRoomRegistry()
        ..seenViaUdp(room(sid: 'a', host: 'Zed'), t0)
        ..seenViaBonjour('Amal x', room(sid: 'b', host: 'Amal'), t0);
      expect(reg.rooms(t0).map((r) => r.sessionId), ['b', 'a']);
    });

    test('duplicate advertisements (both channels, repeats) show once', () {
      final reg = LanRoomRegistry();
      for (var i = 0; i < 5; i++) {
        reg.seenViaUdp(room(players: i), t0.add(Duration(seconds: i)));
      }
      reg.seenViaBonjour('Sara 1', room(players: 9), t0);
      final rooms = reg.rooms(t0.add(const Duration(seconds: 5)));
      expect(rooms, hasLength(1));
      expect(reg.sourcesOf('session-1', t0.add(const Duration(seconds: 5))), {
        LanRoomSource.udp,
        LanRoomSource.bonjour,
      });
    });

    test('UDP rooms expire when the host stops advertising', () {
      final reg = LanRoomRegistry()..seenViaUdp(room(), t0);
      expect(reg.rooms(t0.add(kLanUdpRoomTtl)), hasLength(1));
      expect(
        reg.rooms(t0.add(kLanUdpRoomTtl + const Duration(seconds: 1))),
        isEmpty,
      );
    });

    test('Bonjour rooms stay while published and go when lost', () {
      final reg = LanRoomRegistry()..seenViaBonjour('Sara 1', room(), t0);
      // No refresh needed: still there an hour later.
      expect(reg.rooms(t0.add(const Duration(hours: 1))), hasLength(1));
      final lostAt = t0.add(const Duration(hours: 1));
      reg.lostViaBonjour('Sara 1', lostAt);
      expect(reg.rooms(lostAt.add(const Duration(seconds: 1))), hasLength(1));
      expect(
        reg.rooms(lostAt.add(kLanBonjourLostGrace + const Duration(seconds: 1))),
        isEmpty,
        reason: 'host disappeared',
      );
    });

    test('host re-registering (lost then found) does not drop the room', () {
      final reg = LanRoomRegistry()..seenViaBonjour('Sara 1', room(), t0);
      reg.lostViaBonjour('Sara 1', t0);
      reg.seenViaBonjour('Sara 1', room(players: 3), t0.add(
        const Duration(seconds: 1),
      ));
      final later = t0.add(const Duration(minutes: 5));
      expect(reg.rooms(later).single.playerCount, 3);
    });

    test('clear() recovers from a network change', () {
      final reg = LanRoomRegistry()
        ..seenViaUdp(room(sid: 'a'), t0)
        ..seenViaBonjour('b', room(sid: 'b'), t0)
        ..clear();
      expect(reg.rooms(t0), isEmpty);
      reg.seenViaUdp(room(sid: 'c'), t0);
      expect(reg.rooms(t0).single.sessionId, 'c');
    });

    test('lost for an unknown service is ignored', () {
      final reg = LanRoomRegistry()..lostViaBonjour('nobody', t0);
      expect(reg.rooms(t0), isEmpty);
    });
  });

  group('LanService discovery (fake Bonjour, UDP off)', () {
    test('a Bonjour sighting becomes a room; lost removes it', () async {
      var now = DateTime(2026, 1, 1);
      final bonjour = FakeBonjour();
      final lan = LanService(
        bonjour: bonjour,
        interfaces: loopbackIfaces,
        enableUdp: false,
        clock: () => now,
      );
      final status = await lan.startDiscovery();
      expect(status.bonjour, isTrue);
      expect(status.isFailing, isFalse);

      final updates = <List<LanRoomDescriptor>>[];
      final sub = lan.roomsStream.listen(updates.add);
      final txt = encodeLanTxt(room(), hostIp: '192.168.1.20');
      bonjour.onEvent!(
        LanBonjourSighting(
          name: 'Sara 1',
          port: 47890,
          txt: txt,
          addresses: const ['192.168.1.20'],
          host: 'Saras-iPhone.local.',
        ),
        true,
      );
      // The same room again (duplicate) and an unrelated service.
      bonjour.onEvent!(
        LanBonjourSighting(name: 'Sara 1', port: 47890, txt: txt),
        true,
      );
      bonjour.onEvent!(
        const LanBonjourSighting(name: 'printer', port: 631),
        true,
      );
      await Future<void>.delayed(Duration.zero);
      expect(updates.last.single.hostAddress, '192.168.1.20');

      bonjour.onEvent!(const LanBonjourSighting(name: 'Sara 1'), false);
      now = now.add(kLanBonjourLostGrace + const Duration(seconds: 1));
      expect(lan.rooms, isEmpty);
      await sub.cancel();
      await lan.stop();
      expect(bonjour.browsing, isFalse);
    });

    test('UDP datagrams reach the same list (legacy hosts)', () async {
      final lan = LanService(
        bonjour: FakeBonjour(),
        interfaces: loopbackIfaces,
        enableUdp: false,
      );
      await lan.startDiscovery();
      lan.debugOnDatagram(encodeLanDatagram(room(sid: 'udp')), '192.168.1.5');
      lan.debugOnDatagram(utf8.encode('garbage'), '192.168.1.6');
      expect(lan.rooms.single.hostAddress, '192.168.1.5');
      await lan.stop();
    });

    test('discovery that cannot start reports it instead of failing '
        'silently', () async {
      final bonjour = FakeBonjour()
        ..browseError = Exception('NetService error -72008');
      final lan = LanService(
        bonjour: bonjour,
        interfaces: loopbackIfaces,
        enableUdp: false,
      );
      final status = await lan.startDiscovery();
      expect(status.isFailing, isTrue);
      expect(status.looksLikePermissionDenied, isTrue);
      await lan.stop();
    });

    test('restarting discovery recovers (fresh list, browsing again)', () async {
      final bonjour = FakeBonjour();
      final lan = LanService(
        bonjour: bonjour,
        interfaces: loopbackIfaces,
        enableUdp: false,
      );
      await lan.startDiscovery();
      lan.debugOnDatagram(encodeLanDatagram(room()), '192.168.1.5');
      expect(lan.rooms, hasLength(1));
      await lan.startDiscovery();
      expect(lan.rooms, isEmpty);
      expect(bonjour.browsing, isTrue);
      await lan.stop();
    });
  });

  group('LanService host + joiner over loopback', () {
    late FakeBonjour hostBonjour;
    late LanService host;
    late LanService joiner;

    setUp(() {
      hostBonjour = FakeBonjour();
      host = LanService(
        bonjour: hostBonjour,
        interfaces: loopbackIfaces,
        enableUdp: false,
        dataPort: 0, // ephemeral
      );
      joiner = LanService(
        bonjour: FakeBonjour(),
        interfaces: loopbackIfaces,
        enableUdp: false,
      );
    });

    tearDown(() async {
      await joiner.stop();
      await host.stop();
    });

    test('host advertisement: registers a Bonjour service with the room '
        'and its LAN address', () async {
      final status = await host.startHost(descriptor: room(address: '0.0.0.0'));
      expect(status.bonjour, isTrue);
      expect(status.lanAddress, '192.168.1.20');
      final (name, port, txt) = hostBonjour.registered.single;
      expect(port, host.boundPort);
      expect(name, contains('Sara'));
      final decoded = decodeLanTxt(txt, port: port)!;
      expect(decoded.sessionId, 'session-1');
      expect(decoded.hostAddress, '192.168.1.20', reason: 'TXT ip fallback');
    });

    test('Bonjour failure is reported but hosting still works', () async {
      hostBonjour.registerError = Exception('denied');
      final status = await host.startHost(descriptor: room());
      expect(status.bonjour, isFalse);
      expect(status.isFailing, isTrue);
      expect(host.boundPort, isNotNull);
    });

    test('player count changes re-publish the room', () async {
      await host.startHost(descriptor: room());
      host.updateAdvertisedRoom(playerCount: 3);
      await Future<void>.delayed(const Duration(milliseconds: 1000));
      expect(hostBonjour.unregisterCount, 1);
      final txt = hostBonjour.registered.last.$3;
      expect(utf8.decode(txt['pc']!), '3');
    });

    Future<LanMessage> join(String pid, String name) async {
      final first = joiner.messageStream.first;
      await joiner.connectToHost(
        room: room(address: '127.0.0.1', port: host.boundPort!),
        playerId: pid,
        playerName: name,
      );
      return first.timeout(const Duration(seconds: 5));
    }

    test('joiner connects and receives the joinAck', () async {
      await host.startHost(descriptor: room());
      final peers = host.peerStream.first;
      final ack = await join('p1', 'Amal');
      expect(ack.type, LanMessageType.joinAck);
      expect(ack.payload['session_id'], 'session-1');
      expect((await peers).single.playerName, 'Amal');
    });

    test('refused join (room full) tells the joiner why', () async {
      await host.startHost(descriptor: room());
      host.admission = (_) => LanLeaveReason.roomFull;
      final msg = await join('p1', 'Amal');
      expect(msg.type, LanMessageType.leave);
      expect(msg.payload['reason'], LanLeaveReason.roomFull);
    });

    test('invalid join (empty player id) is refused', () async {
      await host.startHost(descriptor: room());
      final msg = await join('', 'Amal');
      expect(msg.type, LanMessageType.leave);
    });

    test('host disappearing is reported to the joiner', () async {
      await host.startHost(descriptor: room());
      await join('p1', 'Amal');
      final lost = joiner.disconnectStream.first;
      await host.stop();
      expect(await lost.timeout(const Duration(seconds: 5)), 'p1');
    });

    test('same player reconnecting replaces the old connection', () async {
      await host.startHost(descriptor: room());
      await join('p1', 'Amal');
      final second = LanService(
        bonjour: FakeBonjour(),
        interfaces: loopbackIfaces,
        enableUdp: false,
      );
      final ack = second.messageStream.first;
      await second.connectToHost(
        room: room(address: '127.0.0.1', port: host.boundPort!),
        playerId: 'p1',
        playerName: 'Amal',
      );
      await ack.timeout(const Duration(seconds: 5));
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(host.peers.where((p) => p.playerId == 'p1'), hasLength(1));
      await second.stop();
    });

    test('messages from sockets that never joined are ignored', () async {
      await host.startHost(descriptor: room());
      final got = <LanMessage>[];
      final sub = host.messageStream.listen(got.add);
      String chat(String from) =>
          '${LanMessage(type: LanMessageType.chat, senderId: from, payload: {'name': from, 'text': 'hi'}, ts: 1).toJson()}\n';

      // A raw connection that skips the join handshake.
      final stranger = await Socket.connect('127.0.0.1', host.boundPort!);
      stranger.add(utf8.encode(chat('stranger')));
      await stranger.flush();

      await join('p1', 'Amal');
      joiner.sendAction(LanMessage.fromJson(chat('p1').trim())!);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(got.map((m) => m.senderId), ['p1']);
      await sub.cancel();
      stranger.destroy();
    });
  });

  group('host seating (lanSeatPlayers)', () {
    const host = OfflinePlayer(id: 'h', name: 'Host');
    const a = OfflinePlayer(id: 'a', name: 'Amal', seatOrder: 1);
    const b = OfflinePlayer(id: 'b', name: 'Amal', seatOrder: 2);

    test('lobby mirrors connected peers (duplicate names keep own ids)', () {
      final seats = lanSeatPlayers(
        current: const [host],
        peers: const [(id: 'a', name: 'Amal'), (id: 'b', name: 'Amal')],
        gameStarted: false,
      );
      expect(seats.map((p) => p.id), ['h', 'a', 'b']);
    });

    test('mid-game a dropped player keeps the seat, marked disconnected', () {
      final seats = lanSeatPlayers(
        current: const [host, a, b],
        peers: const [(id: 'b', name: 'Amal')],
        gameStarted: true,
      );
      expect(seats.map((p) => p.id), ['h', 'a', 'b']);
      expect(seats[1].isConnected, isFalse);
      expect(seats[2].isConnected, isTrue);
    });

    test('mid-game a rejoining player is connected again', () {
      final seats = lanSeatPlayers(
        current: [host, a.copyWith(isConnected: false), b],
        peers: const [(id: 'a', name: 'Amal'), (id: 'b', name: 'Amal')],
        gameStarted: true,
      );
      expect(seats.every((p) => p.isConnected), isTrue);
    });
  });

  group('watchLanAddress (network change, no connectivity plugin)', () {
    test('emits only when the LAN address changes', () async {
      var ifaces = const [LanIfaceAddress('en0', '192.168.1.20')];
      final lan = LanService(
        bonjour: FakeBonjour(),
        interfaces: () async => ifaces,
        enableUdp: false,
      );
      final seen = <String?>[];
      final sub = lan
          .watchLanAddress(every: const Duration(milliseconds: 20))
          .listen(seen.add);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(seen, isEmpty, reason: 'the starting address is not a change');
      ifaces = const [LanIfaceAddress('en0', '10.0.0.7')];
      await Future<void>.delayed(const Duration(milliseconds: 80));
      ifaces = const [LanIfaceAddress('pdp_ip0', '100.64.1.2')];
      await Future<void>.delayed(const Duration(milliseconds: 80));
      await sub.cancel();
      expect(seen, ['10.0.0.7', null]);
    });
  });
}
