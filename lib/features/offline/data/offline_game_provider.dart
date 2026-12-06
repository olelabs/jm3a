import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:jma3a/features/games/truth_or_dare/truth_or_dare_engine.dart';
import 'package:jma3a/features/offline/data/offline_repository.dart';
import 'package:uuid/uuid.dart';

import '../../../core/utils/app_logger.dart';
import '../../games/engine/base_game_engine.dart';
import '../../games/engine/game_registry.dart';
import '../../games/truth_or_dare/data/tod_repository.dart';
import '../../games/truth_or_dare/domain/tod_models.dart';
import '../../games/never_have_i_ever/never_have_i_ever_engine.dart';
import '../../games/meme_game/meme_game_engine.dart';
import '../domain/offline_session.dart';
import '../services/lan_discovery.dart';
import '../services/lan_service.dart';

const _uuid = Uuid();

enum OfflineLoadState { idle, loading, lobby, ready, error, gameOver }

class LanChatMessage {
  const LanChatMessage({
    required this.senderId,
    required this.senderName,
    required this.text,
    required this.ts,
  });
  final String senderId;
  final String senderName;
  final String text;
  final DateTime ts;
}

/// Failure kinds the offline screens render as localized messages.
enum OfflineErrorKind {
  hostLeft,
  removedByHost,
  resumeFailed,
  connectionFailed,
  roomFull,
  gameInProgress,
  connectionLost,
  noCards,
  other,
}

/// The chosen pack has no cards cached on this device.
class OfflineNoCardsException implements Exception {
  const OfflineNoCardsException(this.packName);
  final String packName;
  @override
  String toString() => 'No cards for "$packName". Download it first.';
}

OfflineErrorKind _kindOf(Object e) =>
    e is OfflineNoCardsException ? OfflineErrorKind.noCards : OfflineErrorKind.other;

/// Most players a LAN room accepts (host included). Also advertised.
const int kLanMaxPlayers = 12;

class OfflineGameProvider extends ChangeNotifier {
  OfflineGameProvider({required OfflineRepository repository})
    : _repo = repository;

  final OfflineRepository _repo;
  final _lan = LanService.instance;

  OfflineSession? _session;
  BaseGameEngine? _engine;
  GameEngineState? _state;
  OfflineLoadState _loadState = OfflineLoadState.idle;
  String? _error;

  /// What kind of failure [error] describes, so screens can show a
  /// localized message ([error] itself is English / technical detail).
  OfflineErrorKind _errorKind = OfflineErrorKind.other;
  OfflineErrorKind get errorKind => _errorKind;
  bool _isLanHost = false;
  bool _disposed = false;

  List<LanRoomDescriptor> _discoveredRooms = [];
  List<LanPeerInfo> _lanPeers = [];
  bool _lanConnected = false;
  String? _lanError;
  String? _clientPlayerId;
  String? _clientPlayerName;
  final List<LanChatMessage> _chatMessages = [];
  int _unreadChatCount = 0;
  Map<String, dynamic>? _pendingSnapshot;
  bool _clientEngineReady = false; // engine init'd with player IDs

  StreamSubscription<LanMessage>? _msgSub;
  StreamSubscription<List<LanPeerInfo>>? _peerSub;
  StreamSubscription<String>? _disconnSub;
  Timer? _snapshotTimer;
  int _eventsSinceSnapshot = 0;
  static const _snapshotInterval = 10;

  // ── Getters ────────────────────────────────────────────────────────────────
  OfflineSession? get session => _session;
  GameEngineState? get state => _state;
  OfflineLoadState get loadState => _loadState;
  String? get error => _error;
  bool get isReady => _loadState == OfflineLoadState.ready;
  bool get isLobby => _loadState == OfflineLoadState.lobby;
  bool get isGameOver => _loadState == OfflineLoadState.gameOver;
  bool get isLanHost => _isLanHost;
  List<LanRoomDescriptor> get discoveredRooms => _discoveredRooms;
  List<LanPeerInfo> get lanPeers => _lanPeers;
  bool get lanConnected => _lanConnected;
  String? get lanError => _lanError;

  /// How the host's room is being announced (null when not hosting).
  LanAdvertiseStatus? get lanAdvertiseStatus => _lan.advertiseStatus;

  /// This device's player id for LAN joins. Stable for the app's lifetime,
  /// so a player who drops and rejoins the same room gets their seat back.
  static final String lanPlayerId = const Uuid().v4();
  List<OfflinePlayer> get players => _session?.players ?? [];
  GameType? get gameType => _session?.gameType;
  OfflineMode? get mode => _session?.mode;
  String? get clientPlayerId => _clientPlayerId;
  List<LanChatMessage> get chatMessages => List.unmodifiable(_chatMessages);
  int get unreadChatCount => _unreadChatCount;

  // ── Pass-and-play ──────────────────────────────────────────────────────────
  Future<void> startPassAndPlay({
    required GameType gameType,
    required GameConfig config,
    required List<String> playerNames,
    required String packId,
    required String packName,
    String? packCoverUrl,
  }) async {
    _setLoadState(OfflineLoadState.loading);
    try {
      final players = playerNames
          .asMap()
          .entries
          .map(
            (e) =>
                OfflinePlayer(id: _uuid.v4(), name: e.value, seatOrder: e.key),
          )
          .toList();
      final session = OfflineSession(
        id: _uuid.v4(),
        mode: OfflineMode.passAndPlay,
        gameType: gameType,
        config: config,
        players: players,
        packId: packId,
        packName: packName,
        packCoverUrl: packCoverUrl,
        createdAt: DateTime.now(),
      );
      await _initEngine(session, isLanClient: false);
      _session = session;
      _state = _engine!.currentState;
      await _repo.saveSession(session);
      _startSnapshotTimer();
      _setLoadState(OfflineLoadState.ready);
    } catch (e, st) {
      AppLogger.error('startPassAndPlay failed', error: e, stackTrace: st);
      _setLoadState(OfflineLoadState.error, error: e.toString(), kind: _kindOf(e));
    }
  }

  // ── Resume ─────────────────────────────────────────────────────────────────
  Future<bool> resumeActiveSession() async {
    final session = await _repo.getActiveSession();
    if (session == null || session.stateSnapshot == null) return false;
    // A LAN game left behind by a killed app cannot continue on one phone
    // (no room, no other players): close it instead of opening a game
    // nobody can act in.
    if (session.mode == OfflineMode.lan) {
      await _repo.endSession(session.id);
      return false;
    }
    _setLoadState(OfflineLoadState.loading);
    try {
      await _initEngine(session, isLanClient: false);
      _engine!.restoreFromSnapshot(
        jsonDecode(session.stateSnapshot!) as Map<String, dynamic>,
      );
      _state = _engine!.currentState;
      _session = session;
      _startSnapshotTimer();
      _setLoadState(OfflineLoadState.ready);
      return true;
    } catch (e) {
      _setLoadState(
        OfflineLoadState.error,
        error: 'Could not resume.',
        kind: OfflineErrorKind.resumeFailed,
      );
      return false;
    }
  }

  // ── Engine actions ─────────────────────────────────────────────────────────
  GameEngineState? advanceTurn() {
    if (_engine == null) return null;
    _state = _engine!.advanceTurn();
    _onEngineStateChanged();
    _scheduleNotify();
    if (_isLanHost) _broadcastState();
    return _state;
  }

  GameEngineState? handleEvent(GameEngineEvent event) {
    if (_engine == null) return null;
    _state = _engine!.handleEvent(event);
    _onEngineStateChanged();
    _scheduleNotify();
    if (_isLanHost) _broadcastState();
    return _state;
  }

  // ── LAN HOST: start ────────────────────────────────────────────────────────
  Future<void> startLanHost({
    required GameType gameType,
    required GameConfig config,
    required List<String> playerNames,
    required String packId,
    required String packName,
    required String hostName,
    String? packCoverUrl,
  }) async {
    _setLoadState(OfflineLoadState.loading);
    try {
      final players = playerNames
          .asMap()
          .entries
          .map(
            (e) =>
                OfflinePlayer(id: _uuid.v4(), name: e.value, seatOrder: e.key),
          )
          .toList();

      final sessionId = _uuid.v4();
      final hostIp = await _lan.resolveLanAddress() ?? '0.0.0.0';

      final descriptor = LanRoomDescriptor(
        sessionId: sessionId,
        hostName: hostName,
        hostAddress: hostIp,
        port: _dataPort,
        gameType: gameType,
        playerCount: players.length,
        maxPlayers: kLanMaxPlayers,
        packName: packName,
        advertisedAt: DateTime.now(),
        maxRounds: config.maxRounds,
        turnTimerSeconds: config.turnTimerSeconds,
        allowSpicy: config.allowSpicy,
        allowSkip: config.allowSkip,
      );

      await _lan.startHost(descriptor: descriptor);
      _lan.admission = _admitLanPlayer;

      final session = OfflineSession(
        id: sessionId,
        mode: OfflineMode.lan,
        gameType: gameType,
        config: config,
        players: players,
        packId: packId,
        packName: packName,
        packCoverUrl: packCoverUrl,
        createdAt: DateTime.now(),
      );

      await _initEngine(session, isLanClient: false);
      _session = session;
      _isLanHost = true;
      _state = null; // will be set when game starts

      _subscribeLanMessages();
      _subscribePeers();
      await _repo.saveSession(session);

      _setLoadState(OfflineLoadState.lobby);
      AppLogger.info('LAN host lobby ready: $sessionId');
    } catch (e, st) {
      AppLogger.error('startLanHost failed', error: e, stackTrace: st);
      await _lan.stop();
      _setLoadState(OfflineLoadState.error, error: e.toString(), kind: _kindOf(e));
    }
  }

  // ── LAN HOST: start game ───────────────────────────────────────────────────
  Future<void> startLanGame() async {
    if (!_isLanHost || _session == null || _engine == null) return;

    // Engine was already init'd in startLanHost with all players (via _subscribePeers)
    _state = _engine!.currentState;

    _lan.broadcastStartGame(_session!.id);
    _lan.broadcastGameState(_session!.id, _engine!.serializeState());

    _loadState = OfflineLoadState.ready;
    _startSnapshotTimer();
    _scheduleNotify();
    AppLogger.info('LAN game started with ${_session!.players.length} players');
  }

  // ── LAN: discovery ─────────────────────────────────────────────────────────
  Future<void> startDiscovery() async {
    _discoveredRooms = [];
    await _lan.startDiscovery();
    _lan.roomsStream.listen((rooms) {
      _discoveredRooms = rooms;
      _scheduleNotify();
    });
  }

  // ── LAN CLIENT: connect ────────────────────────────────────────────────────
  Future<bool> connectToRoom({
    required LanRoomDescriptor room,
    required String playerId,
    required String playerName,
  }) async {
    _setLoadState(OfflineLoadState.loading);
    _clientPlayerId = playerId;
    _clientPlayerName = playerName;
    _isLanHost = false;
    _lanConnected = false;
    _clientEngineReady = false;
    _pendingSnapshot = null;

    // Subscribe BEFORE connecting so joinAck is never missed
    _subscribeLanMessages();

    try {
      await _lan.connectToHost(
        room: room,
        playerId: playerId,
        playerName: playerName,
      );
      _lanConnected = true;
      AppLogger.info('Connected to ${room.hostName}, waiting for joinAck…');
      return true;
    } catch (e) {
      _lanError = 'Could not connect: $e';
      _setLoadState(
        OfflineLoadState.error,
        error: _lanError!,
        kind: OfflineErrorKind.connectionFailed,
      );
      return false;
    }
  }

  /// Joiner: abandon a connection that did not end in the lobby (timeout,
  /// refused). Discovery keeps running so another room can be picked.
  Future<void> leaveLanRoom() async {
    if (_isLanHost) return;
    await _msgSub?.cancel();
    await _disconnSub?.cancel();
    _msgSub = null;
    _disconnSub = null;
    await _lan.disconnectFromHost();
    _clientPlayerId = null;
    _clientPlayerName = null;
    reset();
  }

  /// Leave LAN play for good (host backed out of the lobby, anyone left the
  /// game screen or pressed "Back to menu"): the host tells everyone the
  /// room is closed and stops advertising it; a joiner disconnects. The
  /// provider outlives these screens (it belongs to the Offline menu), so
  /// without this a host's room would stay discoverable after they left.
  /// A LAN game cannot be resumed alone, so the host's session is ended
  /// rather than offered for "Resume".
  Future<void> leaveLan() async {
    final wasLan = _session?.mode == OfflineMode.lan || _lan.isRunning;
    if (!wasLan) return;
    if (_isLanHost && _session != null) {
      _lan.broadcastMessage(
        LanMessage(
          type: LanMessageType.leave,
          senderId: 'host',
          payload: {'reason': LanLeaveReason.hostQuit},
          ts: DateTime.now().millisecondsSinceEpoch,
        ),
      );
      await _repo.endSession(_session!.id);
    }
    _snapshotTimer?.cancel();
    await _msgSub?.cancel();
    await _peerSub?.cancel();
    await _disconnSub?.cancel();
    _msgSub = null;
    _peerSub = null;
    _disconnSub = null;
    await _lan.stop();
    _clientPlayerId = null;
    _clientPlayerName = null;
    reset();
  }

  /// Host: re-announce the room (app resumed, network changed).
  Future<void> refreshLanAdvertising() async {
    if (!_isLanHost) return;
    await _lan.refreshAdvertising();
    _scheduleNotify();
  }

  // ── Chat ───────────────────────────────────────────────────────────────────
  void sendChat(String text) {
    if (text.trim().isEmpty) return;
    final myId = _isLanHost
        ? (_session?.players.firstOrNull?.id ?? '')
        : (_clientPlayerId ?? '');
    final myName = _isLanHost
        ? (_session?.players.firstOrNull?.name ?? 'Host')
        : (_clientPlayerName ?? 'Player');

    final msg = LanMessage(
      type: LanMessageType.chat,
      senderId: myId,
      payload: {'name': myName, 'text': text.trim()},
      ts: DateTime.now().millisecondsSinceEpoch,
    );

    // Always add locally immediately (not incoming, so don't increment unread)
    _addChat(
      myId,
      myName,
      text.trim(),
      DateTime.fromMillisecondsSinceEpoch(msg.ts),
      isIncoming: false,
    );

    if (_isLanHost) {
      _lan.broadcastMessage(msg);
    } else {
      _lan.sendAction(msg);
    }
  }

  void _addChat(
    String id,
    String name,
    String text,
    DateTime ts, {
    bool isIncoming = false,
  }) {
    _chatMessages.add(
      LanChatMessage(senderId: id, senderName: name, text: text, ts: ts),
    );
    if (isIncoming) _unreadChatCount++;
    _scheduleNotify();
  }

  void clearUnreadChat() {
    _unreadChatCount = 0;
    _scheduleNotify();
  }

  /// Host: disconnect a player from the lobby.
  void kickLanPlayer(String playerId) {
    if (!_isLanHost) return;
    _lan.kickPeer(playerId);
  }

  // ── Message dispatch ───────────────────────────────────────────────────────
  void _onLanMessage(LanMessage msg) {
    AppLogger.info('LAN ← ${msg.type} (host=$_isLanHost)');
    if (_isLanHost) {
      _onHostReceived(msg);
    } else {
      _onClientReceived(msg);
    }
  }

  // ── HOST: handle incoming from clients ─────────────────────────────────────
  void _onHostReceived(LanMessage msg) {
    switch (msg.type) {
      case LanMessageType.playerAction:
        if (_state == null || _engine == null) return;
        final ev = msg.payload['event'] as Map<String, dynamic>?;
        if (ev == null) return;
        try {
          final action = ev['action'] as String? ?? ev['type'] as String? ?? '';
          if (action == 'advance') {
            _state = _engine!.advanceTurn();
          } else {
            final event = _parseEvent(ev);
            if (event != null) {
              _state = _engine!.handleEvent(event);
            } else {
              AppLogger.warning('Host: unknown action "$action"');
              return;
            }
          }
          _onEngineStateChanged();
          _scheduleNotify();
          _broadcastState();
        } catch (e) {
          AppLogger.warning('Host: playerAction error: $e');
        }

      case LanMessageType.chat:
        // Add to host list and relay to other clients
        final name = msg.payload['name'] as String? ?? 'Player';
        final text = msg.payload['text'] as String? ?? '';
        _addChat(
          msg.senderId,
          name,
          text,
          DateTime.fromMillisecondsSinceEpoch(msg.ts),
          isIncoming: true,
        );
        _lan.broadcastMessageExcept(msg, msg.senderId);

      default:
        break;
    }
  }

  // ── CLIENT: handle incoming from host ──────────────────────────────────────
  void _onClientReceived(LanMessage msg) {
    switch (msg.type) {
      case LanMessageType.joinAck:
        if (_session != null) return; // already processed
        try {
          final d = LanRoomDescriptor.fromJson(msg.payload);
          _session = OfflineSession(
            id: d.sessionId,
            mode: OfflineMode.lan,
            gameType: d.gameType,
            config: GameConfig(
              maxRounds: d.maxRounds,
              turnTimerSeconds: d.turnTimerSeconds,
              allowSkip: d.allowSkip,
              allowSpicy: d.allowSpicy,
            ),
            players: [
              OfflinePlayer(
                id: _clientPlayerId ?? _uuid.v4(),
                name: _clientPlayerName ?? 'Player',
                seatOrder: 0,
              ),
            ],
            packId: '',
            packName: d.packName,
            createdAt: DateTime.now(),
          );
          // Init engine without cards (client doesn't have the pack)
          _initClientEngine(_session!);
          AppLogger.info('Client: joinAck ok — ${d.gameType} "${d.packName}"');
        } catch (e) {
          AppLogger.error('Client: joinAck failed', error: e);
        }

      case LanMessageType.lobbyUpdate:
        final players = <OfflinePlayer>[
          for (final p in (msg.payload['players'] as List? ?? const []))
            if (p is Map && p['id'] is String && p['name'] is String)
              OfflinePlayer(
                id: p['id'] as String,
                name: p['name'] as String,
                seatOrder: p['seat'] as int? ?? 0,
                isConnected: p['connected'] as bool? ?? true,
              ),
        ];
        if (_session != null) {
          _session = _session!.copyWithPlayers(players);

          // The host seats joiners under the id they joined with, so our
          // own id is in the list. Matching by name would let two players
          // called "Sara" swap identities; the name is only a fallback for
          // hosts on older builds that assigned their own ids.
          final myEntry =
              players.where((p) => p.id == _clientPlayerId).firstOrNull ??
              players.where((p) => p.name == _clientPlayerName).singleOrNull;
          if (myEntry != null && myEntry.id != _clientPlayerId) {
            AppLogger.info(
              'Client: adopting host-assigned ID '
              '${myEntry.id} (was $_clientPlayerId)',
            );
            _clientPlayerId = myEntry.id;
          }

          AppLogger.info(
            'Client: lobby has ${players.length} players: '
            '${players.map((p) => p.name).join(', ')}',
          );

          if (!_clientEngineReady) {
            _initClientEngineWithIds(players.map((p) => p.id).toList());
          }
          if (_pendingSnapshot != null) {
            _tryApplySnapshot(_pendingSnapshot!);
          }
          _scheduleNotify();
        }

      case LanMessageType.startGame:
        // Game state will follow immediately — just log
        AppLogger.info('Client: startGame signal received');

      case LanMessageType.gameState:
        final snap = msg.payload['snapshot'] as Map<String, dynamic>?;
        if (snap != null) {
          AppLogger.info('Client: gameState received');
          _tryApplySnapshot(snap);
        }

      case LanMessageType.chat:
        // Only add if not from myself (already added locally in sendChat)
        if (msg.senderId == _clientPlayerId) break;
        final name = msg.payload['name'] as String? ?? 'Player';
        final text = msg.payload['text'] as String? ?? '';
        _addChat(
          msg.senderId,
          name,
          text,
          DateTime.fromMillisecondsSinceEpoch(msg.ts),
          isIncoming: true,
        );

      case LanMessageType.ping:
        // Send pong with our playerId so host can find us in _peers
        _lan.sendPong(_clientPlayerId ?? _session?.id ?? '');

      case LanMessageType.leave:
        final reason = msg.payload['reason'] as String? ?? '';
        if (reason == LanLeaveReason.hostQuit) {
          _setLoadState(
            OfflineLoadState.error,
            error: 'The host left the game.',
            kind: OfflineErrorKind.hostLeft,
          );
        } else if (reason == LanLeaveReason.roomFull) {
          _setLoadState(
            OfflineLoadState.error,
            error: 'The room is full.',
            kind: OfflineErrorKind.roomFull,
          );
        } else if (reason == LanLeaveReason.inProgress) {
          _setLoadState(
            OfflineLoadState.error,
            error: 'The game has already started.',
            kind: OfflineErrorKind.gameInProgress,
          );
        } else {
          _setLoadState(
            OfflineLoadState.error,
            error: 'You were removed from the room by the host.',
            kind: OfflineErrorKind.removedByHost,
          );
        }

      default:
        break;
    }
  }

  // ── Client engine helpers ──────────────────────────────────────────────────

  /// Create engine without cards. Player IDs will be set when lobbyUpdate arrives.
  void _initClientEngine(OfflineSession session) {
    final factory = gameRegistry[session.gameType];
    if (factory == null) {
      AppLogger.error('Client: no engine for ${session.gameType}');
      return;
    }
    _engine = factory(session.config, <dynamic>[]);
    // Don't init player order yet — wait for lobbyUpdate
    _clientEngineReady = false;
    _loadState = OfflineLoadState.lobby;
    _scheduleNotify();
  }

  /// Init engine player order once we have the full player list from lobbyUpdate.
  void _initClientEngineWithIds(List<String> ids) {
    if (_engine == null || ids.isEmpty) return;
    try {
      if (_engine is TruthOrDareEngine)
        (_engine as TruthOrDareEngine).init(playerOrder: ids);
      else if (_engine is NeverHaveIEverEngine)
        (_engine as NeverHaveIEverEngine).init(ids);
      else if (_engine is MemeGameEngine)
        (_engine as MemeGameEngine).init(ids);
      _clientEngineReady = true;
      AppLogger.info('Client engine ready with players: $ids');
    } catch (e) {
      AppLogger.warning('Client: engine init failed: $e');
    }
  }

  void _tryApplySnapshot(Map<String, dynamic> snapshot) {
    if (_engine == null) {
      _pendingSnapshot = snapshot;
      AppLogger.warning('Client: engine null, queuing snapshot');
      return;
    }

    // If engine not yet init'd with players, try now
    if (!_clientEngineReady && _session != null) {
      final ids = _session!.players.map((p) => p.id).toList();
      _initClientEngineWithIds(ids);
    }

    if (!_clientEngineReady) {
      _pendingSnapshot = snapshot;
      AppLogger.warning('Client: engine not ready, queuing snapshot');
      return;
    }

    try {
      _engine!.restoreFromSnapshot(snapshot);
      _state = _engine!.currentState;
      _loadState = OfflineLoadState.ready;
      _pendingSnapshot = null;
      _scheduleNotify();
      AppLogger.info('Client: snapshot applied, state=${_state.runtimeType}');
    } catch (e, st) {
      AppLogger.error(
        'Client: restoreFromSnapshot failed',
        error: e,
        stackTrace: st,
      );
    }
  }

  // ── Client: send action to host ────────────────────────────────────────────
  Future<void> sendLanAction(Map<String, dynamic> payload) async {
    if (_isLanHost || !_lanConnected) return;
    // Wrap in 'event' key for host's _onHostReceived
    final wrapped = payload.containsKey('event') ? payload : {'event': payload};
    _lan.sendAction(
      LanMessage(
        type: LanMessageType.playerAction,
        senderId: _clientPlayerId ?? '',
        payload: wrapped,
        ts: DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }

  // ── Parse event ────────────────────────────────────────────────────────────
  GameEngineEvent? _parseEvent(Map<String, dynamic> m) {
    final action = m['action'] as String? ?? m['type'] as String? ?? '';
    final userId = m['user_id'] as String? ?? m['userId'] as String? ?? '';
    final ts = m['ts'] as int? ?? DateTime.now().millisecondsSinceEpoch;
    return switch (action) {
      // ── ToD ──────────────────────────────────────────────────────────────
      'tod_choice' || 'choice' => TodChoiceEvent(
        userId: userId,
        ts: ts,
        cardType: (m['card_type'] ?? m['cardType']) == 'dare'
            ? TodCardType.dare
            : TodCardType.truth,
      ),
      'tod_complete' || 'complete' => TodCompleteEvent(
        userId: userId,
        ts: ts,
        response: m['response'] as String? ?? '',
        proofImageB64: m['proof_image'] as String? ?? '',
      ),
      'tod_react' || 'react' => TodReactEvent(
        userId: userId,
        ts: ts,
        emoji: m['emoji'] as String? ?? '👍',
      ),
      'tod_vote_response' ||
      'vote_response' => TodVoteResponseEvent(userId: userId, ts: ts),
      'tod_skip' || 'skip' => TodSkipEvent(userId: userId, ts: ts),
      // ── NHIE ─────────────────────────────────────────────────────────────
      'nhie_vote' => NhieVoteEvent(
        userId: userId,
        ts: ts,
        haveI: m['have_i'] as bool? ?? false,
        message: m['message'] as String? ?? '',
      ),
      'nhie_react' => NhieReactionEvent(
        userId: userId,
        ts: ts,
        sticker: m['sticker'] as String? ?? '',
      ),
      // ── Meme ─────────────────────────────────────────────────────────────
      'meme_submit' => MemeSubmitEvent(
        userId: userId,
        ts: ts,
        caption: m['caption'] as String? ?? '',
        stickerChoice: m['sticker_choice'] as String? ?? '',
      ),
      'meme_vote' => MemeVoteEvent(
        userId: userId,
        ts: ts,
        targetUserId: m['target_user_id'] as String? ?? '',
      ),
      'meme_react' => MemeReactEvent(
        userId: userId,
        ts: ts,
        targetUserId: m['target_user_id'] as String? ?? '',
        emoji: m['emoji'] as String? ?? '👍',
      ),
      _ => null,
    };
  }

  // ── Broadcast state from host ──────────────────────────────────────────────
  void _broadcastState() {
    if (!_isLanHost || _engine == null || _session == null) return;
    _lan.broadcastGameState(_session!.id, _engine!.serializeState());
  }

  // ── Engine init (host / pass-and-play) ────────────────────────────────────
  Future<void> _initEngine(
    OfflineSession session, {
    required bool isLanClient,
  }) async {
    if (isLanClient) {
      // Client: create engine without cards, player IDs set later
      _initClientEngine(session);
      return;
    }
    final cards = await _loadCards(session);
    final factory = gameRegistry[session.gameType];
    if (factory == null) throw Exception('No engine for ${session.gameType}');
    _engine = factory(session.config, cards);
    final ids = session.players.map((p) => p.id).toList();
    if (_engine is TruthOrDareEngine)
      (_engine as TruthOrDareEngine).init(playerOrder: ids);
    else if (_engine is NeverHaveIEverEngine)
      (_engine as NeverHaveIEverEngine).init(ids);
    else if (_engine is MemeGameEngine)
      (_engine as MemeGameEngine).init(ids);
    // Cards exist but none is playable with these settings (e.g. an all-18+
    // pack with 18+ off): fail with a clear message instead of a game
    // that opens on an empty card.
    if (!offlineHasOpeningCard(_engine!.currentState)) {
      throw OfflineNoCardsException(session.packName);
    }
  }

  Future<List<dynamic>> _loadCards(OfflineSession session) async {
    final todCards = await TodRepository.instance.loadCardsFromCache(
      packId: session.packId,
      language: session.config.language,
      allowSpicy: session.config.allowSpicy,
    );
    if (todCards.isEmpty && session.packId.isNotEmpty)
      throw OfflineNoCardsException(session.packName);
    return switch (session.gameType) {
      GameType.neverHaveIEver => todCards.map((c) {
        var t = c.content;
        for (final p in ['Never have I ever ', 'never have I ever '])
          if (t.startsWith(p)) {
            t = t.substring(p.length);
            break;
          }
        if (t.isNotEmpty) t = t[0].toUpperCase() + t.substring(1);
        return NhieCard(id: c.id, content: t, difficulty: c.difficulty.name);
      }).toList(),
      GameType.memeGame =>
        todCards.map((c) => MemePrompt(id: c.id, caption: c.content)).toList(),
      _ => todCards,
    };
  }

  // ── Peer subscription (host only) ─────────────────────────────────────────
  void _subscribePeers() {
    _peerSub?.cancel();
    _peerSub = _lan.peerStream.listen((peers) {
      _lanPeers = peers;
      if (_isLanHost && _session != null) {
        final all = lanSeatPlayers(
          current: _session!.players,
          peers: [for (final p in peers) (id: p.playerId, name: p.playerName)],
          gameStarted: _state != null,
        );
        _session = _session!.copyWithPlayers(all);
        _lan.updateAdvertisedRoom(
          playerCount: all.where((p) => p.isConnected).length,
        );

        // Re-init engine player order if game not started yet
        if (_state == null && _engine != null) {
          final ids = all.map((p) => p.id).toList();
          try {
            if (_engine is TruthOrDareEngine)
              (_engine as TruthOrDareEngine).init(playerOrder: ids);
            else if (_engine is NeverHaveIEverEngine)
              (_engine as NeverHaveIEverEngine).init(ids);
            else if (_engine is MemeGameEngine)
              (_engine as MemeGameEngine).init(ids);
            AppLogger.info('Host engine re-inited: ${ids.length} players');
          } catch (e) {
            AppLogger.warning('Host engine re-init failed: $e');
          }
        }

        _lan.broadcastLobbyUpdate(_session!.id, all);

        // If game running, send state to new joiner
        if (_state != null) {
          Future.delayed(const Duration(milliseconds: 500), _broadcastState);
        }
      }
      _scheduleNotify();
    });
  }

  // ── Message subscription ───────────────────────────────────────────────────
  void _subscribeLanMessages() {
    _msgSub?.cancel();
    _msgSub = _lan.messageStream.listen(
      _onLanMessage,
      onError: (e) => AppLogger.warning('LAN stream error: $e'),
    );

    _disconnSub?.cancel();
    _disconnSub = _lan.disconnectStream.listen((playerId) {
      // Joiner: our own connection to the host ended without a "leave"
      // message (host app killed, Wi-Fi lost, host went silent).
      if (!_isLanHost && playerId == _clientPlayerId) {
        if (_loadState != OfflineLoadState.error &&
            _loadState != OfflineLoadState.gameOver) {
          _lanConnected = false;
          _setLoadState(
            OfflineLoadState.error,
            error: 'Lost connection to the host.',
            kind: OfflineErrorKind.connectionLost,
          );
        }
        return;
      }
      if (_session != null) {
        _session = _session!.copyWithPlayers(
          _session!.players
              .map((p) => p.id == playerId ? p.copyWith(isConnected: false) : p)
              .toList(),
        );
        if (_settleDisconnectedPlayers()) {
          _onEngineStateChanged();
          _broadcastState();
        }
        _scheduleNotify();
      }
    });
  }

  // ── Snapshot ───────────────────────────────────────────────────────────────
  void _onEngineStateChanged() {
    // NHIE keeps going with an empty card when its deck runs out before the
    // round limit (ToD and Meme already end themselves). The engine is
    // shared with online play, so the offline rule lives here.
    final engine = _engine;
    if (engine is NeverHaveIEverEngine && offlineDeckExhausted(engine.currentState)) {
      engine.forceEnd();
      _state = engine.currentState;
    }
    _settleDisconnectedPlayers();
    _eventsSinceSnapshot++;
    if (_engine?.isGameOver == true) {
      _loadState = OfflineLoadState.gameOver;
      _repo.endSession(_session?.id ?? '');
    }
    if (_eventsSinceSnapshot >= _snapshotInterval) {
      _persistSnapshot();
      _eventsSinceSnapshot = 0;
    }
  }

  void _startSnapshotTimer() {
    _snapshotTimer?.cancel();
    _snapshotTimer = Timer.periodic(
      const Duration(seconds: 15),
      (_) => _persistSnapshot(),
    );
  }

  Future<void> _persistSnapshot() async {
    if (_session == null || _engine == null) return;
    try {
      await _repo.updateSnapshot(
        _session!.id,
        jsonEncode(_engine!.serializeState()),
      );
    } catch (_) {}
  }

  // ── Notify helpers ─────────────────────────────────────────────────────────

  /// Schedule notification for next microtask — avoids calling during build.
  void _scheduleNotify() {
    if (_disposed) return;
    // Use microtask so we never call notifyListeners() synchronously
    // from a socket callback while Flutter is building
    scheduleMicrotask(() {
      if (!_disposed) notifyListeners();
    });
  }

  void _setLoadState(
    OfflineLoadState s, {
    String? error,
    OfflineErrorKind kind = OfflineErrorKind.other,
  }) {
    _loadState = s;
    _error = error;
    _errorKind = kind;
    _scheduleNotify();
  }

  // ── Public helpers ─────────────────────────────────────────────────────────
  void endGame() {
    _loadState = OfflineLoadState.gameOver;
    _repo.endSession(_session?.id ?? '');
    _scheduleNotify();
  }

  void reset() {
    _session = null;
    _engine = null;
    _state = null;
    _loadState = OfflineLoadState.idle;
    _error = null;
    _errorKind = OfflineErrorKind.other;
    _isLanHost = false;
    _discoveredRooms = [];
    _lanPeers = [];
    _lanConnected = false;
    _chatMessages.clear();
    _unreadChatCount = 0;
    _pendingSnapshot = null;
    _clientEngineReady = false;
    _scheduleNotify();
  }

  // ── Helpers ────────────────────────────────────────────────────────────────
  static const _dataPort = kLanDataPort;

  bool _settling = false;

  /// Host, mid-game: keep the round moving when a seated player has dropped
  /// out (see [settleDisconnectedPlayers]). Returns true if it changed the
  /// game.
  bool _settleDisconnectedPlayers() {
    final engine = _engine;
    final session = _session;
    if (_settling || !_isLanHost || engine == null || session == null) {
      return false;
    }
    if (_state == null || engine.isGameOver) return false;
    final gone = {
      for (final p in session.players)
        if (!p.isConnected) p.id,
    };
    if (gone.isEmpty) return false;
    _settling = true;
    try {
      final changed = settleDisconnectedPlayers(
        engine,
        gone: gone,
        hostId: session.players.first.id,
      );
      if (changed) _state = engine.currentState;
      return changed;
    } finally {
      _settling = false;
    }
  }

  /// Host admission policy (see [LanAdmission]): players already seated may
  /// always reconnect; new players are refused once the game has started or
  /// the room is full.
  String? _admitLanPlayer(String playerId) {
    final s = _session;
    if (s == null) return null;
    final seated = s.players.any((p) => p.id == playerId);
    if (seated) return null;
    if (_state != null) return LanLeaveReason.inProgress;
    if (s.players.length >= kLanMaxPlayers) return LanLeaveReason.roomFull;
    return null;
  }

  @override
  void dispose() {
    _disposed = true;
    _snapshotTimer?.cancel();
    // If we're the host, broadcast quit so all clients know to leave
    if (_isLanHost && _session != null) {
      try {
        _lan.broadcastMessage(
          LanMessage(
            type: LanMessageType.leave,
            senderId: 'host',
            payload: {'reason': LanLeaveReason.hostQuit},
            ts: DateTime.now().millisecondsSinceEpoch,
          ),
        );
      } catch (_) {}
    }
    _msgSub?.cancel();
    _peerSub?.cancel();
    _disconnSub?.cancel();
    _lan.stop().ignore();
    super.dispose();
  }
}

/// Host seating: who is in the session after the connected-peer list
/// changed. Before the game starts the lobby simply mirrors who is
/// connected. Once it has started, seats are fixed (the engine's turn order
/// references them): a dropped player keeps their seat, marked
/// disconnected, and gets it back on rejoining with the same id.
@visibleForTesting
List<OfflinePlayer> lanSeatPlayers({
  required List<OfflinePlayer> current,
  required List<({String id, String name})> peers,
  required bool gameStarted,
}) {
  final host = current.first;
  if (!gameStarted) {
    return [
      host,
      for (final (i, p) in peers.indexed)
        OfflinePlayer(id: p.id, name: p.name, seatOrder: i + 1),
    ];
  }
  final connected = {for (final p in peers) p.id};
  return [
    for (final p in current)
      p.id == host.id ? p : p.copyWith(isConnected: connected.contains(p.id)),
  ];
}

/// True when the opening state shows a card/prompt (ToD draws on choice, so
/// it always starts fine).
@visibleForTesting
bool offlineHasOpeningCard(GameEngineState? state) => switch (state) {
  NhieState s => s.currentCard != null,
  MemeState s => s.currentPrompt != null,
  _ => true,
};

/// NHIE ran out of cards before reaching its round limit.
@visibleForTesting
bool offlineDeckExhausted(GameEngineState? state) =>
    state is NhieState && !state.isOver && state.currentCard == null;

/// Host-side rule for a seated LAN player who dropped out mid-game ([gone]):
/// play continues without them, using only the engines' own events, the
/// way the round timer already closes a round on stragglers.
///
/// * Meme, submitting: once every *connected* player has submitted, close
///   submissions (same event the round timer sends).
/// * Meme, voting: record a pass for each gone player (a pass already
///   counts toward round completion and scores nobody).
/// * Truth or Dare: a gone player's turn is skipped before they pick.
/// * Never Have I Ever: nothing to do here; the host's "Next card" only
///   waits for connected players (offline_play_screen.dart).
///
/// Returns true if the engine state changed.
@visibleForTesting
bool settleDisconnectedPlayers(
  BaseGameEngine engine, {
  required Set<String> gone,
  required String hostId,
}) {
  if (gone.isEmpty || engine.isGameOver) return false;
  final ts = DateTime.now().millisecondsSinceEpoch;
  var changed = false;

  final st = engine.currentState;
  if (st is MemeState) {
    if (st.phase == MemePhase.submitting) {
      final connected = st.playerOrder.where((id) => !gone.contains(id));
      final waitingOnlyForGone =
          connected.isNotEmpty &&
          connected.every(st.submissions.containsKey) &&
          st.playerOrder.any((id) => !st.submissions.containsKey(id));
      if (waitingOnlyForGone) {
        engine.handleEvent(MemeTimerExpiredEvent(userId: hostId, ts: ts));
        changed = true;
      }
    }
    final v = engine.currentState;
    if (v is MemeState && v.phase == MemePhase.voting) {
      for (final id in v.playerOrder) {
        if (!gone.contains(id)) continue;
        final now = engine.currentState as MemeState;
        if (now.phase != MemePhase.voting) break;
        if (now.votes.containsKey(id) || now.passes.contains(id)) continue;
        engine.handleEvent(MemePassEvent(userId: id, ts: ts));
        changed = true;
      }
    }
  } else if (st is TodState) {
    // Bounded: at most one lap, even if everyone but the host is gone.
    for (var i = 0; i < st.playerOrder.length; i++) {
      final now = engine.currentState as TodState;
      if (now.isOver ||
          now.phase != TodTurnPhase.choosingType ||
          !gone.contains(now.currentPlayerId)) {
        break;
      }
      engine.advanceTurn();
      changed = true;
    }
  }
  return changed;
}
