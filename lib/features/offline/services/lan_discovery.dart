// LAN room discovery — protocol, address selection and the room registry.
//
// Pure Dart (no sockets, no plugins) so all of it is unit-tested; the I/O
// lives in lan_service.dart.
//
// Two advertisement channels carry the same room:
//
//  1. Bonjour / DNS-SD (mDNS), service type [kLanServiceType]. This is the
//     primary channel. It is the only one an iPhone can use to *announce* a
//     room: iOS drops broadcast/multicast UDP sent from plain sockets unless
//     the app holds Apple's restricted multicast entitlement, but it lets any
//     app publish and browse Bonjour services declared in Info.plist
//     (NSBonjourServices) once the user allows Local Network access.
//     Android's NsdManager speaks the same protocol, so iOS and Android see
//     each other's rooms.
//
//  2. The original UDP JSON datagram on [kLanDiscoveryPort] (multicast +
//     broadcast). Kept unchanged on the wire so Android builds that predate
//     Bonjour still find, and are found by, this build.
//
// The registry merges both by session id, so a room heard on both channels
// shows once.
import 'dart:convert';
import 'dart:typed_data';

import '../../games/engine/base_game_engine.dart';
import '../domain/offline_session.dart';

/// DNS-SD service type. Must match NSBonjourServices in ios/Runner/Info.plist.
const String kLanServiceType = '_jma3a._tcp';

/// TCP port the host's game server listens on.
const int kLanDataPort = 47890;

/// UDP port of the legacy datagram advertisement.
const int kLanDiscoveryPort = 47889;

/// Multicast group of the legacy datagram advertisement.
const String kLanDiscoveryGroup = '239.255.255.250';

/// Largest datagram / TXT payload we accept.
const int kLanMaxAdvertBytes = 8 * 1024;

/// Bumped only if the advertisement format changes incompatibly.
const String kLanProtocolVersion = '1';

/// A UDP-heard room disappears this long after its last datagram (hosts
/// send one per second).
const Duration kLanUdpRoomTtl = Duration(seconds: 10);

/// A Bonjour room reported "lost" lingers this long, so a host that
/// re-registers (player count changed, app resumed) does not flicker.
const Duration kLanBonjourLostGrace = Duration(seconds: 4);

// ── Game type wire values ────────────────────────────────────────────────────

/// Strict parse: unknown values are rejected rather than defaulting to a
/// game (protocol values are never translated text).
GameType? lanGameTypeFromWire(Object? s) => switch (s) {
  'truth_or_dare' => GameType.truthOrDare,
  'never_have_i_ever' => GameType.neverHaveIEver,
  'meme_game' => GameType.memeGame,
  _ => null,
};

// ── UDP datagram codec ───────────────────────────────────────────────────────

Uint8List encodeLanDatagram(LanRoomDescriptor room) =>
    Uint8List.fromList(utf8.encode(jsonEncode(room.toJson())));

/// Parses one discovery datagram. Returns null for anything that is not a
/// well-formed room advertisement (foreign SSDP traffic on the shared
/// multicast group, truncated packets, wrong types, unknown games…).
///
/// The host address is always the datagram's *source* address: the value
/// inside the packet is whatever the host guessed about itself and may be a
/// cellular or VPN address.
LanRoomDescriptor? parseLanDatagram(
  List<int> data,
  String sourceAddress, {
  DateTime? now,
}) {
  if (data.isEmpty || data.length > kLanMaxAdvertBytes) return null;
  Object? decoded;
  try {
    decoded = jsonDecode(utf8.decode(data));
  } catch (_) {
    return null;
  }
  if (decoded is! Map<String, dynamic>) return null;
  return _roomFromMap(decoded, hostAddress: sourceAddress, now: now);
}

LanRoomDescriptor? _roomFromMap(
  Map<String, dynamic> j, {
  required String hostAddress,
  DateTime? now,
}) {
  final sid = j['session_id'];
  final hostName = j['host_name'];
  final port = j['port'];
  final gameType = lanGameTypeFromWire(j['game_type']);
  if (sid is! String || sid.isEmpty || sid.length > 64) return null;
  if (hostName is! String) return null;
  if (port is! int || port <= 0 || port > 65535) return null;
  if (gameType == null) return null;
  int intOr(Object? v, int d) => v is int ? v : d;
  bool boolOr(Object? v, bool d) => v is bool ? v : d;
  final pack = j['pack_name'];
  return LanRoomDescriptor(
    sessionId: sid,
    hostName: hostName,
    hostAddress: hostAddress,
    port: port,
    gameType: gameType,
    playerCount: intOr(j['player_count'], 0),
    maxPlayers: intOr(j['max_players'], 6),
    packName: pack is String ? pack : '',
    advertisedAt: now ?? DateTime.now(),
    maxRounds: intOr(j['max_rounds'], 10),
    turnTimerSeconds: intOr(j['turn_timer_secs'], 0),
    allowSpicy: boolOr(j['allow_spicy'], false),
    allowSkip: boolOr(j['allow_skip'], true),
  );
}

// ── Bonjour TXT codec ────────────────────────────────────────────────────────

/// DNS-SD instance name for a room: readable in network tools, unique per
/// session (two hosts called "Sara" must not collide). Max 63 bytes.
String lanServiceInstanceName(LanRoomDescriptor room) {
  final suffix = room.sessionId.replaceAll('-', '');
  final short = suffix.length > 8 ? suffix.substring(0, 8) : suffix;
  var name = room.hostName.replaceAll(RegExp(r'[\x00-\x1F.\\]'), ' ').trim();
  if (name.isEmpty) name = 'Jma3a';
  // Trim by bytes, not characters: Arabic names are 2 bytes per letter.
  while (utf8.encode('$name $short').length > 63 && name.isNotEmpty) {
    name = name.substring(0, name.length - 1);
  }
  return '$name $short';
}

/// TXT record for a room. Each value must stay under 255 bytes, so text
/// fields are clipped. [hostIp] is a fallback for joiners whose platform
/// cannot resolve the service's host name.
Map<String, Uint8List> encodeLanTxt(LanRoomDescriptor room, {String? hostIp}) {
  Uint8List b(String s) => Uint8List.fromList(utf8.encode(s));
  return {
    'v': b(kLanProtocolVersion),
    'sid': b(room.sessionId),
    'hn': b(_clipBytes(room.hostName, 120)),
    'gt': b(room.gameType.toDbString()),
    'pc': b('${room.playerCount}'),
    'mp': b('${room.maxPlayers}'),
    'pn': b(_clipBytes(room.packName, 120)),
    'mr': b('${room.maxRounds}'),
    'tt': b('${room.turnTimerSeconds}'),
    'sp': b(room.allowSpicy ? '1' : '0'),
    'sk': b(room.allowSkip ? '1' : '0'),
    if (hostIp != null && hostIp.isNotEmpty) 'ip': b(hostIp),
  };
}

/// Builds a room from a resolved Bonjour service. [addresses] are the
/// resolved IPv4 addresses (if any) and [host] the service host name.
/// Returns null if the TXT record is not a Jma3a room.
LanRoomDescriptor? decodeLanTxt(
  Map<String, Uint8List?>? txt, {
  required int? port,
  List<String> addresses = const [],
  String? host,
  DateTime? now,
}) {
  if (txt == null || port == null || port <= 0 || port > 65535) return null;
  String? s(String k) {
    final v = txt[k];
    if (v == null) return null;
    try {
      return utf8.decode(v);
    } catch (_) {
      return null;
    }
  }

  if (s('v') != kLanProtocolVersion) return null;
  final sid = s('sid');
  final gt = lanGameTypeFromWire(s('gt'));
  if (sid == null || sid.isEmpty || gt == null) return null;

  final address = chooseJoinAddress(
    resolved: addresses,
    txtIp: s('ip'),
    host: host,
  );
  if (address == null) return null;

  int i(String k, int d) => int.tryParse(s(k) ?? '') ?? d;
  return LanRoomDescriptor(
    sessionId: sid,
    hostName: s('hn') ?? '',
    hostAddress: address,
    port: port,
    gameType: gt,
    playerCount: i('pc', 0),
    maxPlayers: i('mp', 6),
    packName: s('pn') ?? '',
    advertisedAt: now ?? DateTime.now(),
    maxRounds: i('mr', 10),
    turnTimerSeconds: i('tt', 0),
    allowSpicy: s('sp') == '1',
    allowSkip: s('sk') != '0',
  );
}

/// Picks what a joiner connects to: a resolved private IPv4 first, then the
/// IP the host put in its TXT record, then the mDNS host name.
String? chooseJoinAddress({
  required List<String> resolved,
  String? txtIp,
  String? host,
}) {
  final v4 = resolved.where(_isUsableIPv4).toList()
    ..sort((a, b) => _privateRank(a).compareTo(_privateRank(b)));
  if (v4.isNotEmpty) return v4.first;
  if (txtIp != null && _isUsableIPv4(txtIp)) return txtIp;
  if (host != null && host.isNotEmpty) {
    return host.endsWith('.') ? host.substring(0, host.length - 1) : host;
  }
  return null;
}

String _clipBytes(String s, int maxBytes) {
  var out = s;
  while (utf8.encode(out).length > maxBytes && out.isNotEmpty) {
    out = out.substring(0, out.length - 1);
  }
  return out;
}

// ── Interface / address selection ────────────────────────────────────────────

/// One IPv4 address on one interface (a test-friendly NetworkInterface).
class LanIfaceAddress {
  const LanIfaceAddress(this.interfaceName, this.address);
  final String interfaceName;
  final String address;
  @override
  String toString() => '$interfaceName=$address';
}

bool _isUsableIPv4(String a) {
  final p = a.split('.');
  if (p.length != 4) return false;
  final n = p.map(int.tryParse).toList();
  if (n.any((x) => x == null || x < 0 || x > 255)) return false;
  if (n[0] == 127 || n[0] == 0) return false; // loopback / unspecified
  if (n[0] == 169 && n[1] == 254) return false; // link-local
  if (n[0]! >= 224) return false; // multicast / reserved
  return true;
}

/// 0 = RFC 1918 private (a real LAN), 1 = anything else.
int _privateRank(String a) {
  final n = a.split('.').map(int.parse).toList();
  final private =
      n[0] == 10 ||
      (n[0] == 172 && n[1] >= 16 && n[1] <= 31) ||
      (n[0] == 192 && n[1] == 168);
  return private ? 0 : 1;
}

/// Interfaces that are never the shared Wi-Fi: cellular (pdp_ip, rmnet,
/// ccmni), VPN (utun, ipsec, tun, ppp), Apple peer-to-peer (awdl, llw),
/// loopback.
final RegExp _excludedIface = RegExp(
  r'^(lo|pdp_ip|rmnet|v4-rmnet|ccmni|utun|ipsec|tun|ppp|awdl|llw|dummy|p2p)',
  caseSensitive: false,
);

/// Preference among the rest. Wi-Fi first (iOS en0, Android wlan0), then
/// hotspot interfaces (Android ap0/swlan0, iOS bridge100) so a phone sharing
/// its hotspot can host, then wired.
int _ifaceRank(String name) {
  final n = name.toLowerCase();
  if (n == 'en0' || n == 'wlan0') return 0;
  if (n.startsWith('wlan')) return 1;
  if (n.startsWith('swlan') || n.startsWith('ap') || n.startsWith('bridge')) {
    return 2;
  }
  if (n.startsWith('en') || n.startsWith('eth')) return 3;
  return 4;
}

/// The address other devices on the LAN should use to reach this device,
/// or null when there is no usable LAN interface (Wi-Fi off, cellular only).
String? pickLanAddress(List<LanIfaceAddress> candidates) {
  final usable =
      candidates
          .where(
            (c) =>
                !_excludedIface.hasMatch(c.interfaceName) &&
                _isUsableIPv4(c.address),
          )
          .toList()
        ..sort((a, b) {
          final r = _ifaceRank(
            a.interfaceName,
          ).compareTo(_ifaceRank(b.interfaceName));
          if (r != 0) return r;
          return _privateRank(a.address).compareTo(_privateRank(b.address));
        });
  return usable.isEmpty ? null : usable.first.address;
}

/// Every LAN address worth broadcasting from (same filter as
/// [pickLanAddress], all of them).
List<String> lanAddresses(List<LanIfaceAddress> candidates) => candidates
    .where(
      (c) =>
          !_excludedIface.hasMatch(c.interfaceName) && _isUsableIPv4(c.address),
    )
    .map((c) => c.address)
    .toSet()
    .toList();

/// Directed broadcast for [address] assuming a /24 (Dart does not expose
/// the netmask; /24 is what phones and home routers use). Returns null for
/// an invalid address.
String? subnetBroadcastFor(String address) {
  if (!_isUsableIPv4(address)) return null;
  final p = address.split('.');
  return '${p[0]}.${p[1]}.${p[2]}.255';
}

/// Parses a user-typed "192.168.1.20" or "192.168.1.20:47890" for the
/// manual join fallback. Returns (address, port) or null.
(String, int)? parseManualHost(String input) {
  final t = input.trim();
  if (t.isEmpty) return null;
  final parts = t.split(':');
  if (parts.length > 2) return null;
  if (!_isUsableIPv4(parts[0])) return null;
  var port = kLanDataPort;
  if (parts.length == 2) {
    final p = int.tryParse(parts[1]);
    if (p == null || p <= 0 || p > 65535) return null;
    port = p;
  }
  return (parts[0], port);
}

// ── Room registry ────────────────────────────────────────────────────────────

enum LanRoomSource { udp, bonjour }

class _Entry {
  _Entry(this.room);
  LanRoomDescriptor room;
  DateTime? udpSeen;
  DateTime? bonjourLostAt;
  final Set<String> bonjourNames = {};
  bool get onBonjour => bonjourNames.isNotEmpty;
}

/// Rooms currently visible on the network, merged across channels.
///
/// * One entry per session id, however many times / channels it is heard.
/// * UDP rooms expire [kLanUdpRoomTtl] after the last datagram.
/// * Bonjour rooms stay until the service is reported lost, plus
///   [kLanBonjourLostGrace].
class LanRoomRegistry {
  final Map<String, _Entry> _bySession = {};
  final Map<String, String> _sessionByServiceName = {};

  void seenViaUdp(LanRoomDescriptor room, DateTime now) {
    final e = _bySession.putIfAbsent(room.sessionId, () => _Entry(room));
    e.room = room;
    e.udpSeen = now;
  }

  void seenViaBonjour(String serviceName, LanRoomDescriptor room, DateTime now) {
    final previous = _sessionByServiceName[serviceName];
    if (previous != null && previous != room.sessionId) {
      _bySession[previous]?.bonjourNames.remove(serviceName);
    }
    _sessionByServiceName[serviceName] = room.sessionId;
    final e = _bySession.putIfAbsent(room.sessionId, () => _Entry(room));
    // UDP carries the address the packet really came from; keep it unless
    // this is the first sighting.
    final keepAddress = e.udpSeen != null && e.room.hostAddress.isNotEmpty
        ? e.room.hostAddress
        : null;
    e.room = keepAddress == null
        ? room
        : room.copyWith(hostAddress: keepAddress);
    e.bonjourNames.add(serviceName);
    e.bonjourLostAt = null;
  }

  void lostViaBonjour(String serviceName, DateTime now) {
    final sid = _sessionByServiceName.remove(serviceName);
    if (sid == null) return;
    final e = _bySession[sid];
    if (e == null) return;
    e.bonjourNames.remove(serviceName);
    if (!e.onBonjour) e.bonjourLostAt = now;
  }

  /// Drops everything (discovery restarted, network changed).
  void clear() {
    _bySession.clear();
    _sessionByServiceName.clear();
  }

  bool _alive(_Entry e, DateTime now) {
    if (e.onBonjour) return true;
    final lost = e.bonjourLostAt;
    if (lost != null && now.difference(lost) <= kLanBonjourLostGrace) {
      return true;
    }
    final udp = e.udpSeen;
    return udp != null && now.difference(udp) <= kLanUdpRoomTtl;
  }

  /// Visible rooms, oldest-first stable order by host name then id.
  List<LanRoomDescriptor> rooms(DateTime now) {
    _bySession.removeWhere((_, e) => !_alive(e, now));
    _sessionByServiceName.removeWhere((_, sid) => !_bySession.containsKey(sid));
    final list = _bySession.values.map((e) => e.room).toList()
      ..sort((a, b) {
        final c = a.hostName.toLowerCase().compareTo(b.hostName.toLowerCase());
        return c != 0 ? c : a.sessionId.compareTo(b.sessionId);
      });
    return list;
  }

  /// Which channels currently see [sessionId] (for diagnostics/tests).
  Set<LanRoomSource> sourcesOf(String sessionId, DateTime now) {
    final e = _bySession[sessionId];
    if (e == null || !_alive(e, now)) return {};
    return {
      if (e.onBonjour || e.bonjourLostAt != null) LanRoomSource.bonjour,
      if (e.udpSeen != null && now.difference(e.udpSeen!) <= kLanUdpRoomTtl)
        LanRoomSource.udp,
    };
  }
}
