// // // // import 'dart:async';
// // // // import 'dart:convert';
// // // // import 'dart:io';

// // // // import '../../../core/utils/app_logger.dart';
// // // // import '../domain/offline_session.dart';

// // // // const _discoveryGroup = '239.255.255.250';
// // // // const _discoveryPort = 47889;
// // // // const _dataPort = 47890;
// // // // const _maxMessageBytes = 64 * 1024;

// // // // enum LanRole { host, client, none }

// // // // class LanPeerInfo {
// // // //   LanPeerInfo({
// // // //     required this.playerId,
// // // //     required this.playerName,
// // // //     required this.address,
// // // //     this.socket,
// // // //   });
// // // //   final String playerId;
// // // //   final String playerName;
// // // //   final InternetAddress address;
// // // //   Socket? socket;
// // // //   bool isConnected = true;
// // // //   DateTime lastSeen = DateTime.now();
// // // //   void touch() => lastSeen = DateTime.now();
// // // // }

// // // // class LanService {
// // // //   LanService._();
// // // //   static final LanService _instance = LanService._();
// // // //   static LanService get instance => _instance;

// // // //   LanRole _role = LanRole.none;
// // // //   bool get isHost => _role == LanRole.host;
// // // //   bool get isClient => _role == LanRole.client;
// // // //   bool get isRunning => _role != LanRole.none;

// // // //   ServerSocket? _server;
// // // //   Timer? _advertisingTimer;
// // // //   Timer? _pingTimer;
// // // //   final Map<String, LanPeerInfo> _peers = {};
// // // //   LanRoomDescriptor? _descriptor;

// // // //   Socket? _hostSocket;
// // // //   RawDatagramSocket? _listenSocket;

// // // //   // Fresh stream controllers — recreated on each start
// // // //   StreamController<LanRoomDescriptor> _roomCtrl = StreamController.broadcast();
// // // //   StreamController<LanMessage> _messageCtrl = StreamController.broadcast();
// // // //   StreamController<List<LanPeerInfo>> _peerCtrl = StreamController.broadcast();
// // // //   StreamController<String> _disconnectCtrl = StreamController.broadcast();

// // // //   Stream<LanRoomDescriptor> get roomStream => _roomCtrl.stream;
// // // //   Stream<LanMessage> get messageStream => _messageCtrl.stream;
// // // //   Stream<List<LanPeerInfo>> get peerStream => _peerCtrl.stream;
// // // //   Stream<String> get disconnectStream => _disconnectCtrl.stream;

// // // //   List<LanPeerInfo> get peers => List.unmodifiable(_peers.values);

// // // //   // ── Reset streams (called before each new session) ─────────────────────────
// // // //   void _resetStreams() {
// // // //     if (!_roomCtrl.isClosed) _roomCtrl.close().ignore();
// // // //     if (!_messageCtrl.isClosed) _messageCtrl.close().ignore();
// // // //     if (!_peerCtrl.isClosed) _peerCtrl.close().ignore();
// // // //     if (!_disconnectCtrl.isClosed) _disconnectCtrl.close().ignore();

// // // //     _roomCtrl = StreamController.broadcast();
// // // //     _messageCtrl = StreamController.broadcast();
// // // //     _peerCtrl = StreamController.broadcast();
// // // //     _disconnectCtrl = StreamController.broadcast();
// // // //   }

// // // //   // ── HOST: start ────────────────────────────────────────────────────────────
// // // //   Future<void> startHost({required LanRoomDescriptor descriptor}) async {
// // // //     await _cleanup();
// // // //     _resetStreams();
// // // //     _role = LanRole.host;
// // // //     _descriptor = descriptor;

// // // //     _server = await ServerSocket.bind(
// // // //       InternetAddress.anyIPv4,
// // // //       _dataPort,
// // // //       shared: true,
// // // //     );
// // // //     _server!.listen(
// // // //       _onClientConnected,
// // // //       onError: (e) => AppLogger.error('LanService server error', error: e),
// // // //     );

// // // //     _startAdvertising(descriptor);

// // // //     _pingTimer = Timer.periodic(const Duration(seconds: 5), (_) {
// // // //       _sendToPeers(
// // // //         LanMessage(
// // // //           type: LanMessageType.ping,
// // // //           senderId: descriptor.sessionId,
// // // //           payload: {},
// // // //           ts: _ts(),
// // // //         ),
// // // //       );
// // // //       _reapStalePeers();
// // // //     });

// // // //     AppLogger.info('LanService: hosting on port $_dataPort');
// // // //   }

// // // //   // ── HOST: broadcast ────────────────────────────────────────────────────────
// // // //   void broadcastGameState(String sessionId, Map<String, dynamic> snapshot) {
// // // //     _sendToPeers(
// // // //       LanMessage(
// // // //         type: LanMessageType.gameState,
// // // //         senderId: sessionId,
// // // //         payload: {'snapshot': snapshot},
// // // //         ts: _ts(),
// // // //       ),
// // // //     );
// // // //   }

// // // //   void broadcastStartGame(String sessionId) {
// // // //     _sendToPeers(
// // // //       LanMessage(
// // // //         type: LanMessageType.startGame,
// // // //         senderId: sessionId,
// // // //         payload: {},
// // // //         ts: _ts(),
// // // //       ),
// // // //     );
// // // //   }

// // // //   void broadcastLobbyUpdate(String sessionId, List<OfflinePlayer> players) {
// // // //     _sendToPeers(
// // // //       LanMessage(
// // // //         type: LanMessageType.lobbyUpdate,
// // // //         senderId: sessionId,
// // // //         payload: {
// // // //           'players': players
// // // //               .map((p) => {'id': p.id, 'name': p.name, 'seat': p.seatOrder})
// // // //               .toList(),
// // // //         },
// // // //         ts: _ts(),
// // // //       ),
// // // //     );
// // // //   }

// // // //   void broadcastMessage(LanMessage msg) => _sendToPeers(msg);

// // // //   void broadcastMessageExcept(LanMessage msg, String excludeId) {
// // // //     for (final peer in _peers.values.toList()) {
// // // //       if (peer.playerId != excludeId) _sendToPeer(peer, msg);
// // // //     }
// // // //   }

// // // //   // ── HOST: internal ─────────────────────────────────────────────────────────
// // // //   void _onClientConnected(Socket socket) {
// // // //     AppLogger.info(
// // // //       'LanService: client connected from ${socket.remoteAddress.address}',
// // // //     );
// // // //     final buf = StringBuffer();

// // // //     socket.listen(
// // // //       (data) {
// // // //         buf.write(utf8.decode(data, allowMalformed: true));
// // // //         final raw = buf.toString();
// // // //         final lines = raw.split('\n');
// // // //         for (var i = 0; i < lines.length - 1; i++) {
// // // //           final line = lines[i].trim();
// // // //           if (line.isEmpty || line.length > _maxMessageBytes) continue;
// // // //           final msg = LanMessage.fromJson(line);
// // // //           if (msg == null) continue;

// // // //           if (msg.type == LanMessageType.join) {
// // // //             final pid = msg.payload['player_id'] as String? ?? '';
// // // //             final name = msg.payload['player_name'] as String? ?? 'Player';
// // // //             final peer = LanPeerInfo(
// // // //               playerId: pid,
// // // //               playerName: name,
// // // //               address: socket.remoteAddress,
// // // //               socket: socket,
// // // //             );
// // // //             _peers[pid] = peer;
// // // //             if (!_peerCtrl.isClosed) _peerCtrl.add(peers);
// // // //             AppLogger.info('LanService: $name ($pid) joined');

// // // //             // Send joinAck immediately
// // // //             _sendToPeer(
// // // //               peer,
// // // //               LanMessage(
// // // //                 type: LanMessageType.joinAck,
// // // //                 senderId: _descriptor?.sessionId ?? '',
// // // //                 payload: _descriptor?.toJson() ?? {},
// // // //                 ts: _ts(),
// // // //               ),
// // // //             );
// // // //           } else if (msg.type == LanMessageType.pong) {
// // // //             _peers[msg.senderId]?.touch();
// // // //           } else {
// // // //             if (!_messageCtrl.isClosed) _messageCtrl.add(msg);
// // // //           }
// // // //         }
// // // //         buf.clear();
// // // //         if (lines.isNotEmpty) buf.write(lines.last);
// // // //       },
// // // //       onError: (_) => _handleDisconnect(socket),
// // // //       onDone: () => _handleDisconnect(socket),
// // // //       cancelOnError: false,
// // // //     );
// // // //   }

// // // //   void _handleDisconnect(Socket socket) {
// // // //     final entry = _peers.entries
// // // //         .where((e) => e.value.socket == socket)
// // // //         .firstOrNull;
// // // //     if (entry != null) {
// // // //       AppLogger.info('LanService: ${entry.value.playerName} disconnected');
// // // //       entry.value.isConnected = false;
// // // //       _peers.remove(entry.key);
// // // //       if (!_disconnectCtrl.isClosed) _disconnectCtrl.add(entry.key);
// // // //       if (!_peerCtrl.isClosed) _peerCtrl.add(peers);
// // // //     }
// // // //     try {
// // // //       socket.destroy();
// // // //     } catch (_) {}
// // // //   }

// // // //   void _sendToPeers(LanMessage msg) {
// // // //     for (final peer in _peers.values.toList()) _sendToPeer(peer, msg);
// // // //   }

// // // //   void _sendToPeer(LanPeerInfo peer, LanMessage msg) {
// // // //     try {
// // // //       peer.socket?.add(utf8.encode('${msg.toJson()}\n'));
// // // //     } catch (e) {
// // // //       AppLogger.warning('LanService: send to ${peer.playerName} failed: $e');
// // // //       _peers.remove(peer.playerId);
// // // //       if (!_peerCtrl.isClosed) _peerCtrl.add(peers);
// // // //     }
// // // //   }

// // // //   void _reapStalePeers() {
// // // //     final stale = _peers.entries
// // // //         .where(
// // // //           (e) => DateTime.now().difference(e.value.lastSeen).inSeconds > 30,
// // // //         )
// // // //         .map((e) => e.key)
// // // //         .toList();
// // // //     for (final id in stale) {
// // // //       AppLogger.info('LanService: reaping stale peer $id');
// // // //       _peers.remove(id);
// // // //       if (!_disconnectCtrl.isClosed) _disconnectCtrl.add(id);
// // // //     }
// // // //     if (stale.isNotEmpty && !_peerCtrl.isClosed) _peerCtrl.add(peers);
// // // //   }

// // // //   // ── HOST: UDP advertising ──────────────────────────────────────────────────
// // // //   void _startAdvertising(LanRoomDescriptor descriptor) {
// // // //     _advertisingTimer?.cancel();
// // // //     _advertisingTimer = Timer.periodic(const Duration(seconds: 2), (_) async {
// // // //       RawDatagramSocket? sock;
// // // //       try {
// // // //         sock = await RawDatagramSocket.bind(
// // // //           InternetAddress.anyIPv4,
// // // //           0,
// // // //           reuseAddress: true,
// // // //           reusePort: false,
// // // //         );
// // // //         sock.broadcastEnabled = true;
// // // //         final bytes = utf8.encode(jsonEncode(descriptor.toJson()));
// // // //         try {
// // // //           sock.send(bytes, InternetAddress(_discoveryGroup), _discoveryPort);
// // // //         } catch (_) {}
// // // //         sock.send(bytes, InternetAddress('255.255.255.255'), _discoveryPort);
// // // //       } catch (e) {
// // // //         AppLogger.warning('LanService: advertising failed: $e');
// // // //       } finally {
// // // //         sock?.close();
// // // //       }
// // // //     });
// // // //   }

// // // //   // ── CLIENT: discovery ──────────────────────────────────────────────────────
// // // //   Future<void> startDiscovery() async {
// // // //     _resetStreams();
// // // //     // Close any existing listen socket before binding
// // // //     try {
// // // //       _listenSocket?.close();
// // // //     } catch (_) {}
// // // //     _listenSocket = null;

// // // //     // Try binding with reusePort, fallback without
// // // //     for (final reusePort in [true, false]) {
// // // //       try {
// // // //         _listenSocket = await RawDatagramSocket.bind(
// // // //           InternetAddress.anyIPv4,
// // // //           _discoveryPort,
// // // //           reuseAddress: true,
// // // //           reusePort: reusePort,
// // // //         );
// // // //         break;
// // // //       } catch (e) {
// // // //         AppLogger.warning(
// // // //           'LanService: bind attempt (reusePort=$reusePort) failed: $e',
// // // //         );
// // // //       }
// // // //     }

// // // //     if (_listenSocket == null) {
// // // //       AppLogger.error(
// // // //         'LanService: could not bind discovery port $_discoveryPort',
// // // //       );
// // // //       return;
// // // //     }

// // // //     try {
// // // //       _listenSocket!.joinMulticast(InternetAddress(_discoveryGroup));
// // // //     } catch (_) {}
// // // //     try {
// // // //       _listenSocket!.broadcastEnabled = true;
// // // //     } catch (_) {}

// // // //     _listenSocket!.listen((event) {
// // // //       if (event != RawSocketEvent.read) return;
// // // //       final dg = _listenSocket?.receive();
// // // //       if (dg == null || dg.data.length > _maxMessageBytes) return;
// // // //       try {
// // // //         final j = jsonDecode(utf8.decode(dg.data)) as Map<String, dynamic>;
// // // //         var room = LanRoomDescriptor.fromJson(j);
// // // //         room = room.copyWith(hostAddress: dg.address.address);
// // // //         if (!room.isStale && !_roomCtrl.isClosed) _roomCtrl.add(room);
// // // //       } catch (_) {}
// // // //     });
// // // //     AppLogger.info('LanService: discovery started');
// // // //   }

// // // //   // ── CLIENT: connect ────────────────────────────────────────────────────────
// // // //   Future<void> connectToHost({
// // // //     required LanRoomDescriptor room,
// // // //     required String playerId,
// // // //     required String playerName,
// // // //   }) async {
// // // //     _role = LanRole.client;
// // // //     _hostSocket?.destroy();
// // // //     _hostSocket = await Socket.connect(
// // // //       room.hostAddress,
// // // //       room.port,
// // // //       timeout: const Duration(seconds: 10),
// // // //     );

// // // //     final buf = StringBuffer();
// // // //     _hostSocket!.listen(
// // // //       (data) {
// // // //         buf.write(utf8.decode(data, allowMalformed: true));
// // // //         final raw = buf.toString();
// // // //         final lines = raw.split('\n');
// // // //         for (var i = 0; i < lines.length - 1; i++) {
// // // //           final line = lines[i].trim();
// // // //           if (line.isEmpty) continue;
// // // //           final msg = LanMessage.fromJson(line);
// // // //           if (msg != null && !_messageCtrl.isClosed) {
// // // //             AppLogger.info('Client received: ${msg.type}');
// // // //             _messageCtrl.add(msg);
// // // //           }
// // // //         }
// // // //         buf.clear();
// // // //         if (lines.isNotEmpty) buf.write(lines.last);
// // // //       },
// // // //       onError: (e) {
// // // //         AppLogger.warning('Client socket error: $e');
// // // //         if (!_disconnectCtrl.isClosed) _disconnectCtrl.add(playerId);
// // // //       },
// // // //       onDone: () {
// // // //         AppLogger.warning('Client socket closed');
// // // //         if (!_disconnectCtrl.isClosed) _disconnectCtrl.add(playerId);
// // // //       },
// // // //       cancelOnError: false,
// // // //     );

// // // //     _hostSocket!.add(
// // // //       utf8.encode(
// // // //         '${LanMessage(type: LanMessageType.join, senderId: playerId, payload: {'player_id': playerId, 'player_name': playerName}, ts: _ts()).toJson()}\n',
// // // //       ),
// // // //     );

// // // //     AppLogger.info(
// // // //       'LanService: connected to ${room.hostAddress}:${room.port} as $playerName',
// // // //     );
// // // //   }

// // // //   // ── CLIENT: send ───────────────────────────────────────────────────────────
// // // //   void sendAction(LanMessage msg) {
// // // //     try {
// // // //       _hostSocket?.add(utf8.encode('${msg.toJson()}\n'));
// // // //     } catch (e) {
// // // //       AppLogger.error('LanService: sendAction failed', error: e);
// // // //     }
// // // //   }

// // // //   void sendPong(String sessionId) {
// // // //     sendAction(
// // // //       LanMessage(
// // // //         type: LanMessageType.pong,
// // // //         senderId: sessionId,
// // // //         payload: {},
// // // //         ts: _ts(),
// // // //       ),
// // // //     );
// // // //   }

// // // //   /// Stop only UDP discovery (client-side). Does not close TCP connection.
// // // //   void stopDiscovery() {
// // // //     _listenSocket?.close();
// // // //     _listenSocket = null;
// // // //   }

// // // //   // ── Cleanup ────────────────────────────────────────────────────────────────
// // // //   Future<void> _cleanup() async {
// // // //     _advertisingTimer?.cancel();
// // // //     _pingTimer?.cancel();
// // // //     _advertisingTimer = null;
// // // //     _pingTimer = null;

// // // //     _listenSocket?.close();
// // // //     _listenSocket = null;

// // // //     for (final p in _peers.values) {
// // // //       try {
// // // //         p.socket?.destroy();
// // // //       } catch (_) {}
// // // //     }
// // // //     _peers.clear();

// // // //     _hostSocket?.destroy();
// // // //     _hostSocket = null;

// // // //     try {
// // // //       await _server?.close();
// // // //     } catch (_) {}
// // // //     _server = null;

// // // //     _descriptor = null;
// // // //     _role = LanRole.none;
// // // //   }

// // // //   Future<void> stop() async {
// // // //     await _cleanup();
// // // //     AppLogger.info('LanService: stopped');
// // // //   }

// // // //   int _ts() => DateTime.now().millisecondsSinceEpoch;
// // // // }

// // // import 'dart:async';
// // // import 'dart:convert';
// // // import 'dart:io';

// // // import '../../../core/utils/app_logger.dart';
// // // import '../domain/offline_session.dart';

// // // const _discoveryGroup = '239.255.255.250';
// // // const _discoveryPort = 47889;
// // // const _dataPort = 47890;
// // // const _maxMessageBytes = 64 * 1024;

// // // enum LanRole { host, client, none }

// // // class LanPeerInfo {
// // //   LanPeerInfo({
// // //     required this.playerId,
// // //     required this.playerName,
// // //     required this.address,
// // //     this.socket,
// // //   });
// // //   final String playerId;
// // //   final String playerName;
// // //   final InternetAddress address;
// // //   Socket? socket;
// // //   bool isConnected = true;
// // //   DateTime lastSeen = DateTime.now();
// // //   void touch() => lastSeen = DateTime.now();
// // // }

// // // class LanService {
// // //   LanService._();
// // //   static final LanService _instance = LanService._();
// // //   static LanService get instance => _instance;

// // //   LanRole _role = LanRole.none;
// // //   bool get isHost => _role == LanRole.host;
// // //   bool get isClient => _role == LanRole.client;
// // //   bool get isRunning => _role != LanRole.none;

// // //   ServerSocket? _server;
// // //   Timer? _advertisingTimer;
// // //   Timer? _pingTimer;
// // //   final Map<String, LanPeerInfo> _peers = {};
// // //   LanRoomDescriptor? _descriptor;

// // //   Socket? _hostSocket;
// // //   RawDatagramSocket? _listenSocket;

// // //   // Fresh stream controllers — recreated on each start
// // //   StreamController<LanRoomDescriptor> _roomCtrl = StreamController.broadcast();
// // //   StreamController<LanMessage> _messageCtrl = StreamController.broadcast();
// // //   StreamController<List<LanPeerInfo>> _peerCtrl = StreamController.broadcast();
// // //   StreamController<String> _disconnectCtrl = StreamController.broadcast();

// // //   Stream<LanRoomDescriptor> get roomStream => _roomCtrl.stream;
// // //   Stream<LanMessage> get messageStream => _messageCtrl.stream;
// // //   Stream<List<LanPeerInfo>> get peerStream => _peerCtrl.stream;
// // //   Stream<String> get disconnectStream => _disconnectCtrl.stream;

// // //   List<LanPeerInfo> get peers => List.unmodifiable(_peers.values);

// // //   // ── Reset streams (called before each new session) ─────────────────────────
// // //   void _resetStreams() {
// // //     if (!_roomCtrl.isClosed) _roomCtrl.close().ignore();
// // //     if (!_messageCtrl.isClosed) _messageCtrl.close().ignore();
// // //     if (!_peerCtrl.isClosed) _peerCtrl.close().ignore();
// // //     if (!_disconnectCtrl.isClosed) _disconnectCtrl.close().ignore();

// // //     _roomCtrl = StreamController.broadcast();
// // //     _messageCtrl = StreamController.broadcast();
// // //     _peerCtrl = StreamController.broadcast();
// // //     _disconnectCtrl = StreamController.broadcast();
// // //   }

// // //   // ── HOST: start ────────────────────────────────────────────────────────────
// // //   Future<void> startHost({required LanRoomDescriptor descriptor}) async {
// // //     await _cleanup();
// // //     _resetStreams();
// // //     _role = LanRole.host;
// // //     _descriptor = descriptor;

// // //     _server = await ServerSocket.bind(
// // //       InternetAddress.anyIPv4,
// // //       _dataPort,
// // //       shared: true,
// // //     );
// // //     _server!.listen(
// // //       _onClientConnected,
// // //       onError: (e) => AppLogger.error('LanService server error', error: e),
// // //     );

// // //     _startAdvertising(descriptor);

// // //     _pingTimer = Timer.periodic(const Duration(seconds: 5), (_) {
// // //       _sendToPeers(
// // //         LanMessage(
// // //           type: LanMessageType.ping,
// // //           senderId: descriptor.sessionId,
// // //           payload: {},
// // //           ts: _ts(),
// // //         ),
// // //       );
// // //       _reapStalePeers();
// // //     });

// // //     AppLogger.info('LanService: hosting on port $_dataPort');
// // //   }

// // //   // ── HOST: broadcast ────────────────────────────────────────────────────────
// // //   void broadcastGameState(String sessionId, Map<String, dynamic> snapshot) {
// // //     _sendToPeers(
// // //       LanMessage(
// // //         type: LanMessageType.gameState,
// // //         senderId: sessionId,
// // //         payload: {'snapshot': snapshot},
// // //         ts: _ts(),
// // //       ),
// // //     );
// // //   }

// // //   void broadcastStartGame(String sessionId) {
// // //     _sendToPeers(
// // //       LanMessage(
// // //         type: LanMessageType.startGame,
// // //         senderId: sessionId,
// // //         payload: {},
// // //         ts: _ts(),
// // //       ),
// // //     );
// // //   }

// // //   void broadcastLobbyUpdate(String sessionId, List<OfflinePlayer> players) {
// // //     _sendToPeers(
// // //       LanMessage(
// // //         type: LanMessageType.lobbyUpdate,
// // //         senderId: sessionId,
// // //         payload: {
// // //           'players': players
// // //               .map((p) => {'id': p.id, 'name': p.name, 'seat': p.seatOrder})
// // //               .toList(),
// // //         },
// // //         ts: _ts(),
// // //       ),
// // //     );
// // //   }

// // //   void broadcastMessage(LanMessage msg) => _sendToPeers(msg);

// // //   void broadcastMessageExcept(LanMessage msg, String excludeId) {
// // //     for (final peer in _peers.values.toList()) {
// // //       if (peer.playerId != excludeId) _sendToPeer(peer, msg);
// // //     }
// // //   }

// // //   // ── HOST: internal ─────────────────────────────────────────────────────────
// // //   void _onClientConnected(Socket socket) {
// // //     AppLogger.info(
// // //       'LanService: client connected from ${socket.remoteAddress.address}',
// // //     );
// // //     final buf = StringBuffer();

// // //     socket.listen(
// // //       (data) {
// // //         buf.write(utf8.decode(data, allowMalformed: true));
// // //         final raw = buf.toString();
// // //         final lines = raw.split('\n');
// // //         for (var i = 0; i < lines.length - 1; i++) {
// // //           final line = lines[i].trim();
// // //           if (line.isEmpty || line.length > _maxMessageBytes) continue;
// // //           final msg = LanMessage.fromJson(line);
// // //           if (msg == null) continue;

// // //           if (msg.type == LanMessageType.join) {
// // //             final pid = msg.payload['player_id'] as String? ?? '';
// // //             final name = msg.payload['player_name'] as String? ?? 'Player';
// // //             final peer = LanPeerInfo(
// // //               playerId: pid,
// // //               playerName: name,
// // //               address: socket.remoteAddress,
// // //               socket: socket,
// // //             );
// // //             _peers[pid] = peer;
// // //             if (!_peerCtrl.isClosed) _peerCtrl.add(peers);
// // //             AppLogger.info('LanService: $name ($pid) joined');

// // //             // Send joinAck immediately
// // //             _sendToPeer(
// // //               peer,
// // //               LanMessage(
// // //                 type: LanMessageType.joinAck,
// // //                 senderId: _descriptor?.sessionId ?? '',
// // //                 payload: _descriptor?.toJson() ?? {},
// // //                 ts: _ts(),
// // //               ),
// // //             );
// // //           } else if (msg.type == LanMessageType.pong) {
// // //             _peers[msg.senderId]?.touch();
// // //           } else {
// // //             if (!_messageCtrl.isClosed) _messageCtrl.add(msg);
// // //           }
// // //         }
// // //         buf.clear();
// // //         if (lines.isNotEmpty) buf.write(lines.last);
// // //       },
// // //       onError: (_) => _handleDisconnect(socket),
// // //       onDone: () => _handleDisconnect(socket),
// // //       cancelOnError: false,
// // //     );
// // //   }

// // //   void _handleDisconnect(Socket socket) {
// // //     final entry = _peers.entries
// // //         .where((e) => e.value.socket == socket)
// // //         .firstOrNull;
// // //     if (entry != null) {
// // //       AppLogger.info('LanService: ${entry.value.playerName} disconnected');
// // //       entry.value.isConnected = false;
// // //       _peers.remove(entry.key);
// // //       if (!_disconnectCtrl.isClosed) _disconnectCtrl.add(entry.key);
// // //       if (!_peerCtrl.isClosed) _peerCtrl.add(peers);
// // //     }
// // //     try {
// // //       socket.destroy();
// // //     } catch (_) {}
// // //   }

// // //   void _sendToPeers(LanMessage msg) {
// // //     for (final peer in _peers.values.toList()) _sendToPeer(peer, msg);
// // //   }

// // //   void _sendToPeer(LanPeerInfo peer, LanMessage msg) {
// // //     try {
// // //       peer.socket?.add(utf8.encode('${msg.toJson()}\n'));
// // //     } catch (e) {
// // //       AppLogger.warning('LanService: send to ${peer.playerName} failed: $e');
// // //       _peers.remove(peer.playerId);
// // //       if (!_peerCtrl.isClosed) _peerCtrl.add(peers);
// // //     }
// // //   }

// // //   void _reapStalePeers() {
// // //     final stale = _peers.entries
// // //         .where(
// // //           (e) => DateTime.now().difference(e.value.lastSeen).inSeconds > 30,
// // //         )
// // //         .map((e) => e.key)
// // //         .toList();
// // //     for (final id in stale) {
// // //       AppLogger.info('LanService: reaping stale peer $id');
// // //       _peers.remove(id);
// // //       if (!_disconnectCtrl.isClosed) _disconnectCtrl.add(id);
// // //     }
// // //     if (stale.isNotEmpty && !_peerCtrl.isClosed) _peerCtrl.add(peers);
// // //   }

// // //   // ── HOST: UDP advertising ──────────────────────────────────────────────────
// // //   void _startAdvertising(LanRoomDescriptor descriptor) {
// // //     _advertisingTimer?.cancel();
// // //     _advertisingTimer = Timer.periodic(const Duration(seconds: 2), (_) async {
// // //       RawDatagramSocket? sock;
// // //       try {
// // //         sock = await RawDatagramSocket.bind(
// // //           InternetAddress.anyIPv4,
// // //           0,
// // //           reuseAddress: true,
// // //           reusePort: false,
// // //         );
// // //         sock.broadcastEnabled = true;
// // //         final bytes = utf8.encode(jsonEncode(descriptor.toJson()));
// // //         try {
// // //           sock.send(bytes, InternetAddress(_discoveryGroup), _discoveryPort);
// // //         } catch (_) {}
// // //         sock.send(bytes, InternetAddress('255.255.255.255'), _discoveryPort);
// // //       } catch (e) {
// // //         AppLogger.warning('LanService: advertising failed: $e');
// // //       } finally {
// // //         sock?.close();
// // //       }
// // //     });
// // //   }

// // //   // ── CLIENT: discovery ──────────────────────────────────────────────────────
// // //   Future<void> startDiscovery() async {
// // //     _resetStreams();
// // //     // Close any existing listen socket before binding
// // //     try {
// // //       _listenSocket?.close();
// // //     } catch (_) {}
// // //     _listenSocket = null;

// // //     // Try binding with reusePort, fallback without
// // //     for (final reusePort in [true, false]) {
// // //       try {
// // //         _listenSocket = await RawDatagramSocket.bind(
// // //           InternetAddress.anyIPv4,
// // //           _discoveryPort,
// // //           reuseAddress: true,
// // //           reusePort: reusePort,
// // //         );
// // //         break;
// // //       } catch (e) {
// // //         AppLogger.warning(
// // //           'LanService: bind attempt (reusePort=$reusePort) failed: $e',
// // //         );
// // //       }
// // //     }

// // //     if (_listenSocket == null) {
// // //       AppLogger.error(
// // //         'LanService: could not bind discovery port $_discoveryPort',
// // //       );
// // //       return;
// // //     }

// // //     try {
// // //       _listenSocket!.joinMulticast(InternetAddress(_discoveryGroup));
// // //     } catch (_) {}
// // //     try {
// // //       _listenSocket!.broadcastEnabled = true;
// // //     } catch (_) {}

// // //     _listenSocket!.listen((event) {
// // //       if (event != RawSocketEvent.read) return;
// // //       final dg = _listenSocket?.receive();
// // //       if (dg == null || dg.data.length > _maxMessageBytes) return;
// // //       try {
// // //         final j = jsonDecode(utf8.decode(dg.data)) as Map<String, dynamic>;
// // //         var room = LanRoomDescriptor.fromJson(j);
// // //         room = room.copyWith(hostAddress: dg.address.address);
// // //         if (!room.isStale && !_roomCtrl.isClosed) _roomCtrl.add(room);
// // //       } catch (_) {}
// // //     });
// // //     AppLogger.info('LanService: discovery started');
// // //   }

// // //   // ── CLIENT: connect ────────────────────────────────────────────────────────
// // //   Future<void> connectToHost({
// // //     required LanRoomDescriptor room,
// // //     required String playerId,
// // //     required String playerName,
// // //   }) async {
// // //     _role = LanRole.client;
// // //     _hostSocket?.destroy();
// // //     _hostSocket = await Socket.connect(
// // //       room.hostAddress,
// // //       room.port,
// // //       timeout: const Duration(seconds: 10),
// // //     );

// // //     final buf = StringBuffer();
// // //     _hostSocket!.listen(
// // //       (data) {
// // //         buf.write(utf8.decode(data, allowMalformed: true));
// // //         final raw = buf.toString();
// // //         final lines = raw.split('\n');
// // //         for (var i = 0; i < lines.length - 1; i++) {
// // //           final line = lines[i].trim();
// // //           if (line.isEmpty) continue;
// // //           final msg = LanMessage.fromJson(line);
// // //           if (msg != null && !_messageCtrl.isClosed) {
// // //             AppLogger.info('Client received: ${msg.type}');
// // //             _messageCtrl.add(msg);
// // //           }
// // //         }
// // //         buf.clear();
// // //         if (lines.isNotEmpty) buf.write(lines.last);
// // //       },
// // //       onError: (e) {
// // //         AppLogger.warning('Client socket error: $e');
// // //         if (!_disconnectCtrl.isClosed) _disconnectCtrl.add(playerId);
// // //       },
// // //       onDone: () {
// // //         AppLogger.warning('Client socket closed');
// // //         if (!_disconnectCtrl.isClosed) _disconnectCtrl.add(playerId);
// // //       },
// // //       cancelOnError: false,
// // //     );

// // //     _hostSocket!.add(
// // //       utf8.encode(
// // //         '${LanMessage(type: LanMessageType.join, senderId: playerId, payload: {'player_id': playerId, 'player_name': playerName}, ts: _ts()).toJson()}\n',
// // //       ),
// // //     );

// // //     AppLogger.info(
// // //       'LanService: connected to ${room.hostAddress}:${room.port} as $playerName',
// // //     );
// // //   }

// // //   // ── CLIENT: send ───────────────────────────────────────────────────────────
// // //   void sendAction(LanMessage msg) {
// // //     try {
// // //       _hostSocket?.add(utf8.encode('${msg.toJson()}\n'));
// // //     } catch (e) {
// // //       AppLogger.error('LanService: sendAction failed', error: e);
// // //     }
// // //   }

// // //   void sendPong(String sessionId) {
// // //     sendAction(
// // //       LanMessage(
// // //         type: LanMessageType.pong,
// // //         senderId: sessionId,
// // //         payload: {},
// // //         ts: _ts(),
// // //       ),
// // //     );
// // //   }

// // //   /// Stop only UDP discovery (client-side). Does not close TCP connection.
// // //   void stopDiscovery() {
// // //     _listenSocket?.close();
// // //     _listenSocket = null;
// // //   }

// // //   /// Host: forcibly disconnect a peer.
// // //   void kickPeer(String playerId) {
// // //     final peer = _peers[playerId];
// // //     if (peer == null) return;
// // //     // Send a kick message so client knows they were removed
// // //     _sendToPeer(
// // //       peer,
// // //       LanMessage(
// // //         type: LanMessageType.leave,
// // //         senderId: 'host',
// // //         payload: {'reason': 'kicked'},
// // //         ts: _ts(),
// // //       ),
// // //     );
// // //     Future.delayed(const Duration(milliseconds: 200), () {
// // //       try {
// // //         peer.socket?.destroy();
// // //       } catch (_) {}
// // //       _peers.remove(playerId);
// // //       if (!_disconnectCtrl.isClosed) _disconnectCtrl.add(playerId);
// // //       if (!_peerCtrl.isClosed) _peerCtrl.add(peers);
// // //     });
// // //   }

// // //   // ── Cleanup ────────────────────────────────────────────────────────────────
// // //   Future<void> _cleanup() async {
// // //     _advertisingTimer?.cancel();
// // //     _pingTimer?.cancel();
// // //     _advertisingTimer = null;
// // //     _pingTimer = null;

// // //     _listenSocket?.close();
// // //     _listenSocket = null;

// // //     for (final p in _peers.values) {
// // //       try {
// // //         p.socket?.destroy();
// // //       } catch (_) {}
// // //     }
// // //     _peers.clear();

// // //     _hostSocket?.destroy();
// // //     _hostSocket = null;

// // //     try {
// // //       await _server?.close();
// // //     } catch (_) {}
// // //     _server = null;

// // //     _descriptor = null;
// // //     _role = LanRole.none;
// // //   }

// // //   Future<void> stop() async {
// // //     await _cleanup();
// // //     AppLogger.info('LanService: stopped');
// // //   }

// // //   int _ts() => DateTime.now().millisecondsSinceEpoch;
// // // }

// // import 'dart:async';
// // import 'dart:convert';
// // import 'dart:io';

// // import '../../../core/utils/app_logger.dart';
// // import '../domain/offline_session.dart';

// // const _discoveryGroup = '239.255.255.250';
// // const _discoveryPort = 47889;
// // const _dataPort = 47890;
// // const _maxMessageBytes = 64 * 1024;

// // enum LanRole { host, client, none }

// // class LanPeerInfo {
// //   LanPeerInfo({
// //     required this.playerId,
// //     required this.playerName,
// //     required this.address,
// //     this.socket,
// //   });
// //   final String playerId;
// //   final String playerName;
// //   final InternetAddress address;
// //   Socket? socket;
// //   bool isConnected = true;
// //   DateTime lastSeen = DateTime.now();
// //   void touch() => lastSeen = DateTime.now();
// // }

// // class LanService {
// //   LanService._();
// //   static final LanService _instance = LanService._();
// //   static LanService get instance => _instance;

// //   LanRole _role = LanRole.none;
// //   bool get isHost => _role == LanRole.host;
// //   bool get isClient => _role == LanRole.client;
// //   bool get isRunning => _role != LanRole.none;

// //   ServerSocket? _server;
// //   Timer? _advertisingTimer;
// //   Timer? _pingTimer;
// //   final Map<String, LanPeerInfo> _peers = {};
// //   LanRoomDescriptor? _descriptor;

// //   Socket? _hostSocket;
// //   RawDatagramSocket? _listenSocket;

// //   // Fresh stream controllers — recreated on each start
// //   StreamController<LanRoomDescriptor> _roomCtrl = StreamController.broadcast();
// //   StreamController<LanMessage> _messageCtrl = StreamController.broadcast();
// //   StreamController<List<LanPeerInfo>> _peerCtrl = StreamController.broadcast();
// //   StreamController<String> _disconnectCtrl = StreamController.broadcast();

// //   Stream<LanRoomDescriptor> get roomStream => _roomCtrl.stream;
// //   Stream<LanMessage> get messageStream => _messageCtrl.stream;
// //   Stream<List<LanPeerInfo>> get peerStream => _peerCtrl.stream;
// //   Stream<String> get disconnectStream => _disconnectCtrl.stream;

// //   List<LanPeerInfo> get peers => List.unmodifiable(_peers.values);

// //   // ── Reset streams (called before each new session) ─────────────────────────
// //   void _resetStreams() {
// //     if (!_roomCtrl.isClosed) _roomCtrl.close().ignore();
// //     if (!_messageCtrl.isClosed) _messageCtrl.close().ignore();
// //     if (!_peerCtrl.isClosed) _peerCtrl.close().ignore();
// //     if (!_disconnectCtrl.isClosed) _disconnectCtrl.close().ignore();

// //     _roomCtrl = StreamController.broadcast();
// //     _messageCtrl = StreamController.broadcast();
// //     _peerCtrl = StreamController.broadcast();
// //     _disconnectCtrl = StreamController.broadcast();
// //   }

// //   // ── HOST: start ────────────────────────────────────────────────────────────
// //   Future<void> startHost({required LanRoomDescriptor descriptor}) async {
// //     await _cleanup();
// //     _resetStreams();
// //     _role = LanRole.host;
// //     _descriptor = descriptor;

// //     _server = await ServerSocket.bind(
// //       InternetAddress.anyIPv4,
// //       _dataPort,
// //       shared: true,
// //     );
// //     _server!.listen(
// //       _onClientConnected,
// //       onError: (e) => AppLogger.error('LanService server error', error: e),
// //     );

// //     _startAdvertising(descriptor);

// //     _pingTimer = Timer.periodic(const Duration(seconds: 5), (_) {
// //       _sendToPeers(
// //         LanMessage(
// //           type: LanMessageType.ping,
// //           senderId: descriptor.sessionId,
// //           payload: {},
// //           ts: _ts(),
// //         ),
// //       );
// //       _reapStalePeers();
// //     });

// //     AppLogger.info('LanService: hosting on port $_dataPort');
// //   }

// //   // ── HOST: broadcast ────────────────────────────────────────────────────────
// //   void broadcastGameState(String sessionId, Map<String, dynamic> snapshot) {
// //     _sendToPeers(
// //       LanMessage(
// //         type: LanMessageType.gameState,
// //         senderId: sessionId,
// //         payload: {'snapshot': snapshot},
// //         ts: _ts(),
// //       ),
// //     );
// //   }

// //   void broadcastStartGame(String sessionId) {
// //     _sendToPeers(
// //       LanMessage(
// //         type: LanMessageType.startGame,
// //         senderId: sessionId,
// //         payload: {},
// //         ts: _ts(),
// //       ),
// //     );
// //   }

// //   void broadcastLobbyUpdate(String sessionId, List<OfflinePlayer> players) {
// //     _sendToPeers(
// //       LanMessage(
// //         type: LanMessageType.lobbyUpdate,
// //         senderId: sessionId,
// //         payload: {
// //           'players': players
// //               .map((p) => {'id': p.id, 'name': p.name, 'seat': p.seatOrder})
// //               .toList(),
// //         },
// //         ts: _ts(),
// //       ),
// //     );
// //   }

// //   void broadcastMessage(LanMessage msg) => _sendToPeers(msg);

// //   void broadcastMessageExcept(LanMessage msg, String excludeId) {
// //     for (final peer in _peers.values.toList()) {
// //       if (peer.playerId != excludeId) _sendToPeer(peer, msg);
// //     }
// //   }

// //   // ── HOST: internal ─────────────────────────────────────────────────────────
// //   void _onClientConnected(Socket socket) {
// //     AppLogger.info(
// //       'LanService: client connected from ${socket.remoteAddress.address}',
// //     );
// //     final buf = StringBuffer();

// //     socket.listen(
// //       (data) {
// //         buf.write(utf8.decode(data, allowMalformed: true));
// //         final raw = buf.toString();
// //         final lines = raw.split('\n');
// //         for (var i = 0; i < lines.length - 1; i++) {
// //           final line = lines[i].trim();
// //           if (line.isEmpty || line.length > _maxMessageBytes) continue;
// //           final msg = LanMessage.fromJson(line);
// //           if (msg == null) continue;

// //           if (msg.type == LanMessageType.join) {
// //             final pid = msg.payload['player_id'] as String? ?? '';
// //             final name = msg.payload['player_name'] as String? ?? 'Player';
// //             final peer = LanPeerInfo(
// //               playerId: pid,
// //               playerName: name,
// //               address: socket.remoteAddress,
// //               socket: socket,
// //             );
// //             _peers[pid] = peer;
// //             if (!_peerCtrl.isClosed) _peerCtrl.add(peers);
// //             AppLogger.info('LanService: $name ($pid) joined');

// //             // Send joinAck immediately
// //             _sendToPeer(
// //               peer,
// //               LanMessage(
// //                 type: LanMessageType.joinAck,
// //                 senderId: _descriptor?.sessionId ?? '',
// //                 payload: _descriptor?.toJson() ?? {},
// //                 ts: _ts(),
// //               ),
// //             );
// //           } else if (msg.type == LanMessageType.pong) {
// //             _peers[msg.senderId]?.touch();
// //           } else {
// //             if (!_messageCtrl.isClosed) _messageCtrl.add(msg);
// //           }
// //         }
// //         buf.clear();
// //         if (lines.isNotEmpty) buf.write(lines.last);
// //       },
// //       onError: (_) => _handleDisconnect(socket),
// //       onDone: () => _handleDisconnect(socket),
// //       cancelOnError: false,
// //     );
// //   }

// //   void _handleDisconnect(Socket socket) {
// //     final entry = _peers.entries
// //         .where((e) => e.value.socket == socket)
// //         .firstOrNull;
// //     if (entry != null) {
// //       AppLogger.info('LanService: ${entry.value.playerName} disconnected');
// //       entry.value.isConnected = false;
// //       _peers.remove(entry.key);
// //       if (!_disconnectCtrl.isClosed) _disconnectCtrl.add(entry.key);
// //       if (!_peerCtrl.isClosed) _peerCtrl.add(peers);
// //     }
// //     try {
// //       socket.destroy();
// //     } catch (_) {}
// //   }

// //   void _sendToPeers(LanMessage msg) {
// //     for (final peer in _peers.values.toList()) _sendToPeer(peer, msg);
// //   }

// //   void _sendToPeer(LanPeerInfo peer, LanMessage msg) {
// //     try {
// //       peer.socket?.add(utf8.encode('${msg.toJson()}\n'));
// //     } catch (e) {
// //       AppLogger.warning('LanService: send to ${peer.playerName} failed: $e');
// //       _peers.remove(peer.playerId);
// //       if (!_peerCtrl.isClosed) _peerCtrl.add(peers);
// //     }
// //   }

// //   void _reapStalePeers() {
// //     final stale = _peers.entries
// //         .where(
// //           (e) => DateTime.now().difference(e.value.lastSeen).inSeconds > 30,
// //         )
// //         .map((e) => e.key)
// //         .toList();
// //     for (final id in stale) {
// //       AppLogger.info('LanService: reaping stale peer $id');
// //       _peers.remove(id);
// //       if (!_disconnectCtrl.isClosed) _disconnectCtrl.add(id);
// //     }
// //     if (stale.isNotEmpty && !_peerCtrl.isClosed) _peerCtrl.add(peers);
// //   }

// //   // ── HOST: UDP advertising ──────────────────────────────────────────────────
// //   Future<List<String>> _subnetBroadcasts() async {
// //     final result = <String>[];
// //     try {
// //       final interfaces = await NetworkInterface.list(
// //         type: InternetAddressType.IPv4,
// //         includeLinkLocal: false,
// //       );
// //       for (final iface in interfaces) {
// //         for (final addr in iface.addresses) {
// //           final parts = addr.address.split('.');
// //           if (parts.length == 4)
// //             result.add('\${parts[0]}.\${parts[1]}.\${parts[2]}.255');
// //         }
// //       }
// //     } catch (_) {}
// //     return result;
// //   }

// //   void _startAdvertising(LanRoomDescriptor descriptor) {
// //     _advertisingTimer?.cancel();
// //     _advertisingTimer = Timer.periodic(const Duration(seconds: 2), (_) async {
// //       RawDatagramSocket? sock;
// //       try {
// //         sock = await RawDatagramSocket.bind(
// //           InternetAddress.anyIPv4,
// //           0,
// //           reuseAddress: true,
// //           reusePort: false,
// //         );
// //         sock.broadcastEnabled = true;
// //         final bytes = utf8.encode(jsonEncode(descriptor.toJson()));
// //         // 1. Multicast
// //         try {
// //           sock.send(bytes, InternetAddress(_discoveryGroup), _discoveryPort);
// //         } catch (_) {}
// //         // 2. Global broadcast (Android)
// //         try {
// //           sock.send(bytes, InternetAddress('255.255.255.255'), _discoveryPort);
// //         } catch (_) {}
// //         // 3. Subnet broadcast (iOS — global broadcast is blocked)
// //         final subnets = await _subnetBroadcasts();
// //         for (final sb in subnets) {
// //           try {
// //             sock.send(bytes, InternetAddress(sb), _discoveryPort);
// //           } catch (_) {}
// //         }
// //       } catch (e) {
// //         AppLogger.warning('LanService: advertising failed: $e');
// //       } finally {
// //         sock?.close();
// //       }
// //     });
// //   }

// //   // ── CLIENT: discovery ──────────────────────────────────────────────────────
// //   Future<void> startDiscovery() async {
// //     _resetStreams();
// //     // Close any existing listen socket before binding
// //     try {
// //       _listenSocket?.close();
// //     } catch (_) {}
// //     _listenSocket = null;

// //     // Try binding with reusePort, fallback without
// //     for (final reusePort in [true, false]) {
// //       try {
// //         _listenSocket = await RawDatagramSocket.bind(
// //           InternetAddress.anyIPv4,
// //           _discoveryPort,
// //           reuseAddress: true,
// //           reusePort: reusePort,
// //         );
// //         break;
// //       } catch (e) {
// //         AppLogger.warning(
// //           'LanService: bind attempt (reusePort=$reusePort) failed: $e',
// //         );
// //       }
// //     }

// //     if (_listenSocket == null) {
// //       AppLogger.error(
// //         'LanService: could not bind discovery port $_discoveryPort',
// //       );
// //       return;
// //     }

// //     try {
// //       _listenSocket!.joinMulticast(InternetAddress(_discoveryGroup));
// //     } catch (_) {}
// //     try {
// //       _listenSocket!.broadcastEnabled = true;
// //     } catch (_) {}

// //     _listenSocket!.listen((event) {
// //       if (event != RawSocketEvent.read) return;
// //       final dg = _listenSocket?.receive();
// //       if (dg == null || dg.data.length > _maxMessageBytes) return;
// //       try {
// //         final j = jsonDecode(utf8.decode(dg.data)) as Map<String, dynamic>;
// //         var room = LanRoomDescriptor.fromJson(j);
// //         room = room.copyWith(hostAddress: dg.address.address);
// //         if (!room.isStale && !_roomCtrl.isClosed) _roomCtrl.add(room);
// //       } catch (_) {}
// //     });
// //     AppLogger.info('LanService: discovery started');
// //   }

// //   // ── CLIENT: connect ────────────────────────────────────────────────────────
// //   Future<void> connectToHost({
// //     required LanRoomDescriptor room,
// //     required String playerId,
// //     required String playerName,
// //   }) async {
// //     _role = LanRole.client;
// //     _hostSocket?.destroy();
// //     _hostSocket = await Socket.connect(
// //       room.hostAddress,
// //       room.port,
// //       timeout: const Duration(seconds: 10),
// //     );

// //     final buf = StringBuffer();
// //     _hostSocket!.listen(
// //       (data) {
// //         buf.write(utf8.decode(data, allowMalformed: true));
// //         final raw = buf.toString();
// //         final lines = raw.split('\n');
// //         for (var i = 0; i < lines.length - 1; i++) {
// //           final line = lines[i].trim();
// //           if (line.isEmpty) continue;
// //           final msg = LanMessage.fromJson(line);
// //           if (msg != null && !_messageCtrl.isClosed) {
// //             AppLogger.info('Client received: ${msg.type}');
// //             _messageCtrl.add(msg);
// //           }
// //         }
// //         buf.clear();
// //         if (lines.isNotEmpty) buf.write(lines.last);
// //       },
// //       onError: (e) {
// //         AppLogger.warning('Client socket error: $e');
// //         if (!_disconnectCtrl.isClosed) _disconnectCtrl.add(playerId);
// //       },
// //       onDone: () {
// //         AppLogger.warning('Client socket closed');
// //         if (!_disconnectCtrl.isClosed) _disconnectCtrl.add(playerId);
// //       },
// //       cancelOnError: false,
// //     );

// //     _hostSocket!.add(
// //       utf8.encode(
// //         '${LanMessage(type: LanMessageType.join, senderId: playerId, payload: {'player_id': playerId, 'player_name': playerName}, ts: _ts()).toJson()}\n',
// //       ),
// //     );

// //     AppLogger.info(
// //       'LanService: connected to ${room.hostAddress}:${room.port} as $playerName',
// //     );
// //   }

// //   // ── CLIENT: send ───────────────────────────────────────────────────────────
// //   void sendAction(LanMessage msg) {
// //     try {
// //       _hostSocket?.add(utf8.encode('${msg.toJson()}\n'));
// //     } catch (e) {
// //       AppLogger.error('LanService: sendAction failed', error: e);
// //     }
// //   }

// //   void sendPong(String sessionId) {
// //     sendAction(
// //       LanMessage(
// //         type: LanMessageType.pong,
// //         senderId: sessionId,
// //         payload: {},
// //         ts: _ts(),
// //       ),
// //     );
// //   }

// //   /// Stop only UDP discovery (client-side). Does not close TCP connection.
// //   void stopDiscovery() {
// //     _listenSocket?.close();
// //     _listenSocket = null;
// //   }

// //   /// Host: forcibly disconnect a peer.
// //   void kickPeer(String playerId) {
// //     final peer = _peers[playerId];
// //     if (peer == null) return;
// //     // Send a kick message so client knows they were removed
// //     _sendToPeer(
// //       peer,
// //       LanMessage(
// //         type: LanMessageType.leave,
// //         senderId: 'host',
// //         payload: {'reason': 'kicked'},
// //         ts: _ts(),
// //       ),
// //     );
// //     Future.delayed(const Duration(milliseconds: 200), () {
// //       try {
// //         peer.socket?.destroy();
// //       } catch (_) {}
// //       _peers.remove(playerId);
// //       if (!_disconnectCtrl.isClosed) _disconnectCtrl.add(playerId);
// //       if (!_peerCtrl.isClosed) _peerCtrl.add(peers);
// //     });
// //   }

// //   // ── Cleanup ────────────────────────────────────────────────────────────────
// //   Future<void> _cleanup() async {
// //     _advertisingTimer?.cancel();
// //     _pingTimer?.cancel();
// //     _advertisingTimer = null;
// //     _pingTimer = null;

// //     _listenSocket?.close();
// //     _listenSocket = null;

// //     for (final p in _peers.values) {
// //       try {
// //         p.socket?.destroy();
// //       } catch (_) {}
// //     }
// //     _peers.clear();

// //     _hostSocket?.destroy();
// //     _hostSocket = null;

// //     try {
// //       await _server?.close();
// //     } catch (_) {}
// //     _server = null;

// //     _descriptor = null;
// //     _role = LanRole.none;
// //   }

// //   Future<void> stop() async {
// //     await _cleanup();
// //     AppLogger.info('LanService: stopped');
// //   }

// //   int _ts() => DateTime.now().millisecondsSinceEpoch;
// // }

// import 'dart:async';
// import 'dart:convert';
// import 'dart:io';

// import '../../../core/utils/app_logger.dart';
// import '../domain/offline_session.dart';

// const _discoveryGroup = '239.255.255.250';
// const _discoveryPort = 47889;
// const _dataPort = 47890;
// const _maxMessageBytes = 64 * 1024;

// enum LanRole { host, client, none }

// class LanPeerInfo {
//   LanPeerInfo({
//     required this.playerId,
//     required this.playerName,
//     required this.address,
//     this.socket,
//   });
//   final String playerId;
//   final String playerName;
//   final InternetAddress address;
//   Socket? socket;
//   bool isConnected = true;
//   DateTime lastSeen = DateTime.now();
//   void touch() => lastSeen = DateTime.now();
// }

// class LanService {
//   LanService._();
//   static final LanService _instance = LanService._();
//   static LanService get instance => _instance;

//   LanRole _role = LanRole.none;
//   bool get isHost => _role == LanRole.host;
//   bool get isClient => _role == LanRole.client;
//   bool get isRunning => _role != LanRole.none;

//   ServerSocket? _server;
//   Timer? _advertisingTimer;
//   Timer? _pingTimer;
//   final Map<String, LanPeerInfo> _peers = {};
//   LanRoomDescriptor? _descriptor;

//   Socket? _hostSocket;
//   RawDatagramSocket? _listenSocket;

//   // Fresh stream controllers — recreated on each start
//   StreamController<LanRoomDescriptor> _roomCtrl = StreamController.broadcast();
//   StreamController<LanMessage> _messageCtrl = StreamController.broadcast();
//   StreamController<List<LanPeerInfo>> _peerCtrl = StreamController.broadcast();
//   StreamController<String> _disconnectCtrl = StreamController.broadcast();

//   Stream<LanRoomDescriptor> get roomStream => _roomCtrl.stream;
//   Stream<LanMessage> get messageStream => _messageCtrl.stream;
//   Stream<List<LanPeerInfo>> get peerStream => _peerCtrl.stream;
//   Stream<String> get disconnectStream => _disconnectCtrl.stream;

//   List<LanPeerInfo> get peers => List.unmodifiable(_peers.values);

//   // ── Reset streams (called before each new session) ─────────────────────────
//   void _resetStreams() {
//     if (!_roomCtrl.isClosed) _roomCtrl.close().ignore();
//     if (!_messageCtrl.isClosed) _messageCtrl.close().ignore();
//     if (!_peerCtrl.isClosed) _peerCtrl.close().ignore();
//     if (!_disconnectCtrl.isClosed) _disconnectCtrl.close().ignore();

//     _roomCtrl = StreamController.broadcast();
//     _messageCtrl = StreamController.broadcast();
//     _peerCtrl = StreamController.broadcast();
//     _disconnectCtrl = StreamController.broadcast();
//   }

//   // ── HOST: start ────────────────────────────────────────────────────────────
//   Future<void> startHost({required LanRoomDescriptor descriptor}) async {
//     await _cleanup();
//     _resetStreams();
//     _role = LanRole.host;
//     _descriptor = descriptor;

//     _server = await ServerSocket.bind(
//       InternetAddress.anyIPv4,
//       _dataPort,
//       shared: true,
//     );
//     _server!.listen(
//       _onClientConnected,
//       onError: (e) => AppLogger.error('LanService server error', error: e),
//     );

//     _startAdvertising(descriptor);

//     _pingTimer = Timer.periodic(const Duration(seconds: 5), (_) {
//       _sendToPeers(
//         LanMessage(
//           type: LanMessageType.ping,
//           senderId: descriptor.sessionId,
//           payload: {},
//           ts: _ts(),
//         ),
//       );
//       _reapStalePeers();
//     });

//     AppLogger.info('LanService: hosting on port $_dataPort');
//   }

//   // ── HOST: broadcast ────────────────────────────────────────────────────────
//   void broadcastGameState(String sessionId, Map<String, dynamic> snapshot) {
//     _sendToPeers(
//       LanMessage(
//         type: LanMessageType.gameState,
//         senderId: sessionId,
//         payload: {'snapshot': snapshot},
//         ts: _ts(),
//       ),
//     );
//   }

//   void broadcastStartGame(String sessionId) {
//     _sendToPeers(
//       LanMessage(
//         type: LanMessageType.startGame,
//         senderId: sessionId,
//         payload: {},
//         ts: _ts(),
//       ),
//     );
//   }

//   void broadcastLobbyUpdate(String sessionId, List<OfflinePlayer> players) {
//     _sendToPeers(
//       LanMessage(
//         type: LanMessageType.lobbyUpdate,
//         senderId: sessionId,
//         payload: {
//           'players': players
//               .map((p) => {'id': p.id, 'name': p.name, 'seat': p.seatOrder})
//               .toList(),
//         },
//         ts: _ts(),
//       ),
//     );
//   }

//   void broadcastMessage(LanMessage msg) => _sendToPeers(msg);

//   void broadcastMessageExcept(LanMessage msg, String excludeId) {
//     for (final peer in _peers.values.toList()) {
//       if (peer.playerId != excludeId) _sendToPeer(peer, msg);
//     }
//   }

//   // ── HOST: internal ─────────────────────────────────────────────────────────
//   void _onClientConnected(Socket socket) {
//     AppLogger.info(
//       'LanService: client connected from ${socket.remoteAddress.address}',
//     );
//     final buf = StringBuffer();

//     socket.listen(
//       (data) {
//         buf.write(utf8.decode(data, allowMalformed: true));
//         final raw = buf.toString();
//         final lines = raw.split('\n');
//         for (var i = 0; i < lines.length - 1; i++) {
//           final line = lines[i].trim();
//           if (line.isEmpty || line.length > _maxMessageBytes) continue;
//           final msg = LanMessage.fromJson(line);
//           if (msg == null) continue;

//           if (msg.type == LanMessageType.join) {
//             final pid = msg.payload['player_id'] as String? ?? '';
//             final name = msg.payload['player_name'] as String? ?? 'Player';
//             final peer = LanPeerInfo(
//               playerId: pid,
//               playerName: name,
//               address: socket.remoteAddress,
//               socket: socket,
//             );
//             _peers[pid] = peer;
//             if (!_peerCtrl.isClosed) _peerCtrl.add(peers);
//             AppLogger.info('LanService: $name ($pid) joined');

//             // Send joinAck immediately
//             _sendToPeer(
//               peer,
//               LanMessage(
//                 type: LanMessageType.joinAck,
//                 senderId: _descriptor?.sessionId ?? '',
//                 payload: _descriptor?.toJson() ?? {},
//                 ts: _ts(),
//               ),
//             );
//           } else if (msg.type == LanMessageType.pong) {
//             _peers[msg.senderId]?.touch();
//           } else {
//             if (!_messageCtrl.isClosed) _messageCtrl.add(msg);
//           }
//         }
//         buf.clear();
//         if (lines.isNotEmpty) buf.write(lines.last);
//       },
//       onError: (_) => _handleDisconnect(socket),
//       onDone: () => _handleDisconnect(socket),
//       cancelOnError: false,
//     );
//   }

//   void _handleDisconnect(Socket socket) {
//     final entry = _peers.entries
//         .where((e) => e.value.socket == socket)
//         .firstOrNull;
//     if (entry != null) {
//       AppLogger.info('LanService: ${entry.value.playerName} disconnected');
//       entry.value.isConnected = false;
//       _peers.remove(entry.key);
//       if (!_disconnectCtrl.isClosed) _disconnectCtrl.add(entry.key);
//       if (!_peerCtrl.isClosed) _peerCtrl.add(peers);
//     }
//     try {
//       socket.destroy();
//     } catch (_) {}
//   }

//   void _sendToPeers(LanMessage msg) {
//     for (final peer in _peers.values.toList()) _sendToPeer(peer, msg);
//   }

//   void _sendToPeer(LanPeerInfo peer, LanMessage msg) {
//     try {
//       peer.socket?.add(utf8.encode('${msg.toJson()}\n'));
//     } catch (e) {
//       AppLogger.warning('LanService: send to ${peer.playerName} failed: $e');
//       _peers.remove(peer.playerId);
//       if (!_peerCtrl.isClosed) _peerCtrl.add(peers);
//     }
//   }

//   void _reapStalePeers() {
//     final stale = _peers.entries
//         .where(
//           (e) => DateTime.now().difference(e.value.lastSeen).inSeconds > 30,
//         )
//         .map((e) => e.key)
//         .toList();
//     for (final id in stale) {
//       AppLogger.info('LanService: reaping stale peer $id');
//       _peers.remove(id);
//       if (!_disconnectCtrl.isClosed) _disconnectCtrl.add(id);
//     }
//     if (stale.isNotEmpty && !_peerCtrl.isClosed) _peerCtrl.add(peers);
//   }

//   // ── HOST: UDP advertising ──────────────────────────────────────────────────
//   Future<List<String>> _subnetBroadcasts() async {
//     final result = <String>[];
//     try {
//       final interfaces = await NetworkInterface.list(
//         type: InternetAddressType.IPv4,
//         includeLinkLocal: false,
//       );
//       for (final iface in interfaces) {
//         for (final addr in iface.addresses) {
//           final parts = addr.address.split('.');
//           if (parts.length == 4)
//             result.add('\${parts[0]}.\${parts[1]}.\${parts[2]}.255');
//         }
//       }
//     } catch (_) {}
//     return result;
//   }

//   /// Get all own IPv4 addresses (for displaying to users as manual fallback)
//   Future<List<String>> getOwnAddresses() async {
//     final result = <String>[];
//     try {
//       final interfaces = await NetworkInterface.list(
//         type: InternetAddressType.IPv4,
//         includeLinkLocal: false,
//       );
//       for (final iface in interfaces)
//         for (final addr in iface.addresses)
//           if (!addr.address.startsWith('127.')) result.add(addr.address);
//     } catch (_) {}
//     return result;
//   }

//   void _startAdvertising(LanRoomDescriptor descriptor) {
//     _advertisingTimer?.cancel();
//     // Advertise every 1s so clients find host quickly
//     _advertisingTimer = Timer.periodic(const Duration(seconds: 1), (_) async {
//       RawDatagramSocket? sock;
//       try {
//         sock = await RawDatagramSocket.bind(
//           InternetAddress.anyIPv4,
//           0,
//           reuseAddress: true,
//           reusePort: false,
//         );
//         sock.broadcastEnabled = true;
//         final bytes = utf8.encode(jsonEncode(descriptor.toJson()));
//         // 1. Multicast
//         try {
//           sock.send(bytes, InternetAddress(_discoveryGroup), _discoveryPort);
//         } catch (_) {}
//         // 2. Global broadcast (Android)
//         try {
//           sock.send(bytes, InternetAddress('255.255.255.255'), _discoveryPort);
//         } catch (_) {}
//         // 3. Subnet broadcast (iOS — global broadcast is blocked)
//         final subnets = await _subnetBroadcasts();
//         for (final sb in subnets) {
//           try {
//             sock.send(bytes, InternetAddress(sb), _discoveryPort);
//           } catch (_) {}
//         }
//       } catch (e) {
//         AppLogger.warning('LanService: advertising failed: $e');
//       } finally {
//         sock?.close();
//       }
//     });
//   }

//   // ── CLIENT: discovery ──────────────────────────────────────────────────────
//   Future<void> startDiscovery() async {
//     _resetStreams();
//     // Close any existing listen socket before binding
//     try {
//       _listenSocket?.close();
//     } catch (_) {}
//     _listenSocket = null;

//     // Try binding with reusePort, fallback without
//     for (final reusePort in [true, false]) {
//       try {
//         _listenSocket = await RawDatagramSocket.bind(
//           InternetAddress.anyIPv4,
//           _discoveryPort,
//           reuseAddress: true,
//           reusePort: reusePort,
//         );
//         break;
//       } catch (e) {
//         AppLogger.warning(
//           'LanService: bind attempt (reusePort=$reusePort) failed: $e',
//         );
//       }
//     }

//     if (_listenSocket == null) {
//       AppLogger.error(
//         'LanService: could not bind discovery port $_discoveryPort',
//       );
//       return;
//     }

//     try {
//       _listenSocket!.joinMulticast(InternetAddress(_discoveryGroup));
//     } catch (_) {}
//     try {
//       _listenSocket!.broadcastEnabled = true;
//     } catch (_) {}

//     _listenSocket!.listen((event) {
//       if (event != RawSocketEvent.read) return;
//       final dg = _listenSocket?.receive();
//       if (dg == null || dg.data.length > _maxMessageBytes) return;
//       try {
//         final j = jsonDecode(utf8.decode(dg.data)) as Map<String, dynamic>;
//         var room = LanRoomDescriptor.fromJson(j);
//         room = room.copyWith(hostAddress: dg.address.address);
//         if (!room.isStale && !_roomCtrl.isClosed) _roomCtrl.add(room);
//       } catch (_) {}
//     });
//     AppLogger.info('LanService: discovery started');
//   }

//   // ── CLIENT: connect ────────────────────────────────────────────────────────
//   Future<void> connectToHost({
//     required LanRoomDescriptor room,
//     required String playerId,
//     required String playerName,
//   }) async {
//     _role = LanRole.client;
//     _hostSocket?.destroy();
//     _hostSocket = await Socket.connect(
//       room.hostAddress,
//       room.port,
//       timeout: const Duration(seconds: 10),
//     );

//     final buf = StringBuffer();
//     _hostSocket!.listen(
//       (data) {
//         buf.write(utf8.decode(data, allowMalformed: true));
//         final raw = buf.toString();
//         final lines = raw.split('\n');
//         for (var i = 0; i < lines.length - 1; i++) {
//           final line = lines[i].trim();
//           if (line.isEmpty) continue;
//           final msg = LanMessage.fromJson(line);
//           if (msg != null && !_messageCtrl.isClosed) {
//             AppLogger.info('Client received: ${msg.type}');
//             _messageCtrl.add(msg);
//           }
//         }
//         buf.clear();
//         if (lines.isNotEmpty) buf.write(lines.last);
//       },
//       onError: (e) {
//         AppLogger.warning('Client socket error: $e');
//         if (!_disconnectCtrl.isClosed) _disconnectCtrl.add(playerId);
//       },
//       onDone: () {
//         AppLogger.warning('Client socket closed');
//         if (!_disconnectCtrl.isClosed) _disconnectCtrl.add(playerId);
//       },
//       cancelOnError: false,
//     );

//     _hostSocket!.add(
//       utf8.encode(
//         '${LanMessage(type: LanMessageType.join, senderId: playerId, payload: {'player_id': playerId, 'player_name': playerName}, ts: _ts()).toJson()}\n',
//       ),
//     );

//     AppLogger.info(
//       'LanService: connected to ${room.hostAddress}:${room.port} as $playerName',
//     );
//   }

//   // ── CLIENT: send ───────────────────────────────────────────────────────────
//   void sendAction(LanMessage msg) {
//     try {
//       _hostSocket?.add(utf8.encode('${msg.toJson()}\n'));
//     } catch (e) {
//       AppLogger.error('LanService: sendAction failed', error: e);
//     }
//   }

//   void sendPong(String sessionId) {
//     sendAction(
//       LanMessage(
//         type: LanMessageType.pong,
//         senderId: sessionId,
//         payload: {},
//         ts: _ts(),
//       ),
//     );
//   }

//   /// Stop only UDP discovery (client-side). Does not close TCP connection.
//   void stopDiscovery() {
//     _listenSocket?.close();
//     _listenSocket = null;
//   }

//   /// Host: forcibly disconnect a peer.
//   void kickPeer(String playerId) {
//     final peer = _peers[playerId];
//     if (peer == null) return;
//     // Send a kick message so client knows they were removed
//     _sendToPeer(
//       peer,
//       LanMessage(
//         type: LanMessageType.leave,
//         senderId: 'host',
//         payload: {'reason': 'kicked'},
//         ts: _ts(),
//       ),
//     );
//     Future.delayed(const Duration(milliseconds: 200), () {
//       try {
//         peer.socket?.destroy();
//       } catch (_) {}
//       _peers.remove(playerId);
//       if (!_disconnectCtrl.isClosed) _disconnectCtrl.add(playerId);
//       if (!_peerCtrl.isClosed) _peerCtrl.add(peers);
//     });
//   }

//   // ── Cleanup ────────────────────────────────────────────────────────────────
//   Future<void> _cleanup() async {
//     _advertisingTimer?.cancel();
//     _pingTimer?.cancel();
//     _advertisingTimer = null;
//     _pingTimer = null;

//     _listenSocket?.close();
//     _listenSocket = null;

//     for (final p in _peers.values) {
//       try {
//         p.socket?.destroy();
//       } catch (_) {}
//     }
//     _peers.clear();

//     _hostSocket?.destroy();
//     _hostSocket = null;

//     try {
//       await _server?.close();
//     } catch (_) {}
//     _server = null;

//     _descriptor = null;
//     _role = LanRole.none;
//   }

//   Future<void> stop() async {
//     await _cleanup();
//     AppLogger.info('LanService: stopped');
//   }

//   int _ts() => DateTime.now().millisecondsSinceEpoch;
// }

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:nsd/nsd.dart' as nsd;

import '../../../core/utils/app_logger.dart';
import '../domain/offline_session.dart';
import 'lan_discovery.dart';

const _maxMessageBytes = 64 * 1024;

/// Joiners hear a ping every 5 s; this long without any byte from the host
/// means it is gone (Wi-Fi dropped, app killed) even if TCP never noticed.
const Duration kLanHostSilenceTimeout = Duration(seconds: 20);

/// Wire values of `leave.reason` (protocol, never shown to users).
abstract final class LanLeaveReason {
  static const hostQuit = 'host_quit';
  static const kicked = 'kicked';
  static const roomFull = 'room_full';
  static const inProgress = 'in_progress';
}

enum LanRole { host, client, none }

class LanPeerInfo {
  LanPeerInfo({
    required this.playerId,
    required this.playerName,
    required this.address,
    this.socket,
  });
  final String playerId;
  final String playerName;
  final InternetAddress address;
  Socket? socket;
  bool isConnected = true;
  DateTime lastSeen = DateTime.now();
  void touch() => lastSeen = DateTime.now();
}

// ── Bonjour adapter (seam for tests) ─────────────────────────────────────────

/// One resolved Bonjour service.
class LanBonjourSighting {
  const LanBonjourSighting({
    required this.name,
    this.port,
    this.txt,
    this.addresses = const [],
    this.host,
  });
  final String name;
  final int? port;
  final Map<String, Uint8List?>? txt;
  final List<String> addresses;
  final String? host;
}

abstract class LanBonjour {
  Future<Object> register(String name, int port, Map<String, Uint8List> txt);
  Future<void> unregister(Object handle);
  Future<Object> browse(
    void Function(LanBonjourSighting sighting, bool found) onEvent,
  );
  Future<void> stopBrowse(Object handle);
}

/// Real implementation: Android NsdManager / iOS NetService via `nsd`.
class NsdLanBonjour implements LanBonjour {
  const NsdLanBonjour();

  @override
  Future<Object> register(
    String name,
    int port,
    Map<String, Uint8List> txt,
  ) => nsd.register(
    nsd.Service(name: name, type: kLanServiceType, port: port, txt: txt),
  );

  @override
  Future<void> unregister(Object handle) =>
      nsd.unregister(handle as nsd.Registration);

  @override
  Future<Object> browse(
    void Function(LanBonjourSighting, bool) onEvent,
  ) async {
    // No plugin-side IP lookup: when the host's .local name fails to
    // resolve, the plugin drops the service entirely and the room would
    // never appear. Addresses come from the platform resolve (Android
    // reports one), the TXT "ip" record, or the host name, in that order
    // (chooseJoinAddress).
    final d = await nsd.startDiscovery(kLanServiceType);
    void report(nsd.Service s, bool found) {
      final name = s.name;
      if (name == null) return;
      onEvent(
        LanBonjourSighting(
          name: name,
          port: s.port,
          txt: s.txt,
          addresses: [
            for (final a in s.addresses ?? const <InternetAddress>[])
              if (a.type == InternetAddressType.IPv4) a.address,
          ],
          host: s.host,
        ),
        found,
      );
    }

    d.addServiceListener(
      (s, status) => report(s, status == nsd.ServiceStatus.found),
    );
    // The plugin can find services before startDiscovery() returns, and
    // listeners only hear about later additions: replay what it already
    // has, or a room announced before this screen opened can stay
    // invisible (seen on the iOS simulator). Duplicates are harmless (the
    // registry keys rooms by session id).
    for (final s in d.services) {
      report(s, true);
    }
    return d;
  }

  @override
  Future<void> stopBrowse(Object handle) =>
      nsd.stopDiscovery(handle as nsd.Discovery);
}

/// Lists this device's IPv4 interfaces (seam for tests).
typedef LanInterfaceLister = Future<List<LanIfaceAddress>> Function();

Future<List<LanIfaceAddress>> _listInterfaces() async {
  final ifaces = await NetworkInterface.list(
    type: InternetAddressType.IPv4,
    includeLinkLocal: false,
  );
  return [
    for (final i in ifaces)
      for (final a in i.addresses) LanIfaceAddress(i.name, a.address),
  ];
}

// ── Status reporting ─────────────────────────────────────────────────────────

/// How well this device is announcing its room.
class LanAdvertiseStatus {
  const LanAdvertiseStatus({
    required this.bonjour,
    required this.udp,
    this.lanAddress,
    this.error,
  });
  final bool bonjour;
  final bool udp;

  /// Address joiners can type into "Join by IP", or null without Wi-Fi.
  final String? lanAddress;
  final Object? error;

  /// Nobody can find the room automatically.
  bool get isFailing => !bonjour && !udp;
}

/// How well this device is listening for rooms.
class LanDiscoveryStatus {
  const LanDiscoveryStatus({
    required this.bonjour,
    required this.udp,
    this.bonjourError,
    this.udpError,
  });
  final bool bonjour;
  final bool udp;
  final Object? bonjourError;
  final Object? udpError;
  bool get isFailing => !bonjour && !udp;

  /// The Bonjour error looks like a blocked permission (iOS Local Network
  /// switched off reports a policy/security failure).
  bool get looksLikePermissionDenied {
    final e = bonjourError;
    if (e is nsd.NsdError) {
      return e.cause == nsd.ErrorCause.securityIssue ||
          e.message.contains('-72008') ||
          e.message.toLowerCase().contains('policy');
    }
    final s = e?.toString().toLowerCase() ?? '';
    return s.contains('-72008') ||
        s.contains('policy') ||
        s.contains('permission');
  }
}

/// Decides whether a joining player may enter. Returns null to admit, or a
/// [LanLeaveReason] value to refuse.
typedef LanAdmission = String? Function(String playerId);

// ── Service ──────────────────────────────────────────────────────────────────

class LanService {
  LanService({
    LanBonjour bonjour = const NsdLanBonjour(),
    LanInterfaceLister interfaces = _listInterfaces,
    this.dataPort = kLanDataPort,
    this.discoveryPort = kLanDiscoveryPort,
    this.enableUdp = true,
    DateTime Function()? clock,
  }) : _bonjour = bonjour,
       _interfaces = interfaces,
       _now = clock ?? DateTime.now;

  static final LanService _instance = LanService();
  static LanService get instance => _instance;

  final LanBonjour _bonjour;
  final LanInterfaceLister _interfaces;
  final DateTime Function() _now;

  /// TCP port the host listens on (tests use 0 for an ephemeral port).
  final int dataPort;
  final int discoveryPort;

  /// Tests turn the legacy UDP channel off to stay hermetic.
  final bool enableUdp;

  LanRole _role = LanRole.none;
  bool get isHost => _role == LanRole.host;
  bool get isClient => _role == LanRole.client;
  bool get isRunning => _role != LanRole.none;

  ServerSocket? _server;
  int? get boundPort => _server?.port;
  Timer? _advertisingTimer;
  Timer? _pingTimer;
  final Map<String, LanPeerInfo> _peers = {};
  LanRoomDescriptor? _descriptor;
  Object? _registration;
  Timer? _reRegisterDebounce;
  RawDatagramSocket? _advertSocket;
  String? _lanAddress;

  /// Optional host-side admission policy (room full, game in progress).
  LanAdmission? admission;

  Socket? _hostSocket;
  DateTime _lastHostRx = DateTime.now();
  Timer? _hostWatchdog;

  RawDatagramSocket? _listenSocket;
  Object? _browse;
  Timer? _roomTick;
  final LanRoomRegistry _registry = LanRoomRegistry();

  StreamController<LanRoomDescriptor> _roomCtrl = StreamController.broadcast();
  StreamController<List<LanRoomDescriptor>> _roomsCtrl =
      StreamController.broadcast();
  StreamController<LanMessage> _messageCtrl = StreamController.broadcast();
  StreamController<List<LanPeerInfo>> _peerCtrl = StreamController.broadcast();
  StreamController<String> _disconnectCtrl = StreamController.broadcast();

  /// Every advertisement heard (one event per sighting).
  Stream<LanRoomDescriptor> get roomStream => _roomCtrl.stream;

  /// The current, de-duplicated, non-expired room list.
  Stream<List<LanRoomDescriptor>> get roomsStream => _roomsCtrl.stream;
  List<LanRoomDescriptor> get rooms => _registry.rooms(_now());

  Stream<LanMessage> get messageStream => _messageCtrl.stream;
  Stream<List<LanPeerInfo>> get peerStream => _peerCtrl.stream;
  Stream<String> get disconnectStream => _disconnectCtrl.stream;

  List<LanPeerInfo> get peers => List.unmodifiable(_peers.values);

  LanAdvertiseStatus? _advertiseStatus;
  LanAdvertiseStatus? get advertiseStatus => _advertiseStatus;

  void _resetStreams() {
    for (final c in [
      _roomCtrl,
      _roomsCtrl,
      _messageCtrl,
      _peerCtrl,
      _disconnectCtrl,
    ]) {
      if (!c.isClosed) c.close().ignore();
    }
    _roomCtrl = StreamController.broadcast();
    _roomsCtrl = StreamController.broadcast();
    _messageCtrl = StreamController.broadcast();
    _peerCtrl = StreamController.broadcast();
    _disconnectCtrl = StreamController.broadcast();
  }

  /// This device's LAN address (Wi-Fi / hotspot), or null.
  Future<String?> resolveLanAddress() async {
    try {
      return pickLanAddress(await _interfaces());
    } catch (e) {
      AppLogger.warning('LanService: interface listing failed: $e');
      return null;
    }
  }

  /// Emits the device's LAN address each time it changes (joined another
  /// Wi-Fi, hotspot turned on/off, Wi-Fi dropped → null). Purely local:
  /// polls the network interfaces, so offline play needs no connectivity
  /// service. The current address is not emitted, only changes.
  Stream<String?> watchLanAddress({
    Duration every = const Duration(seconds: 3),
  }) {
    late StreamController<String?> ctrl;
    Timer? timer;
    String? last;
    var primed = false;
    var busy = false;
    Future<void> tick() async {
      if (busy) return;
      busy = true;
      try {
        final now = await resolveLanAddress();
        if (!primed) {
          primed = true;
        } else if (now != last && !ctrl.isClosed) {
          ctrl.add(now);
        }
        last = now;
      } finally {
        busy = false;
      }
    }

    ctrl = StreamController<String?>(
      onListen: () {
        tick();
        timer = Timer.periodic(every, (_) => tick());
      },
      onCancel: () => timer?.cancel(),
    );
    return ctrl.stream;
  }

  // ── HOST: start ────────────────────────────────────────────────────────────
  /// Starts the game server and advertises [descriptor] on every channel.
  /// Throws only if the TCP server itself cannot start; advertising
  /// problems are reported through the returned status instead.
  Future<LanAdvertiseStatus> startHost({
    required LanRoomDescriptor descriptor,
  }) async {
    await _cleanup();
    _resetStreams();
    _role = LanRole.host;

    _server = await ServerSocket.bind(
      InternetAddress.anyIPv4,
      dataPort,
      shared: true,
    );
    _server!.listen(
      _onClientConnected,
      onError: (e) => AppLogger.error('LanService server error', error: e),
    );

    _lanAddress = await resolveLanAddress();
    _descriptor = descriptor.copyWith(
      hostAddress: _lanAddress ?? descriptor.hostAddress,
      port: _server!.port,
    );

    final bonjourOk = await _registerBonjour();
    final udpOk = enableUdp && await _startUdpAdvertising();
    _advertiseStatus = LanAdvertiseStatus(
      bonjour: bonjourOk,
      udp: udpOk,
      lanAddress: _lanAddress,
      error: bonjourOk ? null : _lastBonjourError,
    );

    _pingTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      _sendToPeers(
        LanMessage(
          type: LanMessageType.ping,
          senderId: descriptor.sessionId,
          payload: {},
          ts: _ts(),
        ),
      );
      _reapStalePeers();
    });

    AppLogger.info(
      'LanService: hosting on ${_lanAddress ?? '?'}:${_server!.port} '
      '(bonjour=$bonjourOk udp=$udpOk)',
    );
    return _advertiseStatus!;
  }

  /// Host: the room changed (player joined/left). Updates every channel.
  void updateAdvertisedRoom({int? playerCount}) {
    final d = _descriptor;
    if (d == null || !isHost) return;
    _descriptor = d.copyWith(playerCount: playerCount);
    // Bonjour TXT records cannot be edited in place through the plugin:
    // re-register, debounced so a burst of joins causes one update.
    _reRegisterDebounce?.cancel();
    _reRegisterDebounce = Timer(const Duration(milliseconds: 800), () {
      if (isHost) refreshAdvertising();
    });
  }

  /// Host: re-publish the room (after app resume or a network change, when
  /// iOS may have dropped the registration).
  Future<LanAdvertiseStatus?> refreshAdvertising() async {
    if (!isHost || _descriptor == null) return null;
    final address = await resolveLanAddress();
    if (address != null) {
      _lanAddress = address;
      _descriptor = _descriptor!.copyWith(hostAddress: address);
    }
    await _unregisterBonjour();
    final ok = await _registerBonjour();
    final udp = enableUdp && (_advertSocket != null || await _startUdpAdvertising());
    _advertiseStatus = LanAdvertiseStatus(
      bonjour: ok,
      udp: udp,
      lanAddress: _lanAddress,
      error: ok ? null : _lastBonjourError,
    );
    return _advertiseStatus;
  }

  Object? _lastBonjourError;

  Future<bool> _registerBonjour() async {
    final d = _descriptor;
    if (d == null) return false;
    try {
      _registration = await _bonjour
          .register(
            lanServiceInstanceName(d),
            d.port,
            encodeLanTxt(d, hostIp: _lanAddress),
          )
          .timeout(const Duration(seconds: 8));
      _lastBonjourError = null;
      return true;
    } catch (e) {
      _lastBonjourError = e;
      AppLogger.warning('LanService: Bonjour register failed: $e');
      return false;
    }
  }

  Future<void> _unregisterBonjour() async {
    final r = _registration;
    _registration = null;
    if (r == null) return;
    try {
      await _bonjour.unregister(r).timeout(const Duration(seconds: 3));
    } catch (e) {
      AppLogger.warning('LanService: Bonjour unregister failed: $e');
    }
  }

  // ── HOST: broadcast ────────────────────────────────────────────────────────
  void broadcastGameState(String sessionId, Map<String, dynamic> snapshot) {
    _sendToPeers(
      LanMessage(
        type: LanMessageType.gameState,
        senderId: sessionId,
        payload: {'snapshot': snapshot},
        ts: _ts(),
      ),
    );
  }

  void broadcastStartGame(String sessionId) {
    _sendToPeers(
      LanMessage(
        type: LanMessageType.startGame,
        senderId: sessionId,
        payload: {},
        ts: _ts(),
      ),
    );
  }

  void broadcastLobbyUpdate(String sessionId, List<OfflinePlayer> players) {
    _sendToPeers(
      LanMessage(
        type: LanMessageType.lobbyUpdate,
        senderId: sessionId,
        payload: {
          'players': players
              .map(
                (p) => {
                  'id': p.id,
                  'name': p.name,
                  'seat': p.seatOrder,
                  'connected': p.isConnected,
                },
              )
              .toList(),
        },
        ts: _ts(),
      ),
    );
  }

  void broadcastMessage(LanMessage msg) => _sendToPeers(msg);

  void broadcastMessageExcept(LanMessage msg, String excludeId) {
    for (final peer in _peers.values.toList()) {
      if (peer.playerId != excludeId) _sendToPeer(peer, msg);
    }
  }

  // ── HOST: internal ─────────────────────────────────────────────────────────
  void _onClientConnected(Socket socket) {
    AppLogger.info(
      'LanService: client connected from ${socket.remoteAddress.address}',
    );
    final buf = StringBuffer();

    socket.listen(
      (data) {
        buf.write(utf8.decode(data, allowMalformed: true));
        if (buf.length > _maxMessageBytes * 4) {
          // A peer streaming garbage without newlines: drop it.
          _handleDisconnect(socket);
          return;
        }
        final raw = buf.toString();
        final lines = raw.split('\n');
        for (var i = 0; i < lines.length - 1; i++) {
          final line = lines[i].trim();
          if (line.isEmpty || line.length > _maxMessageBytes) continue;
          final msg = LanMessage.fromJson(line);
          if (msg == null) continue;

          if (msg.type == LanMessageType.join) {
            _onJoin(socket, msg);
          } else if (msg.type == LanMessageType.pong) {
            _peers[msg.senderId]?.touch();
          } else {
            // Only players that completed the join may act.
            final known = _peers.values.any((p) => p.socket == socket);
            if (!known) continue;
            if (!_messageCtrl.isClosed) _messageCtrl.add(msg);
          }
        }
        buf.clear();
        if (lines.isNotEmpty) buf.write(lines.last);
      },
      onError: (_) => _handleDisconnect(socket),
      onDone: () => _handleDisconnect(socket),
      cancelOnError: false,
    );
  }

  void _onJoin(Socket socket, LanMessage msg) {
    final pid = (msg.payload['player_id'] as String? ?? '').trim();
    final rawName = (msg.payload['player_name'] as String? ?? '').trim();
    if (pid.isEmpty || pid.length > 64) {
      _refuse(socket, LanLeaveReason.kicked);
      return;
    }
    final refusal = admission?.call(pid);
    if (refusal != null) {
      _refuse(socket, refusal);
      return;
    }
    // Same player reconnecting: replace the old socket.
    final previous = _peers[pid];
    if (previous != null && previous.socket != socket) {
      try {
        previous.socket?.destroy();
      } catch (_) {}
    }
    final peer = LanPeerInfo(
      playerId: pid,
      playerName: rawName.isEmpty
          ? 'Player'
          : rawName.substring(0, math.min(rawName.length, 40)),
      address: socket.remoteAddress,
      socket: socket,
    );
    _peers[pid] = peer;
    AppLogger.info('LanService: ${peer.playerName} ($pid) joined');
    _sendToPeer(
      peer,
      LanMessage(
        type: LanMessageType.joinAck,
        senderId: _descriptor?.sessionId ?? '',
        payload: _descriptor?.toJson() ?? {},
        ts: _ts(),
      ),
    );
    if (!_peerCtrl.isClosed) _peerCtrl.add(peers);
  }

  void _refuse(Socket socket, String reason) {
    AppLogger.info('LanService: refusing join ($reason)');
    try {
      socket.add(
        utf8.encode(
          '${LanMessage(type: LanMessageType.leave, senderId: 'host', payload: {'reason': reason}, ts: _ts()).toJson()}\n',
        ),
      );
      socket.flush().whenComplete(() => socket.destroy()).ignore();
    } catch (_) {
      socket.destroy();
    }
  }

  void _handleDisconnect(Socket socket) {
    final entry = _peers.entries
        .where((e) => e.value.socket == socket)
        .firstOrNull;
    if (entry != null) {
      AppLogger.info('LanService: ${entry.value.playerName} disconnected');
      entry.value.isConnected = false;
      _peers.remove(entry.key);
      if (!_disconnectCtrl.isClosed) _disconnectCtrl.add(entry.key);
      if (!_peerCtrl.isClosed) _peerCtrl.add(peers);
    }
    try {
      socket.destroy();
    } catch (_) {}
  }

  void _sendToPeers(LanMessage msg) {
    for (final peer in _peers.values.toList()) {
      _sendToPeer(peer, msg);
    }
  }

  void _sendToPeer(LanPeerInfo peer, LanMessage msg) {
    try {
      peer.socket?.add(utf8.encode('${msg.toJson()}\n'));
    } catch (e) {
      AppLogger.warning('LanService: send to ${peer.playerName} failed: $e');
      if (_peers.remove(peer.playerId) != null) {
        if (!_disconnectCtrl.isClosed) _disconnectCtrl.add(peer.playerId);
        if (!_peerCtrl.isClosed) _peerCtrl.add(peers);
      }
    }
  }

  void _reapStalePeers() {
    final now = DateTime.now();
    final stale = _peers.entries
        .where((e) => now.difference(e.value.lastSeen).inSeconds > 30)
        .map((e) => e.key)
        .toList();
    for (final id in stale) {
      AppLogger.info('LanService: reaping stale peer $id');
      try {
        _peers[id]?.socket?.destroy();
      } catch (_) {}
      _peers.remove(id);
      if (!_disconnectCtrl.isClosed) _disconnectCtrl.add(id);
    }
    if (stale.isNotEmpty && !_peerCtrl.isClosed) _peerCtrl.add(peers);
  }

  // ── HOST: legacy UDP advertising ───────────────────────────────────────────
  Future<bool> _startUdpAdvertising() async {
    _advertisingTimer?.cancel();
    try {
      _advertSocket?.close();
      _advertSocket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      _advertSocket!.broadcastEnabled = true;
    } catch (e) {
      AppLogger.warning('LanService: UDP advert socket failed: $e');
      _advertSocket = null;
      return false;
    }
    _advertisingTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _sendUdpAdvert(),
    );
    _sendUdpAdvert();
    return true;
  }

  Future<void> _sendUdpAdvert() async {
    final sock = _advertSocket;
    final d = _descriptor;
    if (sock == null || d == null) return;
    final bytes = encodeLanDatagram(d.copyWith(advertisedAt: _now()));
    void send(String to) {
      try {
        sock.send(bytes, InternetAddress(to), discoveryPort);
      } catch (_) {
        // iOS refuses broadcast/multicast without the multicast
        // entitlement; Bonjour covers iOS. Android delivers these.
      }
    }

    send(kLanDiscoveryGroup);
    send('255.255.255.255');
    List<String> own = const [];
    try {
      own = lanAddresses(await _interfaces());
    } catch (_) {}
    for (final a in own) {
      final b = subnetBroadcastFor(a);
      if (b != null) send(b);
    }
  }

  // ── CLIENT: discovery ──────────────────────────────────────────────────────
  /// Starts listening on every channel. Never throws: the status says which
  /// channels work so the UI can explain a failure instead of spinning.
  Future<LanDiscoveryStatus> startDiscovery() async {
    await stopDiscovery();
    _resetStreams();
    _registry.clear();

    Object? bonjourError;
    var bonjourOk = false;
    try {
      _browse = await _bonjour
          .browse(_onBonjourEvent)
          .timeout(const Duration(seconds: 8));
      bonjourOk = true;
    } catch (e) {
      bonjourError = e;
      AppLogger.warning('LanService: Bonjour browse failed: $e');
    }

    Object? udpError;
    var udpOk = false;
    if (enableUdp) {
      try {
        udpOk = await _startUdpListener();
      } catch (e) {
        udpError = e;
      }
    }

    _roomTick = Timer.periodic(const Duration(seconds: 1), (_) => _emitRooms());
    AppLogger.info('LanService: discovery started (bonjour=$bonjourOk udp=$udpOk)');
    return LanDiscoveryStatus(
      bonjour: bonjourOk,
      udp: udpOk,
      bonjourError: bonjourError,
      udpError: udpError,
    );
  }

  void _onBonjourEvent(LanBonjourSighting s, bool found) {
    final now = _now();
    if (found) {
      final room = decodeLanTxt(
        s.txt,
        port: s.port,
        addresses: s.addresses,
        host: s.host,
        now: now,
      );
      if (room == null) return;
      _registry.seenViaBonjour(s.name, room, now);
      if (!_roomCtrl.isClosed) _roomCtrl.add(room);
    } else {
      _registry.lostViaBonjour(s.name, now);
    }
    _emitRooms();
  }

  /// Test hook: feed a Bonjour sighting as if the plugin reported it.
  void debugOnBonjourEvent(LanBonjourSighting s, bool found) =>
      _onBonjourEvent(s, found);

  /// Test hook: feed a datagram as if the UDP listener received it.
  void debugOnDatagram(List<int> data, String source) =>
      _onDatagram(data, source);

  void _onDatagram(List<int> data, String source) {
    final now = _now();
    final room = parseLanDatagram(data, source, now: now);
    if (room == null) return;
    // Our own advertisement looping back (host browsing is not a thing, but
    // be safe).
    if (_descriptor?.sessionId == room.sessionId) return;
    _registry.seenViaUdp(room, now);
    if (!_roomCtrl.isClosed) _roomCtrl.add(room);
    _emitRooms();
  }

  void _emitRooms() {
    if (!_roomsCtrl.isClosed) _roomsCtrl.add(_registry.rooms(_now()));
  }

  Future<bool> _startUdpListener() async {
    for (final reusePort in [true, false]) {
      try {
        _listenSocket = await RawDatagramSocket.bind(
          InternetAddress.anyIPv4,
          discoveryPort,
          reuseAddress: true,
          reusePort: reusePort,
        );
        break;
      } catch (e) {
        AppLogger.warning(
          'LanService: bind attempt (reusePort=$reusePort) failed: $e',
        );
      }
    }
    final sock = _listenSocket;
    if (sock == null) return false;
    try {
      sock.broadcastEnabled = true;
    } catch (_) {}
    try {
      sock.joinMulticast(InternetAddress(kLanDiscoveryGroup));
    } catch (_) {}
    sock.listen((event) {
      if (event != RawSocketEvent.read) return;
      final dg = _listenSocket?.receive();
      if (dg == null) return;
      _onDatagram(dg.data, dg.address.address);
    });
    return true;
  }

  /// Stop only discovery (client-side). Does not close the TCP connection.
  Future<void> stopDiscovery() async {
    _roomTick?.cancel();
    _roomTick = null;
    _listenSocket?.close();
    _listenSocket = null;
    final b = _browse;
    _browse = null;
    if (b != null) {
      try {
        await _bonjour.stopBrowse(b).timeout(const Duration(seconds: 3));
      } catch (e) {
        AppLogger.warning('LanService: Bonjour stop failed: $e');
      }
    }
  }

  // ── CLIENT: connect ────────────────────────────────────────────────────────
  Future<void> connectToHost({
    required LanRoomDescriptor room,
    required String playerId,
    required String playerName,
  }) async {
    _role = LanRole.client;
    _hostWatchdog?.cancel();
    _hostSocket?.destroy();
    final socket = await Socket.connect(
      room.hostAddress,
      room.port,
      timeout: const Duration(seconds: 10),
    );
    _hostSocket = socket;
    _lastHostRx = DateTime.now();

    var reported = false;
    void lost(String why) {
      if (reported || _hostSocket != socket) return;
      reported = true;
      AppLogger.warning('LanService: lost host ($why)');
      _hostWatchdog?.cancel();
      if (!_disconnectCtrl.isClosed) _disconnectCtrl.add(playerId);
    }

    final buf = StringBuffer();
    socket.listen(
      (data) {
        _lastHostRx = DateTime.now();
        buf.write(utf8.decode(data, allowMalformed: true));
        final raw = buf.toString();
        final lines = raw.split('\n');
        for (var i = 0; i < lines.length - 1; i++) {
          final line = lines[i].trim();
          if (line.isEmpty) continue;
          final msg = LanMessage.fromJson(line);
          if (msg != null && !_messageCtrl.isClosed) {
            _messageCtrl.add(msg);
          }
        }
        buf.clear();
        if (lines.isNotEmpty) buf.write(lines.last);
      },
      onError: (e) => lost('error: $e'),
      onDone: () => lost('closed'),
      cancelOnError: false,
    );

    _hostWatchdog = Timer.periodic(const Duration(seconds: 5), (_) {
      if (DateTime.now().difference(_lastHostRx) > kLanHostSilenceTimeout) {
        lost('silent for ${kLanHostSilenceTimeout.inSeconds}s');
        try {
          socket.destroy();
        } catch (_) {}
      }
    });

    socket.add(
      utf8.encode(
        '${LanMessage(type: LanMessageType.join, senderId: playerId, payload: {'player_id': playerId, 'player_name': playerName}, ts: _ts()).toJson()}\n',
      ),
    );

    AppLogger.info(
      'LanService: connected to ${room.hostAddress}:${room.port} as $playerName',
    );
  }

  /// Joiner: drop the connection to the host (failed or abandoned join)
  /// without touching discovery, so the player can pick another room.
  Future<void> disconnectFromHost() async {
    _hostWatchdog?.cancel();
    final socket = _hostSocket;
    _hostSocket = null; // before destroy: the close is then not reported
    try {
      socket?.destroy();
    } catch (_) {}
    if (_role == LanRole.client) _role = LanRole.none;
  }

  // ── CLIENT: send ───────────────────────────────────────────────────────────
  void sendAction(LanMessage msg) {
    try {
      _hostSocket?.add(utf8.encode('${msg.toJson()}\n'));
    } catch (e) {
      AppLogger.error('LanService: sendAction failed', error: e);
    }
  }

  void sendPong(String senderId) {
    sendAction(
      LanMessage(
        type: LanMessageType.pong,
        senderId: senderId,
        payload: {},
        ts: _ts(),
      ),
    );
  }

  /// Host: forcibly disconnect a peer.
  void kickPeer(String playerId) {
    final peer = _peers[playerId];
    if (peer == null) return;
    _sendToPeer(
      peer,
      LanMessage(
        type: LanMessageType.leave,
        senderId: 'host',
        payload: {'reason': LanLeaveReason.kicked},
        ts: _ts(),
      ),
    );
    Future.delayed(const Duration(milliseconds: 200), () {
      try {
        peer.socket?.destroy();
      } catch (_) {}
      _peers.remove(playerId);
      if (!_disconnectCtrl.isClosed) _disconnectCtrl.add(playerId);
      if (!_peerCtrl.isClosed) _peerCtrl.add(peers);
    });
  }

  // ── Cleanup ────────────────────────────────────────────────────────────────
  Future<void> _cleanup() async {
    _advertisingTimer?.cancel();
    _pingTimer?.cancel();
    _reRegisterDebounce?.cancel();
    _hostWatchdog?.cancel();
    _advertisingTimer = null;
    _pingTimer = null;
    _advertSocket?.close();
    _advertSocket = null;

    await stopDiscovery();
    await _unregisterBonjour();

    // Give queued messages (e.g. "host quit") a moment to leave before the
    // sockets are torn down.
    final flushes = <Future<void>>[
      for (final p in _peers.values.toList())
        if (p.socket != null) p.socket!.flush().catchError((_) {}),
      if (_hostSocket != null) _hostSocket!.flush().catchError((_) {}),
    ];
    if (flushes.isNotEmpty) {
      await Future.wait(
        flushes,
      ).timeout(const Duration(milliseconds: 500), onTimeout: () => const []);
    }
    // Snapshot first: destroying a socket runs its close handler, which
    // removes the peer from [_peers].
    final leaving = _peers.values.toList();
    _peers.clear();
    for (final p in leaving) {
      try {
        p.socket?.destroy();
      } catch (_) {}
    }

    final hostSocket = _hostSocket;
    _hostSocket = null;
    hostSocket?.destroy();

    try {
      await _server?.close();
    } catch (_) {}
    _server = null;

    _descriptor = null;
    _advertiseStatus = null;
    _lanAddress = null;
    admission = null;
    _role = LanRole.none;
  }

  Future<void> stop() async {
    await _cleanup();
    AppLogger.info('LanService: stopped');
  }

  int _ts() => DateTime.now().millisecondsSinceEpoch;
}
